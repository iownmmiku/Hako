import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dio/dio.dart' show Dio, Options, ResponseType;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../shared/error_view.dart';
import 'hub.dart';
import 'novel_text.dart';
import 'play/magnet.dart';

Future<void> openSite(
  BuildContext context,
  WidgetRef ref,
  String url, {
  String? mode,
  Map<String, String> alternatives = const <String, String>{},
  String? subjectId,
  String? subjectTitle,
  int? firstEpisode,
}) async {
  final bridge = ref.read(systemBridgeProvider);
  if (mode != null) {
    try {
      final opened = await bridge.openMedia(
        url,
        mode,
        alternatives: alternatives,
        subjectId: subjectId,
        subjectTitle: subjectTitle,
        firstEpisode: firstEpisode,
      );
      if (opened) return;
    } catch (_) {
      // 旧版系统通道不可用时，继续尝试外部打开。
    }
    if (!context.mounted) return;
    if (url.isEmpty) {
      showMessage(context, '当前平台不支持本地播放');
      return;
    }
  }
  try {
    if (await bridge.openUrl(url.split('\n').first)) return;
  } catch (_) {
    // 部分机型没有浏览器。
  }
  if (context.mounted) showMessage(context, '无法打开链接，请检查浏览器设置');
}

bool validVideoUrl(String url) {
  if (url.contains('\n')) return url.split('\n').every(validVideoUrl);
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !RegExp(r'\s').hasMatch(url);
}

Future<void> showPlayer(BuildContext context, WidgetRef ref, {String? subjectId, String? subjectTitle}) async {
  var initial = 1;
  if (subjectId != null) {
    try {
      initial = await nextEpisode(ref, subjectId);
    } catch (_) {
      // 本地记录损坏时从第 1 集开始，用户仍可手动修改。
    }
  }
  if (!context.mounted) return;
  var firstEpisode = initial;
  bool validEpisode() => firstEpisode > 0 && firstEpisode <= 0x7fffffff;
  var url = '';
  bool playable(String text) => validVideoUrl(text) || isMagnetLink(text);
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => AlertDialog(
        title: const Text('视频播放器'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('选择本地视频，或输入可直接播放的 HTTPS 地址、磁力链接。平台作品请从番剧库打开。'),
              if (subjectId != null) ...<Widget>[
                const SizedBox(height: 16),
                TextFormField(
                  initialValue: '$initial',
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                  onChanged: (value) => update(() => firstEpisode = int.tryParse(value) ?? 0),
                  decoration: InputDecoration(
                    labelText: '从第几集开始',
                    errorText: validEpisode() ? null : '请输入有效的正整数集数',
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                keyboardType: TextInputType.multiline,
                maxLines: 4,
                minLines: 1,
                autocorrect: false,
                onChanged: (value) => update(() => url = value.trim()),
                decoration: InputDecoration(
                  labelText: '视频直链（每行一集）或磁力链接',
                  hintText: 'https://…/video.mp4 或 magnet:?xt=urn:btih:…',
                  errorText: url.isNotEmpty && !playable(url) ? '请输入有效的 HTTPS 地址或磁力链接' : null,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          if (subjectId == null)
            TextButton(onPressed: () => Navigator.pop(ctx, 'history'), child: const Text('播放历史')),
          TextButton(onPressed: validEpisode() ? () => Navigator.pop(ctx, '') : null, child: const Text('本地视频')),
          FilledButton(
            onPressed: validEpisode() && playable(url) ? () => Navigator.pop(ctx, url) : null,
            child: const Text('播放'),
          ),
        ],
      ),
    ),
  );
  if (result != null && context.mounted) {
    if (result == 'history') {
      await openSite(context, ref, '', mode: 'history');
    } else if (isMagnetLink(result)) {
      // 磁力链接在应用里边下边播。
      if (!await confirmTorrentData(context, ref.read(systemBridgeProvider)) || !context.mounted) return;
      await openSite(
        context,
        ref,
        result.trim(),
        mode: 'torrent',
        subjectId: subjectId,
        subjectTitle: subjectTitle,
        firstEpisode: subjectId == null ? null : firstEpisode,
      );
    } else {
      await openSite(
        context,
        ref,
        result,
        mode: 'video',
        subjectId: subjectId,
        subjectTitle: subjectTitle,
        firstEpisode: subjectId == null ? null : firstEpisode,
      );
    }
  }
}

class Anime {
  Anime(List<dynamic> row)
    : id = row[0] as String,
      names = (row[1] as List).cast<String>(),
      date = row[2] as String,
      format = row[3] as String,
      sites = Map<String, String>.from(row[4] as Map);
  final String id, date, format;
  final List<String> names;
  final Map<String, String> sites;
  late final String keywords = names.join(' ').toLowerCase();
}

final animeIndexProvider = FutureProvider<Map<String, Anime>>((ref) async {
  final data = await rootBundle.load('assets/media/anime.json.gz');
  return Isolate.run(() {
    final rows =
        jsonDecode(utf8.decode(gzip.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)))) as List;
    return <String, Anime>{for (final row in rows.cast<List<dynamic>>()) row.first as String: Anime(row)};
  });
});

final platformNamesProvider = Provider<List<String>>((ref) {
  final index = ref.watch(animeIndexProvider).value;
  return index == null ? [] : (index.values.expand((e) => e.sites.keys).toSet().toList()..sort());
});

class Portal {
  const Portal(this.name, this.home, this.query);
  final String name, home, query;
  String url(String text) => text.trim().isEmpty || query.isEmpty ? home : query + Uri.encodeComponent(text.trim());
}

const videoSites = <Portal>[
  Portal('哔哩哔哩', 'https://www.bilibili.com/anime/', 'https://search.bilibili.com/bangumi?keyword='),
  Portal('腾讯视频', 'https://v.qq.com/channel/cartoon', 'https://v.qq.com/x/search/?q='),
  Portal('爱奇艺', 'https://www.iqiyi.com/dongman/', 'https://so.iqiyi.com/so/q_'),
  Portal('优酷', 'https://www.youku.com/', 'https://so.youku.com/search_video/q_'),
  Portal('芒果 TV', 'https://www.mgtv.com/', 'https://so.mgtv.com/so?k='),
  Portal('AcFun', 'https://www.acfun.cn/', 'https://www.acfun.cn/search?keyword='),
  Portal('巴哈姆特动画疯', 'https://ani.gamer.com.tw/', 'https://ani.gamer.com.tw/search.php?keyword='),
  Portal('Netflix', 'https://www.netflix.com/', 'https://www.netflix.com/search?q='),
  Portal('Crunchyroll', 'https://www.crunchyroll.com/', 'https://www.crunchyroll.com/search?q='),
  Portal('YouTube', 'https://www.youtube.com/', 'https://www.youtube.com/results?search_query='),
];
const bookSites = <Portal>[
  Portal('起点中文网', 'https://www.qidian.com/', 'https://www.qidian.com/search?kw='),
  Portal('番茄小说', 'https://fanqienovel.com/', 'https://fanqienovel.com/search?keyword='),
  Portal('纵横中文网', 'https://www.zongheng.com/', 'https://search.zongheng.com/s?keyword='),
  Portal('晋江文学城', 'https://www.jjwxc.net/', 'https://www.jjwxc.net/search.php?kw='),
  Portal('QQ 阅读', 'https://book.qq.com/', 'https://book.qq.com/search?kw='),
  Portal('17K', 'https://www.17k.com/', 'https://search.17k.com/search.xhtml?c.st=0&c.q='),
  Portal('菠萝包', 'https://book.sfacg.com/', 'https://s.sfacg.com/?Key='),
  Portal('轻之文库', 'https://www.linovel.net/', 'https://www.linovel.net/search.html?kw='),
  Portal('Kakuyomu', 'https://kakuyomu.jp/', 'https://kakuyomu.jp/search?q='),
  Portal('成为小说家吧', 'https://syosetu.com/', 'https://yomou.syosetu.com/search.php?word='),
  Portal('BOOK☆WALKER', 'https://bookwalker.jp/', 'https://bookwalker.jp/search/?qkw='),
];

void showSites(
  BuildContext context,
  WidgetRef ref,
  String title, {
  bool anime = false,
  String? subjectId,
  Map<String, String> direct = const {},
  List<String> names = const <String>[],
}) {
  final sites = anime ? videoSites : bookSites;
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(title.isEmpty ? '选择平台' : title, style: Theme.of(ctx).textTheme.titleLarge),
            if (anime && subjectId != null && subjectId.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.manage_search),
                label: const Text('找播放源'),
                onPressed: () {
                  Navigator.pop(ctx);
                  context.push(AppRoutes.animePlay(subjectId, title, names: names));
                },
              ),
              const Text('网页源、Jellyfin / Emby、蜜柑计划，在「我的 → 番剧源」里管理'),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.video_library_outlined),
                label: const Text('本地视频或直链播放'),
                onPressed: () {
                  Navigator.pop(ctx);
                  showPlayer(context, ref, subjectId: subjectId, subjectTitle: title);
                },
              ),
            ],
            if (direct.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('应用内播放 · 地区限制以平台为准'),
              _CheckLinks(direct),
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in direct.entries)
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.play_circle_outline),
                      onPressed: () async {
                        if (subjectId != null) await saveWatch(ref, subjectId, title, platform: entry.key);
                        if (ctx.mounted) await openSite(ctx, ref, entry.value, mode: 'anime', alternatives: direct);
                      },
                      label: Text(entry.key),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Text(title.isEmpty ? '打开官方网站' : '在以下平台搜索同名作品'),
            Wrap(
              spacing: 8,
              children: [
                for (final site in sites)
                  ActionChip(
                    label: Text(site.name),
                    onPressed: () => openSite(ctx, ref, site.url(title), mode: anime ? "anime" : "book"),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

enum BookFeed {
  sf('菠萝包', 'https://book.sfacg.com/List/', '/Novel/', '/'),
  cat('刺猬猫', 'https://wap.ciweimao.com/rank_list', '/book/', ''),
  light('轻之文库', 'https://www.linovel.net/rank.html', '/book/', '.html'),
  kaku('Kakuyomu', 'https://kakuyomu.jp/rankings/all/weekly', '/works/', ''),
  qidian('起点', 'https://m.qidian.com/rank/yuepiao/', '/book/', '/'),
  seventeen('17K', 'https://www.17k.com/top/', '/book/', '.html'),
  qq('QQ 阅读', 'https://book.qq.com/book-rank', '/book-detail/', ''),
  red('红袖读书', 'https://www.hongxiu.com/rank', '/book/', ''),
  shuqi('书旗', 'https://www.shuqi.com/', '/book/', '.html'),
  yanqing('言情小说吧', 'https://www.xs8.cn/', '/book/', ''),
  luoqiu('落秋中文', 'https://www.luoqiuzw.com/', '/book/', '/'),
  // 晋江的书目和章节都挂在查询参数上（onebook.php?novelid=&chapterid=），页面是 GB18030。
  jjwxc(
    '晋江文学城',
    'https://www.jjwxc.net/topten.php?t=1&p=1',
    '',
    '',
    queryKey: 'novelid',
    gbk: true,
  ),
  // 三掌门（5200 小说网）是老版笔趣阁目录结构：/files/article/html/{a}/{b}/，页面 GBK。
  zm('三掌门小说', 'https://www.3zm.net/', '', '', gbk: true, bookPath: r'^/files/article/html/(\d+)/(\d+)/$'),
  // 同一家的镜像，域名挂了还能切过去。
  zm2('三掌门镜像', 'https://www.3zmtxt.cc/', '', '', gbk: true, bookPath: r'^/files/article/html/(\d+)/(\d+)/$');

  const BookFeed(
    this.label,
    this.url,
    this.prefix,
    this.suffix, {
    this.queryKey,
    this.gbk = false,
    this.bookPath,
  });
  final String label, url, prefix, suffix;

  /// 书目 id 在查询参数里时用的参数名（例如晋江的 `novelid`）。
  final String? queryKey;

  /// 页面是 GB18030 编码，取回来要先按 GBK 解码。
  final bool gbk;

  /// 书目地址是多段数字时用的匹配式（例如三掌门的 `/files/article/html/{a}/{b}/`），
  /// 匹配到的各组用 `/` 拼成 id。
  final String? bookPath;

  bool get lightNovel => index <= BookFeed.kaku.index;
}

typedef WebBook = ({String name, String url});

/// 落秋中文的手机版域名证书有问题，只有电脑版 UA 能正常打开书页和章节页。
const String novelDesktopUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

/// 某个书源请求时要用的 UA；null 表示用应用默认的浏览器 UA。
String? bookUserAgent(BookFeed feed) => feed == BookFeed.luoqiu ? novelDesktopUserAgent : null;

/// 书旗拒绝自动请求（返回 403），聚合搜索不检索它；发现页仍可点开原站。
final List<BookFeed> searchableFeeds = <BookFeed>[
  for (final feed in BookFeed.values)
    if (feed != BookFeed.shuqi) feed,
];

/// 按站点归类收藏的书。同一站的 www、wap、m 子域视为同一站，刺猬猫书目已改用手机版。
BookFeed? feedFor(String url) {
  String site(String host) => host.replaceFirst(RegExp(r'^(?:www|wap|m)\.'), '');
  final host = site(Uri.tryParse(url)?.host ?? '');
  if (host.isEmpty) return null;
  return BookFeed.values.where((f) => site(Uri.parse(f.url).host) == host).firstOrNull;
}

/// 刺猬猫手机版排行页返回 404 状态码，但页面里是完整的书目，所以只对这个入口放行 404。
/// 其他站状态码异常时仍按失败处理。
bool feedStatusOk(BookFeed feed, int? status) =>
    status != null && ((status >= 200 && status < 300) || (feed == BookFeed.cat && status == 404));

/// 刺猬猫手机版排行：封面链接的书名在 h3 里，后面跟着点击数；文字链接前面有【分类】。
String? _catTitle(String inside) {
  final h3 = RegExp(r'<h3[^>]*>([\s\S]*?)</h3>').firstMatch(inside)?[1];
  final text = (h3 ?? inside)
      .replaceAll(RegExp(r'<span class="num">[\s\S]*?</span>'), '')
      .replaceAll(RegExp(r'<b>[^<]*</b>'), '');
  if (text.contains('<')) return null;
  return text.replaceFirst(RegExp(r'\s*[\d.]+万?点击\s*$'), '');
}

final _anchor = RegExp(r'''<a\s([^>]*?\bhref=["']([^"']+)["'][^>]*)>([\s\S]*?)</a>''', caseSensitive: false);
List<WebBook> parseBookFeed(BookFeed feed, String body) {
  final found = <String, String>{};
  final base = Uri.parse(feed.url);
  for (final item in _anchor.allMatches(body)) {
    final parsed = Uri.tryParse(item[2]!);
    final url = parsed == null ? null : base.resolveUri(parsed);
    if (url == null || url.host != base.host) continue;
    final String link;
    if (feed.bookPath != null) {
      // 多段数字的书目地址：/files/article/html/{a}/{b}/。
      final match = RegExp(feed.bookPath!).firstMatch(url.path);
      if (match == null) continue;
      link = '${base.origin}${url.path}';
    } else if (feed.queryKey != null) {
      // 查询式书目：onebook.php?novelid=123，id 在查询参数里。
      final value = url.queryParameters[feed.queryKey!];
      if (value == null || !RegExp(r'^\d+$').hasMatch(value)) continue;
      // 带 chapterid 的是章节链接，不是书目。
      if (url.queryParameters.containsKey('chapterid')) continue;
      link = url.replace(queryParameters: <String, String>{feed.queryKey!: value}).toString();
    } else {
      if (!url.path.startsWith(feed.prefix) || !url.path.endsWith(feed.suffix)) continue;
      final id = url.path.substring(feed.prefix.length).split(RegExp(r'[/.]')).first;
      if (!RegExp(r'^\d+$').hasMatch(id) || url.path != feed.prefix + id + feed.suffix) continue;
      link = base.resolve(url.path).toString();
    }
    if (found.containsKey(link)) continue;
    final inside = item[3]!.trim();
    final raw = switch (feed) {
      BookFeed.kaku => RegExp(r'title="([^"]+)"').firstMatch(item[1]!)?[1],
      BookFeed.cat => _catTitle(inside),
      BookFeed.qidian || BookFeed.qq => RegExp(r'<h[24][^>]*>([^<]+)<').firstMatch(inside)?[1],
      BookFeed.light => RegExp(r'class="book-name">\s*([^<]+)<').firstMatch(inside)?[1],
      // 晋江的书名常包在 span 里，取纯文字即可。
      BookFeed.jjwxc => inside.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim(),
      _ => inside.contains('<') ? null : inside,
    };
    if (raw == null) continue;
    final title = raw
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ')
        .trim();
    if (title.isNotEmpty && title.length <= 200) found[link] = title;
  }
  if (found.isEmpty) throw const FormatException('没有可识别的书目');
  return [for (final item in found.entries) (name: item.value, url: item.key)];
}

Future<List<WebBook>> _parseAsync(BookFeed feed, String body) => Isolate.run(() => parseBookFeed(feed, body));

final bookFeedProvider = FutureProvider.autoDispose.family<List<WebBook>, BookFeed>((ref, feed) async {
  final client = await ref
      .watch(appHttpProvider)
      .clientFor('_books.${feed.name}', requestsPerSecond: 1, userAgent: bookUserAgent(feed));
  final pages = await ref.read(bookPageTextProvider.future);
  final body = await pages.fetch(
    client,
    feed,
    feed.url,
    validateStatus: (status) => feedStatusOk(feed, status),
  );
  return _parseAsync(feed, body);
});

/// GBK 码表（生成方式见 tool/gbk_index.mjs），晋江这类 GB18030 站点用它解码。
final gbkTableProvider = FutureProvider<ByteData>((ref) async => await rootBundle.load('assets/media/gbk.bin'));

/// 书源页面的取文：GB18030 的站按字节取回来再解码，其他站照旧按文字取。
class BookPageText {
  const BookPageText(this.gbk);

  final ByteData gbk;

  Future<String> fetch(
    Dio client,
    BookFeed feed,
    String url, {
    bool Function(int? status)? validateStatus,
  }) async {
    if (feed.gbk) {
      final response = await client.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes, validateStatus: validateStatus),
      );
      // 网页偶尔有 GB18030 四字节区，解码时跳过坏字节，不整页失败。
      return decodeNovel(Uint8List.fromList(response.data ?? const <int>[]), gbk, lenient: true);
    }
    final response = await client.get<String>(url, options: Options(validateStatus: validateStatus));
    return response.data ?? '';
  }
}

/// 要等码表载入完再取文：码表还在加载时就取，GBK 站会被当成 UTF-8 读成乱码
/// （每次启动后第一次打开晋江、三掌门都会碰上）。
final bookPageTextProvider = FutureProvider<BookPageText>(
  (ref) async => BookPageText(await ref.watch(gbkTableProvider.future)),
);

final savedBooksProvider = FutureProvider.autoDispose<Map<String, String>>(
  (ref) => ref.watch(sourceKvDaoProvider).readWithPrefix('_novels', 'site:'),
);

Future<void> toggleBook(WidgetRef ref, WebBook book) async {
  final dao = ref.read(sourceKvDaoProvider);
  final saved = await ref.read(savedBooksProvider.future);
  if (saved.containsKey(book.url)) {
    await dao.remove('_novels', 'site:${book.url}');
  } else {
    await dao.write('_novels', 'site:${book.url}', book.name);
  }
  if (ref.context.mounted) ref.invalidate(savedBooksProvider);
}

class _CheckLinks extends ConsumerStatefulWidget {
  const _CheckLinks(this.links);
  final Map<String, String> links;
  @override
  ConsumerState<_CheckLinks> createState() => _CheckState();
}

class _CheckState extends ConsumerState<_CheckLinks> {
  bool busy = false;
  final results = <String, String>{};
  Future<void> check() async {
    setState(() {
      busy = true;
      results.clear();
    });
    final http = ref.read(appHttpProvider);
    await Future.wait(
      widget.links.entries.map((e) async {
        try {
          final client = await http.clientFor('_media.${Uri.parse(e.value).host}', requestsPerSecond: 2);
          final response = await client.head(e.value).timeout(const Duration(seconds: 7));
          results[e.key] = response.statusCode == 200 ? '可访问' : '未确认';
        } catch (_) {
          results[e.key] = '未确认';
        }
        if (mounted) setState(() {});
      }),
    );
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton.icon(
        onPressed: busy ? null : check,
        icon: const Icon(Icons.network_check),
        label: Text(busy ? '检测中…' : '检测页面连通性'),
      ),
      if (results.isNotEmpty) Text(results.entries.map((e) => '${e.key} · ${e.value}').join('  ')),
    ],
  );
}
