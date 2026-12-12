import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/core/database/app_db.dart';
import 'package:mangaflow/core/log/logger.dart';
import 'package:mangaflow/core/network/client.dart';
import 'package:mangaflow/core/network/proxy.dart';
import 'package:mangaflow/core/storage/settings_store.dart';
import 'package:mangaflow/source/api/manga_source.dart';
import 'package:mangaflow/source/engine/flutter_js_engine.dart';
import 'package:mangaflow/source/engine/source_runtime.dart';
import 'package:mangaflow/source/host/source_host.dart';
import 'package:mangaflow/source/js_source.dart';
import 'package:mangaflow/source/loader/manifest.dart';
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
}
