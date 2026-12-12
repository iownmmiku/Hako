import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/core/database/app_db.dart';
import 'package:mangaflow/core/log/logger.dart';
import 'package:mangaflow/core/network/client.dart';
import 'package:mangaflow/core/network/proxy.dart';
import 'package:mangaflow/core/storage/settings_store.dart';
import 'package:mangaflow/source/host/source_host.dart';
import 'package:mangaflow/source/loader/manifest.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoProxyReader implements SystemProxyReader {
  @override
  Future<SystemProxy?> read() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late AppDb db;
  late AppHttpClient http;
  late HttpServer server;
  late String base;
  late SourceHost host;
  late SourceConsoleLog console;
  final received = <HttpRequest>[];
  final bodies = <String>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final settings = SettingsStore(await SharedPreferences.getInstance());
    db = AppDb.inMemory();
    final log = Logger(echo: false);
    http = AppHttpClient(
      settings: settings,
      kv: db.sourceKvDao,
      log: log,
      requestLog: RequestLog(),
      proxyResolver: ProxyResolver(reader: _NoProxyReader()),
    );
    received.clear();
    bodies.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = 'http://127.0.0.1:${server.port}';
    unawaited(
      server.forEach((request) async {
        received.add(request);
        bodies.add(await utf8.decoder.bind(request).join());
        final response = request.response;
        switch (request.uri.path) {
          case '/json':
            response.headers.contentType = ContentType.json;
            response.write('{"ok":true,"name":"海贼王"}');
          case '/bytes':
            response.add(<int>[0, 1, 2, 255]);
          case '/missing':
            response.statusCode = 404;
            response.write('not here');
          case '/cookie':
            response.headers.add(HttpHeaders.setCookieHeader, 'sid=xyz; Path=/');
            response.write('ok');
          case '/echo-cookie':
            response.write(request.headers.value(HttpHeaders.cookieHeader) ?? '');
          default:
            response.write('hello');
        }
        await response.close();
      }),
    );
    console = SourceConsoleLog();
    host = SourceHost(
      manifest: const SourceManifest(id: 'demo', name: 'Demo', version: '1.0.0', userAgent: 'DemoAgent/1'),
      http: http,
      kv: db.sourceKvDao,
      log: log,
      console: console,
    );
  });

  tearDown(() async {
    http.dispose();
    await server.close(force: true);
    await db.close();
  });

  Future<Map<String, dynamic>> bridge(Map<String, dynamic> message) async {
    final raw = await host.handle(message);
    return (jsonDecode(raw!) as Map).cast<String, dynamic>();
  }

  test('http：文本响应、状态码、请求头和 UA', () async {
    final result = await bridge(<String, dynamic>{
      'op': 'http',
      'request': <String, dynamic>{
        'method': 'POST',
        'url': '$base/json',
        'headers': <String, dynamic>{'x-test': 1},
        'body': '{"q":1}',
      },
    });
    final response = result['response'] as Map;
    expect(response['status'], 200);
    expect(jsonDecode(response['body'] as String), <String, Object?>{'ok': true, 'name': '海贼王'});
    expect((response['headers'] as Map)['content-type'], contains('application/json'));
    expect(received.single.method, 'POST');
    expect(received.single.headers.value('x-test'), '1');
    expect(received.single.headers.value(HttpHeaders.userAgentHeader), 'DemoAgent/1');
    expect(bodies.single, '{"q":1}');
  });

  test('http：二进制响应用 base64，非 2xx 照常返回给脚本判断', () async {
    final bytes = await bridge(<String, dynamic>{
      'op': 'http',
      'request': <String, dynamic>{'url': '$base/bytes', 'responseType': 'bytes'},
    });
    expect(base64Decode((bytes['response'] as Map)['bytes'] as String), <int>[0, 1, 2, 255]);

    final missing = await bridge(<String, dynamic>{
      'op': 'http',
      'request': <String, dynamic>{'url': '$base/missing'},
    });
    expect((missing['response'] as Map)['status'], 404);
    expect((missing['response'] as Map)['body'], 'not here');
  });

  test('http：地址无效和连不上都放在顶层 failure', () async {
    final invalid = await bridge(<String, dynamic>{
      'op': 'http',
      'request': <String, dynamic>{'url': 'ftp://x'},
    });
    expect((invalid['failure'] as Map)['kind'], 'invalidUrl');

    final port = server.port;
    await server.close(force: true);
    final down = await bridge(<String, dynamic>{
      'op': 'http',
      'request': <String, dynamic>{'url': 'http://127.0.0.1:$port/x', 'timeoutSeconds': 3},
    });
    expect(down['failure'], isA<Map>());
    expect((down['failure'] as Map)['message'], isNotEmpty);
  });

  test('Cookie：响应里的 Set-Cookie 存进源自己的罐子，脚本也能读写', () async {
    await bridge(<String, dynamic>{
      'op': 'http',
      'request': <String, dynamic>{'url': '$base/cookie'},
    });
    final echoed = await bridge(<String, dynamic>{
      'op': 'http',
      'request': <String, dynamic>{'url': '$base/echo-cookie'},
    });
    expect((echoed['response'] as Map)['body'], contains('sid=xyz'));

    await host.handle(<String, dynamic>{
      'op': 'setCookies',
      'url': base,
      'cookies': <Object?>[
        <String, Object?>{'name': 'token', 'value': 't1'},
      ],
    });
    final cookies = await bridge(<String, dynamic>{'op': 'getCookies', 'url': base});
    final names = (cookies['cookies'] as List).map((c) => (c as Map)['name']).toSet();
    expect(names, containsAll(<String>['sid', 'token']));
  });

  test('私有存储、设置、账号各自独立，并只属于这个源', () async {
    await host.handle(<String, dynamic>{'op': 'setData', 'key': 'k', 'value': <String, Object?>{'a': 1}});
    expect(await host.handle(<String, dynamic>{'op': 'getData', 'key': 'k'}), '{"a":1}');
    expect(await host.handle(<String, dynamic>{'op': 'getData', 'key': 'none'}), 'null');
    await host.handle(<String, dynamic>{'op': 'deleteData', 'key': 'k'});
    expect(await host.handle(<String, dynamic>{'op': 'getData', 'key': 'k'}), 'null');

    await host.handle(<String, dynamic>{'op': 'setSetting', 'key': 'lang', 'value': 'zh'});
    expect(await host.loadConfig(), <String, Object?>{'lang': 'zh'});

    await host.handle(<String, dynamic>{'op': 'saveAccount', 'data': <String, Object?>{'token': 'abc'}});
    expect(await host.loadAccount(), <String, Object?>{'token': 'abc'});
    await host.saveAccount(null);
    expect(await host.loadAccount(), isNull);

    // 键都落在这个源自己的命名空间下。
    expect(await db.sourceKvDao.read('demo', 'settings:lang'), '"zh"');
    expect(await db.sourceKvDao.read('other', 'settings:lang'), isNull);
  });

  test('console 输出进日志总线；未知请求和缺 key 报错', () async {
    await host.handle(<String, dynamic>{'op': 'log', 'level': 'warn', 'text': '注意'});
    expect(console.entries.single.text, '注意');
    expect(console.entries.single.level, 'warn');
    await expectLater(host.handle(<String, dynamic>{'op': 'nope'}), throwsUnsupportedError);
    await expectLater(host.handle(<String, dynamic>{'op': 'getData'}), throwsArgumentError);
  });
}
