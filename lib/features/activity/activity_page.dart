import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/database/app_db.dart';
import '../media/hub.dart';
import '../media/text_reader.dart';
import '../shared/comic_cover.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../shared/media_kind.dart';
import '../sources/source_install.dart';
import '../updates/update_service.dart';

final StreamProvider<List<UpdateEntry>> updatesProvider = StreamProvider<List<UpdateEntry>>(
  (ref) => ref.watch(activityDaoProvider).watchUpdates(),
);

final StreamProvider<List<HistoryEntry>> historyProvider = StreamProvider<List<HistoryEntry>>(
  (ref) => ref.watch(activityDaoProvider).watchHistory(),
);

/// 本地 id 拆回源 id、漫画 id、章节 id（见 comicKey / chapterKey）。
({String sourceId, String comicId}) splitComicKey(String key) {
  final slash = key.indexOf('/');
  return (sourceId: key.substring(0, slash), comicId: key.substring(slash + 1));
}

String chapterIdOf(String comicKey, String chapterKey) =>
    chapterKey.startsWith('$comicKey/') ? chapterKey.substring(comicKey.length + 1) : chapterKey;

/// 日期分组的标题：今天、昨天、或具体日期。
String dayLabel(DateTime time, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final day = DateUtils.dateOnly(time.toLocal());
  final diff = today.difference(day).inDays;
  if (diff == 0) return '今天';
  if (diff == 1) return '昨天';
  if (diff < 7 && diff > 1) return '$diff 天前';
  return '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}

String timeLabel(DateTime time) {
  final local = time.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

/// 动态：追更发现的新章节，以及漫画、番剧、小说的阅读历史。
class ActivityPage extends ConsumerWidget {
  const ActivityPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          title: Text('动态', style: AppTheme.pageTitle(context)),
          actions: <Widget>[
            IconButton(
              tooltip: '全部标为已看',
              onPressed: () => ref.read(activityDaoProvider).markUpdatesSeen(),
              icon: const Icon(Icons.done_all),
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                final dao = ref.read(activityDaoProvider);
                if (value == 'clearUpdates' && context.mounted) {
                  if (await confirm(context, title: '清空更新列表？', action: '清空', destructive: true)) await dao.clearUpdates();
                }
                if (value == 'clearHistory' && context.mounted) {
                  if (await confirm(context, title: '清空全部漫画阅读历史？', message: '书架上的阅读进度不受影响。', action: '清空', destructive: true)) {
                    await dao.clearHistory();
                  }
                }
              },
              itemBuilder: (context) => const <PopupMenuEntry<String>>[
                PopupMenuItem(value: 'clearUpdates', child: Text('清空更新列表')),
                PopupMenuItem(value: 'clearHistory', child: Text('清空漫画阅读历史')),
              ],
            ),
          ],
          bottom: const TabBar(
            tabAlignment: TabAlignment.start,
            isScrollable: true,
            tabs: <Widget>[Tab(text: '更新'), Tab(text: '历史')],
          ),
        ),
        body: const TabBarView(children: <Widget>[_UpdatesTab(), _HistoryTab()]),
      ),
    );
  }
}

/// 动态里的一行：封面、类型角标和标题、说明，右边是时间或操作。
class _FeedRow extends StatelessWidget {
  const _FeedRow({
    required this.kind,
    required this.cover,
    required this.title,
    required this.detail,
    required this.time,
    required this.onTap,
    this.onLongPress,
    this.unseen = false,
    this.trailing,
  });

  final MediaKind kind;
  final Widget cover;
  final String title, detail, time;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool unseen;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      // 电脑上用鼠标右键代替长按。
      onSecondaryTap: onLongPress,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 10, trailing == null ? 14 : 4, 10),
        child: Row(
          children: <Widget>[
            SizedBox(width: 40, height: 54, child: cover),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      KindTag(kind),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  time,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
                if (unseen) ...<Widget>[
                  const SizedBox(height: 6),
                  Semantics(
                    label: '未读',
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                    ),
                  ),
                ],
              ],
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// 按天分组后的一格：日期标题，或者某天卡片里的一行。
typedef _Slot<T> = ({String? day, T? row, bool first, bool last});

List<_Slot<T>> _slots<T>(List<T> rows, DateTime Function(T) timeOf) {
  final days = <String>[for (final row in rows) dayLabel(timeOf(row))];
  final slots = <_Slot<T>>[];
  for (final (i, row) in rows.indexed) {
    final first = i == 0 || days[i - 1] != days[i];
    if (first) slots.add((day: days[i], row: null, first: false, last: false));
    slots.add((day: null, row: row, first: first, last: i + 1 == rows.length || days[i + 1] != days[i]));
  }
  return slots;
}

/// 同一天的条目连成一张圆角卡片，上面写日期。每一行单独构建，记录再多也只建屏幕上那几行。
Widget _feedList<T>({
  required List<T> rows,
  required DateTime Function(T) timeOf,
  required Widget Function(T) build,
  List<Widget> header = const <Widget>[],
  List<Widget> footer = const <Widget>[SizedBox(height: 24)],
}) {
  final slots = _slots(rows, timeOf);
  return ListView.builder(
    physics: const AlwaysScrollableScrollPhysics(),
    itemCount: header.length + slots.length + footer.length,
    itemBuilder: (context, index) {
      if (index < header.length) return header[index];
      final at = index - header.length;
      if (at >= slots.length) return footer[at - slots.length];
      final slot = slots[at];
      final scheme = Theme.of(context).colorScheme;
      if (slot.day case final day?) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
          child: Text(
            day,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant),
          ),
        );
      }
      const radius = Radius.circular(16);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
          color: scheme.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.vertical(
            top: slot.first ? radius : Radius.zero,
            bottom: slot.last ? radius : Radius.zero,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!slot.first) Divider(height: 1, indent: 66, color: scheme.outlineVariant.withValues(alpha: 0.6)),
              build(slot.row as T),
            ],
          ),
        ),
      );
    },
  );
}

class _UpdatesTab extends ConsumerStatefulWidget {
  const _UpdatesTab();

  @override
  ConsumerState<_UpdatesTab> createState() => _UpdatesTabState();
}

class _UpdatesTabState extends ConsumerState<_UpdatesTab> {
  /// 进入时还没看过的条目，离开前一直高亮。
  final Set<String> _unseen = <String>{};
  Set<String> _pending = <String>{};
  Timer? _markTimer;

  @override
  void dispose() {
    _markTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final result = await ref.read(updateStatusProvider.notifier).check();
    if (mounted && result != null) {
      showMessage(context, result.newChapters > 0 ? '发现 ${result.newChapters} 话新章节' : '没有新章节');
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = TickerMode.valuesOf(context).enabled && ModalRoute.isCurrentOf(context) == true;
    if (!visible) {
      _markTimer?.cancel();
      _pending = <String>{};
      _unseen.clear();
    }
    final updates = ref.watch(updatesProvider);
    final status = ref.watch(updateStatusProvider);
    return updates.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(error: error),
      data: (list) {
        if (visible) {
          final ids = <String>{for (final entry in list) if (!entry.seen) entry.chapterId};
          _unseen.addAll(ids);
          if (!setEquals(ids, _pending)) {
            _pending = ids;
            _markTimer?.cancel();
            if (ids.isNotEmpty) {
              _markTimer = Timer(const Duration(seconds: 2), () {
                ref.read(activityDaoProvider).markUpdatesSeen(chapterIds: ids);
              });
            }
          }
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: _feedList<UpdateEntry>(
            rows: list,
            timeOf: (entry) => entry.fetchedAt,
            header: <Widget>[
              if (status.running) LinearProgressIndicator(value: status.total == 0 ? null : status.done / status.total),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 120),
                  child: EmptyState(
                    icon: Icons.notifications_none_outlined,
                    title: '还没有新章节',
                    message: '下拉或点下面的按钮，检查书架上漫画的更新。',
                    action: FilledButton.tonal(
                      onPressed: status.running ? null : _refresh,
                      child: Text(status.running ? '正在检查…' : '检查更新'),
                    ),
                  ),
                ),
            ],
            build: (entry) {
              final ids = splitComicKey(entry.comicId);
              return _FeedRow(
                kind: MediaKind.comic,
                cover: ComicCover(
                  sourceId: ids.sourceId,
                  url: entry.cover,
                  borderRadius: 6,
                  targetWidth: 120,
                  placeholderTitle: entry.comicTitle,
                ),
                title: entry.comicTitle,
                detail: entry.chapterName,
                time: timeLabel(entry.fetchedAt),
                unseen: _unseen.contains(entry.chapterId) || !entry.seen,
                onTap: () => context.push(AppRoutes.reader(ids.sourceId, ids.comicId, chapterIdOf(entry.comicId, entry.chapterId))),
                onLongPress: () => context.push(AppRoutes.comic(ids.sourceId, ids.comicId)),
              );
            },
          ),
        );
      },
    );
  }
}

typedef _HistoryRow = ({
  MediaKind kind,
  DateTime time,
  Widget cover,
  String title,
  String detail,
  VoidCallback onTap,
  VoidCallback? onLongPress,
  VoidCallback? onDelete,
});

class _HistoryTab extends ConsumerStatefulWidget {
  const _HistoryTab();

  @override
  ConsumerState<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends ConsumerState<_HistoryTab> {
  /// null 表示全部类型。
  MediaKind? _filter;

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(historyProvider);
    final watch = ref.watch(watchListProvider).value ?? const <Map<String, dynamic>>[];
    final novels = ref.watch(novelRecentProvider).value ?? const <NovelRecent>[];
    if (history.isLoading && !history.hasValue) return const LoadingView();
    if (history.hasError) return ErrorView(error: history.error!);
    final rows = <_HistoryRow>[
      for (final entry in history.value ?? const <HistoryEntry>[])
        _comicRow(entry),
      for (final row in watch)
        if (row['time'] case final int time)
          (
            kind: MediaKind.anime,
            time: DateTime.fromMillisecondsSinceEpoch(time),
            cover: BangumiCover(id: row['id'], title: row['title'], borderRadius: 6, targetWidth: 120),
            title: row['title'] as String,
            detail: row['progress'] == null ? '打开过详情' : '看到第 ${row['progress']} 集',
            onTap: () => openAnime(context, row['id'], row['title']),
            onLongPress: null,
            onDelete: null,
          ),
      for (final novel in novels)
        (
          kind: MediaKind.novel,
          time: novel.time,
          cover: TitleCover(title: novel.entry.name, borderRadius: 6),
          title: novel.entry.name,
          detail: novel.total == null ? '读到第 ${novel.chapter} 章' : '读到第 ${novel.chapter} 章 · 共 ${novel.total} 章',
          onTap: () => openNovel(context, novel.entry),
          onLongPress: null,
          onDelete: () => forgetNovelHistory(ref, novel.entry.id),
        ),
    ]..sort((a, b) => b.time.compareTo(a.time));
    final shown = rows.where((row) => _filter == null || row.kind == _filter).toList();
    return _feedList<_HistoryRow>(
      rows: shown,
      timeOf: (row) => row.time,
      header: <Widget>[
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            children: <Widget>[
              for (final kind in <MediaKind?>[null, ...MediaKind.values])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(kind?.label ?? '全部'),
                    selected: _filter == kind,
                    onSelected: (_) => setState(() => _filter = kind),
                  ),
                ),
            ],
          ),
        ),
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 96),
            child: EmptyState(icon: Icons.history, title: '还没有阅读记录'),
          ),
      ],
      build: (row) => _FeedRow(
        kind: row.kind,
        cover: row.cover,
        title: row.title,
        detail: row.detail,
        time: timeLabel(row.time),
        onTap: row.onTap,
        onLongPress: row.onLongPress,
        trailing: row.onDelete == null
            ? null
            : IconButton(tooltip: '删除记录', onPressed: row.onDelete, icon: const Icon(Icons.close, size: 20)),
      ),
    );
  }

  _HistoryRow _comicRow(HistoryEntry entry) {
    final ids = splitComicKey(entry.comicId);
    final chapterKey = entry.chapterId;
    return (
      kind: MediaKind.comic,
      time: entry.readAt,
      cover: ComicCover(
        sourceId: ids.sourceId,
        url: entry.cover,
        borderRadius: 6,
        targetWidth: 120,
        placeholderTitle: entry.title,
      ),
      title: entry.title,
      detail: <String>[
        ?entry.chapterName,
        if (entry.pageCount > 0) '第 ${entry.page + 1}/${entry.pageCount} 页',
      ].join(' · '),
      onTap: chapterKey == null
          ? () => context.push(AppRoutes.comic(ids.sourceId, ids.comicId))
          : () => context.push(
              AppRoutes.reader(ids.sourceId, ids.comicId, chapterIdOf(entry.comicId, chapterKey), page: entry.page),
            ),
      onLongPress: () => context.push(AppRoutes.comic(ids.sourceId, ids.comicId)),
      onDelete: () => ref.read(activityDaoProvider).removeHistory(entry.comicId),
    );
  }
}
