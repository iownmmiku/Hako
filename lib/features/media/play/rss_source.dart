import 'dart:io' show HttpDate;

import 'package:xml/xml.dart';

import 'anime_garden.dart';

/// 把一条 RSS / Atom 的资源列表解析成和动漫花园镜像一样的 [GardenRelease]。
///
/// 支持两种条目：
/// - RSS 的 `<item>`：`<link>` 是资源页、`<enclosure url="magnet:…">` 或 `length` 给大小和磁力；
/// - Atom 的 `<entry>`：`<link href="…"/>`，磁力可能写在 `<link>` 或正文里。
///
/// 不是 XML 时抛 [FormatException]。
List<GardenRelease> parseRssReleases(String body) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(body);
  } on XmlException {
    throw const FormatException('RSS 内容不是有效的 XML，可能被拦截了');
  }
  final items = <XmlElement>[
    ...document.findAllElements('item'),
    ...document.findAllElements('entry'),
  ];
  final releases = <GardenRelease>[];
  final seen = <String>{};
  for (final item in items) {
    String childText(String name) => item.childElements
        .where((element) => element.name.local == name)
        .map((element) => element.innerText.trim())
        .firstOrNull ?? '';

    final title = childText('title');
    if (title.isEmpty) continue;

    var page = childText('link');
    if (page.isEmpty) {
      page = item.childElements
              .where((element) => element.name.local == 'link')
              .map((element) => element.getAttribute('href') ?? '')
              .firstOrNull ??
          '';
    }

    var magnet = '';
    var size = 0;
    String? dateText;
    var infoHash = '';
    var guid = '';
    for (final element in item.descendants.whereType<XmlElement>()) {
      final name = element.name.local;
      if (name == 'enclosure') {
        final url = element.getAttribute('url') ?? '';
        if (url.startsWith('magnet:')) magnet = url;
        // 动漫花园的 enclosure 一律写 length="1"，太小的当作没给。
        final length = int.tryParse(element.getAttribute('length') ?? '');
        if (length != null && length >= 1024) size = length;
      } else if (name == 'link') {
        final href = element.getAttribute('href') ?? element.innerText.trim();
        if (magnet.isEmpty && href.startsWith('magnet:')) magnet = href;
      } else if (name == 'contentLength') {
        size = int.tryParse(element.innerText.trim()) ?? size;
      } else if (name == 'infoHash') {
        // nyaa 不给磁力，只给 nyaa:infoHash。
        final hash = element.innerText.trim();
        if (RegExp(r'^[0-9a-fA-F]{40}$').hasMatch(hash)) infoHash = hash;
      } else if (name == 'size' && size == 0) {
        // nyaa:size 是「23.8 GiB」这种文字。
        size = _parseSize(element.innerText.trim());
      } else if (name == 'guid' && element.getAttribute('isPermaLink') != 'false') {
        final value = element.innerText.trim();
        if (value.startsWith('http')) guid = value;
      } else if (name == 'pubDate' || name == 'published' || name == 'updated') {
        final value = element.innerText.trim();
        if (value.isNotEmpty) dateText ??= value;
      }
    }
    if (magnet.isEmpty) magnet = _findMagnet(item.innerText);
    if (magnet.isEmpty && infoHash.isNotEmpty) magnet = 'magnet:?xt=urn:btih:$infoHash';
    // nyaa 的 <link> 是 .torrent 下载地址，资源页在 <guid> 里。
    if (guid.isNotEmpty && Uri.tryParse(page)?.path.endsWith('.torrent') == true) page = guid;
    if (magnet.isNotEmpty) magnet = _withName(magnet, title);
    if (magnet.isEmpty && page.startsWith('magnet:')) {
      magnet = page;
      page = '';
    }
    if (magnet.isEmpty && page.isEmpty) continue;
    if (!seen.add(magnet.isEmpty ? page : magnet)) continue;

    releases.add(
      GardenRelease(
        title: title,
        magnet: magnet,
        page: page,
        size: size,
        published: _parseDate(dateText),
      ),
    );
  }
  return releases;
}

/// 磁力链接没有名字（或 dn 为空，动漫花园就是这样）时用标题补上，下载器在拿到种子信息前也能显示名字。
String _withName(String magnet, String title) {
  final name = Uri.encodeComponent(title);
  final empty = RegExp(r'([?&])dn=(?=&|$)');
  final match = empty.firstMatch(magnet);
  if (match != null) return magnet.replaceRange(match.start, match.end, '${match[1]}dn=$name');
  if (RegExp(r'[?&]dn=').hasMatch(magnet)) return magnet;
  return '$magnet&dn=$name';
}

/// 「23.8 GiB」「700 MB」这种大小文字转成字节数，认不出时为 0。
int _parseSize(String text) {
  final match = RegExp(r'^([\d.]+)\s*([KMGT]?)i?B$', caseSensitive: false).firstMatch(text);
  final value = match == null ? null : double.tryParse(match[1]!);
  if (match == null || value == null) return 0;
  const units = <String, int>{'': 0, 'K': 1, 'M': 2, 'G': 3, 'T': 4};
  return (value * (1 << (10 * units[match[2]!.toUpperCase()]!))).round();
}

final RegExp _magnet = RegExp(r'''magnet:\?[^\s"<>]+''', caseSensitive: false);

/// 正文 / 描述里嵌着的磁力链接。
String _findMagnet(String text) => _magnet.firstMatch(text)?[0] ?? '';

DateTime? _parseDate(String? text) {
  if (text == null || text.isEmpty) return null;
  final iso = DateTime.tryParse(text);
  if (iso != null) return iso;
  try {
    return HttpDate.parse(text);
  } on Exception {
    // 继续按 RFC 822 的形式试（带 +0800 这种数字时区的 HttpDate 不认）。
  }
  final match = RegExp(r'^\w{3},?\s+(\d{1,2})\s+(\w{3})\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s+([+-]\d{4}|[A-Z]{1,5})$')
      .firstMatch(text.trim());
  if (match == null) return null;
  const months = <String, int>{
    'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
    'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
  };
  final month = months[match[2]!];
  if (month == null) return null;
  final zone = match[7]!;
  var offsetMinutes = 0;
  if (zone.startsWith('+') || zone.startsWith('-')) {
    offsetMinutes = (int.parse(zone.substring(1, 3)) * 60 + int.parse(zone.substring(3))) * (zone.startsWith('-') ? -1 : 1);
  }
  return DateTime.utc(
    int.parse(match[3]!),
    month,
    int.parse(match[1]!),
    int.parse(match[4]!),
    int.parse(match[5]!),
    int.parse(match[6]!),
  ).subtract(Duration(minutes: offsetMinutes));
}
