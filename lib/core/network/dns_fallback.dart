import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 系统 DNS 查不到域名时，改用公共 DNS（阿里 DoH）再查一次。
///
/// 有的运营商 DNS 会把个别站点（例如漫蛙）的查询直接丢掉，系统解析一直超时，
/// 但站点本身连得上。这里只在系统解析失败或超时时介入：系统能解析的域名完全照旧，
/// 用公共 DNS 查到的地址连接时，TLS 的 SNI 和证书校验仍然按原域名进行。
class DnsFallback {
  DnsFallback({
    Future<List<InternetAddress>> Function(String host)? systemLookup,
    Future<String> Function(Uri url)? fetch,
    this.systemTimeout = const Duration(seconds: 4),
    DateTime Function()? clock,
  }) : _systemLookup = systemLookup ?? InternetAddress.lookup,
       _fetch = fetch ?? _fetchDirect,
       _clock = clock ?? DateTime.now;

  /// 阿里公共 DNS 的 JSON 接口，用 IP 直连，不依赖系统 DNS。
  static const List<String> endpoints = <String>['https://223.5.5.5/resolve', 'https://223.6.6.6/resolve'];

  /// 系统解析成功的结果记多久，免得每条新连接都再查一次。
  static const Duration systemOkFor = Duration(minutes: 1);

  /// 公共 DNS 结果的缓存时长范围（实际取记录的 TTL，夹在这个范围里）。
  static const Duration minCache = Duration(minutes: 5);
  static const Duration maxCache = Duration(minutes: 30);

  final Future<List<InternetAddress>> Function(String host) _systemLookup;
  final Future<String> Function(Uri url) _fetch;
  final DateTime Function() _clock;
  final Duration systemTimeout;

  final Map<String, DateTime> _systemOk = <String, DateTime>{};
  final Map<String, ({List<InternetAddress> addresses, DateTime expires})> _cache =
      <String, ({List<InternetAddress> addresses, DateTime expires})>{};
  final Map<String, Future<List<InternetAddress>?>> _pending = <String, Future<List<InternetAddress>?>>{};

  /// 系统能解析时返回 null（照常连接）；系统解析不了、公共 DNS 查到了时返回要连的地址。
  /// 公共 DNS 也查不到时返回 null，让连接照常失败、报原来的错。
  Future<List<InternetAddress>?> overrideFor(String host) {
    if (InternetAddress.tryParse(host) != null || host == 'localhost') return Future<List<InternetAddress>?>.value();
    final now = _clock();
    final cached = _cache[host];
    if (cached != null && cached.expires.isAfter(now)) return Future<List<InternetAddress>?>.value(cached.addresses);
    final ok = _systemOk[host];
    if (ok != null && ok.isAfter(now)) return Future<List<InternetAddress>?>.value();
    // whenComplete 的回调不能返回 remove 的结果：那正是这个 future 本身，会自己等自己。
    return _pending.putIfAbsent(
      host,
      () => _resolve(host).whenComplete(() {
        _pending.remove(host);
      }),
    );
  }

  Future<List<InternetAddress>?> _resolve(String host) async {
    try {
      final found = await _systemLookup(host).timeout(systemTimeout);
      if (found.isNotEmpty) {
        _systemOk[host] = _clock().add(systemOkFor);
        return null;
      }
    } on Object {
      // 解析失败或超时，往下用公共 DNS。
    }
    for (final endpoint in endpoints) {
      try {
        final uri = Uri.parse(endpoint).replace(queryParameters: <String, String>{'name': host, 'type': 'A'});
        final answers = parseDohAnswer(await _fetch(uri));
        if (answers.isEmpty) continue;
        final ttl = answers.map((answer) => answer.ttl).reduce((a, b) => a < b ? a : b);
        final seconds = ttl.clamp(minCache.inSeconds, maxCache.inSeconds);
        final addresses = <InternetAddress>[for (final answer in answers) answer.address];
        _cache[host] = (addresses: addresses, expires: _clock().add(Duration(seconds: seconds)));
        return addresses;
      } on Object {
        continue;
      }
    }
    return null;
  }

  static Future<String> _fetchDirect(Uri url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..findProxy = (_) => 'DIRECT';
    try {
      final request = await client.getUrl(url);
      request.headers.set(HttpHeaders.acceptHeader, 'application/dns-json');
      final response = await request.close().timeout(const Duration(seconds: 6));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('公共 DNS 返回了 ${response.statusCode}', uri: url);
      }
      return await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 6));
    } finally {
      client.close(force: true);
    }
  }
}

/// 解析 DoH 的 JSON 应答，只取 A 记录（跳过 CNAME 等）。查无此域名或格式不对时返回空列表。
List<({InternetAddress address, int ttl})> parseDohAnswer(String body) {
  final Object? data;
  try {
    data = jsonDecode(body);
  } on FormatException {
    return const <({InternetAddress address, int ttl})>[];
  }
  if (data is! Map || data['Status'] != 0) return const <({InternetAddress address, int ttl})>[];
  final answers = data['Answer'];
  if (answers is! List) return const <({InternetAddress address, int ttl})>[];
  return <({InternetAddress address, int ttl})>[
    for (final answer in answers)
      if (answer is Map && answer['type'] == 1 && answer['data'] is String)
        if (InternetAddress.tryParse(answer['data'] as String) case final address?
            when address.type == InternetAddressType.IPv4)
          (address: address, ttl: answer['TTL'] is int ? answer['TTL'] as int : 300),
  ];
}

/// 给 [HttpClient] 装上 DNS 兜底。走代理时由代理解析域名，这里不介入。
void installDnsFallback(HttpClient client, DnsFallback dns) {
  client.connectionFactory = (Uri uri, String? proxyHost, int? proxyPort) async {
    if (proxyHost != null && proxyPort != null) return Socket.startConnect(proxyHost, proxyPort);
    final secure = uri.isScheme('https');
    final port = uri.port;
    final addresses = await dns.overrideFor(uri.host);
    if (addresses == null || addresses.isEmpty) {
      return secure ? SecureSocket.startConnect(uri.host, port) : Socket.startConnect(uri.host, port);
    }
    final task = await Socket.startConnect(addresses.first, port);
    if (!secure) return task;
    // 连的是公共 DNS 给的 IP，TLS 握手仍然用原域名（SNI 和证书校验都按域名）。
    return ConnectionTask.fromSocket(
      task.socket.then((socket) => SecureSocket.secure(socket, host: uri.host)),
      task.cancel,
    );
  };
}
