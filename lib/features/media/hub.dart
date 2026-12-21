import '../search/title_index.dart';
import 'dart:async';
import 'dart:convert';
import '../../app/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../app/routes.dart';
import '../../source/api/models.dart';
import '../../source/providers.dart';
import '../tracking/tracking_service.dart';
import '../shared/comic_cover.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../shared/media_kind.dart';
import 'airtime.dart';
import 'bangumi_cache.dart';
import 'media_data.dart';

final watchListProvider = FutureProvider.autoDispose((ref) async {
  final dao = ref.watch(sourceKvDaoProvider);
  final data = await dao.readWithPrefix('_media', 'watch:');
  final rows = <Map<String, dynamic>>[];
  for (final e in data.entries) {
    final item = jsonDecode(e.value) as Map<String, dynamic>;
    rows.add({...item, 'id': e.key});
  }
  return rows..sort((a, b) => b['time'].compareTo(a['time']));
});

/// 和分集页一样，优先用本地标记，没有时再看 Bangumi 的追踪进度。
Future<int> nextEpisode(WidgetRef ref, String id) async {
  final tracks = ref.read(trackDaoProvider);
  final value = await ref.read(sourceKvDaoProvider).read('_media', 'watch:$id');
  final local = value == null ? null : (jsonDecode(value) as Map<String, dynamic>)['progress'] as num?;
  final progress = local ?? (await tracks.find('bangumi/$id', 'bangumi'))?.progress ?? 0;
  return progress.floor() + 1;
}

Future<int?> saveWatch(
  WidgetRef ref,
  String id,
  String title, {
  int? progress,
  String? platform,
  bool? follow,
  bool keepHigherProgress = false,
  int? time,
}) async {
  final dao = ref.read(sourceKvDaoProvider);
  final saved = await dao.attachedDatabase.transaction(() async {
    final old = jsonDecode(await dao.read('_media', 'watch:$id') ?? '{}') as Map<String, dynamic>;
    final previous = (old['progress'] as num?)?.toInt() ?? 0;
    final next = keepHigherProgress && progress != null && previous > progress ? previous : progress;
    await dao.write(
      '_media',
      'watch:$id',
      jsonEncode(<String, dynamic>{
        ...old,
        'title': title,
        'time': time ?? DateTime.now().millisecondsSinceEpoch,
        'progress': ?next,
        'platform': ?platform,
        'follow': ?follow,
      }),
    );
    return next;
  });
  if (ref.context.mounted) ref.invalidate(watchListProvider);
  return saved;
}

/// 有追着的番时才在启动时更新放送数据。
Future<void> refreshAirtimesIfFollowing(WidgetRef ref) async {
  try {
    final rows = await ref.read(sourceKvDaoProvider).readWithPrefix('_media', 'watch:');
    final following = rows.values.any((value) => (jsonDecode(value) as Map)['follow'] == true);
    if (following && ref.context.mounted) await ref.read(airtimeProvider.notifier).refresh();
  } catch (error) {
    if (ref.context.mounted) ref.read(loggerProvider).w('media', '更新放送数据失败', error);
  }
}

/// 追番、放送数据或设置变化后，重排系统里的提醒。
final reminderSyncProvider = FutureProvider.autoDispose<void>((ref) async {
  final bridge = ref.watch(systemBridgeProvider);
  if (!ref.watch(settingsProvider.select((s) => s.animeReminder))) return bridge.setReminders(const <AirReminder>[]);
  final air = ref.watch(airtimeProvider.future);
  final watch = ref.watch(watchListProvider.future);
  return bridge.setReminders(planReminders(await watch, await air, DateTime.now()));
});

const _syncFailure = '本地已保存，Bangumi 同步失败';

/// 手动标记可以回退本地进度。同步只比较本次看到的集数和追踪进度。
Future<({int progress, bool syncFailed})> recordEpisode(
  WidgetRef ref,
  String subjectId,
  String title,
  int n, {
  bool manual = false,
  int? time,
}) async {
  final saved = await saveWatch(
    ref,
    subjectId,
    title,
    progress: n,
    follow: true,
    keepHigherProgress: !manual,
    time: time,
  );
  final progress = saved ?? n;
  try {
    if (ref.context.mounted && ref.read(settingsProvider).autoSyncTracking) {
      final track = await ref.read(trackDaoProvider).find('bangumi/$subjectId', 'bangumi');
      if (track != null && track.autoSync && n > track.progress && ref.context.mounted) {
        await ref
            .read(trackingServiceProvider)
            .update(track, progress: n.toDouble(), status: track.status == 0 ? 3 : null);
      }
    }
  } catch (_) {
    return (progress: progress, syncFailed: true);
  }
  return (progress: progress, syncFailed: false);
}

/// 依次应用整批记录，避免同一条目的多次推送互相覆盖。每部番剧只展示最终进度。
Future<String?> consumeWatchEvents(WidgetRef ref) async {
  final bridge = ref.read(systemBridgeProvider);
  final events = await bridge.pendingWatchEvents();
  final summaries = <String, String>{};
  var failed = false;
  for (final event in events) {
    if (!ref.context.mounted) return null;
    final result = await recordEpisode(ref, event.subjectId, event.title, event.episode, time: event.time);
    await bridge.ackWatchEvent(event);
    summaries[event.subjectId] = '${event.title} 看到第 ${result.progress} 集';
    failed = failed || result.syncFailed;
  }
  if (summaries.isEmpty) return null;
  final message = summaries.length == 1 ? '已记录 ${summaries.values.single}' : '已记录 ${summaries.length} 部番剧的观看进度';
  return failed ? '$message\n$_syncFailure' : message;
}

/// 启动和每次回到前台时读取播放器记下的分集，应用后提示。放在 MaterialApp 的 builder 里。
class WatchEventsListener extends ConsumerStatefulWidget {
  const WatchEventsListener({super.key, required this.child, this.onOpenSubject});

  final Widget child;

  /// 用户点了追番提醒，要打开哪个 Bangumi 条目。
  final void Function(String id, String title)? onOpenSubject;

  @override
  ConsumerState<WatchEventsListener> createState() => _WatchEventsListenerState();
}

class _WatchEventsListenerState extends ConsumerState<WatchEventsListener> with WidgetsBindingObserver {
  Future<void> _queue = Future<void>.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _take());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _take();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _openFromReminder() async {
    try {
      final subject = await ref.read(systemBridgeProvider).takeOpenSubject();
      if (mounted && subject != null) widget.onOpenSubject?.call(subject.id, subject.title);
    } catch (error) {
      if (mounted) ref.read(loggerProvider).w('media', '打开追番提醒失败', error);
    }
  }

  // 上一批可能还在同步。每次回前台都排队取一次，避免漏掉新记录。
  void _take() {
    _queue = _queue.then((_) async {
      if (!mounted) return;
      await _openFromReminder();
      if (!mounted) return;
      try {
        final message = await consumeWatchEvents(ref);
        if (!mounted || message == null) return;
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
      } catch (error, stack) {
        if (mounted) ref.read(loggerProvider).e('media', '读取播放器分集记录失败', error, stack);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(reminderSyncProvider, (_, next) {
      if (next.hasError) ref.read(loggerProvider).w('media', '追番提醒没有排上', next.error);
    });
    return widget.child;
  }
}

void openAnime(BuildContext context, String id, String title) => pushAnime(GoRouter.of(context), id, title);

void pushAnime(GoRouter router, String id, String title) => router.push(
  AppRoutes.comic('bangumi', id),
  extra: SourceComic(id: id, title: title, extra: const {'medium': 'anime'}),
);
final scheduleProvider = FutureProvider.autoDispose((ref) async {
  final source = await ref.watch(mangaSourceProvider('bangumi').future);
  return (await source.call('community.calendar', [], timeout: const Duration(seconds: 12)) as List).cast<Map>();
});
String quarter(String date) {
  final d = DateTime.tryParse(date);
  if (d == null) return '';
  return '${d.year} 年 ${(d.month - 1) ~/ 3 * 3 + 1} 月';
}

class CalendarPanel extends ConsumerStatefulWidget {
  const CalendarPanel({super.key, required this.query, required this.daily});
  final String query;
  final bool daily;
  @override
  ConsumerState<CalendarPanel> createState() => _CalendarState();
}

class _CalendarState extends ConsumerState<CalendarPanel> {
  int day = DateTime.now().weekday;
  String? season;

  @override
  void initState() {
    super.initState();
    if (widget.daily) unawaited(ref.read(airtimeProvider.notifier).refresh());
  }

  @override
  void didUpdateWidget(CalendarPanel old) {
    super.didUpdateWidget(old);
    if (widget.daily && !old.daily) unawaited(ref.read(airtimeProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(animeIndexProvider).value;
    if (index == null) return const LoadingView();
    final seasons = index.values.map((a) => quarter(a.date)).where((s) => s.isNotEmpty).toSet().toList();
    final current = quarter(DateTime.now().toIso8601String());
    final selected = season ?? (seasons.contains(current) ? current : seasons.firstOrNull);
    final calendar = widget.daily ? ref.watch(scheduleProvider) : null;
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final rows = <String, String>{};
    final times = <String, String>{};
    if (widget.daily) {
      final table = ref.watch(airtimeProvider).value ?? AirTable.empty;
      final aired = airingsOn(table, DateTime(today.year, today.month, today.day + day - today.weekday));
      for (final (info, at) in aired) {
        rows[info.id] = index[info.id]?.names.first ?? info.title;
        times[info.id] = airingLabel(info, at, now);
      }
      // 放送数据里没有时刻的番，按 Bangumi 的星期排在后面。
      final items = calendar?.value?.where((r) => r['weekday']?['id'] == day).firstOrNull?['items'] ?? [];
      for (final row in items) {
        final id = row['id'].toString();
        if (table.items.containsKey(id)) continue;
        rows[id] = index[id]?.names.first ?? (row['name_cn'] == '' ? row['name'] : row['name_cn'] ?? row['name']);
      }
    } else {
      for (final a in index.values) {
        if (quarter(a.date) == selected) rows[a.id] = a.names.first;
      }
    }
    final q = foldedTitle(widget.query);
    final matches = rows.entries
        .where((e) => (index[e.key]?.searchIndex ?? TitleIndex([e.value])).rank(q) < 99)
        .toList();
    final scheme = Theme.of(context).colorScheme;
    final followed = <String>{
      for (final row in ref.watch(watchListProvider).value ?? const <Map<String, dynamic>>[])
        if (row['follow'] == true) '${row['id']}',
    };
    return Column(
      children: [
        if (widget.daily)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
            child: Row(
              children: [
                for (int i = 1; i <= 7; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Semantics(
                        selected: day == i,
                        button: true,
                        child: Material(
                          color: day == i ? scheme.onSurface : scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() => day = i),
                            child: SizedBox(
                              height: 52,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '周${"一二三四五六日"[i - 1]}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: day == i ? scheme.surface : scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '${today.add(Duration(days: i - today.weekday)).day}',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: day == i ? scheme.surface : scheme.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: '刷新放送表',
                  onPressed: () {
                    ref.invalidate(scheduleProvider);
                    unawaited(ref.read(airtimeProvider.notifier).refresh(force: true));
                  },
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButton<String>(
                    value: selected,
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    items: [for (final s in seasons) DropdownMenuItem(value: s, child: Text(s))],
                    onChanged: (s) => setState(() => season = s),
                  ),
                ),
                Text('${matches.length} 部', style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        if (calendar?.isLoading == true) const LinearProgressIndicator(),
        if (calendar?.hasError == true)
          TextButton(
            onPressed: () => openSite(context, ref, 'https://bgm.tv/calendar', mode: 'community'),
            child: Text(rows.isEmpty ? '放送表加载失败，查看网页' : '连不上 Bangumi，只列出有播出时刻的番剧'),
          ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            itemCount: matches.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final item = matches[i];
              final on = followed.contains(item.key);
              return Material(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => openAnime(context, item.key, item.value),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 36,
                          height: 48,
                          child: BangumiCover(id: item.key, title: item.value, borderRadius: 6, targetWidth: 120),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                times[item.key] ?? index[item.key]?.date ?? 'Bangumi',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        on
                            ? FilledButton.tonal(
                                style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
                                onPressed: () => saveWatch(ref, item.key, item.value, follow: false),
                                child: const Text('已追'),
                              )
                            : FilledButton(
                                style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
                                onPressed: () => saveWatch(ref, item.key, item.value, follow: true),
                                child: const Text('追番'),
                              ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

final subjectInfoProvider = FutureProvider.autoDispose.family<List<Map>, (String, String)>((ref, key) async {
  final source = await ref.watch(mangaSourceProvider('bangumi').future);
  if (key.$2 == 'episodes') {
    final rows = <Map>[];
    for (int i = 1; i <= 30; i++) {
      final result = await source.call('community.episodes', [key.$1, i]) as Map;
      final page = (result['data'] as List).cast<Map>();
      rows.addAll(page);
      if (page.length < 100 || rows.length >= (result['total'] ?? rows.length)) break;
      if (!ref.mounted) break;
    }
    return rows;
  }
  final rows = (await source.call('community.info', [key.$1, key.$2]) as List)
      .cast<Map>()
      .map((e) => Map.of(e))
      .toList();
  if (key.$2 == 'subjects') {
    int order(Map e) => switch (e['relation']) {
      '前传' => 0,
      '续集' || '续作' => 1,
      _ => 2,
    };
    if (!ref.mounted) return rows;
    final index = await ref.read(animeIndexProvider.future);
    for (final row in rows) {
      final date = index[row['id'].toString()]?.date;
      if (date != null && date.isNotEmpty) row['begin'] = date;
    }
    rows.sort((a, b) {
      final relation = order(a).compareTo(order(b));
      if (relation != 0) return relation;
      return (a['begin'] as String? ?? '9999').compareTo(b['begin'] as String? ?? '9999');
    });
  }
  return rows;
});

class InfoPage extends ConsumerWidget {
  const InfoPage({super.key, required this.id, required this.title, required this.kind, required this.label});
  final String id, title, kind, label;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(subjectInfoProvider((id, kind)));
    final watched = kind == 'episodes'
        ? ref.watch(watchListProvider).value?.where((e) => e['id'] == id).firstOrNull
        : null;
    final track = kind == 'episodes'
        ? ref.watch(comicTracksProvider('bangumi/$id')).value?.where((e) => e.trackerId == 'bangumi').firstOrNull
        : null;
    final target = switch (kind) {
      'episodes' => 'ep',
      'persons' => 'persons',
      'characters' => 'characters',
      _ => '',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(label),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_browser),
            onPressed: () => openSite(context, ref, 'https://bgm.tv/subject/$id/$target', mode: 'community'),
          ),
        ],
      ),
      body: data.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(subjectInfoProvider((id, kind)))),
        data: (rows) {
          if (rows.isEmpty) return const Center(child: Text('暂时没有资料'));
          return ListView.builder(
            itemCount: rows.length,
            itemBuilder: (ctx, i) {
              final row = rows[i];
              final name =
                  [row['name_cn'], row['name']].whereType<String>().where((s) => s.isNotEmpty).firstOrNull ?? '未命名';
              final rid = row['id'].toString();
              if (kind == 'episodes') {
                final n = (row['sort'] as num?)?.toInt() ?? i + 1;
                return ListTile(
                  leading: Text('第 $n 集'),
                  title: Text(name),
                  subtitle: Text(row['airdate'] ?? ''),
                  onTap: () => openSite(context, ref, 'https://bgm.tv/ep/$rid', mode: 'community'),
                  trailing: IconButton(
                    tooltip: '标记看到这集',
                    icon: Icon(
                      n <= (watched?['progress'] ?? track?.progress ?? 0)
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                    ),
                    onPressed: () async {
                      final result = await recordEpisode(ref, id, title, n, manual: true);
                      if (context.mounted) showMessage(context, result.syncFailed ? _syncFailure : '已记录看到第 $n 集');
                    },
                  ),
                );
              }
              final actors = (row['actors'] as List?)?.whereType<Map>().map((e) => e['name']).join('、');
              return ListTile(
                title: Text(name),
                subtitle: Text(
                  [row['relation'], row['begin'], actors].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
                ),
                onTap: () => kind == 'subjects'
                    ? context.push(
                        AppRoutes.comic('bangumi', rid),
                        extra: SourceComic(id: rid, title: name),
                      )
                    : openSite(
                        context,
                        ref,
                        'https://bgm.tv/${kind == "persons" ? "person" : "character"}/$rid',
                        mode: 'community',
                      ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Bangumi 条目的封面：读本地缓存的详情，没有缓存时用书名色块。
class BangumiCover extends ConsumerWidget {
  const BangumiCover({super.key, required this.id, required this.title, this.borderRadius = 8, this.targetWidth = 240});

  final String id, title;
  final double borderRadius;
  final int targetWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ComicCover(
    sourceId: 'bangumi',
    url: ref.watch(cachedDetailsProvider(id)).value?.cover,
    placeholderTitle: title,
    borderRadius: borderRadius,
    targetWidth: targetWidth,
  );
}

/// 书架「番剧」：在追的和最近打开过的番剧。
class AnimeShelf extends ConsumerWidget {
  const AnimeShelf({super.key, this.query = ""});
  final String query;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(watchListProvider);
    final index = ref.watch(animeIndexProvider).value;
    final scheme = Theme.of(context).colorScheme;
    return list.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(error: e),
      data: (rows) {
        rows = rows.where((e) => matchesTitle(e['title'].toString(), query)).toList();
        if (rows.isEmpty) {
          return EmptyState(
            icon: Icons.live_tv_outlined,
            title: query.isEmpty ? '还没有追番' : '没有匹配的番剧',
            message: query.isEmpty ? '在番剧详情页点「追番」，或在发现页选择播放平台。' : null,
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            for (final group in [true, false])
              if (rows.any((r) => (r['follow'] == true) == group)) ...[
                SectionHeader(title: group ? '在追' : '最近打开'),
                for (final row in rows.where((r) => (r['follow'] == true) == group))
                  ListTile(
                    contentPadding: const EdgeInsets.only(left: 16, right: 4),
                    leading: SizedBox(
                      width: 40,
                      height: 54,
                      child: BangumiCover(id: row['id'], title: row['title'], borderRadius: 6, targetWidth: 120),
                    ),
                    title: Text(row['title'], maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [
                        row['progress'] == null ? '还没开始看' : '看到第 ${row["progress"]} 集',
                        if (row['platform'] != null) row['platform'],
                      ].join(' · '),
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    onTap: () => openAnime(context, row['id'], row['title']),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '选择播放平台',
                          icon: Icon(Icons.play_circle_outline, color: MediaKind.anime.color),
                          onPressed: () => showSites(
                            context,
                            ref,
                            row['title'],
                            anime: true,
                            subjectId: row['id'],
                            direct: index?[row['id']]?.sites ?? {},
                          ),
                        ),
                        IconButton(
                          tooltip: '移除记录',
                          icon: const Icon(Icons.close),
                          onPressed: () async {
                            await ref.read(sourceKvDaoProvider).remove('_media', 'watch:${row["id"]}');
                            if (context.mounted) ref.invalidate(watchListProvider);
                          },
                        ),
                      ],
                    ),
                  ),
              ],
          ],
        );
      },
    );
  }
}
