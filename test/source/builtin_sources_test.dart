import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/log/logger.dart';
import 'package:hako/core/network/client.dart';
import 'package:hako/core/network/proxy.dart';
import 'package:hako/core/storage/settings_store.dart';
import 'package:hako/source/api/manga_source.dart';
import 'package:hako/source/engine/flutter_js_engine.dart';
import 'package:hako/source/engine/source_runtime.dart';
import 'package:hako/source/host/source_host.dart';
import 'package:hako/source/js_source.dart';
import 'package:hako/source/loader/manifest.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/native_engine.dart';

class _NoProxyReader implements SystemProxyReader {
  @override
  Future<SystemProxy?> read() async => null;
}

/// 一条假路由：匹配 `METHOD /path`，回答 `{status, headers, body}`。
typedef _Route = Map<String, Object?> Function(Map<String, dynamic> request);

String _fixture(String source, String name) =>
    File('tool/sdk_tests/fixtures/$source/$name').readAsStringSync();

Map<String, Object?> _json(String body, [int status = 200]) => <String, Object?>{
  'status': status,
  'headers': <String, String>{'content-type': 'application/json'},
  'body': body,
};

/// 内置源在真实 QuickJS 引擎里跑一遍完整链路：清单 → 脚本 → 桥 → 宿主存储 → Dart 模型。
/// 网络请求由夹具回答（Bangumi 本机连不上，MangaDex 也不该在测试里真的访问）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  ensureEngineNativeLibrary();

  late AppDb db;
  late AppHttpClient http;
  final prelude = File('assets/source_sdk/prelude.js').readAsStringSync();
  final opened = <MangaSource>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final settings = SettingsStore(await SharedPreferences.getInstance());
    db = AppDb.inMemory();
    http = AppHttpClient(
      settings: settings,
      kv: db.sourceKvDao,
      log: Logger(echo: false),
      requestLog: RequestLog(),
      proxyResolver: ProxyResolver(reader: _NoProxyReader()),
    );
  });

  tearDown(() async {
    for (final source in opened) {
      source.dispose();
    }
    opened.clear();
    http.dispose();
    await db.close();
  });

  ({JsSource source, List<Map<String, dynamic>> seen}) open(String id, Map<String, _Route> routes) {
    final manifest = SourceManifest.parse(File('assets/sources/$id/manifest.json').readAsStringSync());
    final host = SourceHost(manifest: manifest, http: http, kv: db.sourceKvDao, log: Logger(echo: false));
    final seen = <Map<String, dynamic>>[];

    Future<String?> bridge(Map<String, dynamic> message) async {
      if (message['op'] != 'http') return host.handle(message);
      final request = (message['request'] as Map).cast<String, dynamic>();
      seen.add(request);
      final url = Uri.parse(request['url'] as String);
      final key = '${request['method'] ?? 'GET'} ${url.path}';
      for (final entry in routes.entries) {
        if (RegExp(entry.key).hasMatch(key)) {
          return jsonEncode(<String, Object?>{'response': entry.value(request)});
        }
      }
      return jsonEncode(<String, Object?>{'response': _json('{"result":"error"}', 404)});
    }

    final source = JsSource(
      manifest: manifest,
      host: host,
      appVersion: '0.1.0',
      runtime: SourceRuntime(
        prelude: prelude,
        sourceCode: File('assets/sources/$id/main.js').readAsStringSync(),
        bridge: bridge,
        createEngine: (bridge, onWarning) => FlutterJsEngine(bridge: bridge, onWarning: onWarning),
      ),
    );
    opened.add(source);
    return (source: source, seen: seen);
  }

  group('MangaDex', () {
    test('describe 和设置默认值', () async {
      final (:source, seen: _) = open('mangadex', const <String, _Route>{});
      final spec = await source.spec();
      expect(spec.explore.map((part) => part.title), <String>['最近更新', '热门', '高分', '新上架']);
      expect(spec.canSearch, isTrue);
      expect(spec.canLoadPages, isTrue);
      expect(spec.hasResolvePage, isTrue);
      expect((await source.config())['lang'], 'zh,zh-hk');
    });

    test('热门列表 → 详情（带章节）→ 图片列表', () async {
      final mangaList = _fixture('mangadex', 'manga-list.json');
      final sampleId = (jsonDecode(mangaList) as Map)['data'][0]['id'] as String;
      final (:source, :seen) = open('mangadex', <String, _Route>{
        r'^GET /manga$': (_) => _json(mangaList),
        '^GET /manga/$sampleId\$': (_) => _json(_fixture('mangadex', 'manga-detail.json')),
        '^GET /manga/$sampleId/feed\$': (_) => _json(_fixture('mangadex', 'feed.json')),
        r'^GET /at-home/server/': (_) => _json(_fixture('mangadex', 'at-home.json')),
      });

      final page = await source.explore(1, 1);
      expect(page.comics, isNotEmpty);
      expect(page.comics.first.id, sampleId);
      expect(page.comics.first.cover, startsWith('https://uploads.mangadex.org/covers/$sampleId/'));
      expect(page.maxPage, greaterThan(1));

      final details = await source.loadInfo(sampleId);
      expect(details.id, sampleId);
      expect(details.title, isNotEmpty);
      expect(details.readable, isTrue);
      expect(details.chapters, hasLength(5));

      final pages = await source.loadPages(sampleId, details.chapters.first.id);
      expect(pages, isNotEmpty);
      expect(pages.first.index, 0);
      expect(pages.first.url, startsWith('http'));
      expect(seen.map((request) => request['method'] ?? 'GET'), everyElement('GET'));
    });

    test('改设置后请求带上新值', () async {
      final (:source, :seen) = open('mangadex', <String, _Route>{
        r'^GET /manga$': (_) => _json(_fixture('mangadex', 'manga-list.json')),
      });
      await source.saveSetting('lang', 'en');
      await source.explore(0, 1);
      final params = Uri.parse(seen.single['url'] as String).queryParametersAll;
      expect(params['availableTranslatedLanguage[]'], <String>['en']);
    });
  });

  group('Bangumi', () {
    test('目录型源：详情不可阅读，带跨源搜索名', () async {
      final (:source, seen: _) = open('bangumi', <String, _Route>{
        r'^GET /v0/subjects/7157$': (_) => _json(_fixture('bangumi', 'subject.json')),
      });
      final spec = await source.spec();
      expect(spec.canLoadPages, isFalse);
      expect(spec.canTrack, isTrue);
      expect(spec.cookieLoginFields, <String>['token']);
      final details = await source.loadInfo('7157');
      expect(details.title, '海贼王');
      expect(details.readable, isFalse);
      expect(details.extra['crossSearch'], <Object?>['海贼王', 'ONE PIECE']);
    });

    test('Token 登录：有效时保存账号，无效时报 loginRequired', () async {
      final (:source, seen: _) = open('bangumi', <String, _Route>{
        r'^GET /v0/me$': (request) => (request['headers'] as Map)['Authorization'] == 'Bearer good'
            ? _json(_fixture('bangumi', 'me.json'))
            : _json('', 401),
      });
      await expectLater(
        source.loginWithCookies(<String, String>{'token': 'bad'}),
        throwsA(isA<SourceException>().having((e) => e.isLoginRequired, 'isLoginRequired', isTrue)),
      );
      expect(await source.account(), isNull);

      await source.loginWithCookies(<String, String>{'token': 'good'});
      expect(await source.account(), containsPair('username', 'reader'));

      await source.logout();
      expect(await source.account(), isNull);
    });

    test('追踪：未登录要求登录；登录后搜索、拉取、推送', () async {
      final (:source, :seen) = open('bangumi', <String, _Route>{
        r'^GET /v0/me$': (_) => _json(_fixture('bangumi', 'me.json')),
        r'^POST /v0/search/subjects$': (_) => _json(_fixture('bangumi', 'search.json')),
        r'^GET /v0/users/-/collections/7157$': (_) => _json(_fixture('bangumi', 'collection.json')),
        r'^POST /v0/users/-/collections/7157$': (_) => <String, Object?>{'status': 204, 'headers': <String, String>{}, 'body': ''},
      });
      await expectLater(source.trackPull('7157'), throwsA(isA<SourceException>()));

      await source.loginWithCookies(<String, String>{'token': 'tok'});
      final candidates = await source.trackSearch('海贼王');
      expect(candidates.first.id, '7157');
      expect(candidates.first.title, '海贼王');

      final remote = await source.trackPull('7157');
      expect(remote, isNotNull);
      expect(remote!.status, 3);
      expect(remote.progress, 1050);
      expect(remote.score, 9);

      await source.trackPush('7157', const RemoteTrackState(status: 2, progress: 1130, score: 10));
      final push = seen.last;
      expect(push['method'], 'POST');
      expect(jsonDecode(push['body'] as String), <String, Object?>{'type': 2, 'ep_status': 1130, 'rate': 10});
    });
  });

  group('国内漫画源', () {
    test('再漫画：更新列表 → 详情 → 图片', () async {
      final (:source, :seen) = open('zaimanhua', <String, _Route>{
        r'^GET /app/v1/comic/update/list/0/1$': (_) => _json(_fixture('zaimanhua', 'update.json')),
        r'^GET /app/v1/comic/detail/20844$': (_) => _json(_fixture('zaimanhua', 'detail.json')),
        r'^GET /app/v1/comic/chapter/20844/77290$': (_) => _json(_fixture('zaimanhua', 'chapter.json')),
      });
      final spec = await source.spec();
      expect(spec.hasCategories, isTrue);
      expect(spec.hasCategoryRanking, isTrue);

      final page = await source.explore(0, 1);
      expect(page.comics.first.id, '84011');
      expect(page.comics.first.cover, startsWith('https://images.zaimanhua.com/'));

      final details = await source.loadInfo('20844');
      expect(details.chapters.map((c) => c.id), <String>['77288', '77289', '77290']);
      expect(details.chapters.last.number, 307);
      expect(details.status, 'ongoing');

      final pages = await source.loadPages('20844', '77290');
      expect(pages, hasLength(2));
      expect(pages.first.url, contains('sign='));
      expect(seen.first['url'], startsWith('https://v4api.zaimanhua.com/app/v1/'));
    });

    test('漫蛙：POST 分类列表 → 详情 → 图片', () async {
      final (:source, :seen) = open('manwaba', <String, _Route>{
        r'^POST /api/cate/fantasy$': (_) => _json(_fixture('manwaba', 'cate.json')),
        r'^GET /api/comic/3300$': (_) => _json(_fixture('manwaba', 'detail.json')),
        r'^GET /api/comic/chapter$': (_) => _json(_fixture('manwaba', 'chapters.json')),
        r'^GET /api/comic/image/184990$': (_) => _json(_fixture('manwaba', 'images.json')),
      });
      final page = await source.categoryComics('奇幻', 'fantasy', const <String>['3', '-1'], 1);
      final body = jsonDecode(seen.first['body'] as String) as Map<String, Object?>;
      expect(body['sort'], 3);
      expect(page.comics.first.id, '968');
      expect(page.maxPage, 54);

      final details = await source.loadInfo('3300');
      expect(details.chapters, hasLength(3));
      expect(details.chapters.first.number, 1);

      final pages = await source.loadPages('3300', '184990');
      expect(pages.map((p) => p.url).first, 'https://tu.mhttu.cc/en_images/20254/3300/184990/0.jpg');
    });
  });

  group('自建服务器', () {
    test('官方平台的六个源都能在真实引擎里加载', () async {
      for (final id in <String>['kuaikan', 'mkzhan', 'kanman', 'tapas', 'ganganonline', 'theduck']) {
        final (:source, seen: _) = open(id, <String, _Route>{});
        final spec = await source.spec();
        expect(spec.explore.length, greaterThanOrEqualTo(2), reason: id);
        expect(source.manifest.nsfw, isFalse, reason: id);
      }
    });

    test('快看：网页里的字面量数据在真实引擎里解析，付费话带官网地址', () async {
      const page =
          r'<script>window.__NUXT__=(function(a,b,c){c[0]="热血";return {data:[{res:{data:{topic_info:{id:7,title:"示例",'
          r'tags:c,comics:[{id:11,title:"第1话 开始",locked:a},{id:12,title:"第2话",locked:b}]}}}}]}}(false,true,Array(1)));</script>';
      final (:source, seen: _) = open('kuaikan', <String, _Route>{
        r'GET /web/topic/7/$': (_) => _json(page),
      });
      final info = await source.loadInfo('7');
      expect(info.title, '示例');
      expect(info.chapters.map((c) => c.number), <double>[1, 2]);
      expect(info.chapters.map((c) => c.externalUrl), <String?>[
        null,
        'https://www.kuaikanmanhua.com/web/comic/12/',
      ]);
    });

    test('GanGan Online：全角字符的搜索在真实引擎里可用', () async {
      const page =
          '<script id="__NEXT_DATA__" type="application/json">{"props":{"pageProps":{"data":{"sections":'
          '[{"titleLinks":[{"titleId":1,"name":"ＡＢＣ　物語"},{"titleId":2,"name":"別の作品"}]}]}}}}</script>';
      final (:source, seen: _) = open('ganganonline', <String, _Route>{r'GET /search$': (_) => _json(page)});
      final found = await source.search('abc物語', const <String>[], 1);
      expect(found.comics.map((c) => c.id), <String>['1']);
    });

    test('Komga：登录后登记图片请求头，退出登录时清掉', () async {
      final (:source, :seen) = open('komga', <String, _Route>{
        r'^GET /api/v2/users/me$': (request) =>
            (request['headers'] as Map)['Authorization'] == 'Basic ${base64Encode(utf8.encode('me@example.com:pw'))}'
                ? _json('{"id":"u","email":"me@example.com"}')
                : _json('', 401),
        r'^GET /api/v1/series/new$': (_) => _json(
          '{"content":[{"id":"S1","name":"S","metadata":{"title":"系列","status":"ENDED"}}],"totalPages":1}',
        ),
        r'^GET /api/v1/books/B1/pages$': (_) => _json('[{"number":1,"mediaType":"image/avif"}]'),
      });
      await expectLater(source.explore(1, 1), throwsA(isA<SourceException>()));

      await source.loginWithCookies(<String, String>{'server': 'nas:25600', 'email': 'me@example.com', 'password': 'pw'});
      expect(await source.account(), containsPair('username', 'me@example.com'));
      final stored = await db.sourceKvDao.read('komga', SourceHost.imageHeadersKey);
      final headers = SourceHost.imageHeadersFor(stored, 'http://nas:25600/api/v1/series/S1/thumbnail');
      expect(headers['Authorization'], startsWith('Basic '));
      expect(SourceHost.imageHeadersFor(stored, 'http://nas:256001/x'), isEmpty, reason: '前缀按路径边界匹配');

      final page = await source.explore(1, 1);
      expect(page.comics.single.cover, 'http://nas:25600/api/v1/series/S1/thumbnail');
      expect(page.comics.single.status, 'completed');

      final pages = await source.loadPages('S1', 'B1');
      expect(pages.single.url, 'http://nas:25600/api/v1/books/B1/pages/1?convert=png');
      expect(pages.single.headers['Authorization'], startsWith('Basic '));
      expect(seen.last['headers'], containsPair('Authorization', headers['Authorization']));

      await source.logout();
      expect(await db.sourceKvDao.read('komga', SourceHost.imageHeadersKey), isNull);
    });

    test('LANraragi：API Key 按 Bearer base64 发送', () async {
      final (:source, :seen) = open('lanraragi', <String, _Route>{
        r'^GET /api/info$': (_) => _json('{"name":"Lib","version":"0.9.21","archives_per_page":25}'),
        r'^GET /api/search$': (_) => _json(
          '{"data":[{"arcid":"a1","title":"档案","tags":"artist:甲, date_added:1700000000","pagecount":3}],"recordsFiltered":60}',
        ),
      });
      await source.loginWithCookies(<String, String>{'server': 'http://nas:3000', 'apiKey': '密钥'});
      expect(seen.first['headers'], containsPair('Authorization', 'Bearer ${base64Encode(utf8.encode('密钥'))}'));
      final page = await source.explore(0, 2);
      expect(Uri.parse(seen.last['url'] as String).queryParameters['start'], '25');
      expect(page.maxPage, 3);
      expect(page.comics.single.subtitle, '甲');
      expect(page.comics.single.cover, 'http://nas:3000/api/archives/a1/thumbnail');
    });
  });

  group('图片请求头的登记和匹配', () {
    test('取最长前缀；地址不在前缀下时不带', () {
      final raw = jsonEncode(<String, Object?>{
        'http://a.com/': <String, String>{'X': '1'},
        'http://a.com/api/': <String, String>{'X': '2'},
      });
      expect(SourceHost.imageHeadersFor(raw, 'http://a.com/api/x.jpg'), <String, String>{'X': '2'});
      expect(SourceHost.imageHeadersFor(raw, 'http://a.com/x.jpg'), <String, String>{'X': '1'});
      expect(SourceHost.imageHeadersFor(raw, 'http://a.com.evil.net/x.jpg'), isEmpty);
      expect(SourceHost.imageHeadersFor(null, 'http://a.com/x.jpg'), isEmpty);
      expect(SourceHost.imageHeadersFor('not json', 'http://a.com/x.jpg'), isEmpty);
    });
  });
}
