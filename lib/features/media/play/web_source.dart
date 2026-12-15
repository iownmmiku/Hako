import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'css_select.dart';
import 'json_path.dart';
import 'play_common.dart';

/// 网页源：按配置在站点上搜索条目、列出线路和剧集，播放时在网页里找视频地址。
///
/// 配置和 Animeko 的“Selector 数据源”（factoryId 为 `web-selector`）格式兼容，
/// 可以直接用它的订阅地址或导出的配置。这里只按格式重新实现，没有使用 Animeko 的代码。
/// 导出时没改过的字段不会写出来，所以缺省值要和它保持一致。
class WebSourceConfig {
  const WebSourceConfig({
    required this.searchUrl,
    this.rawBaseUrl = '',
    this.userAgent = '',
    this.requestIntervalMs = 3000,
    this.onlyFirstWord = true,
    this.removeSpecial = true,
    this.filterByEpisode = true,
    this.subjectFormat = 'a',
    this.subjectLists = 'div.video-info-header > a',
    this.subjectNames = '.search-box .thumb-content > .thumb-txt',
    this.subjectLinks = '.search-box .thumb-menu > a',
    this.jsonNames = r"$[*]['title','name']",
    this.jsonLinks = r"$[*]['url', 'link']",
    this.linkTemplate = '',
    this.preferShorterName = true,
    this.channelFormat = 'no-channel',
    this.channelNames = '.anthology-tab > .swiper-wrapper a',
    this.matchChannelName = r'^(?<ch>.+?)(\d+)?$',
    this.episodeLists = '.anthology-list-box',
    this.episodesFromList = 'a',
    this.episodeLinksFromList = '',
    this.groupedEpisodeSort = defaultEpisodeSort,
    this.episodes = '#glist-1 > div.module-blocklist.scroll-box.scroll-box-y > div > a',
    this.episodeLinks = '',
    this.episodeSort = defaultEpisodeSort,
    this.enableNested = true,
    this.matchNested = r'^.+(m3u8|vip|xigua\.php).+\?',
    this.matchVideo =
        r'(^http(s)?:\/\/(?!.*http(s)?:\/\/).+((\.mp4)|(\.mkv)|(m3u8)).*(\?.+)?)|(akamaized)|(bilivideo.com)',
    this.cookies = 'quality=1080',
    this.videoReferer = '',
    this.videoUserAgent = defaultVideoUserAgent,
  });

  static const String defaultEpisodeSort = r'第\s*(?<ep>.+)\s*[话集]';
  static const String defaultVideoUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/58.0.3029.110 Safari/537.3';

  /// 读取 `searchConfig`。旧版把自动匹配的几个开关放在顶层，新版放在 `autoMatch` 里，两种都认。
  factory WebSourceConfig.fromJson(Map<String, Object?> json) {
    Map<String, Object?> map(Object? value) =>
        value is Map ? value.map((k, v) => MapEntry('$k', v)) : const <String, Object?>{};
    final a = map(json['selectorSubjectFormatA']);
    final indexed = map(json['selectorSubjectFormatIndexed']);
    final jsonPath = map(json['selectorSubjectFormatJsonPathIndexed']);
    final grouped = map(json['selectorChannelFormatFlattened']);
    final flat = map(json['selectorChannelFormatNoChannel']);
    final video = map(json['matchVideo']);
    final headers = map(video['addHeadersToVideo']);
    final auto = map(json['autoMatch']);
    const d = WebSourceConfig(searchUrl: '');
    String text(Map<String, Object?> from, String key, String fallback) {
      final value = from[key];
      return value is String ? value : fallback;
    }

    bool flag(String key, bool fallback) {
      final value = auto[key] ?? json[key];
      return value is bool ? value : fallback;
    }

    final format = json['subjectFormatId'];
    final channels = json['channelFormatId'];
    final interval = json['requestInterval'];
    final subjectFormat = format is String ? format : d.subjectFormat;
    String template(Map<String, Object?> from) => text(from, 'linkTemplate', '');
    bool shorter(Map<String, Object?> from) {
      final value = auto['preferShorterName'] ?? from['preferShorterName'];
      return value is bool ? value : true;
    }

    final subjectConfig = switch (subjectFormat) {
      'indexed' => indexed,
      'json-path-indexed' => jsonPath,
      _ => a,
    };
    return WebSourceConfig(
      searchUrl: text(json, 'searchUrl', ''),
      rawBaseUrl: text(json, 'rawBaseUrl', ''),
      userAgent: text(json, 'userAgent', ''),
      requestIntervalMs: interval is num ? interval.toInt() : d.requestIntervalMs,
      onlyFirstWord: flag('searchUseOnlyFirstWord', true),
      removeSpecial: flag('searchRemoveSpecial', true),
      filterByEpisode: flag('filterByEpisodeSort', true),
      subjectFormat: subjectFormat,
      subjectLists: text(a, 'selectLists', d.subjectLists),
      subjectNames: text(indexed, 'selectNames', d.subjectNames),
      subjectLinks: text(indexed, 'selectLinks', d.subjectLinks),
      jsonNames: text(jsonPath, 'selectNames', d.jsonNames),
      jsonLinks: text(jsonPath, 'selectLinks', d.jsonLinks),
      linkTemplate: template(subjectConfig),
      preferShorterName: shorter(subjectConfig),
      // 有的导出里写成 indexgrouped（少了连字符），和 index-grouped 是同一种。
      channelFormat: channels is String
          ? (channels == 'indexgrouped' ? 'index-grouped' : channels)
          : d.channelFormat,
      channelNames: text(grouped, 'selectChannelNames', d.channelNames),
      matchChannelName: text(grouped, 'matchChannelName', d.matchChannelName),
      episodeLists: text(grouped, 'selectEpisodeLists', d.episodeLists),
      episodesFromList: text(grouped, 'selectEpisodesFromList', d.episodesFromList),
      episodeLinksFromList: text(grouped, 'selectEpisodeLinksFromList', ''),
      groupedEpisodeSort: text(grouped, 'matchEpisodeSortFromName', defaultEpisodeSort),
      episodes: text(flat, 'selectEpisodes', d.episodes),
      episodeLinks: text(flat, 'selectEpisodeLinks', ''),
      episodeSort: text(flat, 'matchEpisodeSortFromName', defaultEpisodeSort),
      enableNested: video['enableNestedUrl'] is bool ? video['enableNestedUrl']! as bool : true,
      matchNested: text(video, 'matchNestedUrl', d.matchNested),
      matchVideo: text(video, 'matchVideoUrl', d.matchVideo),
      cookies: text(video, 'cookies', d.cookies),
      videoReferer: text(headers, 'referer', ''),
      videoUserAgent: text(headers, 'userAgent', defaultVideoUserAgent),
    );
  }

  final String searchUrl, rawBaseUrl, userAgent;
  final int requestIntervalMs;
  final bool onlyFirstWord, removeSpecial, filterByEpisode;

  /// `a`：一组链接，名字取 title 属性或文字；`indexed`：名字和链接分开选，按序号配对；
  /// `json-path-indexed`：搜索接口返回 JSON，用 JSONPath 取名字和链接。
  final String subjectFormat;
  final String subjectLists, subjectNames, subjectLinks, jsonNames, jsonLinks, linkTemplate;
  final bool preferShorterName;

  /// `index-grouped`：线路名和剧集列表分开选，按序号配对；`no-channel`：只有一个剧集列表。
  final String channelFormat;
  final String channelNames, matchChannelName, episodeLists, episodesFromList, episodeLinksFromList;
  final String groupedEpisodeSort, episodes, episodeLinks, episodeSort;

  final bool enableNested;
  final String matchNested, matchVideo, cookies, videoReferer, videoUserAgent;

  /// 没写基础地址时取搜索地址的协议和主机。
  String get baseUrl {
    if (rawBaseUrl.trim().isNotEmpty) return rawBaseUrl.trim();
    final uri = Uri.tryParse(searchUrl.replaceAll('{keyword}', 'x'));
    if (uri == null || !uri.hasScheme) return searchUrl;
    return '${uri.scheme}://${uri.authority}';
  }

  /// 请求网页时用的 UA。
  String get pageUserAgent => userAgent.trim().isNotEmpty ? userAgent.trim() : desktopUserAgent;

  /// 播放器请求视频时带的请求头。
  Map<String, String> get videoHeaders => <String, String>{
    'User-Agent': userAgent.trim().isNotEmpty ? userAgent.trim() : videoUserAgent,
    if (videoReferer.trim().isNotEmpty) 'Referer': videoReferer.trim(),
  };

  /// 交给原生网页嗅探的规则。
  Map<String, String> get sniffRules => <String, String>{
    'matchVideo': matchVideo,
    if (enableNested && matchNested.trim().isNotEmpty) 'matchNested': matchNested,
    'userAgent': pageUserAgent,
    if (cookies.trim().isNotEmpty) 'cookies': cookies,
  };

  /// 配置里所有正则能否编译。
  String? validate() {
    if (!searchUrl.contains('{keyword}')) return '搜索地址里没有 {keyword}';
    final uri = Uri.tryParse(searchUrl.replaceAll('{keyword}', 'x'));
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return '搜索地址不是网址';
    for (final pattern in <String>[matchVideo, if (enableNested) matchNested]) {
      try {
        RegExp(pattern);
      } on FormatException {
        return '视频匹配规则无效';
      }
    }
    return null;
  }
}

/// 订阅里的一个网页源。[key] 由订阅地址和源 id 组成，用来记住启用状态。
class WebSource {
  const WebSource({
    required this.id,
    required this.name,
    required this.config,
    this.description = '',
    this.iconUrl = '',
  });

  final String id, name, description, iconUrl;
  final WebSourceConfig config;
}

/// 订阅里的一个 RSS 数据源（Animeko 的 `rss` 工厂）：按 searchUrl 模板搜到一份 RSS，
/// 每条是一个 BT 资源。nyaa、动漫花园、AnimeGarden 的 feed 都是这种。
class RssSource {
  const RssSource({
    required this.id,
    required this.name,
    required this.searchUrl,
    this.description = '',
    this.iconUrl = '',
  });

  final String id, name, description, iconUrl;

  /// 搜索地址模板，里面带 `{keyword}`。
  final String searchUrl;

  /// 把关键词填进模板得到搜索地址。
  Uri searchUri(String keyword) =>
      Uri.parse(searchUrl.replaceAll('{keyword}', Uri.encodeQueryComponent(keyword)));
}

/// 订阅内容：一组网页源、一组 RSS 源，以及看不懂、被跳过的数量。
class SubscriptionContent {
  const SubscriptionContent({
    this.name = '',
    this.description = '',
    required this.sources,
    this.rssSources = const <RssSource>[],
    this.skipped = 0,
  });

  final String name, description;
  final List<WebSource> sources;
  final List<RssSource> rssSources;

  /// 不是 web-selector / rss 类型（比如 BT、JSON 接口）或配置有误而跳过的源。
  final int skipped;
}

/// 读取订阅或导出的配置。认这几种写法：
/// - 订阅：`{schemaVersion, name, description, mediaSources: [...]}`；
/// - 旧订阅：`{exportedMediaSourceDataList: {mediaSources: [...]}}`；
/// - 单个导出的源：`{factoryId, arguments, ...}`。
/// 格式不对时抛 [FormatException]。
SubscriptionContent parseSubscription(String text) {
  final Object? data;
  try {
    data = jsonDecode(text.trim());
  } on FormatException {
    throw const FormatException('不是 JSON，请确认是数据源订阅地址或导出的配置');
  }
  if (data is! Map) throw const FormatException('订阅格式不对');
  final version = data['schemaVersion'];
  if (version is num && version > 2) {
    throw const FormatException('订阅格式版本太新，暂不支持');
  }
  final legacy = data['exportedMediaSourceDataList'];
  final list = data['mediaSources'] ??
      (legacy is Map ? legacy['mediaSources'] : null) ??
      (data.containsKey('factoryId') ? <Object?>[data] : null);
  if (list is! List) throw const FormatException('订阅里没有数据源');
  final sources = <WebSource>[];
  final rssSources = <RssSource>[];
  final ids = <String>{};
  var skipped = 0;
  for (final item in list) {
    if (item is! Map) {
      skipped++;
      continue;
    }
    if (item['factoryId'] == 'rss') {
      final rss = _readRssSource(item);
      if (rss == null || !ids.add('rss:${rss.id}')) {
        skipped++;
        continue;
      }
      rssSources.add(rss);
      continue;
    }
    final source = _readSource(item);
    if (source == null || !ids.add(source.id)) {
      skipped++;
      continue;
    }
    sources.add(source);
  }
  final Map<Object?, Object?> root = data;
  String field(String key) => root[key] is String ? root[key]! as String : '';
  return SubscriptionContent(
    name: field('name'),
    description: field('description'),
    sources: sources,
    rssSources: rssSources,
    skipped: skipped,
  );
}

RssSource? _readRssSource(Map<Object?, Object?> item) {
  final arguments = item['arguments'];
  if (arguments is! Map) return null;
  final search = arguments['searchConfig'];
  if (search is! Map) return null;
  final template = search['searchUrl'];
  if (template is! String || !template.contains('{keyword}')) return null;
  final probe = Uri.tryParse(template.replaceAll('{keyword}', 'x'));
  if (probe == null || (probe.scheme != 'https' && probe.scheme != 'http')) return null;
  final name = arguments['name'] is String ? (arguments['name'] as String).trim() : '';
  final id = item['id'] is String && (item['id'] as String).isNotEmpty ? item['id'] as String : name;
  if (id.isEmpty) return null;
  return RssSource(
    id: id,
    name: name.isEmpty ? id : name,
    searchUrl: template,
    description: arguments['description'] is String ? arguments['description'] as String : '',
    iconUrl: arguments['iconUrl'] is String ? arguments['iconUrl'] as String : '',
  );
}

WebSource? _readSource(Map<Object?, Object?> item) {
  // Animeko 导出的配置里，工厂名偶尔少一个连字符。
  final factory = item['factoryId'];
  if (factory != 'web-selector' && factory != 'webselector') return null;
  final arguments = item['arguments'];
  if (arguments is! Map) return null;
  final search = arguments['searchConfig'];
  if (search is! Map) return null;
  final config = WebSourceConfig.fromJson(search.map((k, v) => MapEntry('$k', v)));
  if (config.validate() != null) return null;
  final name = arguments['name'] is String ? (arguments['name'] as String).trim() : '';
  final id = item['id'] is String && (item['id'] as String).isNotEmpty ? item['id'] as String : name;
  if (id.isEmpty) return null;
  return WebSource(
    id: id,
    name: name.isEmpty ? id : name,
    description: arguments['description'] is String ? arguments['description'] as String : '',
    iconUrl: arguments['iconUrl'] is String ? arguments['iconUrl'] as String : '',
    config: config,
  );
}

/// 站点搜索结果里的一个条目。
class WebSubject {
  const WebSubject(this.name, this.url);

  final String name, url;

  @override
  bool operator ==(Object other) => other is WebSubject && other.name == name && other.url == url;

  @override
  int get hashCode => Object.hash(name, url);
}

/// 条目页里的一集。[url] 是剧集页，播放时在那个页面里找视频地址。
class WebEpisode {
  const WebEpisode({required this.name, required this.url, this.number});

  final String name, url;
  final double? number;
}

/// 一条线路。只有一个列表的站点线路名为空。
class WebChannel {
  const WebChannel(this.name, this.episodes);

  final String name;
  final List<WebEpisode> episodes;
}

/// 在哪里解析网页。App 里放到后台 isolate，免得大页面卡住界面；测试里直接运行。
typedef ParseRunner = Future<R> Function<R>(R Function() task);

Future<R> _inline<R>(R Function() task) async => task();

/// 按配置取搜索结果和剧集列表。
class WebSourceEngine {
  const WebSourceEngine(this.fetch, {this.run = _inline});

  final TextFetcher fetch;
  final ParseRunner run;

  /// 搜索 [title]，结果按和标题的接近程度排好。
  Future<List<WebSubject>> search(WebSourceConfig config, String title) async {
    final keyword = searchKeyword(title, removeSpecial: config.removeSpecial, onlyFirstWord: config.onlyFirstWord);
    final url = Uri.parse(config.searchUrl.replaceAll('{keyword}', Uri.encodeComponent(keyword)));
    final body = await fetch.get(url, headers: <String, String>{'User-Agent': config.pageUserAgent});
    final subjects = await run(() => parseSubjects(config, body));
    return rankSubjects(subjects, title, preferShorter: config.preferShorterName);
  }

  Future<List<WebChannel>> channels(WebSourceConfig config, String subjectUrl) async {
    final body = await fetch.get(
      Uri.parse(subjectUrl),
      headers: <String, String>{'User-Agent': config.pageUserAgent},
    );
    return run(() => parseChannels(config, body));
  }
}

String _resolve(String base, String href) {
  final link = href.trim();
  if (link.isEmpty) return '';
  final parsed = Uri.tryParse(link);
  if (parsed != null && parsed.hasScheme) return link;
  final root = Uri.tryParse(base);
  if (root == null) return link;
  return root.resolve(link).toString();
}

String _applyTemplate(String template, String href) =>
    template.trim().isEmpty ? href : template.replaceAll('{value}', href);

/// 解析搜索结果页。选择器有误时抛 [FormatException]。
List<WebSubject> parseSubjects(WebSourceConfig config, String body) {
  final base = config.baseUrl;
  WebSubject? make(String name, String href) {
    final link = _resolve(base, _applyTemplate(config.linkTemplate, href));
    final title = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (link.isEmpty || title.isEmpty) return null;
    return WebSubject(title, link);
  }

  final found = <WebSubject>[];
  switch (config.subjectFormat) {
    case 'json-path-indexed':
      final Object? data;
      try {
        data = jsonDecode(body);
      } on FormatException {
        throw const FormatException('搜索接口返回的不是 JSON');
      }
      final names = jsonPathSelect(data, config.jsonNames).map((v) => v == null ? '' : '$v').toList();
      final links = jsonPathSelect(data, config.jsonLinks).map((v) => v == null ? '' : '$v').toList();
      for (var i = 0; i < names.length && i < links.length; i++) {
        found.add(make(names[i], links[i]) ?? const WebSubject('', ''));
      }
    case 'indexed':
      final document = html.parse(body);
      final names = cssSelect(document, config.subjectNames).map(elementText).toList();
      final links = cssSelect(document, config.subjectLinks).map((e) => e.attributes['href'] ?? '').toList();
      for (var i = 0; i < names.length && i < links.length; i++) {
        found.add(make(names[i], links[i]) ?? const WebSubject('', ''));
      }
    default:
      final document = html.parse(body);
      for (final a in cssSelect(document, config.subjectLists)) {
        final title = a.attributes['title']?.trim();
        found.add(
          make(title != null && title.isNotEmpty ? title : elementText(a), a.attributes['href'] ?? '') ??
              const WebSubject('', ''),
        );
      }
  }
  final seen = <WebSubject>{};
  return <WebSubject>[
    for (final subject in found)
      if (subject.url.isNotEmpty && seen.add(subject)) subject,
  ];
}

/// 按和 [title] 的接近程度排序：名字相同的在前，其次互相包含的，同一档里名字短的在前。
List<WebSubject> rankSubjects(List<WebSubject> subjects, String title, {bool preferShorter = true}) {
  final target = normalizeTitle(title);
  int score(WebSubject s) {
    final name = normalizeTitle(s.name);
    if (name == target) return 0;
    if (name.isNotEmpty && target.isNotEmpty && (name.contains(target) || target.contains(name))) return 1;
    return 2;
  }

  final indexed = subjects.indexed.toList()
    ..sort((a, b) {
      final byScore = score(a.$2).compareTo(score(b.$2));
      if (byScore != 0) return byScore;
      if (preferShorter) {
        final byLength = a.$2.name.length.compareTo(b.$2.name.length);
        if (byLength != 0) return byLength;
      }
      return a.$1.compareTo(b.$1);
    });
  return <WebSubject>[for (final entry in indexed) entry.$2];
}

RegExp? _optionalRegex(String pattern) {
  if (pattern.trim().isEmpty) return null;
  try {
    return RegExp(pattern);
  } on FormatException {
    throw FormatException('正则 "$pattern" 有误');
  }
}

/// 匹配时取名为 [group] 的分组，没有这个分组时取整段文字；没匹配上返回 null。
String? _groupOrText(RegExp? pattern, String text, String group) {
  if (pattern == null) return text;
  final match = pattern.firstMatch(text);
  if (match == null) return null;
  if (match.groupNames.contains(group)) return match.namedGroup(group) ?? text;
  return text;
}

WebEpisode _episode(String name, String href, String base, RegExp? sort) {
  final raw = _groupOrText(sort, name, 'ep');
  return WebEpisode(
    name: name,
    url: _resolve(base, href),
    number: parseEpisodeNumber(raw ?? name) ?? (raw == null ? null : parseEpisodeNumber(name)),
  );
}

List<String>? _links(String selector, Node parent) {
  if (selector.trim().isEmpty) return null;
  return <String>[
    for (final e in cssSelect(parent, selector))
      if ((e.attributes['href'] ?? '').isNotEmpty) e.attributes['href']!,
  ];
}

/// 解析条目页的线路和剧集。选择器或正则有误时抛 [FormatException]。
List<WebChannel> parseChannels(WebSourceConfig config, String body) {
  final document = html.parse(body);
  final base = config.baseUrl;
  if (config.channelFormat == 'index-grouped') {
    final nameRule = _optionalRegex(config.matchChannelName);
    final sort = _optionalRegex(config.groupedEpisodeSort);
    final labels = cssSelect(document, config.channelNames).map((e) {
      final text = elementText(e);
      if (text.isEmpty) return null;
      return _groupOrText(nameRule, text, 'ch')?.trim();
    }).toList();
    final lists = cssSelect(document, config.episodeLists);
    final channels = <WebChannel>[];
    for (var i = 0; i < lists.length && i < labels.length; i++) {
      final label = labels[i];
      if (label == null) continue;
      final links = _links(config.episodeLinksFromList, lists[i]);
      final items = cssSelect(lists[i], config.episodesFromList);
      channels.add(
        WebChannel(label, <WebEpisode>[
          for (final (index, a) in items.indexed)
            _episode(elementText(a), links?.elementAtOrNull(index) ?? a.attributes['href'] ?? '', base, sort),
        ]),
      );
    }
    return _withoutEmpty(channels);
  }
  final sort = _optionalRegex(config.episodeSort);
  final links = _links(config.episodeLinks, document);
  final items = cssSelect(document, config.episodes);
  return _withoutEmpty(<WebChannel>[
    WebChannel('', <WebEpisode>[
      for (final (index, a) in items.indexed)
        _episode(elementText(a), links?.elementAtOrNull(index) ?? a.attributes['href'] ?? '', base, sort),
    ]),
  ]);
}

List<WebChannel> _withoutEmpty(List<WebChannel> channels) => <WebChannel>[
  for (final channel in channels)
    if (channel.episodes.any((e) => e.url.isNotEmpty))
      WebChannel(channel.name, <WebEpisode>[
        for (final e in channel.episodes)
          if (e.url.isNotEmpty) e,
      ]),
];
