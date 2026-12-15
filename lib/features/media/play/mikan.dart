import 'package:xml/xml.dart';

import 'play_common.dart';

/// 蜜柑计划的两个域名。mikanani.me 在中国大陆连不上，mikanime.tv 是它的国内镜像。
const List<String> mikanHosts = <String>['mikanime.tv', 'mikanani.me'];

/// 蜜柑计划搜索结果里的一条资源（字幕组发布的种子）。
class MikanRelease {
  const MikanRelease({
    required this.title,
    required this.hash,
    required this.page,
    required this.torrent,
    this.size = 0,
    this.published,
  });

  final String title;

  /// 种子的 info hash（40 位十六进制），蜜柑的剧集页地址最后一段就是它。
  final String hash;
  final String page, torrent;
  final int size;
  final DateTime? published;

  String get magnet => 'magnet:?xt=urn:btih:$hash&dn=${Uri.encodeComponent(title)}';

  /// 这条资源包含的集数范围；认不出时为 null。
  EpisodeRange? get episodes => parseReleaseEpisodes(title);

  /// 标题里的分辨率、字幕语言等标签，用来在列表里一眼区分。
  List<String> get tags => releaseTags(title);
}

/// 资源包含的集数：单集时 [first] 和 [last] 相同。
class EpisodeRange {
  const EpisodeRange(this.first, this.last);

  final double first, last;

  bool get single => first == last;

  bool contains(double episode) => episode >= first && episode <= last;

  @override
  String toString() {
    String show(double n) => n == n.truncateToDouble() ? n.toInt().toString().padLeft(2, '0') : '$n';
    return single ? '第 ${show(first)} 集' : '第 ${show(first)}–${show(last)} 集';
  }
}

String mikanSearchUrl(String host, String keyword) =>
    'https://$host/RSS/Search?searchstr=${Uri.encodeQueryComponent(keyword)}';

/// 搜索蜜柑计划。只按关键词搜，集数在列表里筛选。
Future<List<MikanRelease>> searchMikan(TextFetcher fetch, String host, String title) async {
  final keyword = searchKeyword(title);
  final body = await fetch.get(Uri.parse(mikanSearchUrl(host, keyword)));
  return parseMikanRss(body);
}

final RegExp _hash = RegExp(r'([0-9a-fA-F]{40})');

/// 解析蜜柑的 RSS。格式不对时抛 [FormatException]。
List<MikanRelease> parseMikanRss(String body) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(body);
  } on XmlException {
    throw const FormatException('蜜柑返回的不是 RSS，可能被拦截了');
  }
  final releases = <MikanRelease>[];
  for (final item in document.findAllElements('item')) {
    String text(String name) => item.findElements(name).firstOrNull?.innerText.trim() ?? '';
    final title = text('title');
    final page = text('link');
    final enclosure = item.findElements('enclosure').firstOrNull;
    final torrent = enclosure?.getAttribute('url') ?? '';
    final hash = _hash.firstMatch(page)?[1] ?? _hash.firstMatch(torrent)?[1];
    if (title.isEmpty || hash == null) continue;
    final details = item.findElements('torrent').firstOrNull;
    final length = details?.findElements('contentLength').firstOrNull?.innerText.trim();
    final date = details?.findElements('pubDate').firstOrNull?.innerText.trim();
    releases.add(
      MikanRelease(
        title: title,
        hash: hash.toLowerCase(),
        page: page,
        torrent: torrent,
        size: int.tryParse(length ?? '') ?? int.tryParse(enclosure?.getAttribute('length') ?? '') ?? 0,
        published: date == null ? null : DateTime.tryParse(date),
      ),
    );
  }
  return releases;
}

final List<RegExp> _rangePatterns = <RegExp>[
  RegExp(r'[\[【第\s](\d{1,4}(?:\.\d)?)\s*[-~～]\s*(\d{1,4}(?:\.\d)?)(?:\s*(?:话|話|集|Fin|END|\+|\]|】|\s|$))', caseSensitive: false),
];
final List<RegExp> _singlePatterns = <RegExp>[
  RegExp(r'第\s*(\d{1,4}(?:\.\d)?)\s*[话話集]'),
  RegExp(r'[\[【](\d{1,4}(?:\.\d)?)(?:v\d)?(?:\s*(?:END|Fin|完))?[\]】]', caseSensitive: false),
  RegExp(r'\s-\s(\d{1,4}(?:\.\d)?)(?:v\d)?(?:\s*(?:END|Fin))?(?=[\s\[(【]|$)', caseSensitive: false),
  RegExp(r'(?:^|[\s\[])(?:EP|E)(\d{1,4})(?=[\s\]v]|$)', caseSensitive: false),
];
final RegExp _resolutionNumber = RegExp(r'^(?:480|540|720|1080|1440|2160|4320)$');

/// 从资源标题认出集数，比如“[01]”“- 01”“第01话”“[01-12]”。年份、分辨率不算。
EpisodeRange? parseReleaseEpisodes(String title) {
  for (final pattern in _rangePatterns) {
    for (final m in pattern.allMatches(title)) {
      final first = double.parse(m[1]!);
      final last = double.parse(m[2]!);
      if (last > first && last - first < 500 && !_resolutionNumber.hasMatch(m[2]!)) {
        return EpisodeRange(first, last);
      }
    }
  }
  for (final pattern in _singlePatterns) {
    for (final m in pattern.allMatches(title)) {
      final raw = m[1]!;
      final value = double.parse(raw);
      if (_resolutionNumber.hasMatch(raw) || (value >= 1900 && value <= 2100)) continue;
      return EpisodeRange(value, value);
    }
  }
  return null;
}

final List<(RegExp, String)> _tagRules = <(RegExp, String)>[
  (RegExp(r'2160p|4k', caseSensitive: false), '4K'),
  (RegExp(r'1080p|1920x1080', caseSensitive: false), '1080P'),
  (RegExp(r'720p|1280x720', caseSensitive: false), '720P'),
  (RegExp(r'简繁|簡繁|CHS.?CHT', caseSensitive: false), '简繁'),
  (RegExp(r'简体|简中|简日|CHS|GB(?![a-z])', caseSensitive: false), '简体'),
  (RegExp(r'繁体|繁中|繁日|繁體|CHT|BIG5', caseSensitive: false), '繁体'),
  (RegExp(r'内封|內封'), '内封字幕'),
  (RegExp(r'内嵌|內嵌'), '内嵌字幕'),
  (RegExp(r'HEVC|x265|H\.?265', caseSensitive: false), 'HEVC'),
  (RegExp(r'AV1'), 'AV1'),
  (RegExp(r'BDRip|BD(?:\s|\]|$)', caseSensitive: false), 'BD'),
  (RegExp(r'\bmkv\b', caseSensitive: false), 'MKV'),
];

List<String> releaseTags(String title) {
  final tags = <String>[];
  for (final (pattern, tag) in _tagRules) {
    if (!pattern.hasMatch(title)) continue;
    // 有“简繁”时不再单独标简体、繁体。
    if ((tag == '简体' || tag == '繁体') && tags.contains('简繁')) continue;
    tags.add(tag);
  }
  return tags;
}

/// 资源大小显示成“1.2 GB”“350 MB”。
String formatSize(int bytes) {
  if (bytes <= 0) return '';
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 100 || unit == 0 ? 0 : 1)} ${units[unit]}';
}
