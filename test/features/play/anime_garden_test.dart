import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/media/play/anime_garden.dart';
import 'package:hako/features/media/play/anime_sources.dart';
import 'package:hako/features/media/play/play_common.dart';

/// 结构照着资源接口的真实返回写，标题是编的。
final String _body = jsonEncode(<String, Object?>{
  'status': 'OK',
  'resources': <Object?>[
    <String, Object?>{
      'id': 1,
      'provider': 'dmhy',
      'title': '[示例字幕组] 示例动画 第二季 / Example S2 - 05 [1080P][简体][MP4]',
      'href': 'https://share.dmhy.org/topics/view/1_demo.html',
      'magnet': 'magnet:?xt=urn:btih:ABCDEF0123456789ABCDEF0123456789ABCDEF01',
      'size': 367001600,
      'createdAt': '2026-12-13T20:44:00.000Z',
      'fansub': <String, Object?>{'id': 1, 'name': '示例字幕组'},
    },
    <String, Object?>{
      'id': 2,
      'title': '【另一组】示例动画 [01-12][BDRip][HEVC][简繁内封]',
      'href': 'https://share.dmhy.org/topics/view/2_demo.html',
      'magnet': 'magnet:?xt=urn:btih:FEDCBA9876543210FEDCBA9876543210FEDCBA98',
      'size': 8160437760,
      'createdAt': '2026-11-02T21:30:00.000Z',
      'fansub': <String, Object?>{'id': 2, 'name': '另一组'},
    },
    // 重复的磁力链接只留一条。
    <String, Object?>{
      'id': 3,
      'title': '[示例字幕组] 示例动画 第二季 - 05 [1080P]',
      'magnet': 'magnet:?xt=urn:btih:ABCDEF0123456789ABCDEF0123456789ABCDEF01',
    },
    // 既没有磁力也没有页面，用不了。
    <String, Object?>{'id': 4, 'title': '空条目'},
    '不是对象',
  ],
  'pagination': <String, Object?>{'page': 1, 'pageSize': 100, 'complete': true},
});

class _Fetch implements TextFetcher {
  _Fetch(this.responses);

  final Map<String, String> responses;
  final List<Uri> calls = <Uri>[];

  @override
  Future<String> get(Uri url, {Map<String, String> headers = const <String, String>{}}) async {
    calls.add(url);
    final body = responses[url.toString()];
    if (body == null) throw StateError('没有准备 $url');
    return body;
  }

  @override
  Future<String> post(Uri url, Object body, {Map<String, String> headers = const <String, String>{}}) async =>
      throw UnimplementedError();
}

void main() {
  group('解析资源接口', () {
    test('取出标题、磁力、大小、字幕组和时间，重复和坏条目跳过', () {
      final releases = parseAnimeGarden(_body);
      expect(releases, hasLength(2));
      final first = releases.first;
      expect(first.title, contains('示例动画'));
      expect(first.magnet, startsWith('magnet:?xt=urn:btih:'));
      expect(first.size, 367001600);
      expect(first.fansub, '示例字幕组');
      expect(first.page, 'https://share.dmhy.org/topics/view/1_demo.html');
      expect(first.published, DateTime.parse('2026-12-13T20:44:00.000Z').toLocal());
      expect(releases[1].fansub, '另一组');
    });

    test('集数和标签照蜜柑的规则认出来', () {
      final releases = parseAnimeGarden(_body);
      expect(releases[0].episodes?.single, isTrue);
      expect(releases[0].episodes?.first, 5);
      expect(releases[0].tags, containsAll(<String>['1080P', '简体']));
      expect(releases[1].episodes?.first, 1);
      expect(releases[1].episodes?.last, 12);
      expect(releases[1].tags, containsAll(<String>['BD', 'HEVC', '简繁']));
    });

    test('不是 JSON 或者接口报错时抛 FormatException', () {
      expect(() => parseAnimeGarden('<html>parked</html>'), throwsFormatException);
      expect(() => parseAnimeGarden('{"ok":false,"message":"限流"}'), throwsFormatException);
      expect(() => parseAnimeGarden('{"resources":"坏"}'), throwsFormatException);
      expect(parseAnimeGarden('{"resources":[]}'), isEmpty);
    });
  });

  test('搜索地址带上关键词和分页，名前缀按 searchKeyword 收窄', () async {
    final fetch = _Fetch(<String, String>{
      animeGardenSearchUrl('示例动画'): _body,
    });
    final releases = await searchAnimeGarden(fetch, '示例动画 第二季');
    final call = fetch.calls.single;
    expect(call.host, 'api.animes.garden');
    expect(call.path, '/resources');
    // 接口不认 q：传 q 会拿到全站最新资源，关键词必须放在 search 里。
    expect(call.queryParameters['search'], '示例动画');
    expect(call.queryParameters.containsKey('q'), isFalse);
    expect(call.queryParameters['page'], '1');
    expect(call.queryParameters['pageSize'], '100');
    expect(releases, hasLength(2));
    expect(animeGardenHost, 'api.animes.garden');
  });

  group('筛选', () {
    final all = parseAnimeGarden(_body);

    test('字幕组交给接口筛，本地再过滤一次', () async {
      final fetch = _Fetch(<String, String>{
        animeGardenSearchUrl('示例动画', fansub: '另一组'): _body,
      });
      final filtered = await searchAnimeGarden(
        fetch,
        '示例动画 第二季',
        filter: const GardenFilter(fansub: '另一组'),
      );
      expect(fetch.calls.single.queryParameters['fansub'], '另一组');
      expect(filtered.map((release) => release.fansub).toSet(), <String>{'另一组'});
    });

    test('只看合集：只要写着一整季的种子', () {
      final filtered = filterGardenReleases(all, const GardenFilter(collectionsOnly: true));
      expect(filtered, hasLength(1));
      expect(filtered.single.episodes?.single, isFalse);
    });

    test('只看本季：按 1、4、7、10 月换季', () {
      expect(animeSeasonStart(DateTime(2026, 1, 15)), DateTime(2026, 1));
      expect(animeSeasonStart(DateTime(2026, 3, 31)), DateTime(2026, 1));
      expect(animeSeasonStart(DateTime(2026, 4, 1)), DateTime(2026, 4));
      expect(animeSeasonStart(DateTime(2026, 9, 9)), DateTime(2026, 7));
      expect(animeSeasonStart(DateTime(2026, 12, 14)), DateTime(2026, 10));

      final old = GardenRelease(title: '旧番 [01][1080P]', published: DateTime(2026, 8, 1));
      final mixed = <GardenRelease>[all.first, old];
      final season = filterGardenReleases(mixed, const GardenFilter(thisSeason: true), now: DateTime(2026, 12, 14));
      expect(season.map((release) => release.title), <String>[all.first.title]);
      // 没有发布时间的资源，只看本季时排除。
      final undated = <GardenRelease>[const GardenRelease(title: '没有时间')];
      expect(filterGardenReleases(undated, const GardenFilter(thisSeason: true)), isEmpty);
    });

    test('没有筛选时原样返回，字幕组按出现次数排', () {
      expect(filterGardenReleases(all, const GardenFilter()), all);
      expect(gardenFansubs(all), <String>['另一组', '示例字幕组']);
      expect(gardenFansubs(all.take(1).toList()), <String>['示例字幕组']);
    });
  });

  test('番剧源设置为空时要算上动漫花园镜像', () {
    const onlyGarden = AnimeSourceSettings(mikan: false, animeGarden: true);
    expect(onlyGarden.isEmpty, isFalse);
    const nothing = AnimeSourceSettings(mikan: false, animeGarden: false);
    expect(nothing.isEmpty, isTrue);
    const byDefault = AnimeSourceSettings();
    expect(byDefault.animeGarden, isTrue);
    expect(byDefault.mikan, isTrue);
  });
}
