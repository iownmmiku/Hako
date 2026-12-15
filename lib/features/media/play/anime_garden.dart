import 'dart:convert';

import 'mikan.dart';
import 'play_common.dart';

/// 动漫花园镜像 AnimeGarden 的公开接口。它汇总了动漫花园、萌番组等站的资源，
/// 返回 JSON，国内可以直连，不用登录。蜜柑计划在大陆连不上时用它顶上。
///
/// - 搜索：GET https://api.animes.garden/resources?search={关键词}&page=&pageSize=
///
/// 旧地址 `animes.garden/api/resources` 会 301 到这里。关键词参数必须叫 `search`
/// （或 `keyword`）：接口不认 `q`，传 `q` 会返回全站最新资源，和要找的番无关。
const String animeGardenHost = 'api.animes.garden';

/// 一条 BT 资源。
class GardenRelease {
  const GardenRelease({
    required this.title,
    this.magnet = '',
    this.page = '',
    this.size = 0,
    this.fansub = '',
    this.published,
  });

  final String title;

  /// 磁力链接；极少数资源只给了种子页面，这时为空。
  final String magnet;

  /// 资源详情页（动漫花园的帖子）。
  final String page;
  final int size;

  /// 字幕组 / 发布组。
  final String fansub;
  final DateTime? published;

  /// 这条资源包含的集数范围；认不出时为 null。
  EpisodeRange? get episodes => parseReleaseEpisodes(title);

  /// 标题里的分辨率、字幕语言等标签。
  List<String> get tags => releaseTags(title);
}

String animeGardenSearchUrl(String keyword, {int page = 1, int pageSize = 100, String fansub = ''}) {
  final query = Uri.encodeQueryComponent(keyword);
  final filter = fansub.trim().isEmpty ? '' : '&fansub=${Uri.encodeQueryComponent(fansub.trim())}';
  return 'https://$animeGardenHost/resources?search=$query&page=$page&pageSize=$pageSize$filter';
}

/// 搜索动漫花园镜像。字幕组交给接口筛，集数和合集在列表里筛。
Future<List<GardenRelease>> searchAnimeGarden(TextFetcher fetch, String title, {GardenFilter filter = const GardenFilter()}) async {
  final keyword = searchKeyword(title);
  final body = await fetch.get(Uri.parse(animeGardenSearchUrl(keyword, fansub: filter.fansub)));
  return filterGardenReleases(parseAnimeGarden(body), filter);
}

/// 一条资源要满足的筛选条件。
class GardenFilter {
  const GardenFilter({this.fansub = '', this.collectionsOnly = false, this.thisSeason = false});

  /// 只看某个字幕组 / 发布组发布的资源。
  final String fansub;

  /// 只看合集：标题里写着一整季（例如 `[01-12]`）的种子。
  final bool collectionsOnly;

  /// 只看本季：日本动画按 1、4、7、10 月换季。
  final bool thisSeason;

  bool get isEmpty => fansub.isEmpty && !collectionsOnly && !thisSeason;

  GardenFilter copyWith({String? fansub, bool? collectionsOnly, bool? thisSeason}) => GardenFilter(
    fansub: fansub ?? this.fansub,
    collectionsOnly: collectionsOnly ?? this.collectionsOnly,
    thisSeason: thisSeason ?? this.thisSeason,
  );

  @override
  bool operator ==(Object other) =>
      other is GardenFilter &&
      other.fansub == fansub &&
      other.collectionsOnly == collectionsOnly &&
      other.thisSeason == thisSeason;

  @override
  int get hashCode => Object.hash(fansub, collectionsOnly, thisSeason);
}

/// 本季的第一天：1、4、7、10 月的 1 号。
DateTime animeSeasonStart(DateTime now) {
  final month = (now.month - 1) ~/ 3 * 3 + 1;
  return DateTime(now.year, month);
}

/// 按筛选条件过滤资源。时间以资源的发布时间为准。
List<GardenRelease> filterGardenReleases(List<GardenRelease> all, GardenFilter filter, {DateTime? now}) {
  if (filter.isEmpty) return all;
  final seasonStart = animeSeasonStart(now ?? DateTime.now());
  return <GardenRelease>[
    for (final release in all)
      if (filter.fansub.isEmpty || release.fansub == filter.fansub)
        if (!filter.collectionsOnly || (release.episodes != null && !release.episodes!.single))
          if (!filter.thisSeason || (release.published != null && !release.published!.isBefore(seasonStart))) release,
  ];
}

/// 结果里出现过的字幕组，按出现次数从多到少。
List<String> gardenFansubs(List<GardenRelease> releases) {
  final counts = <String, int>{};
  for (final release in releases) {
    if (release.fansub.isEmpty) continue;
    counts[release.fansub] = (counts[release.fansub] ?? 0) + 1;
  }
  final names = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : a.compareTo(b);
    });
  return names;
}

/// 解析资源接口的 JSON。格式不对时抛 [FormatException]。
List<GardenRelease> parseAnimeGarden(String body) {
  final Object? data;
  try {
    data = jsonDecode(body);
  } on FormatException {
    throw const FormatException('动漫花园镜像返回的不是 JSON，可能被拦截了');
  }
  if (data is! Map) throw const FormatException('资源接口返回的格式不对');
  if (data['ok'] == false) {
    throw FormatException('资源接口报错：${data['message'] ?? '未知原因'}');
  }
  final resources = data['resources'];
  if (resources is! List) throw const FormatException('资源接口返回的格式不对');
  final releases = <GardenRelease>[];
  final seen = <String>{};
  for (final item in resources) {
    if (item is! Map) continue;
    final title = '${item['title'] ?? ''}'.trim();
    if (title.isEmpty) continue;
    final magnet = '${item['magnet'] ?? ''}'.trim();
    final page = '${item['href'] ?? ''}'.trim();
    // 既没有磁力也没有详情页的条目用不了。
    if (magnet.isEmpty && page.isEmpty) continue;
    final key = magnet.isEmpty ? page : magnet;
    if (!seen.add(key)) continue;
    final size = item['size'];
    final fansub = item['fansub'];
    releases.add(
      GardenRelease(
        title: title,
        magnet: magnet,
        page: page,
        size: size is num ? size.toInt() : int.tryParse('$size') ?? 0,
        fansub: fansub is Map ? '${fansub['name'] ?? ''}'.trim() : '',
        published: DateTime.tryParse('${item['createdAt'] ?? ''}')?.toLocal(),
      ),
    );
  }
  return releases;
}
