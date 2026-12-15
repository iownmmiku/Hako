import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

import '../database/daos/source_kv_dao.dart';
import '../log/logger.dart';
import '../storage/settings.dart' as model;
import '../storage/settings_store.dart';
import 'cookies.dart';
import 'dns_fallback.dart';
import 'proxy.dart';
import 'rate_limiter.dart';

/// 一次 HTTP 请求的摘要，源调试台用它展示请求记录。
class RequestRecord {
  const RequestRecord({
    required this.time,
    required this.sourceId,
    required this.method,
    required this.url,
    required this.duration,
    this.statusCode,
    this.error,
    this.responseBytes,
  });

  final DateTime time;
  final String sourceId;

  /// 大写的 HTTP 方法名。
  final String method;
  final String url;
  final Duration duration;
  final int? statusCode;
  final String? error;
  final int? responseBytes;

  bool get ok => statusCode != null && statusCode! >= 200 && statusCode! < 400;
}

/// 请求记录的总线：保留最近若干条，并向监听者（调试台）广播。
class RequestLog {
  RequestLog({this.maxRecords = 500});

  final int maxRecords;
  final List<RequestRecord> _records = <RequestRecord>[];
  final StreamController<RequestRecord> _controller =
      StreamController<RequestRecord>.broadcast();

  List<RequestRecord> get records => List.unmodifiable(_records);

  Stream<RequestRecord> get onRequest => _controller.stream;

  void add(RequestRecord record) {
    _records.add(record);
    if (_records.length > maxRecords) {
      _records.removeRange(0, _records.length - maxRecords);
    }
    if (!_controller.isClosed) _controller.add(record);
  }

  void clear() => _records.clear();
}

/// 网络错误的分类，界面据此给出有针对性的提示。
enum NetworkErrorKind {
  timeout,
  connection,
  proxy,
  cancelled,
  http,
  tls,
  unknown,
}

class NetworkException implements Exception {
  const NetworkException(this.kind, this.message, {this.statusCode, this.url});

  final NetworkErrorKind kind;
  final String message;
  final int? statusCode;
  final String? url;

  @override
  String toString() => 'NetworkException(${kind.name}, $message'
      '${statusCode != null ? ', http $statusCode' : ''})';
}

/// 给用户看的错误文案。
String describeNetworkError(NetworkException error) {
  final blocked = _blockedSiteName(error.url);
  if (blocked != null &&
      const <NetworkErrorKind>{
        NetworkErrorKind.timeout,
        NetworkErrorKind.connection,
        NetworkErrorKind.tls,
        NetworkErrorKind.unknown,
      }.contains(error.kind)) {
    return '$blocked 在中国大陆无法直连，需要代理。开了代理或 VPN 的话，到「我的 → 网络」选「跟随系统」或手动填写代理';
  }
  return switch (error.kind) {
    NetworkErrorKind.timeout => '连接超时，请检查网络或代理设置',
    NetworkErrorKind.connection => '无法连接服务器，可能需要代理才能访问',
    NetworkErrorKind.proxy => '代理连接失败，请检查代理设置',
    NetworkErrorKind.cancelled => '请求已取消',
    NetworkErrorKind.tls => '安全连接失败（证书校验未通过），所在网络可能拦截了这个站点',
    NetworkErrorKind.http => '服务器返回了 ${error.statusCode}',
    NetworkErrorKind.unknown => error.message,
  };
}

/// 已知在中国大陆被屏蔽（DNS 污染加 SNI 阻断）的站点。连不上时直接说明原因，免得用户反复排查自己的网络。
String? _blockedSiteName(String? url) {
  final host = url == null ? null : Uri.tryParse(url)?.host.toLowerCase();
  if (host == null || host.isEmpty) return null;
  bool under(String domain) => host == domain || host.endsWith('.$domain');
  if (under('bgm.tv') || under('bangumi.tv') || under('chii.in')) return 'Bangumi';
  return null;
}

NetworkException mapDioError(Object error, {String? url}) {
  if (error is! DioException) {
    return NetworkException(
      NetworkErrorKind.unknown,
      error.toString(),
      url: url,
    );
  }
  final message = error.message ?? '';
  final isProxy = message.toLowerCase().contains('proxy');
  final kind = switch (error.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => NetworkErrorKind.timeout,
    DioExceptionType.connectionError => isProxy
        ? NetworkErrorKind.proxy
        : NetworkErrorKind.connection,
    DioExceptionType.badCertificate => NetworkErrorKind.tls,
    DioExceptionType.cancel => NetworkErrorKind.cancelled,
    DioExceptionType.badResponse => NetworkErrorKind.http,
    _ => NetworkErrorKind.unknown,
  };
  return NetworkException(
    kind,
    message.isEmpty ? error.type.name : message,
    statusCode: error.response?.statusCode,
    url: url ?? error.requestOptions.uri.toString(),
  );
}

/// 全应用共用的 HTTP 客户端工厂。
///
/// 每个内容源拿到的是独立的 Dio：自己的 Cookie 罐、限速器、UA。
/// 代理和超时取自全局设置，设置变化后已有的客户端会在下次获取时重建。
class AppHttpClient {
  AppHttpClient({
    required SettingsStore settings,
    required this.kv,
    required this.log,
    required this.requestLog,
    RateLimiterRegistry? limiters,
    ProxyResolver? proxyResolver,
    this.sourceUserAgent,
  }) : _settings = settings,
       _limiters = limiters ?? RateLimiterRegistry(),
       _proxyResolver = proxyResolver ?? ProxyResolver() {
    settings.addListener(_invalidate);
  }

  final SettingsStore _settings;

  /// 查某个源在清单里声明的 UA，没有声明返回 null。
  ///
  /// 封面、正文图片和下载不经过源脚本，也得用源自己的 UA：有的站（如 MangaDex）
  /// 见到自称浏览器、却没有浏览器 Cookie 的请求，会转去人机验证页，返回的就不是图片了。
  final Future<String?> Function(String sourceId)? sourceUserAgent;

  /// 已经查到的源 UA。查不到的不记，源可能稍后才装好。
  final Map<String, String> _sourceAgents = <String, String>{};

  /// 源私有存储，Cookie 罐的持久化走这里。
  final SourceKvDao kv;
  final Logger log;
  final RateLimiterRegistry _limiters;
  final ProxyResolver _proxyResolver;

  /// 全部请求的记录总线。
  final RequestLog requestLog;

  final Map<String, Dio> _clients = <String, Dio>{};
  final Map<String, Future<Dio>> _pending = <String, Future<Dio>>{};

  /// 系统 DNS 查不到时改用公共 DNS，所有客户端共用一份解析缓存。
  final DnsFallback _dns = DnsFallback();

  /// 每个源一个 Cookie 罐，网络请求和源脚本的 `Network.setCookies/getCookies` 共用同一个实例：
  /// PersistCookieJar 自带内存缓存，两个实例各写各的会互相看不见。
  final Map<String, PersistCookieJar> _jars = <String, PersistCookieJar>{};

  PersistCookieJar cookieJarFor(String sourceId) => _jars.putIfAbsent(
    sourceId,
    () => PersistCookieJar(
      storage: SourceCookieStorage(kv, sourceId),
      persistSession: true,
    ),
  );

  /// 默认的浏览器 UA。不少站点会对非浏览器 UA 做限制。
  static const String defaultUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  /// 取得某个源的客户端。[requestsPerSecond] 是该源的限速，
  /// 不传表示不限速（仅保留一个很小的间隔防止瞬间打满）。
  ///
  /// [limiterKey] 决定和谁共用限速器，默认是源本身。图片走单独的限速器：
  /// 图片服务器和接口服务器通常不是同一台，不该互相占用名额。
  ///
  /// 不传 [userAgent] 时先用源在清单里声明的 UA，源没声明才用浏览器 UA。
  Future<Dio> clientFor(
    String sourceId, {
    double? requestsPerSecond,
    String? userAgent,
    String? limiterKey,
  }) async {
    final settings = _settings.value;
    final ua = userAgent ?? await _declaredUserAgent(sourceId) ?? defaultUserAgent;
    final limiter = limiterKey ?? sourceId;
    final cacheKey =
        '$sourceId\u0000$limiter\u0000$ua\u0000${settings.requestTimeoutSeconds}'
        '\u0000${settings.proxyMode.name}\u0000${settings.proxyHost}'
        '\u0000${settings.proxyPort}';
    final existing = _clients[cacheKey];
    if (existing != null) return existing;
    // 并发请求同一个源时只创建一次。
    return _pending.putIfAbsent(cacheKey, () async {
      try {
        final dio = await _create(sourceId, limiter, ua, requestsPerSecond);
        _clients[cacheKey] = dio;
        return dio;
      } finally {
        _pending.remove(cacheKey);
      }
    });
  }

  Future<String?> _declaredUserAgent(String sourceId) async {
    final known = _sourceAgents[sourceId];
    if (known != null || sourceUserAgent == null) return known;
    try {
      final found = await sourceUserAgent!(sourceId);
      if (found == null || found.trim().isEmpty) return null;
      return _sourceAgents[sourceId] = found.trim();
    } catch (error) {
      log.w('http', '读取 $sourceId 的 UA 失败', error);
      return null;
    }
  }

  Future<Dio> _create(
    String sourceId,
    String limiterKey,
    String userAgent,
    double? requestsPerSecond,
  ) async {
    final settings = _settings.value;
    final proxyMode = switch (settings.proxyMode) {
      model.ProxyModeSetting.direct => ProxyMode.direct,
      model.ProxyModeSetting.system => ProxyMode.system,
      model.ProxyModeSetting.manual => ProxyMode.manual,
    };
    final proxyLine = await _proxyResolver.resolve(
      config: ProxyConfig(
        mode: proxyMode,
        host: settings.proxyHost,
        port: settings.proxyPort,
      ),
    );
    final timeout = Duration(seconds: settings.requestTimeoutSeconds);
    final dio = Dio(
      BaseOptions(
        connectTimeout: timeout,
        sendTimeout: timeout,
        receiveTimeout: timeout,
        headers: <String, String>{HttpHeaders.userAgentHeader: userAgent},
      ),
    );
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        if (proxyLine != null) {
          client.findProxy = (Uri uri) => proxyLine;
        }
        // 运营商 DNS 拦截个别站点（例如漫蛙）时，换公共 DNS 解析再连。
        installDnsFallback(client, _dns);
        return client;
      },
    );
    dio.interceptors.add(_RecordingInterceptor(sourceId, requestLog, log));
    dio.interceptors.add(CookieManager(cookieJarFor(sourceId)));
    dio.interceptors.add(
      _RateLimitInterceptor(
        _limiters.forSource(
          limiterKey,
          requestsPerSecond: requestsPerSecond,
        ),
      ),
    );
    return dio;
  }

  /// 清空该源的全部 Cookie（退出登录时用）。
  Future<void> clearCookies(String sourceId) async {
    await cookieJarFor(sourceId).deleteAll();
    _clients.removeWhere((key, _) => key.startsWith('$sourceId\u0000'));
  }

  /// 设置变化后丢弃缓存的客户端。
  void _invalidate() => _clients.clear();

  void dispose() {
    _settings.removeListener(_invalidate);
    for (final dio in _clients.values) {
      dio.close(force: true);
    }
    _clients.clear();
  }
}

class _RecordingInterceptor extends Interceptor {
  _RecordingInterceptor(this.sourceId, this.log, this.logger);

  final String sourceId;
  final RequestLog log;
  final Logger logger;

  static const String _startTimeKey = 'hako.startTime';

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) {
    options.extra[_startTimeKey] = DateTime.now();
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _record(
      options: response.requestOptions,
      statusCode: response.statusCode,
      bytes: _responseSize(response.data),
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _record(
      options: err.requestOptions,
      statusCode: err.response?.statusCode,
      bytes: _responseSize(err.response?.data),
      error: describeNetworkError(mapDioError(err)),
    );
    handler.next(err);
  }

  void _record({
    required RequestOptions options,
    int? statusCode,
    int? bytes,
    String? error,
  }) {
    final now = DateTime.now();
    final startTime = options.extra[_startTimeKey] as DateTime?;
    final duration = startTime == null
        ? Duration.zero
        : now.difference(startTime);
    final url = options.uri.toString();
    final method = options.method.toUpperCase();
    log.add(
      RequestRecord(
        time: now,
        sourceId: sourceId,
        method: method,
        url: url,
        duration: duration,
        statusCode: statusCode,
        error: error,
        responseBytes: bytes,
      ),
    );
    final outcome = error ?? '${statusCode ?? '?'} ${_humanBytes(bytes)}'.trim();
    logger.log(
      error == null ? LogLevel.debug : LogLevel.warning,
      'http',
      '$method ${_shortUrl(url)} → $outcome (${duration.inMilliseconds}ms)',
    );
  }

  static int? _responseSize(Object? data) => switch (data) {
    Uint8List bytes => bytes.length,
    List<int> list => list.length,
    String text => utf8.encode(text).length,
    Map() || List() => utf8.encode(jsonEncode(data)).length,
    _ => null,
  };

  static String _shortUrl(String url) =>
      url.length > 160 ? '${url.substring(0, 157)}...' : url;

  static String _humanBytes(int? bytes) {
    if (bytes == null) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

/// 在请求真正发出前排队等待限速名额。放在拦截器链最后，紧贴网络层。
class _RateLimitInterceptor extends Interceptor {
  _RateLimitInterceptor(this.limiter);

  final RateLimiter limiter;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    await limiter.acquire();
    handler.next(options);
  }
}
