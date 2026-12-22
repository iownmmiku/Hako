import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../core/database/daos/activity_dao.dart';
import '../../core/database/daos/library_dao.dart';
import '../../core/database/daos/source_kv_dao.dart';
import '../../core/log/logger.dart';
import '../../core/parallel.dart';
import '../../source/api/manga_source.dart';
import '../../source/providers.dart';
import '../shared/error_view.dart';

/// 一次检查更新的进度和结果。
class UpdateStatus {
  const UpdateStatus({this.running = false, this.done = 0, this.total = 0, this.current, this.newChapters = 0, this.errors = const <String>[]});

  final bool running;
  final int done;
  final int total;

  /// 最近开始检查的漫画标题。
  final String? current;
  final int newChapters;

  /// 失败的漫画及原因。
  final List<String> errors;
}

/// 检查书架上漫画的新章节：拉详情、和本地章节做差，新章节写进“更新”。
///
/// 几个源同时查，慢的源不拖住别的源。同一个源仍一部接一部：源脚本本来就一次只执行一个调用。
class UpdateChecker {
  UpdateChecker({
    required this.library,
    required this.activity,
    required this.kv,
    required this.log,
    required this.openSource,
    required this.isSourceUsable,
  });

  static const String kvOwner = '_app';
  static const String lastCheckKey = 'lastUpdateCheck';

  /// 同时查几个源。
  static const int _sourcesAtOnce = 6;

  final LibraryDao library;
  final ActivityDao activity;
  final SourceKvDao kv;
  final Logger log;
  final Future<MangaSource> Function(String sourceId) openSource;

  /// 源是否启用且能阅读（停用或目录型的源跳过）。
  final Future<bool> Function(String sourceId) isSourceUsable;

  Future<DateTime?> lastCheck() async {
    final raw = await kv.read(kvOwner, lastCheckKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  /// 距上次检查超过 [interval] 了吗。
  Future<bool> isDue(Duration interval, {DateTime? now}) async {
    final last = await lastCheck();
    return last == null || (now ?? DateTime.now()).difference(last) >= interval;
  }

  /// 检查书架（[keys] 给了就只查这些）。[onProgress] 每查完一部回调一次。
  Future<UpdateStatus> run({Iterable<String>? keys, void Function(UpdateStatus status)? onProgress, DateTime? now}) async {
    final items = await library.watchLibrary().first;
    final wanted = keys?.toSet();
    final comics = <LibraryComic>[
      for (final item in items)
        if (wanted == null || wanted.contains(item.comic.id)) item.comic,
    ];
    final usable = <String, bool>{};
    final bySource = <String, List<LibraryComic>>{};
    for (final comic in comics) {
      if (usable[comic.sourceId] ??= await isSourceUsable(comic.sourceId)) {
        (bySource[comic.sourceId] ??= <LibraryComic>[]).add(comic);
      }
    }
    // 作品多的源先开始，免得最后只剩它一个在查。
    final groups = bySource.values.toList()..sort((a, b) => b.length.compareTo(a.length));
    final total = groups.fold<int>(0, (sum, group) => sum + group.length);
    var done = 0;
    var found = 0;
    String? current;
    final errors = <String>[];
    void report() => onProgress?.call(
      UpdateStatus(running: true, done: done, total: total, current: current, newChapters: found, errors: errors),
    );

    Future<void> checkOne(LibraryComic comic) async {
      current = comic.title;
      report();
      try {
        final source = await openSource(comic.sourceId);
        final details = await source.loadInfo(comic.comicId);
        final result = await library.saveDetails(comic.sourceId, details, nsfw: comic.isNsfw, now: now);
        if (!result.isFirstSync && result.newChapters.isNotEmpty) {
          final time = now ?? DateTime.now();
          await activity.addUpdates(<UpdateEntriesCompanion>[
            for (final chapter in result.newChapters)
              UpdateEntriesCompanion.insert(
                chapterId: chapter.id,
                comicId: comic.id,
                comicTitle: result.comic.title,
                chapterName: chapter.name,
                cover: Value(result.comic.cover),
                fetchedAt: time,
              ),
          ]);
          await library.markUpdatedNow(comic.id, now: time);
          found += result.newChapters.length;
        }
      } catch (error) {
        errors.add('${comic.title}：${describeError(error)}');
        log.w('update', '检查 ${comic.title} 失败', error);
      }
      done++;
      report();
    }

    report();
    await forEachParallel(groups, _sourcesAtOnce, (group) async {
      for (final comic in group) {
        await checkOne(comic);
      }
    });
    await kv.write(kvOwner, lastCheckKey, (now ?? DateTime.now()).toIso8601String());
    final status = UpdateStatus(done: total, total: total, newChapters: found, errors: errors);
    onProgress?.call(status);
    log.i('update', '检查更新完成：$total 部，新章节 $found 话，失败 ${errors.length} 部');
    return status;
  }
}

final Provider<UpdateChecker> updateCheckerProvider = Provider<UpdateChecker>((ref) {
  return UpdateChecker(
    library: ref.watch(libraryDaoProvider),
    activity: ref.watch(activityDaoProvider),
    kv: ref.watch(sourceKvDaoProvider),
    log: ref.watch(loggerProvider),
    openSource: (id) => ref.read(mangaSourceProvider(id).future),
    isSourceUsable: (id) async {
      final rows = await ref.read(installedSourcesProvider.future);
      final row = rows.where((row) => row.id == id).firstOrNull;
      if (row == null || !row.enabled) return false;
      return manifestOf(row)?.canRead ?? false;
    },
  );
});

/// 当前的检查状态；界面订阅它显示进度。
class UpdateNotifier extends Notifier<UpdateStatus> {
  @override
  UpdateStatus build() => const UpdateStatus();

  /// 开始检查（已经在查时什么也不做）。
  Future<UpdateStatus?> check({Iterable<String>? keys}) async {
    if (state.running) return null;
    state = const UpdateStatus(running: true);
    try {
      return await ref.read(updateCheckerProvider).run(keys: keys, onProgress: (status) => state = status);
    } catch (error) {
      state = UpdateStatus(errors: <String>[describeError(error)]);
      return null;
    }
  }

  /// 启动时：开启了“启动时检查”且距上次超过间隔才查。
  Future<void> checkIfDue() async {
    final settings = ref.read(settingsProvider);
    if (!settings.updateOnLaunch || settings.updateIntervalHours <= 0) return;
    if (await ref.read(updateCheckerProvider).isDue(Duration(hours: settings.updateIntervalHours))) {
      await check();
    }
  }
}

final NotifierProvider<UpdateNotifier, UpdateStatus> updateStatusProvider =
    NotifierProvider<UpdateNotifier, UpdateStatus>(UpdateNotifier.new);

/// 还没看过的新章节数（底部导航的角标）。
final StreamProvider<int> unseenUpdatesProvider = StreamProvider<int>(
  (ref) => ref.watch(activityDaoProvider).watchUnseenUpdateCount(),
);
