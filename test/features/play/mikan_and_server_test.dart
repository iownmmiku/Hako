import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/features/media/play/anime_sources.dart';
import 'package:hako/features/media/play/media_server.dart';
import 'package:hako/features/media/play/mikan.dart';
import 'package:hako/features/media/play/play_common.dart';

const _hashA = '0123456789abcdef0123456789abcdef01234567';
const _hashB = 'fedcba9876543210fedcba9876543210fedcba98';

/// 结构照着蜜柑的 RSS 写，标题是编的。
final _rss =
    '''
<?xml version="1.0" encoding="utf-8"?><rss version="2.0"><channel><title>Mikan Project - 搜索结果:示例</title>
<item><guid isPermaLink="false">[某字幕组] 示例动画 第二季 / Example S2 [05][WebRip][1080p][简日内嵌]</guid>
<link>https://mikanime.tv/Home/Episode/$_hashA</link>
<title>[某字幕组] 示例动画 第二季 / Example S2 [05][WebRip][1080p][简日内嵌]</title>
<torrent xmlns="https://mikanime.tv/0.1/"><link>https://mikanime.tv/Home/Episode/$_hashA</link>
<contentLength>367001600</contentLength><pubDate>2026-11-02T21:30:00</pubDate></torrent>
<enclosure type="application/x-bittorrent" length="367001600" url="https://mikanime.tv/Download/20261102/$_hashA.torrent" /></item>
<item><title>【另一组】示例动画 [01-12][BDRip][HEVC][简繁内封]</title>
<link>https://mikanime.tv/Home/Episode/${_hashB.toUpperCase()}</link>
<enclosure type="application/x-bittorrent" length="8160437760" url="https://mikanime.tv/Download/20261001/$_hashB.torrent" /></item>
<item><title>没有哈希的条目</title><link>https://mikanime.tv/Home/Bangumi/1</link></item>
</channel></rss>''';

class _Fetch implements TextFetcher {
  _Fetch(this.responses);

  final Map<String, String> responses;
  final List<(String, Uri, Object?, Map<String, String>)> calls = <(String, Uri, Object?, Map<String, String>)>[];

  String _answer(Uri url) {
    final key = url.replace(queryParameters: const <String, String>{}).toString().replaceAll('?', '');
    final body = responses[key] ?? responses[url.toString()];
    if (body == null) throw StateError('没有准备 $url');
    return body;
  }

  @override
  Future<String> get(Uri url, {Map<String, String> headers = const <String, String>{}}) async {
    calls.add(('GET', url, null, headers));
    return _answer(url);
  }

  @override
  Future<String> post(Uri url, Object body, {Map<String, String> headers = const <String, String>{}}) async {
    calls.add(('POST', url, body, headers));
    return _answer(url);
  }
}

void main() {
  group('蜜柑计划', () {
    test('解析 RSS，哈希统一成小写，没有哈希的跳过', () {
      final releases = parseMikanRss(_rss);
      expect(releases.length, 2);
      final first = releases.first;
      expect(first.hash, _hashA);
      expect(first.size, 367001600);
      expect(first.published, DateTime(2026, 11, 2, 21, 30));
      expect(first.torrent, endsWith('$_hashA.torrent'));
      expect(first.magnet, startsWith('magnet:?xt=urn:btih:$_hashA&dn='));
      expect(first.episodes.toString(), '第 05 集');
      expect(first.tags, <String>['1080P', '简体', '内嵌字幕']);
      final batch = releases.last;
      expect(batch.hash, _hashB);
      expect(batch.size, 8160437760);
      expect(batch.episodes!.contains(7), isTrue);
      expect(batch.episodes!.contains(13), isFalse);
      expect(batch.tags, <String>['简繁', '内封字幕', 'HEVC', 'BD']);
      expect(() => parseMikanRss('<html'), throwsFormatException);
    });

    test('从标题认集数，年份和分辨率不算', () {
      String? ep(String title) => parseReleaseEpisodes(title)?.toString();
      expect(ep('[组] 番名 - 07 [1080p]'), '第 07 集');
      expect(ep('[组] 番名 - 10 END [WEB 1920x1080]'), '第 10 集');
      expect(ep('[组][番名][08v2][1080P]'), '第 08 集');
      expect(ep('【组】番名 第3话 1080p'), '第 03 集');
      expect(ep('[组] 番名 | 01-28+SPx11 [简繁字幕] 1080p'), '第 01–28 集');
      expect(ep('[组][番名][29-38][BDRip][1080p]'), '第 29–38 集');
      expect(ep('[组] 番名 E05 [1080p]'), '第 05 集');
      expect(ep('[组] 番名 [2024] [1080p]'), isNull);
      expect(ep('[组] 番名 S2 4k 2160p x265'), isNull);
    });

    test('大小显示', () {
      expect(formatSize(0), '');
      expect(formatSize(512), '512 B');
      expect(formatSize(367001600), '350 MB');
      expect(formatSize(8160437760), '7.6 GB');
    });
  });

  group('媒体服务器', () {
    test('地址补全和校验', () {
      expect(normalizeServerUrl('192.168.1.5:8096/'), 'http://192.168.1.5:8096');
      expect(normalizeServerUrl('https://media.example/jellyfin//'), 'https://media.example/jellyfin');
      expect(normalizeServerUrl('ftp://x'), isNull);
      expect(normalizeServerUrl('http://user:pw@host'), isNull);
      expect(normalizeServerUrl('  '), isNull);
    });

    test('Jellyfin 登录、搜索、列剧集、播放地址', () async {
      final fetch = _Fetch(<String, String>{
        'http://nas:8096/Users/AuthenticateByName': jsonEncode(<String, Object?>{
          'AccessToken': 'tok',
          'User': <String, Object?>{'Id': 'u1', 'Name': 'miku'},
        }),
        'http://nas:8096/System/Info/Public': jsonEncode(<String, Object?>{'ServerName': '家里的 NAS'}),
        'http://nas:8096/Items': jsonEncode(<String, Object?>{
          'Items': <Object?>[
            <String, Object?>{'Id': 's1', 'Name': '示例动画', 'Type': 'Series', 'ProductionYear': 2026},
            <String, Object?>{'Id': 'm1', 'Name': '示例动画 剧场版', 'Type': 'Movie'},
          ],
        }),
        'http://nas:8096/Shows/s1/Episodes': jsonEncode(<String, Object?>{
          'Items': <Object?>[
            <String, Object?>{'Id': 'e1', 'Name': '开始', 'IndexNumber': 1, 'SeasonName': '第 1 季'},
            <String, Object?>{'Id': 'e2', 'Name': '继续', 'IndexNumber': 2, 'ParentIndexNumber': 1},
            <String, Object?>{'Id': 'sp', 'Name': '特典'},
          ],
        }),
      });
      final client = MediaServerClient(fetch);
      final server = await client.login(ServerKind.jellyfin, 'http://nas:8096', 'miku', 'secret');
      expect(server.token, 'tok');
      expect(server.userId, 'u1');
      expect(server.title, '家里的 NAS');
      expect(server.deviceId, hasLength(32));
      final login = fetch.calls.first;
      expect(login.$1, 'POST');
      expect(login.$3, <String, String>{'Username': 'miku', 'Pw': 'secret'});
      expect(login.$4['Authorization'], contains('DeviceId="${server.deviceId}"'));
      expect(login.$4.containsKey('X-Emby-Token'), isFalse);
      // 保存的账号里没有密码。
      expect(jsonEncode(server.toJson()), isNot(contains('secret')));

      final items = await client.search(server, '示例动画');
      expect(items.map((i) => i.isSeries), <bool>[true, false]);
      final search = fetch.calls.last;
      expect(search.$2.queryParameters['userId'], 'u1');
      expect(search.$2.queryParameters['SearchTerm'], '示例动画');
      expect(search.$4['X-Emby-Token'], 'tok');
      expect(search.$4['Authorization'], contains('Token="tok"'));

      final episodes = await client.episodes(server, items.first);
      expect(episodes.map((e) => '${e.number}|${e.season}'), <String>['1|第 1 季', '2|第 1 季', 'null|']);
      expect((await client.episodes(server, items.last)).single.id, 'm1');
      expect(client.streamUrl(server, 'e1'), 'http://nas:8096/Videos/e1/stream?static=true&mediaSourceId=e1');
    });

    test('Emby 走 /emby 前缀和 /Users/{id}/Items', () async {
      final fetch = _Fetch(<String, String>{
        'https://emby.example/emby/Users/AuthenticateByName': jsonEncode(<String, Object?>{
          'AccessToken': 't2',
          'User': <String, Object?>{'Id': 'u2'},
        }),
        'https://emby.example/emby/Users/u2/Items': '{"Items": []}',
      });
      final client = MediaServerClient(fetch);
      final server = await client.login(ServerKind.emby, 'https://emby.example', 'a', 'b');
      expect(server.apiBase, 'https://emby.example/emby');
      expect(server.username, 'a');
      expect(server.title, 'emby.example');
      expect(await client.search(server, 'x'), isEmpty);
      expect(() => client.login(ServerKind.emby, 'https://emby.example/emby', 'a', 'b'), returnsNormally);
    });

    test('登录响应不对时报错', () async {
      final client = MediaServerClient(_Fetch(<String, String>{'http://h/Users/AuthenticateByName': '<html>'}));
      await expectLater(client.login(ServerKind.jellyfin, 'http://h', 'a', 'b'), throwsFormatException);
      final empty = MediaServerClient(_Fetch(<String, String>{'http://h/Users/AuthenticateByName': '{}'}));
      await expectLater(empty.login(ServerKind.jellyfin, 'http://h', 'a', 'b'), throwsFormatException);
    });
  });

  group('设置存储', () {
    late AppDb db;
    late AnimeSourceStore store;
    setUp(() {
      db = AppDb.inMemory();
      store = AnimeSourceStore(db.sourceKvDao);
    });
    tearDown(() => db.close());

    String subscription(List<String> names) => jsonEncode(<String, Object?>{
      'name': '订阅',
      'mediaSources': <Object?>[
        for (final name in names)
          <String, Object?>{
            'factoryId': 'web-selector',
            'version': 3,
            'arguments': <String, Object?>{
              'name': name,
              'searchConfig': <String, Object?>{'searchUrl': 'https://$name.example/{keyword}'},
            },
          },
      ],
    });

    test('订阅、启用开关、服务器、蜜柑设置都能存取', () async {
      expect((await store.load()).mikan, isTrue);
      await store.putSubscription('https://sub.example/a.json', subscription(<String>['one', 'two']));
      await store.putSubscription('paste:1', subscription(<String>['three']));
      var settings = await store.load();
      expect(settings.subscriptions.map((s) => s.title), <String>['订阅', '订阅']);
      expect(settings.enabledWebSources.map((e) => e.$2.name), <String>['one', 'two', 'three']);

      await store.setEnabled('https://sub.example/a.json#two', false);
      settings = await store.load();
      expect(settings.enabledWebSources.map((e) => e.$2.name), <String>['one', 'three']);

      // 更新订阅保留位置和开关。
      await store.putSubscription('https://sub.example/a.json', subscription(<String>['one', 'two', 'four']));
      settings = await store.load();
      expect(settings.subscriptions.first.url, 'https://sub.example/a.json');
      expect(settings.enabledWebSources.map((e) => e.$2.name), <String>['one', 'four', 'three']);

      await store.removeSubscription('https://sub.example/a.json');
      settings = await store.load();
      expect(settings.subscriptions.single.pasted, isTrue);
      expect(settings.disabled, isEmpty);

      const server = MediaServer(
        kind: ServerKind.jellyfin,
        server: 'http://nas:8096',
        userId: 'u',
        token: 't',
        deviceId: 'd',
      );
      await store.putServer(server);
      await store.putServer(server);
      expect((await store.load()).servers.single.token, 't');
      await store.removeServer(server.id);
      expect((await store.load()).servers, isEmpty);

      await store.setMikan(enabled: false, host: 'mikanani.me');
      settings = await store.load();
      expect(settings.mikan, isFalse);
      expect(settings.mikanHost, 'mikanani.me');
      await store.setMikan(host: 'evil.example');
      expect((await store.load()).mikanHost, 'mikanani.me');
    });

    test('没有可用源的订阅不保存', () async {
      final bt = jsonEncode(<String, Object?>{
        'mediaSources': <Object?>[
          <String, Object?>{'factoryId': 'dmhy', 'version': 1, 'arguments': <String, Object?>{}},
        ],
      });
      await expectLater(store.putSubscription('https://x', bt), throwsFormatException);
      expect((await store.load()).subscriptions, isEmpty);
    });

    test('只有 RSS 源的订阅也能保存', () async {
      final rss = jsonEncode(<String, Object?>{
        'mediaSources': <Object?>[
          <String, Object?>{
            'factoryId': 'rss',
            'version': 1,
            'arguments': <String, Object?>{
              'name': '动漫花园 RSS',
              'searchConfig': <String, Object?>{'searchUrl': 'https://share.dmhy.org/rss.xml?keyword={keyword}'},
            },
          },
        ],
      });
      final content = await store.putSubscription('https://rss.example/list.json', rss);
      expect(content.rssSources.single.name, '动漫花园 RSS');
      final settings = await store.load();
      expect(settings.enabledRssSources.single.$2.name, '动漫花园 RSS');
      expect(settings.isEmpty, isFalse);

      await store.setEnabled('https://rss.example/list.json#rss:动漫花园 RSS', false);
      expect((await store.load()).enabledRssSources, isEmpty);
    });

    test('内置订阅只装一次，用户删掉后不再自动加回来', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await store.ensureBuiltins();
      var settings = await store.load();
      expect(settings.subscriptions.single.url, builtinSubscriptionUrl);
      expect(settings.subscriptions.single.title, '内置番剧源');
      expect(settings.enabledWebSources.map((e) => e.$2.name), <String>['嘀嗒影视', 'MiFun']);
      expect(settings.enabledRssSources.single.$2.name, '动漫花园 RSS');

      // 再跑一次不会重复安装。
      await store.ensureBuiltins();
      expect((await store.load()).subscriptions, hasLength(1));

      // 用户删掉之后，就算再触发也不会回来。
      await store.removeSubscription(builtinSubscriptionUrl);
      await store.ensureBuiltins();
      expect((await store.load()).subscriptions, isEmpty);
    });

    test('装过旧版内置订阅的，升级后换成新版，用户的停用和其他订阅不动', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final old = jsonEncode(<String, Object?>{
        'name': '内置番剧源',
        'mediaSources': <Object?>[
          <String, Object?>{
            'factoryId': 'web-selector',
            'arguments': <String, Object?>{
              'name': '旧站',
              'searchConfig': <String, Object?>{'searchUrl': 'https://old.example/search?wd={keyword}'},
            },
          },
        ],
      });
      await store.kv.write('_anime', 'sub:$builtinSubscriptionUrl', old);
      await store.kv.write(
        '_anime',
        'config',
        jsonEncode(<String, Object?>{
          'subscriptions': <Object?>[
            <String, Object?>{'url': builtinSubscriptionUrl, 'updatedAt': '2026-12-15T00:00:00.000'},
          ],
          'disabled': <Object?>['$builtinSubscriptionUrl#MiFun'],
          'builtinSourcesVersion': 1,
        }),
      );
      await store.ensureBuiltins();
      final settings = await store.load();
      expect(settings.subscriptions.single.content.sources.map((s) => s.name), <String>['嘀嗒影视', 'MiFun']);
      expect(settings.enabledWebSources.map((e) => e.$2.name), <String>['嘀嗒影视']);
    });
  });
}
