import '../search/title_index.dart';
import '../me/reading_report.dart';
import 'dart:async';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:html/dom.dart' show Document;
import 'package:html/parser.dart';
import 'package:xml/xml.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../core/database/daos/source_kv_dao.dart';
import '../shared/desktop_input.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../shared/media_kind.dart';
import '../sources/source_install.dart';
import 'media_data.dart';
import 'novel_text.dart';

// 解码函数在 novel_text.dart，这里再导出一份，原有的 import 不用改。
export 'novel_text.dart';

part 'novel_parsing.dart';
part 'novel_reader.dart';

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
      result.add((entry: entry, time: time, chapter: ((position['chapter'] as num?)?.toInt() ?? 0) + 1, total: total));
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
                  final books = items.entries.where((b) => matchesTitle(b.value, query)).toList();
                  final sites =
                      ref
                          .watch(savedBooksProvider)
                          .value
                          ?.entries
                          .where(
                            (b) =>
                                matchesTitle(b.value, query) && b.key.startsWith('https://') && feedFor(b.key) != null,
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
