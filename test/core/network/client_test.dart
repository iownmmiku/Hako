import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/log/logger.dart';
import 'package:hako/core/network/client.dart';
import 'package:hako/core/network/proxy.dart';
import 'package:hako/core/storage/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoProxyReader implements SystemProxyReader {
  @override
  Future<SystemProxy?> read() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_test 默认把 HttpClient 替换成永远返回 400 的假实现，这里要真实发请求。
  HttpOverrides.global = null;

  late AppDb db;
  late Logger log;
  late RequestLog requestLog;
  late SettingsStore settings;
  late AppHttpClient http;
  late HttpServer server;
  late String baseUrl;
  late int hits;
  String? lastUserAgent;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    settings = SettingsStore(await SharedPreferences.getInstance());
    db = AppDb.inMemory();
    log = Logger(echo: false);
    requestLog = RequestLog();
    hits = 0;
    http = AppHttpClient(
      settings: settings,
      kv: db.sourceKvDao,
      log: log,
      requestLog: requestLog,
      proxyResolver: ProxyResolver(reader: _NoProxyReader()),
    );
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';
    unawaited(
      server.forEach((request) async {
        hits++;
        lastUserAgent = request.headers.value(HttpHeaders.userAgentHeader);
        final response = request.response;
        switch (request.uri.path) {
          case '/set':
            response.headers.add(
              HttpHeaders.setCookieHeader,
              'sid=abc; Path=/',
            );
            response.write('set');
          case '/echo':
            final cookies = request.headers.value(HttpHeaders.cookieHeader) ?? '';
            response.write('cookies=$cookies');
          case '/status/500':
            response.statusCode = 500;
            response.write('boom');
          case '/slow':
            await Future<void>.delayed(const Duration(milliseconds: 1500));
            response.write('slow');
          default:
            response.statusCode = 404;
        }
        await response.close();
      }),
    );
  });

  tearDown(() async {
    http.dispose();
    await server.close(force: true);
    await db.close();
    await log.close();
    settings.dispose();
  });

  test('不同内容源的 Cookie 互相隔离', () async {
    final a = await http.clientFor('source-a');
    final b = await http.clientFor('source-b');

    await a.get<String>('$baseUrl/set');
    final echoA = await a.get<String>('$baseUrl/echo');
    final echoB = await b.get<String>('$baseUrl/echo');

    expect(echoA.data, 'cookies=sid=abc');
    expect(echoB.data, 'cookies=');
  });

  test('默认带上浏览器 User-Agent', () async {
    final client = await http.clientFor('ua');
    await client.get<String>('$baseUrl/echo');
    expect(lastUserAgent, AppHttpClient.defaultUserAgent);
  });

  test('图片等不经过源脚本的请求用源在清单里声明的 UA', () async {
    final lookups = <String>[];
    final withAgents = AppHttpClient(
      settings: settings,
      kv: db.sourceKvDao,
      log: log,
      requestLog: requestLog,
      proxyResolver: ProxyResolver(reader: _NoProxyReader()),
      sourceUserAgent: (id) async {
        lookups.add(id);
        return id == 'declared' ? 'Hako/test' : null;
      },
    );
    addTearDown(withAgents.dispose);

    await (await withAgents.clientFor('declared', limiterKey: 'declared#images')).get<String>('$baseUrl/echo');
    expect(lastUserAgent, 'Hako/test');
    await (await withAgents.clientFor('declared')).get<String>('$baseUrl/echo');
    expect(lookups, <String>['declared'], reason: '查到的 UA 记下来，不重复查');

    await (await withAgents.clientFor('plain')).get<String>('$baseUrl/echo');
    expect(lastUserAgent, AppHttpClient.defaultUserAgent);

    // 显式传入的 UA 优先。
    await (await withAgents.clientFor('declared', userAgent: 'Explicit/1')).get<String>('$baseUrl/echo');
    expect(lastUserAgent, 'Explicit/1');
  });

  test('Bangumi 连不上时直接说明需要代理，别的站照常提示', () {
    for (final url in <String>['https://api.bgm.tv/v0/subjects/1', 'https://lain.bgm.tv/pic/a.jpg', 'https://bangumi.tv/']) {
      final text = describeNetworkError(NetworkException(NetworkErrorKind.tls, 'reset', url: url));
      expect(text, contains('Bangumi 在中国大陆无法直连'), reason: url);
    }
    expect(
      describeNetworkError(const NetworkException(NetworkErrorKind.http, 'x', statusCode: 404, url: 'https://api.bgm.tv/v0')),
      '服务器返回了 404',
    );
    expect(
      describeNetworkError(const NetworkException(NetworkErrorKind.connection, 'x', url: 'https://notbgm.tv/')),
      '无法连接服务器，可能需要代理才能访问',
    );
  });

  test('请求会进入请求记录', () async {
    final client = await http.clientFor('log');
    await client.get<String>('$baseUrl/echo');
    expect(hits, 1);
    final record = requestLog.records.single;
    expect(record.sourceId, 'log');
    expect(record.method, 'GET');
    expect(record.statusCode, 200);
    expect(record.url, '$baseUrl/echo');
    expect(record.ok, isTrue);
  });

  test('HTTP 错误被归类为 http 并带上状态码', () async {
    final client = await http.clientFor('err');
    try {
      await client.get<String>('$baseUrl/status/500');
      fail('应该抛出异常');
    } on DioException catch (error) {
      final mapped = mapDioError(error);
      expect(mapped.kind, NetworkErrorKind.http);
      expect(mapped.statusCode, 500);
    }
    expect(requestLog.records.single.error, '服务器返回了 500');
  });

  test('连不上服务器时归类为 connection', () async {
    final client = await http.clientFor('down');
    final unused = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final closedPort = unused.port;
    await unused.close();
    try {
      await client.get<String>('http://127.0.0.1:$closedPort/');
      fail('应该抛出异常');
    } on DioException catch (error) {
      expect(mapDioError(error).kind, NetworkErrorKind.connection);
    }
  });

  test('超过设置的超时时间后归类为 timeout', () async {
    await settings.update(
      (current) => current.copyWith(requestTimeoutSeconds: 1),
    );
    final client = await http.clientFor('slow');
    try {
      await client.get<String>('$baseUrl/slow');
      fail('应该抛出异常');
    } on DioException catch (error) {
      expect(mapDioError(error).kind, NetworkErrorKind.timeout);
    }
  });

  test('clearCookies 之后该源不再携带 Cookie', () async {
    var client = await http.clientFor('clear');
    await client.get<String>('$baseUrl/set');
    await http.clearCookies('clear');

    client = await http.clientFor('clear');
    final echo = await client.get<String>('$baseUrl/echo');
    expect(echo.data, 'cookies=');
  });
}
