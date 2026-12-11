import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/core/database/app_db.dart';
import 'package:mangaflow/core/image/image_cache.dart';
import 'package:mangaflow/core/log/logger.dart';
import 'package:mangaflow/core/network/client.dart';
import 'package:mangaflow/core/network/proxy.dart';
import 'package:mangaflow/core/storage/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoProxyReader implements SystemProxyReader {
  @override
  Future<SystemProxy?> read() async => null;
}

/// 一段带固定规律的字节，充当假图片；长度可以指定。
Uint8List _fakeImage(int length) =>
    Uint8List.fromList(List<int>.generate(length, (index) => index % 251));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late Directory temp;
  late AppDb db;
  late Logger log;
  late SettingsStore settings;
  late AppHttpClient http;
  late HttpServer server;
  late String baseUrl;
  final hits = <String, int>{};

  ImageRequest imageRequest(String cacheKey, String path) => ImageRequest(
    cacheKey: cacheKey,
    url: '$baseUrl$path',
    sourceId: 'mangadex',
  );

  Future<ImageCacheService> createCache({int maxBytes = 1024 * 1024}) async {
    return ImageCacheService(
      directory: Directory('${temp.path}/images'),
      http: http,
      log: log,
      maxBytes: maxBytes,
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    settings = SettingsStore(await SharedPreferences.getInstance());
    db = AppDb.inMemory();
    log = Logger(echo: false);
    http = AppHttpClient(
      settings: settings,
      kv: db.sourceKvDao,
      log: log,
      requestLog: RequestLog(),
      proxyResolver: ProxyResolver(reader: _NoProxyReader()),
    );
    temp = await Directory.systemTemp.createTemp('mf_image_test_');
    hits.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';
    server.listen((request) async {
      final name = request.uri.path;
      hits[name] = (hits[name] ?? 0) + 1;
      final response = request.response;
      if (name.startsWith('/img/')) {
        final length = int.parse(name.substring('/img/'.length));
        response.headers.contentType = ContentType('image', 'jpeg');
        response.add(_fakeImage(length));
      } else if (name == '/html') {
        response.headers.contentType = ContentType.html;
        response.write('<html>not an image</html>');
      } else {
        response.statusCode = 404;
      }
      await response.close();
    });
  });

  tearDown(() async {
    http.dispose();
    await server.close(force: true);
    await db.close();
    await log.close();
    settings.dispose();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('首次访问会下载并写入缓存，内容与服务器一致', () async {
    final cache = await createCache();
    final file = await cache.fetch(imageRequest('k1', '/img/1000'));
    expect(await file.exists(), isTrue);
    expect(await file.length(), 1000);
    expect((await file.readAsBytes()).take(50).toList(), _fakeImage(50));
    expect(hits['/img/1000'], 1);
  });

  test('命中缓存后不再发请求', () async {
    final cache = await createCache();
    await cache.fetch(imageRequest('k1', '/img/1000'));
    await cache.fetch(imageRequest('k1', '/img/1000'));
    expect(hits['/img/1000'], 1);
  });

  test('forceRefresh 会跳过缓存重新下载', () async {
    final cache = await createCache();
    await cache.fetch(imageRequest('k1', '/img/1000'));
    await cache.fetch(imageRequest('k1', '/img/1000'), forceRefresh: true);
    expect(hits['/img/1000'], 2);
  });

  test('并发请求同一个键只下载一次', () async {
    final cache = await createCache();
    final files = await Future.wait(<Future<File>>[
      cache.fetch(imageRequest('k1', '/img/1000')),
      cache.fetch(imageRequest('k1', '/img/1000')),
      cache.fetch(imageRequest('k1', '/img/1000')),
    ]);
    expect(hits['/img/1000'], 1);
    expect(files.toSet(), hasLength(1));
  });

  test('服务器返回网页而不是图片时报错，且不留下缓存文件', () async {
    final cache = await createCache();
    await expectLater(
      cache.fetch(imageRequest('bad', '/html')),
      throwsA(
        isA<NetworkException>().having(
          (error) => error.kind,
          'kind',
          NetworkErrorKind.http,
        ),
      ),
    );
    expect(await cache.fileFor('bad').exists(), isFalse);
  });

  test('超出容量上限时淘汰最久未用的文件', () async {
    // 每个文件 1000 字节，上限设为 2500，三个文件共 3000 字节会超限。
    final cache = await createCache(maxBytes: 2500);
    final oldest = await cache.fetch(imageRequest('oldest', '/img/1000'));
    final middle = await cache.fetch(imageRequest('middle', '/img/1000'));
    final newest = await cache.fetch(imageRequest('newest', '/img/1000'));
    final now = DateTime.now();
    await oldest.setLastModified(now.subtract(const Duration(minutes: 3)));
    await middle.setLastModified(now.subtract(const Duration(minutes: 2)));
    await newest.setLastModified(now.subtract(const Duration(minutes: 1)));

    await cache.enforceLimit();

    expect(await oldest.exists(), isFalse, reason: '最久未用的应该被删');
    expect(await middle.exists(), isTrue);
    expect(await newest.exists(), isTrue);
    expect(await cache.computeSize(), 2000);
  });

  test('clear 清空全部缓存', () async {
    final cache = await createCache();
    await cache.fetch(imageRequest('k1', '/img/500'));
    expect(await cache.computeSize(), 500);
    await cache.clear();
    expect(await cache.computeSize(), 0);
  });
}
