import 'dart:async';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:html/dom.dart' show Document;
import 'package:html/parser.dart';
import 'package:xml/xml.dart';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../core/database/daos/source_kv_dao.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../shared/media_kind.dart';
import '../sources/source_install.dart';
import 'media_data.dart';
import 'novel_text.dart';

// 解码函数在 novel_text.dart，这里再导出一份，原有的 import 不用改。
export 'novel_text.dart';

typedef Section = ({String title, String body});

List<Section> splitNovel(String text) {
  final heading = RegExp(
    r'^(?:第[零一二三四五六七八九十百千万两〇\d]+[卷部章节话回集篇]|序章|序言|尾声|后记|番外|chapter\s+\d+).{0,65}$',
    caseSensitive: false,
  );
  final sections = <Section>[];
  var title = '正文';
  var part = 1;
  final buffer = StringBuffer();
  void flush() {
    final body = buffer.toString().trim();
    if (body.isNotEmpty) sections.add((title: part == 1 ? title : '$title · $part', body: body));
    buffer.clear();
    part++;
  }

  for (final line in const LineSplitter().convert(text)) {
    final value = line.trim();
    if (value.isEmpty) continue;
    if (heading.hasMatch(value)) {
      flush();
      title = value;
      part = 1;
    }
    if (buffer.length + value.length > 8000 && buffer.isNotEmpty) flush();
    var from = 0;
    while (value.length - from > 8000) {
      var end = from + 8000;
      if (value.codeUnitAt(end - 1) >> 10 == 0x36) end--;
      buffer.write(value.substring(from, end));
      flush();
      from = end;
    }
    buffer.writeln(value.substring(from));
  }
  flush();
  if (sections.isEmpty) throw const FormatException('文件里没有正文');
  return sections;
}

/// 支持内置阅读的站和正文段落的选择器。起点的正文在页面内嵌的 JSON 里，另行处理。
const supportedBooks = {
  BookFeed.sf: '#ChapterBody p',
  BookFeed.light: '#readerArticle p',
  BookFeed.seventeen: '.readAreaBox .p p',
  BookFeed.kaku: '.widget-episodeBody p',
  BookFeed.qidian: '#vite-plugin-ssr_pageContext',
  BookFeed.qq: '#article.chapter-content p',
  BookFeed.red: '.read-content.j_readContent p',
  BookFeed.yanqing: '.read-content.j_readContent p',
  BookFeed.luoqiu: '#content',
  BookFeed.jjwxc: 'div.noveltext',
  BookFeed.zm: '#content',
  BookFeed.zm2: '#content',
};
BookFeed? nativeFeed(String url) =>
    supportedBooks.keys.where((e) => Uri.parse(e.url).host == Uri.tryParse(url)?.host).firstOrNull;
List<WebBook> chapterLinks((String, String) input) {
  final (url, body) = input;
  final feed = nativeFeed(url);
  final base = Uri.parse(url);
  // 晋江的目录和章节都在 onebook.php 的查询参数上，单独处理。
  if (feed == BookFeed.jjwxc) return _jjwxcChapters(base, body);
  // 三掌门沿用老版笔趣阁的 /files/article/html/{a}/{b}/ 目录结构。
  if (feed == BookFeed.zm || feed == BookFeed.zm2) return _zmChapters(base, body);
  final id = RegExp(r'\d+').firstMatch(base.path)![0]!;
  final pattern = switch (feed) {
    BookFeed.sf => '/Novel/$id/[0-9]+/[0-9]+/',
    BookFeed.light => '/book/$id/[0-9]+[.]html',
    BookFeed.kaku => '/works/$id/episodes/[0-9]+',
    BookFeed.seventeen => '/chapter/$id/[0-9]+[.]html',
    BookFeed.qidian => '/chapter/$id/[0-9]+/',
    BookFeed.qq => '/book-read/$id/[0-9]+',
    BookFeed.red || BookFeed.yanqing => '/chapter/$id/[0-9]+',
    BookFeed.luoqiu => '/book/$id/[0-9]+[.]html',
    _ => throw const FormatException(),
  };
  final re = RegExp('^$pattern\$');
  final result = <String, String>{};
  for (final a in parse(body).querySelectorAll(feed == BookFeed.light ? 'li a[href]' : 'a[href]')) {
    final href = Uri.tryParse(a.attributes['href']!);
    if (href == null) continue;
    final link = base.resolveUri(href);
    if (link.host != base.host || !re.hasMatch(link.path)) continue;
    // 起点的章节名在 h2 里，QQ 阅读在 .name 里，链接里的其他文字是更新时间。
    final label = switch (feed) {
      BookFeed.qidian => a.querySelector('h2') ?? a,
      BookFeed.qq => a.querySelector('.name') ?? a,
      _ => a,
    };
    final title = label.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (title.isEmpty) continue;
    final key = base.resolve(link.path).toString();
    // 起点、落秋目录顶部的「最新章节」会在正文目录里再出现一次，以目录里的位置和章节名为准。
    if (feed == BookFeed.qidian || feed == BookFeed.luoqiu) result.remove(key);
    result[key] = title;
  }
  if (result.isEmpty) throw const FormatException('未找到可用目录');
  final rows = [for (final e in result.entries) (url: e.key, name: e.value)];
  // QQ 阅读的目录页同时有最新章节、倒序和正序列表，按章节序号排好。
  if (feed == BookFeed.qq) rows.sort((a, b) => _order(a.url).compareTo(_order(b.url)));
  return rows;
}

int _order(String url) => int.parse(Uri.parse(url).pathSegments.last);

/// 晋江：书页 `/onebook.php?novelid=489425`，章节 `/onebook.php?novelid=489425&chapterid=1`。
List<WebBook> _jjwxcChapters(Uri bookUrl, String body) {
  final novelId = bookUrl.queryParameters['novelid'];
  if (novelId == null) throw const FormatException('未找到可用目录');
  final result = <String, String>{};
  for (final a in parse(body).querySelectorAll('a[href]')) {
    final href = Uri.tryParse(a.attributes['href']!);
    if (href == null) continue;
    final link = bookUrl.resolveUri(href);
    if (link.host != bookUrl.host || !link.path.endsWith('onebook.php')) continue;
    final chapterId = link.queryParameters['chapterid'];
    if (link.queryParameters['novelid'] != novelId || chapterId == null) continue;
    if (!RegExp(r'^\d+$').hasMatch(chapterId)) continue;
    final title = a.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (title.isEmpty) continue;
    final key = 'https://www.jjwxc.net/onebook.php?novelid=$novelId&chapterid=$chapterId';
    result[key] = title;
  }
  if (result.isEmpty) throw const FormatException('未找到可用目录');
  return <WebBook>[for (final entry in result.entries) (name: entry.value, url: entry.key)];
}

const _locked = FormatException('该章节须在原站阅读');
final _privateUse = RegExp('[-]');
final _placeholder = RegExp(r'^请稍后[.。…]*$');
final _hongxiuVip = RegExp(r'g_data\.chapter\s*=\s*\{[^}]*?vipStatus\s*:\s*(\d+)');

/// 只读免费章节。付费、加密、需要登录或字体混淆的章节一律抛出，由阅读页转到原站。
String publicText((String, String) input) {
  final (url, body) = input;
  final feed = nativeFeed(url);
  final doc = parse(body);
  // QQ 阅读的付费章节只给几段试读，后面跟着购买提示。
  if (feed == BookFeed.qq && doc.querySelector('.purchase') != null) throw _locked;
  // 红袖和言情小说吧的页面脚本里标明了本章是否为 VIP 章节。
  if ((feed == BookFeed.red || feed == BookFeed.yanqing) && (_hongxiuVip.firstMatch(body)?[1] ?? '0') != '0') {
    throw _locked;
  }
  final paragraphs = switch (feed) {
    BookFeed.qidian => _qidianParagraphs(doc),
    BookFeed.luoqiu => _luoqiuParagraphs(doc),
    BookFeed.jjwxc => _jjwxcParagraphs(doc),
    BookFeed.zm => _zmParagraphs(doc),
    BookFeed.zm2 => _zmParagraphs(doc),
    _ => doc.querySelectorAll(supportedBooks[feed]!).map((e) => e.text),
  };
  final text = paragraphs
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty && !_placeholder.hasMatch(s))
      .join('\n\n');
  // 私有区字符说明正文用了自定义字体打乱，直接显示是乱码。
  if (text.isEmpty || _privateUse.hasMatch(text)) throw _locked;
  return text;
}

/// 起点手机版把章节信息放在 vite-plugin-ssr_pageContext 里。只有 vipStatus、cES、fEnS 都为 0 时
/// content 才是完整的明文正文，否则是试读片段或加密内容。
Iterable<String> _qidianParagraphs(Document doc) {
  final script = doc.getElementById('vite-plugin-ssr_pageContext');
  if (script == null) throw _locked;
  final Object? data;
  try {
    data = jsonDecode(script.text);
  } on FormatException {
    throw _locked;
  }
  if (data case {'pageContext': {'pageProps': {'pageData': {'chapterInfo': final Map<String, dynamic> info}}}}) {
    final content = info['content'];
    if (info['vipStatus'] != 0 || info['cES'] != 0 || info['fEnS'] != 0 || content is! String) throw _locked;
    final fragment = parseFragment(content);
    final paragraphs = fragment.querySelectorAll('p');
    return paragraphs.isEmpty ? (fragment.text ?? '').split('\n') : paragraphs.map((e) => e.text);
  }
  throw _locked;
}

/// 晋江的正文在 `div.noveltext` 里，一段一个 `<div>`，最上面那个居中的 div 是章节标题。
/// VIP 章节不给正文，页面上只有购买提示，这里一律当作要到原站阅读。
Iterable<String> _jjwxcParagraphs(Document doc) {
  final content = doc.querySelector('div.noveltext');
  if (content == null) throw _locked;
  // 晋江把整章正文放在一个 div 里，其余 div 是书签、投诉、作者话这类零件，
  // 所以取「文字最多的那一块」；短章节可能是每段一个 div，长度不够时退回拼接。
  String best = '';
  final blocks = <String>[];
  for (final block in content.querySelectorAll('div')) {
    if (block.querySelector('a') != null) continue;
    final html = block.innerHtml.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    final text = parseFragment(html).text?.trim() ?? '';
    if (text.isEmpty) continue;
    blocks.add(text);
    if (text.length > best.length) best = text;
  }
  final source = best.length >= 200 ? best : blocks.join('\n');
  final lines = source
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty && !_jjwxcChrome.hasMatch(line));
  if (lines.isEmpty) throw _locked;
  return lines;
}

final RegExp _jjwxcChrome = RegExp(r'^(?:投诉|举报|章节报错|返回目录|上一章|下一章|加入书签|←|→)');

/// 三掌门（5200 小说网）：书页 `/files/article/html/{a}/{b}/`，章节同级 `{cid}.html`。
List<WebBook> _zmChapters(Uri bookUrl, String body) {
  final match = RegExp(r'^/files/article/html/(\d+)/(\d+)/').firstMatch(bookUrl.path);
  if (match == null) throw const FormatException('未找到可用目录');
  final prefix = '/files/article/html/${match[1]}/${match[2]}/';
  final result = <String, String>{};
  for (final a in parse(body).querySelectorAll('a[href]')) {
    final href = Uri.tryParse(a.attributes['href']!);
    if (href == null) continue;
    final link = bookUrl.resolveUri(href);
    if (link.host != bookUrl.host || !link.path.startsWith(prefix) || !link.path.endsWith('.html')) continue;
    final stem = link.path.substring(prefix.length, link.path.length - '.html'.length);
    if (!RegExp(r'^\d+$').hasMatch(stem)) continue;
    final title = a.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (title.isEmpty) continue;
    result['${bookUrl.origin}$prefix$stem.html'] = title;
  }
  if (result.isEmpty) throw const FormatException('未找到可用目录');
  return <WebBook>[for (final entry in result.entries) (name: entry.value, url: entry.key)];
}

/// 三掌门正文在 `#content.showtxt` 里，一段一行，用 `<br>` 分隔，夹着脚本和站点推广。
Iterable<String> _zmParagraphs(Document doc) {
  final content = doc.getElementById('content');
  if (content == null) throw _locked;
  // 正文里夹着 app2()、chaptererror() 这类脚本，先整段扔掉，只剩文字和 <br>。
  final html = content.innerHtml
      .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  final text = parseFragment(html).text ?? '';
  final lines = text
      .split(RegExp(r'\r?\n'))
      .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((line) => line.isNotEmpty)
      // 站点在正文里塞的推广地址和导航残留。
      .where((line) => !line.startsWith('http') && !_zmChrome.hasMatch(line))
      .toList();
  if (lines.isEmpty) throw _locked;
  return lines;
}

final RegExp _zmChrome = RegExp(r'^(?:[\w$]+\(\);?|章节报错|加入书签|返回目录|上一[章页]|下一[章页]|目录)$');

/// 落秋中文（笔趣阁系）的正文是 base64 包在 script 里的：
/// `document.writeln(qsbs.bb('PHA+5q2j5paHPC9wPg=='))`，解出来才是 `<p>正文</p>`。
Iterable<String> _luoqiuParagraphs(Document doc) {
  final content = doc.getElementById('content');
  if (content == null) throw _locked;
  final buffer = StringBuffer();
  for (final script in content.querySelectorAll('script')) {
    final match = _luoqiuChunk.firstMatch(script.text);
    if (match == null) continue;
    try {
      buffer.writeln(utf8.decode(base64.decode(match.group(1)!)));
    } on FormatException {
      // 解不出来的加密片段跳过，剩下的正文照样能读。
      continue;
    }
  }
  // 有些页面已经把正文直接写进 #content，这时按普通段落取。
  if (buffer.isEmpty) return content.querySelectorAll('p').map((e) => e.text);
  return parseFragment(buffer.toString()).querySelectorAll('p').map((e) => e.text);
}

final RegExp _luoqiuChunk = RegExp(r"""qsbs\.bb\('([^']+)'\)""");

Future<String> _fetchBook(WidgetRef ref, String url) async {
  final feed = nativeFeed(url)!;
  final client = await ref
      .read(appHttpProvider)
      .clientFor('_books.${feed.name}', requestsPerSecond: 1, userAgent: bookUserAgent(feed));
  // 晋江、三掌门是 GB18030，要等码表载入后按字节取回来再解码。
  final pages = await ref.read(bookPageTextProvider.future);
  return pages.fetch(client, feed, url);
}

/// 书页地址对应的目录页地址。
String directoryAddress(String url) => switch (nativeFeed(url)) {
  BookFeed.sf => '${url}MainIndex/',
  BookFeed.seventeen => url.replaceFirst('/book/', '/list/'),
  BookFeed.qidian => '${url.endsWith('/') ? url : '$url/'}catalog/',
  BookFeed.qq => url.replaceFirst('/book-detail/', '/book-chapter/'),
  BookFeed.red || BookFeed.yanqing => url.replaceFirst('/book/', '/chapterlist/'),
  _ => url,
};

Future<List<WebBook>> fetchDirectory(WidgetRef ref, String url) async {
  final html = await _fetchBook(ref, directoryAddress(url));
  return compute(chapterLinks, (url, html));
}

Future<void> readOnline(BuildContext context, WidgetRef ref, WebBook book) async {
  if (nativeFeed(book.url) == null) {
    await openSite(context, ref, book.url, mode: 'book');
    return;
  }
  final id = sha256.convert(utf8.encode(book.url)).toString();
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => _NovelReader(id: id, title: book.name, url: book.url),
    ),
  );
}

Future<void> checkNovels(BuildContext context, WidgetRef ref) async {
  final saved = await ref.read(savedBooksProvider.future);
  if (!context.mounted) return;
  final dao = ref.read(sourceKvDaoProvider);
  final results = <String>[];
  for (final entry in saved.entries) {
    if (!context.mounted) return;
    if (nativeFeed(entry.key) == null) continue;
    try {
      final rows = await fetchDirectory(ref, entry.key);
      final key = 'latest:${entry.key}';
      final old = await dao.read(_scope, key);
      final last = rows.last;
      results.add(
        '${old == null
            ? '首次检查'
            : old == last.url
            ? '暂无更新'
            : '目录有变化'} · ${entry.value}\n${last.name}',
      );
      await dao.write(_scope, key, last.url);
    } catch (_) {
      results.add('${entry.value} · 目录暂不可用');
    }
  }
  if (context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('小说更新'),
        content: SingleChildScrollView(child: Text(results.isEmpty ? '请先收藏支持公开目录的小说' : results.join('\n\n'))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭'))],
      ),
    );
  }
}

const _scope = '_novels';
final textShelfProvider = FutureProvider.autoDispose<Map<String, String>>(
  (ref) => ref.watch(sourceKvDaoProvider).readWithPrefix(_scope, 'name:'),
);

List<Section> readEpub(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  var total = 0;
  String read(String path) {
    final f = archive.findFile(path);
    if (f == null || f.size > 8 * 1024 * 1024 || (total += f.size) > 48 * 1024 * 1024) {
      throw const FormatException('电子书内容无效或过大');
    }
    return utf8.decode(f.content as List<int>);
  }

  final opf = XmlDocument.parse(
    read('META-INF/container.xml'),
  ).descendants.whereType<XmlElement>().firstWhere((e) => e.name.local == 'rootfile').getAttribute('full-path')!;
  final nodes = XmlDocument.parse(read(opf)).descendants.whereType<XmlElement>();
  final files = {
    for (final n in nodes.where((e) => e.name.local == 'item')) n.getAttribute('id'): n.getAttribute('href'),
  };
  final sections = <Section>[];
  for (final e in nodes.where((e) => e.name.local == 'itemref')) {
    final href = files[e.getAttribute('idref')];
    if (href == null) continue;
    final doc = parse(
      read(p.posix.normalize(p.posix.join(p.posix.dirname(opf), Uri.decodeComponent(href.split('#').first)))),
    );
    final title = doc.querySelector('h1,h2,h3')?.text.trim();
    final body = doc.querySelectorAll('h1,h2,h3,p,li,blockquote').map((e) => e.text.trim()).join('\n');
    final text = body.trim().isEmpty ? doc.body?.text.trim() ?? '' : body;
    if (text.isEmpty) continue;
    for (final part in splitNovel(text)) {
      sections.add((
        title: part.title.startsWith('正文')
            ? (title?.isNotEmpty == true ? title! : '第 ${sections.length + 1} 节')
            : part.title,
        body: part.body,
      ));
    }
  }
  if (sections.isEmpty) throw const FormatException();
  return sections;
}

(String, List<Section>) _readText((String, ByteData) request) {
  final file = File(request.$1);
  if (file.lengthSync() > 32 * 1024 * 1024) throw const FormatException();
  final bytes = file.readAsBytesSync();
  final key = sha256.convert(bytes).toString();
  if (file.path.toLowerCase().endsWith('.epub')) return (key, readEpub(bytes));
  final text = decodeNovel(bytes, request.$2);
  if (text.contains('\u0000')) throw const FormatException();
  return (key, splitNovel(text));
}

Future<void> storeParts(SourceKvDao dao, String key, List<Section> parts) async {
  await dao.write(_scope, 'toc:$key', jsonEncode(parts.map((e) => e.title).toList()));
  for (final (i, part) in parts.indexed) {
    await dao.write(_scope, 'section:$key:$i', part.body);
  }
}

Future<String> importNovel(SourceKvDao dao, File file) async {
  final (key, parts) = await compute(_readText, (file.path, await rootBundle.load('assets/media/gbk.bin')));
  await dao.attachedDatabase.transaction(() async {
    if (await dao.read(_scope, 'toc:$key') == null) {
      await storeParts(dao, key, parts);
      await dao.remove(_scope, 'body:$key');
    }
    await dao.write(_scope, 'name:$key', p.basenameWithoutExtension(file.path));
  });
  return key;
}

typedef NovelEntry = ({String name, String id, String? url});
final novelHistoryProvider = FutureProvider.autoDispose((ref) async {
  final dao = ref.watch(sourceKvDaoProvider);
  final stamps = await dao.readWithPrefix(_scope, 'recent:');
  final names = await dao.readWithPrefix(_scope, 'name:');
  final web = await dao.readWithPrefix(_scope, 'web:');
  final rows = stamps.keys.toList()..sort((a, b) => stamps[b]!.compareTo(stamps[a]!));
  final result = <NovelEntry>[];
  for (final key in rows) {
    if (names.containsKey(key)) {
      result.add((id: key, name: names[key]!, url: null));
    } else if (web.containsKey(key)) {
      final pair = jsonDecode(web[key]!) as List;
      result.add((id: key, name: pair.first as String, url: pair.last as String));
    }
  }
  return result;
});

/// 最近读过的小说，带最后阅读时间和读到第几章（从 1 开始）。书架「继续」和动态「历史」用。
typedef NovelRecent = ({NovelEntry entry, DateTime time, int chapter, int? total});
final novelRecentProvider = FutureProvider.autoDispose<List<NovelRecent>>((ref) async {
  final entries = await ref.watch(novelHistoryProvider.future);
  final dao = ref.read(sourceKvDaoProvider);
  final stamps = await dao.readWithPrefix(_scope, 'recent:');
  final result = <NovelRecent>[];
  for (final entry in entries.take(30)) {
    final time = DateTime.tryParse(stamps[entry.id] ?? '');
    if (time == null) continue;
    // 单本数据损坏时跳过这一本，不让整个列表读不出来。
    try {
      final position = jsonDecode(await dao.read(_scope, 'position:${entry.id}') ?? '{}') as Map;
      // 本地书数目录，网络书用上次打开时记下的章数。
      final total = entry.url == null
          ? switch (await dao.read(_scope, 'toc:${entry.id}')) {
              final String toc => (jsonDecode(toc) as List).length,
              null => null,
            }
          : int.tryParse(await dao.read(_scope, 'count:${entry.id}') ?? '');
      result.add((
        entry: entry,
        time: time,
        chapter: ((position['chapter'] as num?)?.toInt() ?? 0) + 1,
        total: total,
      ));
    } catch (_) {
      continue;
    }
  }
  return result;
});

/// 从阅读历史里去掉一本小说，阅读进度和书架收藏不受影响。
Future<void> forgetNovelHistory(WidgetRef ref, String id) async {
  await ref.read(sourceKvDaoProvider).remove(_scope, 'recent:$id');
  if (ref.context.mounted) ref.invalidate(novelHistoryProvider);
}

Future<void> openNovel(BuildContext context, NovelEntry entry) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => _NovelReader(id: entry.id, title: entry.name, url: entry.url),
  ),
);

class NovelHistory extends ConsumerWidget {
  const NovelHistory({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(novelHistoryProvider).value ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('小说阅读历史')),
      body: rows.isEmpty
          ? const Center(child: Text('暂无阅读记录'))
          : ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => ListTile(
                title: Text(rows[i].name),
                subtitle: Text(rows[i].url == null ? '本地阅读' : '在线阅读'),
                onTap: () => openNovel(context, rows[i]),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => forgetNovelHistory(ref, rows[i].id),
                ),
              ),
            ),
    );
  }
}

class TextShelf extends ConsumerStatefulWidget {
  const TextShelf({super.key, this.query = ''});
  final String query;
  @override
  ConsumerState<TextShelf> createState() => _ShelfState();
}

class _ShelfState extends ConsumerState<TextShelf> {
  bool _busy = false;
  Future<void> _pick() async {
    setState(() => _busy = true);
    try {
      final dao = ref.read(sourceKvDaoProvider);
      final file = await ref
          .read(systemBridgeProvider)
          .pickFile(mimeTypes: ['text/plain', 'application/epub+zip', 'application/octet-stream']);
      if (file == null) return;
      final key = await importNovel(dao, file);
      if (!mounted) return;
      ref.invalidate(textShelfProvider);
      await _open(key, p.basenameWithoutExtension(file.path));
    } catch (e) {
      if (mounted) showMessage(context, e is FormatException ? '请选择有效 TXT 或无加密 EPUB，最大 32 MB' : '无法导入文件');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String id, String name) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => _NovelReader(id: id, title: name),
      ),
    );
  }

  Future<void> _remove(String id, String name) async {
    if (!await confirm(
          context,
          title: '移除《$name》？',
          message: '仅删除应用中的副本和进度，原文件会保留。',
          action: '移除',
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    final dao = ref.read(sourceKvDaoProvider);
    await dao.attachedDatabase.transaction(() async {
      await dao.removeWithPrefix(_scope, 'section:$id:');
      for (final prefix in ['name', 'body', 'position', 'toc', 'recent', 'marks']) {
        await dao.remove(_scope, '$prefix:$id');
      }
    });
    if (mounted) {
      ref.invalidate(novelHistoryProvider);
      ref.invalidate(textShelfProvider);
    }
  }

  Widget _thumb(String title) => SizedBox(width: 40, height: 54, child: TitleCover(title: title, borderRadius: 6));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = widget.query.toLowerCase();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _busy ? null : _pick,
                  icon: const Icon(Icons.file_open_outlined),
                  label: const Text('导入 TXT 小说 / EPUB'),
                ),
              ),
              IconButton(
                tooltip: '检查小说更新',
                icon: const Icon(Icons.refresh),
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          await checkNovels(context, ref);
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            '支持 UTF-8、GBK、UTF-16 编码，最大 32 MB',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
        Expanded(
          child: ref
              .watch(textShelfProvider)
              .when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(textShelfProvider)),
                data: (items) {
                  final books = items.entries.where((b) => b.value.toLowerCase().contains(query)).toList();
                  final sites =
                      ref
                          .watch(savedBooksProvider)
                          .value
                          ?.entries
                          .where(
                            (b) =>
                                b.value.toLowerCase().contains(query) &&
                                b.key.startsWith('https://') &&
                                feedFor(b.key) != null,
                          )
                          .toList() ??
                      [];
                  if (books.isEmpty && sites.isEmpty) {
                    return const EmptyState(
                      icon: Icons.menu_book_outlined,
                      title: '还没有小说',
                      message: '导入 TXT 或 EPUB，或在发现页点书目旁的书签收藏。',
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      if (books.isNotEmpty) const SectionHeader(title: '本地导入'),
                      for (final b in books)
                        ListTile(
                          contentPadding: const EdgeInsets.only(left: 16, right: 4),
                          leading: _thumb(b.value),
                          title: Text(b.value, maxLines: 1, overflow: TextOverflow.ellipsis),
                          onTap: () => _open(b.key, b.value),
                          trailing: IconButton(
                            tooltip: '移除',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _remove(b.key, b.value),
                          ),
                        ),
                      if (sites.isNotEmpty) const SectionHeader(title: '在线收藏'),
                      for (final site in sites)
                        ListTile(
                          contentPadding: const EdgeInsets.only(left: 16, right: 4),
                          leading: _thumb(site.value),
                          title: Text(site.value, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(feedFor(site.key)!.label, style: TextStyle(color: scheme.onSurfaceVariant)),
                          onTap: () => readOnline(context, ref, (name: site.value, url: site.key)),
                          trailing: IconButton(
                            tooltip: '取消收藏',
                            icon: Icon(Icons.bookmark, color: MediaKind.novel.color),
                            onPressed: () => toggleBook(ref, (name: site.value, url: site.key)),
                          ),
                        ),
                    ],
                  );
                },
              ),
        ),
      ],
    );
  }
}
class _NovelReader extends ConsumerStatefulWidget {
  const _NovelReader({required this.id, required this.title, this.url});
  final String? url;
  final String id, title;
  @override
  ConsumerState<_NovelReader> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<_NovelReader> with WidgetsBindingObserver {
  Timer? _checkpoint;
  void _scrolled() {
    if (!_restoring && _mode == 0 && _sections != null) {
      _advanceIfPassed();
      _checkpoint ??= Timer(const Duration(milliseconds: 400), () {
        _checkpoint = null;
        if (mounted) _save();
      });
    }
  }

  // ─── 连续阅读：读完一章直接接着读下一章 ───

  /// 预取好的下一章正文；滚动模式下接在本章后面，翻页模式翻过最后一页时直接用。
  String? _nextBody;

  /// [_nextBody] 属于第几章；-1 表示还没开始取。
  int _nextIndex = -1;

  /// 下一章取不到（要到原站看、网络错误）时的提示。
  String? _nextError;
  int _prefetchToken = 0;

  /// 滚动模式里本章正文、接在后面的部分（下一章或章末提示）、下一章标题，以及滚动视图本身。
  final _currentKey = GlobalKey();
  final _tailKey = GlobalKey();
  final _nextHeadKey = GlobalKey();
  final _viewKey = GlobalKey();
  bool _advancing = false;

  String _nameOf(int i) => _online == null ? _sections![i] : _online![i].name;

  /// 预取下一章。换章（手动或连续阅读）后都要调一次。
  Future<void> _prefetch() async {
    final sections = _sections;
    if (sections == null) return;
    final next = _chapter + 1;
    final token = ++_prefetchToken;
    setState(() {
      _nextIndex = next;
      _nextBody = null;
      _nextError = null;
    });
    if (next >= sections.length) return;
    try {
      final body = await _read(next);
      if (!mounted || token != _prefetchToken) return;
      setState(() => _nextBody = body);
    } catch (_) {
      if (!mounted || token != _prefetchToken) return;
      setState(() => _nextError = _online == null ? '下一章读取失败' : '下一章暂时不能直接读，可能要到原站看');
    }
  }

  /// 接在本章后面的部分有多高（下一章或章末提示）。
  double get _tailHeight => (_tailKey.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 0;

  /// 滚动模式下「本章」能滚动的长度：总长度去掉接在后面的部分，进度和恢复位置都按它算。
  double get _chapterExtent => (_scroll.position.maxScrollExtent - _tailHeight).clamp(0, double.infinity);

  /// 滚动模式：下一章的正文滚到屏幕顶端时，把它当成当前章，去掉上面读完的这一章，
  /// 同时把滚动位置减去去掉的高度，画面不跳。
  void _advanceIfPassed() {
    final body = _nextBody;
    if (body == null || _advancing || !_scroll.hasClients) return;
    final view = _viewKey.currentContext?.findRenderObject() as RenderBox?;
    final current = _currentKey.currentContext?.findRenderObject() as RenderBox?;
    final tail = _tailKey.currentContext?.findRenderObject() as RenderBox?;
    final head = _nextHeadKey.currentContext?.findRenderObject() as RenderBox?;
    if (view == null || current == null || tail == null || head == null) return;
    if (!current.hasSize || !head.hasSize || !tail.attached) return;
    final nextTextTop = tail.localToGlobal(Offset.zero, ancestor: view).dy + head.size.height;
    if (nextTextTop > 0) return;
    final shift = current.size.height + head.size.height;
    _advancing = true;
    // 和去掉上一章放在同一帧生效：先修正滚动位置（不打断手指正在进行的拖动），
    // 下一次布局时内容和位置一起变，画面不跳也不闪。
    _scroll.position.correctBy(-shift);
    setState(() {
      _chapter = _nextIndex;
      _body = body;
      _fraction = 0;
      _nextBody = null;
      _nextIndex = -1;
      _nextError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _advancing = false;
      if (mounted) _save();
    });
    _touch();
    _prefetch();
  }

  /// 换章也算一次阅读，「继续」和历史按最后读的时间排。
  Future<void> _touch() async {
    await _dao.write(_scope, 'recent:${widget.id}', DateTime.now().toIso8601String());
    if (mounted) ref.invalidate(novelHistoryProvider);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _save();
  }

  late final SourceKvDao _dao;
  final _scroll = ScrollController(keepScrollOffset: false);
  List<WebBook>? _online;
  bool _fetching = false;
  Future<String> _read(int i) async {
    if (_online == null) return (await _dao.read(_scope, 'section:${widget.id}:$i'))!;
    final url = _online![i].url;
    final text = await _fetchBook(ref, url);
    return compute(publicText, (url, text));
  }

  List<String>? _sections;
  String _body = '';
  int _mode = 0;
  double _line = 1.85;
  double _spacing = 0;
  String _font = 'serif';
  bool _night = false;
  int _paper = 0;
  final _marks = <int, double>{};
  int _request = 0;

  Future<void> _index({bool marks = false}) async {
    final sections = _sections!;
    var results = [
      for (int i = 0; i < sections.length; i++)
        if (!marks || _marks.containsKey(i)) i,
    ];
    var query = '';
    var busy = false;
    bool full = false;
    int generation = 0;
    final chosen = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          Future<void> filter() async {
            final token = ++generation;
            final q = query.trim().toLowerCase();
            update(() {
              busy = full && q.isNotEmpty;
            });
            final found = <int>[];
            for (int i = 0; i < sections.length; i++) {
              if (marks && !_marks.containsKey(i)) continue;
              if (sections[i].toLowerCase().contains(q) ||
                  (full && (await _dao.read(_scope, 'section:${widget.id}:$i') ?? '').toLowerCase().contains(q))) {
                found.add(i);
              }
              if (!ctx.mounted || token != generation) return;
            }
            if (ctx.mounted) {
              update(() {
                busy = false;
                results = found;
              });
            }
          }

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: FractionallySizedBox(
              heightFactor: 0.7,
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: marks
                              ? '搜索书签'
                              : _online == null
                              ? '搜索目录，按回车检索全文'
                              : '搜索目录',
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.search),
                            onPressed: () {
                              full = !marks && _online == null;
                              filter();
                            },
                          ),
                        ),
                        onChanged: (v) {
                          full = false;
                          query = v;
                          filter();
                        },
                        onSubmitted: (_) {
                          full = !marks && _online == null;
                          filter();
                        },
                      ),
                    ),
                    if (busy) const LinearProgressIndicator(),
                    if (!busy && results.isEmpty) const Text('暂无匹配'),
                    Expanded(
                      child: ListView.builder(
                        itemCount: results.length,
                        itemExtent: 56,
                        itemBuilder: (_, j) {
                          final i = results[j];
                          return ListTile(
                            selected: i == _chapter,
                            title: Text(sections[i], maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: _marks.containsKey(i) ? const Icon(Icons.bookmark) : null,
                            onTap: () => Navigator.pop(ctx, i),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (chosen != null && mounted) _go(chosen, marks ? (_marks[chosen] ?? 0) : 0);
  }

  void _settings() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (_, update) {
          void change(VoidCallback edit) {
            _save();
            setState(edit);
            _restore();
            _save();
            update(() {});
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('翻页'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (i, name) in ['上下滚动', '左右翻页', '仿真翻页'].indexed)
                        ChoiceChip(label: Text(name), selected: _mode == i, onSelected: (_) => change(() => _mode = i)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text('字体'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final e in {'serif': '宋体', 'sans-serif': '黑体', 'monospace': '等宽'}.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: _font == e.key,
                          onSelected: (_) => change(() => _font = e.key),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('行距'),
                      Expanded(
                        child: Slider(min: 1.2, max: 2.6, value: _line, onChanged: (v) => change(() => _line = v)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('段距'),
                      Expanded(
                        child: Slider(
                          min: 0,
                          max: 2,
                          divisions: 2,
                          value: _spacing,
                          onChanged: (v) => change(() => _spacing = v),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String? _error;
  int _chapter = 0;
  double _size = 19;
  double _fraction = 0;
  bool _restoring = true;
  String get _key => 'position:${widget.id}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_scrolled);
    _dao = ref.read(sourceKvDaoProvider);
    _load();
  }

  Future<void> _load() async {
    try {
      if (widget.url != null) {
        _online = await fetchDirectory(ref, widget.url!);
        await _dao.write(_scope, 'latest:${widget.url}', _online!.last.url);
      }
      var toc = _online == null
          ? await _dao.read(_scope, 'toc:${widget.id}')
          : jsonEncode(_online!.map((e) => e.name).toList());
      if (toc == null) {
        final text = await _dao.read(_scope, 'body:${widget.id}');
        if (text == null) throw const FormatException();
        final legacy = await compute(splitNovel, text);
        await _dao.attachedDatabase.transaction(() async {
          await storeParts(_dao, widget.id, legacy);
          await _dao.remove(_scope, 'body:${widget.id}');
        });
        toc = await _dao.read(_scope, 'toc:${widget.id}');
      }
      final parts = (jsonDecode(toc!) as List).cast<String>();
      final marks = jsonDecode(await _dao.read(_scope, 'marks:${widget.id}') ?? '{}') as Map;
      for (final e in marks.entries) {
        _marks[int.parse(e.key)] = (e.value as num).toDouble();
      }
      final position = jsonDecode(await _dao.read(_scope, _key) ?? '{}') as Map;
      if (!mounted) return;
      _chapter = ((position['chapter'] as int?) ?? 0).clamp(0, parts.length - 1);
      _size = (position['size'] as num?)?.toDouble().clamp(14, 32) ?? 19;
      _fraction = (position['fraction'] as num?)?.toDouble().clamp(0, 1) ?? 0;
      _mode = position['mode'] ?? 0;
      _line = position['line'] ?? 1.85;
      _spacing = position['spacing'] ?? 0.0;
      _night = position['night'] ?? false;
      _paper = position['paper'] ?? 0;
      _font = position['font'] ?? 'serif';
      if (_online != null) {
        final saved = _online!.indexWhere((e) => e.url == position['url']);
        if (saved >= 0) _chapter = saved;
        await _dao.write(_scope, 'web:${widget.id}', jsonEncode([widget.title, widget.url]));
        await _dao.write(_scope, 'count:${widget.id}', '${_online!.length}');
      }
      if (!mounted) return;
      _body = await _read(_chapter);
      await _dao.write(_scope, 'recent:${widget.id}', DateTime.now().toIso8601String());
      if (!mounted) return;
      ref.invalidate(novelHistoryProvider);
      setState(() => _sections = parts);
      _restore();
      _prefetch();
    } catch (_) {
      if (mounted) setState(() => _error = '无法读取小说，请尝试重新导入');
    }
  }

  void _restore() {
    if (_mode != 0) {
      _restoring = false;
      return;
    }
    _restoring = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_chapterExtent * _fraction);
      _restoring = false;
    });
  }

  void _save() {
    _checkpoint?.cancel();
    _checkpoint = null;
    if (_sections == null) return;
    if (_mode == 0 && !_restoring && !_advancing && _scroll.hasClients) {
      final max = _chapterExtent;
      _fraction = max > 0 ? (_scroll.offset / max).clamp(0, 1) : 0;
    }
    _dao.write(
      _scope,
      _key,
      jsonEncode({
        'chapter': _chapter,
        if (_online != null) 'url': _online![_chapter].url,
        'size': _size,
        'fraction': _fraction,
        'mode': _mode,
        'night': _night,
        'paper': _paper,
        'line': _line,
        'spacing': _spacing,
        'font': _font,
      }),
    );
  }

  Future<void> _go(int i, [double offset = 0]) async {
    final token = ++_request;
    late final String body;
    setState(() => _fetching = true);
    try {
      // 预取过的下一章直接用，不再请求一次。
      final ready = i == _nextIndex ? _nextBody : null;
      body = ready ?? await _read(i);
    } catch (_) {
      if (mounted && token == _request && _online != null) await openSite(context, ref, _online![i].url, mode: 'book');
      return;
    } finally {
      if (mounted && token == _request) setState(() => _fetching = false);
    }
    if (!mounted || token != _request) return;
    _body = body;
    setState(() {
      _chapter = i;
      _fraction = offset;
    });
    _restore();
    _save();
    _prefetch();
    await _touch();
  }

  void _resize(double delta) {
    _save();
    setState(() => _size = (_size + delta).clamp(14, 32));
    _restore();
    _save();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _checkpoint?.cancel();
    _save();
    _scroll.dispose();
    super.dispose();
  }

  /// 阅读菜单是否显示。点正文切换，菜单浮在正文上，不挤动排版。
  bool _chrome = true;

  /// 拖动章节滑块时的预览位置。
  double? _seek;

  static const _papers = <({String label, Color paper, Color ink, Color bar, Color line})>[
    (label: '米白', paper: Color(0xFFF4EEE2), ink: Color(0xFF2B2620), bar: Color(0xFFFBF7EF), line: Color(0xFFE2D9C8)),
    (label: '青灰', paper: Color(0xFFE3EAE4), ink: Color(0xFF1F2A24), bar: Color(0xFFEEF3EF), line: Color(0xFFCCD8CF)),
    (label: '夜间', paper: Color(0xFF1B1B1F), ink: Color(0xFFC9C6BD), bar: Color(0xFF26262B), line: Color(0xFF3A3A40)),
  ];

  /// 当前纸张：0 跟随主题，1 米白，2 青灰；夜间单独记在 _night。
  ({String label, Color paper, Color ink, Color bar, Color line}) _look(ColorScheme scheme) {
    if (_night) return _papers[2];
    if (_paper == 1 || _paper == 2) return _papers[_paper - 1];
    return (
      label: '跟随主题',
      paper: scheme.surface,
      ink: scheme.onSurface,
      bar: scheme.surfaceContainerLow,
      line: scheme.outlineVariant,
    );
  }

  void _setPaper(int paper, bool night) {
    _save();
    setState(() {
      _paper = paper;
      _night = night;
    });
    _save();
  }

  void _toggleMark() {
    _save();
    setState(() {
      if (_marks.remove(_chapter) == null) _marks[_chapter] = _fraction;
    });
    _dao.write(_scope, 'marks:${widget.id}', jsonEncode(_marks.map((k, v) => MapEntry(k.toString(), v))));
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    final theme = Theme.of(context);
    if (sections == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: _error == null
            ? const LoadingView()
            : Center(
                child: widget.url == null
                    ? Text(_error!)
                    : TextButton(
                        onPressed: () => openSite(context, ref, _online?[_chapter].url ?? widget.url!, mode: 'book'),
                        child: const Text('暂不可直接阅读，打开原站'),
                      ),
              ),
      );
    }
    final look = _look(theme.colorScheme);
    final insets = MediaQuery.paddingOf(context);
    final style = TextStyle(fontSize: _size, height: _line, fontFamily: _font, letterSpacing: 0.5, color: look.ink);
    final content = _body.replaceAll('\n', '\n' * (1 + _spacing.round()));
    final chapterName = _online == null ? sections[_chapter] : _online![_chapter].name;
    void toggle() => setState(() => _chrome = !_chrome);
    final body = _mode != 0
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: toggle,
            child: Padding(
              padding: EdgeInsets.fromLTRB(24, insets.top + 20, 24, insets.bottom + 28),
              child: _Pages(
                key: ValueKey((_chapter, _mode, _size, _line, _spacing, _font)),
                text: content,
                style: style,
                position: _fraction,
                turn: _mode == 2,
                changed: (v) {
                  _fraction = v;
                  _save();
                },
                // 最后一页后面多一页，翻过去直接进入下一章。
                next: _chapter + 1 < sections.length ? _nameOf(_chapter + 1) : null,
                onEnd: () => _go(_chapter + 1),
              ),
            ),
          )
        : NotificationListener<ScrollEndNotification>(
            onNotification: (_) {
              if (!_restoring) _save();
              return false;
            },
            child: SingleChildScrollView(
              key: _viewKey,
              controller: _scroll,
              // 开头留出菜单栏的高度，刚打开时第一行不被菜单挡住。
              padding: EdgeInsets.fromLTRB(24, insets.top + 72, 24, insets.bottom + 64),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SelectableText(content, key: _currentKey, style: style, onTap: toggle),
                  // 读到本章末尾直接接着读：后面接上预取好的下一章。
                  KeyedSubtree(key: _tailKey, child: _tail(sections, style, look.ink, toggle)),
                ],
              ),
            ),
          );
    // 菜单用纸张的配色，夜间纸张配浅色主题时图标也要跟着变浅。
    final barTheme = theme.copyWith(
      colorScheme: theme.colorScheme.copyWith(
        surface: look.bar,
        onSurface: look.ink,
        onSurfaceVariant: look.ink,
        outlineVariant: look.line,
      ),
      iconTheme: IconThemeData(color: look.ink),
    );
    return Scaffold(
      backgroundColor: look.paper,
      body: Stack(
        children: [
          Positioned.fill(child: body),
          if (_chrome)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Theme(
                data: barTheme,
                child: Material(
                  color: look.bar,
                  shape: Border(bottom: BorderSide(color: look.line)),
                  child: SafeArea(
                    bottom: false,
                    child: SizedBox(
                      height: 56,
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: '返回',
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.arrow_back),
                          ),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink),
                                ),
                                Text(
                                  chapterName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: look.ink.withValues(alpha: 0.75)),
                                ),
                              ],
                            ),
                          ),
                          if (_fetching)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            ),
                          if (widget.url != null)
                            IconButton(
                              tooltip: '原站阅读',
                              icon: const Icon(Icons.open_in_browser),
                              onPressed: () => openSite(context, ref, _online?[_chapter].url ?? widget.url!, mode: 'book'),
                            ),
                          IconButton(
                            tooltip: _marks.containsKey(_chapter) ? '移除本章书签' : '加入书签',
                            icon: Icon(_marks.containsKey(_chapter) ? Icons.bookmark : Icons.bookmark_outline),
                            onPressed: _toggleMark,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (_chrome)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Theme(data: barTheme, child: _menu(sections, look)),
            ),
        ],
      ),
    );
  }

  /// 滚动模式里接在本章后面的部分：下一章（带标题），或者正在加载、取不到、全书完的提示。
  Widget _tail(List<String> sections, TextStyle style, Color ink, VoidCallback toggle) {
    final hint = TextStyle(fontSize: 13, color: ink.withValues(alpha: 0.6));
    if (_chapter + 1 >= sections.length) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Text('全书完', textAlign: TextAlign.center, style: hint),
      );
    }
    final next = _nextBody;
    if (next != null && _nextIndex == _chapter + 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            key: _nextHeadKey,
            padding: const EdgeInsets.only(top: 40, bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(color: ink.withValues(alpha: 0.15)),
                const SizedBox(height: 16),
                Text(
                  _nameOf(_chapter + 1),
                  textAlign: TextAlign.center,
                  style: style.copyWith(fontSize: (style.fontSize ?? 19) + 2, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          SelectableText(next.replaceAll('\n', '\n' * (1 + _spacing.round())), style: style, onTap: toggle),
        ],
      );
    }
    if (_nextError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Text(_nextError!, textAlign: TextAlign.center, style: hint),
            const SizedBox(height: 8),
            TextButton(onPressed: () => _go(_chapter + 1), child: Text('打开下一章：${_nameOf(_chapter + 1)}')),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Text('正在加载下一章…', textAlign: TextAlign.center, style: hint),
    );
  }

  Widget _menu(List<String> sections, ({String label, Color paper, Color ink, Color bar, Color line}) look) {
    final scheme = Theme.of(context).colorScheme;
    final count = sections.length;
    final shown = (_seek ?? _chapter.toDouble()).round();
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: look.ink),
              const SizedBox(height: 3),
              Text(label, style: TextStyle(fontSize: 12, color: look.ink)),
            ],
          ),
        ),
      ),
    );
    Widget sizeButton(String label, String tip, VoidCallback? onTap) => Tooltip(
      message: tip,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: EdgeInsets.zero,
          foregroundColor: look.ink,
          side: BorderSide(color: look.line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: onTap,
        child: Text(label, style: const TextStyle(fontSize: 15)),
      ),
    );
    final papers = <({String label, Color color, bool selected, VoidCallback onTap})>[
      (
        label: '跟随主题',
        color: Theme.of(context).scaffoldBackgroundColor,
        selected: !_night && _paper == 0,
        onTap: () => _setPaper(0, false),
      ),
      (label: '米白', color: _papers[0].paper, selected: !_night && _paper == 1, onTap: () => _setPaper(1, false)),
      (label: '青灰', color: _papers[1].paper, selected: !_night && _paper == 2, onTap: () => _setPaper(2, false)),
      (label: '夜间', color: _papers[2].paper, selected: _night, onTap: () => _setPaper(_paper, true)),
    ];
    return Material(
      color: look.bar,
      shape: Border(top: BorderSide(color: look.line)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: '上一章',
                    onPressed: _chapter > 0 ? () => _go(_chapter - 1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: count > 1
                        ? Slider(
                            min: 0,
                            max: (count - 1).toDouble(),
                            divisions: count - 1,
                            value: (_seek ?? _chapter.toDouble()).clamp(0, (count - 1).toDouble()),
                            label: sections[shown],
                            onChanged: (v) => setState(() => _seek = v),
                            onChangeEnd: (v) {
                              setState(() => _seek = null);
                              if (v.round() != _chapter) _go(v.round());
                            },
                          )
                        : const SizedBox.shrink(),
                  ),
                  Text(
                    '${shown + 1} / $count',
                    style: TextStyle(
                      fontSize: 13,
                      color: look.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  IconButton(
                    tooltip: '下一章',
                    onPressed: _chapter + 1 < count ? () => _go(_chapter + 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: [
                    sizeButton('A−', '缩小字号', _size > 14 ? () => _resize(-1) : null),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${_size.round()}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink),
                      ),
                    ),
                    sizeButton('A+', '放大字号', _size < 32 ? () => _resize(1) : null),
                    const Spacer(),
                    for (final paper in papers)
                      Tooltip(
                        message: paper.label,
                        child: Semantics(
                          selected: paper.selected,
                          button: true,
                          label: paper.label,
                          // 色块 32，点按区域 44。
                          child: InkResponse(
                            onTap: paper.onTap,
                            radius: 22,
                            child: SizedBox.square(
                              dimension: 44,
                              child: Center(
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: paper.color,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: paper.selected ? scheme.primary : look.line,
                                      width: paper.selected ? 3 : 1,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  action(Icons.format_list_bulleted, '目录', () => _index()),
                  action(Icons.bookmarks_outlined, '书签', () => _index(marks: true)),
                  action(Icons.text_fields, '排版', _settings),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
class _Pages extends StatefulWidget {
  const _Pages({
    super.key,
    required this.text,
    required this.style,
    required this.position,
    required this.turn,
    required this.changed,
    this.next,
    this.onEnd,
  });
  final String text;
  final TextStyle style;
  final double position;
  final bool turn;
  final ValueChanged<double> changed;

  /// 下一章的标题；有下一章时最后一页后面多一页，翻到这页就调 [onEnd] 进入下一章。
  final String? next;
  final VoidCallback? onEnd;
  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  PageController? controller;
  Size? size;
  List<String> pages = [];
  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (size != c.biggest) {
        size = c.biggest;
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: c.maxWidth);
        final lines = painter.computeLineMetrics();
        int start = 0;
        double top = 0;
        pages = [];
        for (final l in lines) {
          final bottom = l.baseline + l.descent;
          if (bottom - top > c.maxHeight) {
            final at = painter.getPositionForOffset(Offset(0, l.baseline - l.ascent / 2)).offset;
            if (at > start) {
              pages.add(widget.text.substring(start, at));
              start = at;
            }
            top = l.baseline - l.ascent;
          }
        }
        pages.add(widget.text.substring(start));
        painter.dispose();
        final old = controller;
        controller = PageController(initialPage: (widget.position * (pages.length - 1)).round());
        if (old != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            old.dispose();
          });
        }
      }
      final next = widget.next;
      return PageView.builder(
        controller: controller,
        itemCount: pages.length + (next == null ? 0 : 1),
        onPageChanged: (i) {
          if (i >= pages.length) {
            widget.onEnd?.call();
            return;
          }
          widget.changed(i / (pages.length > 1 ? pages.length - 1 : 1));
        },
        itemBuilder: (context, i) {
          if (i >= pages.length) {
            // 过渡页：停留时已经在取下一章，取到后整页换成下一章的第一页。
            return Center(
              child: Text(
                '下一章\n\n$next',
                textAlign: TextAlign.center,
                style: widget.style.copyWith(color: widget.style.color?.withValues(alpha: 0.7)),
              ),
            );
          }
          final text = SingleChildScrollView(child: Text(pages[i], style: widget.style));
          if (!widget.turn) return text;
          return AnimatedBuilder(
            animation: controller!,
            child: text,
            builder: (_, child) {
              final t = controller!.hasClients ? (controller!.page ?? i.toDouble()) - i : 0.0;
              return Transform(
                alignment: Alignment.centerLeft,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateY(-t.clamp(0, 1) * 1.5),
                child: child,
              );
            },
          );
        },
      );
    },
  );
}
