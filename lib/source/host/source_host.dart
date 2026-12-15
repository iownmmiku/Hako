import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../core/database/daos/source_kv_dao.dart';
import '../../core/log/logger.dart';
import '../../core/network/client.dart';
import '../loader/manifest.dart';

/// 源脚本里 console.* 的一条输出。
class SourceConsoleEntry {
  const SourceConsoleEntry({
    required this.time,
    required this.sourceId,
    required this.level,
    required this.text,
  });

  final DateTime time;
  final String sourceId;

  /// debug / info / warn / error。
  final String level;
  final String text;
}

/// 全部源的 console 输出总线，源调试台订阅它。
class SourceConsoleLog {
  SourceConsoleLog({this.maxEntries = 500});

  final int maxEntries;
  final List<SourceConsoleEntry> _entries = <SourceConsoleEntry>[];
  final StreamController<SourceConsoleEntry> _controller =
      StreamController<SourceConsoleEntry>.broadcast();

  List<SourceConsoleEntry> get entries => List.unmodifiable(_entries);

  Stream<SourceConsoleEntry> get onEntry => _controller.stream;

  void add(SourceConsoleEntry entry) {
    _entries.add(entry);
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    if (!_controller.isClosed) _controller.add(entry);
  }

  void clear() => _entries.clear();
}

/// 宿主替某一个源办事：源脚本经桥发来的请求（`{op, ...}`）都在这里处理。
///
/// 每个源只能碰自己的东西：网络请求用它自己的客户端（Cookie 罐、限速），
/// 键值存储只读写它自己 sourceId 下的键。
class SourceHost {
  SourceHost({
    required this.manifest,
    required this.http,
    required this.kv,
    required this.log,
    this.console,
  });

  static const String dataPrefix = 'storage:';
  static const String settingPrefix = 'settings:';
  static const String accountKey = 'account:data';

  final SourceManifest manifest;
  final AppHttpClient http;
  final SourceKvDao kv;
  final Logger log;
  final SourceConsoleLog? console;

  String get sourceId => manifest.id;

  /// 桥的处理函数：返回 JSON 文本，交回脚本。
  Future<String?> handle(Map<String, dynamic> message) async {
    final op = message['op'];
    switch (op) {
      case 'http':
        final request = message['request'];
        if (request is! Map) throw ArgumentError('http 请求缺少 request');
        return jsonEncode(await performHttp(request.cast<String, dynamic>()));
      case 'log':
        _log('${message['level'] ?? 'info'}', '${message['text'] ?? ''}');
        return 'null';
      case 'getData':
        return await kv.read(sourceId, '$dataPrefix${_key(message)}') ?? 'null';
      case 'setData':
        await kv.write(sourceId, '$dataPrefix${_key(message)}', jsonEncode(message['value']));
        return 'true';
      case 'deleteData':
        await kv.remove(sourceId, '$dataPrefix${_key(message)}');
        return 'true';
      case 'getSetting':
        return await kv.read(sourceId, '$settingPrefix${_key(message)}') ?? 'null';
      case 'setSetting':
        await saveSetting(_key(message), message['value']);
        return 'true';
      case 'saveAccount':
        await saveAccount(message['data']);
        return 'true';
      case 'setCookies':
        await _setCookies(message);
        return 'true';
      case 'getCookies':
        return jsonEncode(<String, Object?>{'cookies': await _getCookies(message)});
      case 'setImageHeaders':
        await _setImageHeaders(message);
        return 'true';
      default:
        throw UnsupportedError('未知的桥请求：$op');
    }
  }

  // ─────────────── 设置与账号 ───────────────

  /// 用户在设置页保存过的值（没保存过的项不在里面，默认值由调用方补）。
  Future<Map<String, Object?>> loadConfig() async {
    final rows = await kv.readWithPrefix(sourceId, settingPrefix);
    final out = <String, Object?>{};
    rows.forEach((key, value) {
      try {
        out[key] = jsonDecode(value);
      } on FormatException {
        // 坏掉的值当作没设置过。
      }
    });
    return out;
  }

  Future<void> saveSetting(String key, Object? value) {
    return kv.write(sourceId, '$settingPrefix$key', jsonEncode(value));
  }

  Future<Map<String, Object?>?> loadAccount() async {
    final raw = await kv.read(sourceId, accountKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded.cast<String, Object?>() : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> saveAccount(Object? data) async {
    if (data == null) {
      await kv.remove(sourceId, accountKey);
      // 图片请求头多半是登录凭据，退出登录时一并清掉。
      await kv.remove(sourceId, imageHeadersKey);
    } else {
      await kv.write(sourceId, accountKey, jsonEncode(data));
    }
  }

  // ─────────────── 图片请求头 ───────────────

  static const String imageHeadersKey = 'image:headers';
  static const int maxImageHeaderPrefixes = 8;

  /// 封面和图片不经过脚本，需要鉴权的源（如自建的 Komga）用它登记请求头：
  /// 地址以 prefix 开头的图片请求都带上这些头。headers 为空表示取消登记。
  Future<void> _setImageHeaders(Map<String, dynamic> message) async {
    final uri = Uri.tryParse('${message['prefix'] ?? ''}');
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) {
      throw ArgumentError('setImageHeaders 的 prefix 必须是 http(s) 地址');
    }
    final prefix = normalizeImagePrefix(uri);
    final all = decodeImageHeaders(await kv.read(sourceId, imageHeadersKey));
    final headers = message['headers'];
    if (headers is Map && headers.isNotEmpty) {
      all[prefix] = <String, String>{
        for (final entry in headers.entries)
          if (entry.value != null) '${entry.key}': '${entry.value}',
      };
    } else {
      all.remove(prefix);
    }
    if (all.length > maxImageHeaderPrefixes) {
      throw ArgumentError('图片请求头最多登记 $maxImageHeaderPrefixes 个地址前缀');
    }
    if (all.isEmpty) {
      await kv.remove(sourceId, imageHeadersKey);
    } else {
      await kv.write(sourceId, imageHeadersKey, jsonEncode(all));
    }
  }

  /// 前缀统一以 `/` 结尾，`https://a.com` 就不会误配到 `https://a.com.evil.net`。
  static String normalizeImagePrefix(Uri uri) {
    final text = uri.removeFragment().toString();
    return uri.path.isEmpty ? '$text/' : text;
  }

  static Map<String, Map<String, String>> decodeImageHeaders(String? raw) {
    if (raw == null) return <String, Map<String, String>>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, Map<String, String>>{};
      return <String, Map<String, String>>{
        for (final entry in decoded.entries)
          if (entry.value is Map)
            '${entry.key}': <String, String>{
              for (final header in (entry.value as Map).entries) '${header.key}': '${header.value}',
            },
      };
    } on FormatException {
      return <String, Map<String, String>>{};
    }
  }

  /// [url] 应带的图片请求头：匹配最长的前缀，没有匹配返回空表。
  static Map<String, String> imageHeadersFor(String? raw, String url) {
    final all = decodeImageHeaders(raw);
    String? best;
    for (final prefix in all.keys) {
      if (url.startsWith(prefix) && (best == null || prefix.length > best.length)) best = prefix;
    }
    return best == null ? const <String, String>{} : all[best]!;
  }

  // ─────────────── 网络 ───────────────

  /// 按预置脚本的约定发请求。网络层失败返回 `{failure}`，拿到响应（不论状态码）返回 `{response}`。
  Future<Map<String, Object?>> performHttp(Map<String, dynamic> request) async {
    final url = '${request['url'] ?? ''}';
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) {
      return _failure('invalidUrl', '请求地址无效：$url');
    }
    final dio = await http.clientFor(
      sourceId,
      requestsPerSecond: manifest.rateLimit,
      userAgent: manifest.userAgent,
    );

    final rawCookies = request['cookies'];
    if (rawCookies is List && rawCookies.isNotEmpty) {
      await http.cookieJarFor(sourceId).saveFromResponse(uri, _toCookies(rawCookies));
    }

    Object? body;
    if (request['bodyBase64'] is String) {
      body = base64Decode(request['bodyBase64'] as String);
    } else if (request['body'] is String) {
      body = request['body'];
    }
    final headers = <String, dynamic>{};
    final rawHeaders = request['headers'];
    if (rawHeaders is Map) {
      rawHeaders.forEach((key, value) {
        if (value != null) headers['$key'] = '$value';
      });
    }
    final timeoutSeconds = request['timeoutSeconds'];
    final timeout = timeoutSeconds is num && timeoutSeconds > 0
        ? Duration(milliseconds: (timeoutSeconds * 1000).round())
        : null;
    final asBytes = request['responseType'] == 'bytes';

    try {
      final response = await dio.requestUri<List<int>>(
        uri,
        data: body,
        options: Options(
          method: '${request['method'] ?? 'GET'}'.toUpperCase(),
          headers: headers,
          responseType: ResponseType.bytes,
          followRedirects: request['redirect'] != 'manual',
          maxRedirects: 8,
          // 非 2xx 也交给脚本自己判断。
          validateStatus: (_) => true,
          sendTimeout: timeout,
          receiveTimeout: timeout,
        ),
      );
      final bytes = response.data ?? const <int>[];
      final outHeaders = <String, String>{};
      response.headers.forEach((name, values) {
        // Set-Cookie 不能用逗号连接（日期里本身就有逗号）。
        outHeaders[name.toLowerCase()] = values.join(name.toLowerCase() == 'set-cookie' ? '\n' : ', ');
      });
      return <String, Object?>{
        'response': <String, Object?>{
          'status': response.statusCode,
          'url': response.realUri.toString(),
          'headers': outHeaders,
          if (asBytes) 'bytes': base64Encode(bytes) else 'body': utf8.decode(bytes, allowMalformed: true),
        },
      };
    } on DioException catch (error) {
      final mapped = mapDioError(error, url: url);
      return _failure(mapped.kind.name, describeNetworkError(mapped));
    }
  }

  Map<String, Object?> _failure(String kind, String message) => <String, Object?>{
    'failure': <String, Object?>{'kind': kind, 'message': message},
  };

  Future<void> _setCookies(Map<String, dynamic> message) async {
    final uri = Uri.tryParse('${message['url'] ?? ''}');
    if (uri == null || uri.host.isEmpty) throw ArgumentError('setCookies 的 url 无效');
    final cookies = message['cookies'];
    if (cookies is! List) throw ArgumentError('setCookies 需要 cookies 数组');
    await http.cookieJarFor(sourceId).saveFromResponse(uri, _toCookies(cookies));
  }

  Future<List<Map<String, Object?>>> _getCookies(Map<String, dynamic> message) async {
    final uri = Uri.tryParse('${message['url'] ?? ''}');
    if (uri == null || uri.host.isEmpty) throw ArgumentError('getCookies 的 url 无效');
    final cookies = await http.cookieJarFor(sourceId).loadForRequest(uri);
    return <Map<String, Object?>>[
      for (final cookie in cookies)
        <String, Object?>{
          'name': cookie.name,
          'value': cookie.value,
          'domain': ?cookie.domain,
          'path': ?cookie.path,
        },
    ];
  }

  List<Cookie> _toCookies(List<Object?> raw) {
    final out = <Cookie>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final name = item['name'];
      final value = item['value'];
      if (name is! String || value == null) continue;
      final cookie = Cookie(name, '$value');
      if (item['domain'] is String) cookie.domain = item['domain'] as String;
      cookie.path = item['path'] is String ? item['path'] as String : '/';
      out.add(cookie);
    }
    return out;
  }

  // ─────────────── 日志 ───────────────

  void _log(String level, String text) {
    final logLevel = switch (level) {
      'debug' => LogLevel.debug,
      'warn' => LogLevel.warning,
      'error' => LogLevel.error,
      _ => LogLevel.info,
    };
    log.log(logLevel, 'source:$sourceId', text);
    console?.add(
      SourceConsoleEntry(time: DateTime.now(), sourceId: sourceId, level: level, text: text),
    );
  }

  String _key(Map<String, dynamic> message) {
    final key = message['key'];
    if (key is! String || key.isEmpty) throw ArgumentError('缺少 key');
    return key;
  }
}
