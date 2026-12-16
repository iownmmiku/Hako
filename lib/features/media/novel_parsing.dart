part of 'text_reader.dart';

// 本地 TXT 的章节切分，以及各网页小说站的目录、正文解析和在线阅读入口。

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
