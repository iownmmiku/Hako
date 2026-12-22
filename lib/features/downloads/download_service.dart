import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../core/database/daos/library_dao.dart';
import '../../core/image/image_cache.dart';
import '../../core/log/logger.dart';
import '../../core/network/client.dart';
import '../../core/parallel.dart';
import '../../core/paths.dart';
import '../../core/platform/system_bridge.dart';
import '../../core/storage/settings_store.dart';
import '../../source/api/manga_source.dart';
import '../../source/api/models.dart';
import '../../source/providers.dart';
import '../comic/chapter_logic.dart';

/// 下载任务的状态（存在 download_tasks.state 里）。
abstract final class DownloadState {
  static const String queued = 'queued';
  static const String downloading = 'downloading';
  static const String paused = 'paused';
  static const String error = 'error';
}

/// 下载页“存储占用”里的一部漫画。
class DownloadedComic {
  const DownloadedComic({
    required this.comicKey,
    required this.title,
    required this.chapters,
    required this.bytes,
    required this.directory,
  });

  final String comicKey;
  final String title;
  final int chapters;
  final int bytes;
  final Directory directory;
}

/// 下载队列：按顺序下载章节的全部图片到 `downloads/<源>/<漫画>/<章节>/`，
/// 写一个 meta.json 记下文件列表。阅读器优先读这里的文件。
///
/// 任务存在数据库里，应用重启后接着下；同时下载的章节数取自设置（1–5），每话几页同时下。
class DownloadService {
  DownloadService({
    required this.db,
    required this.library,
    required this.paths,
    required this.http,
    required this.settings,
    required this.bridge,
    required this.log,
    required this.openSource,
  });

  static const String metaFile = 'meta.json';

  /// 一话里同时下几页，以及同一个源的所有章节加起来最多同时下几页（和浏览器对单个站点的连接数相当）。
  static const int _pagesPerChapter = 3;
  static const int _pagesPerSource = 6;

  /// 取消下载时的原因：单个暂停的任务停在“已暂停”，其余（全部暂停、退出）回到排队。
  static const String _pauseOne = 'pause-one';
  static const String _pauseAll = 'pause-all';

  final AppDb db;
  final LibraryDao library;
  final AppPaths paths;
  final AppHttpClient http;
  final SettingsStore settings;
  final SystemBridge bridge;
  final Logger log;
  final Future<MangaSource> Function(String sourceId) openSource;

  final Map<String, CancelToken> _running = <String, CancelToken>{};

  /// 每个源的下载名额。
  final Map<String, Slots> _slots = <String, Slots>{};
  bool _started = false;
  bool _disposed = false;

  /// 全部暂停时为 true，新任务只排队不开始。
  bool _paused = false;
  bool get isPaused => _paused;

  Stream<List<DownloadTask>> watchQueue() {
    return (db.select(db.downloadTasks)
          ..orderBy(<OrderClauseGenerator<$DownloadTasksTable>>[(t) => OrderingTerm.asc(t.sequence)]))
        .watch();
  }

  Future<DownloadTask?> _task(String id) =>
      (db.select(db.downloadTasks)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> _update(String id, DownloadTasksCompanion companion) {
    return (db.update(db.downloadTasks)..where((t) => t.id.equals(id))).write(
      companion.copyWith(updatedAt: Value(DateTime.now())),
    );
  }

  /// 应用启动后调用一次：上次没下完的任务重新排队。
  Future<void> resumeOnLaunch() async {
    if (_started) return;
    _started = true;
    await (db.update(db.downloadTasks)..where((t) => t.state.equals(DownloadState.downloading))).write(
      const DownloadTasksCompanion(state: Value(DownloadState.queued)),
    );
    _pump();
  }

  /// 把章节加入队列（已下载或已在队列里的跳过）。
  Future<void> enqueue(LibraryComic comic, List<Chapter> chapters) async {
    final last = await (db.selectOnly(db.downloadTasks)..addColumns(<Expression<Object>>[db.downloadTasks.sequence.max()]))
        .map((row) => row.read(db.downloadTasks.sequence.max()))
        .getSingle();
    var sequence = (last ?? 0) + 1;
    final now = DateTime.now();
    for (final chapter in chapters) {
      if (chapter.downloadState == 'downloaded') continue;
      // 只能在官网看的章节没有图可下。
      if (officialChapterUrl(chapter) != null) continue;
      if (await _task(chapter.id) != null) continue;
      await db.into(db.downloadTasks).insert(
        DownloadTasksCompanion.insert(
          id: chapter.id,
          sourceId: comic.sourceId,
          comicId: comic.comicId,
          sequence: sequence++,
          chapterId: chapter.chapterId,
          chapterName: chapter.name,
          comicTitle: comic.title,
          cover: Value(comic.cover),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await library.setDownloadState(chapter.id, DownloadState.queued);
    }
    _started = true;
    _pump();
  }

  void pauseAll() {
    _paused = true;
    for (final entry in _running.entries.toList()) {
      entry.value.cancel(_pauseAll);
    }
  }

  void resumeAll() {
    _paused = false;
    _pump();
  }

  Future<void> pause(String id) async {
    _running[id]?.cancel(_pauseOne);
    await _update(id, const DownloadTasksCompanion(state: Value(DownloadState.paused)));
  }

  /// 继续单个任务；也用来重试失败的任务。
  Future<void> resume(String id) async {
    await _update(id, const DownloadTasksCompanion(state: Value(DownloadState.queued), error: Value(null)));
    final task = await _task(id);
    if (task != null) await library.setDownloadState(id, DownloadState.queued);
    _pump();
  }

  /// 取消并删掉已下载的部分。
  Future<void> cancel(String id) async {
    _running.remove(id)?.cancel('cancelled');
    final task = await _task(id);
    if (task == null) return;
    await (db.delete(db.downloadTasks)..where((t) => t.id.equals(id))).go();
    await _deleteDir(_dirOf(task.sourceId, task.comicId, task.chapterId));
    await library.setDownloadState(id, 'none');
    _pump();
  }

  Future<void> clearQueue() async {
    for (final task in await watchQueue().first) {
      await cancel(task.id);
    }
  }

  /// 删除已下载的章节（也会把它们从队列里拿掉）。
  Future<void> deleteChapters(List<Chapter> chapters) async {
    for (final chapter in chapters) {
      final comic = await library.comic(chapter.comicId);
      if (comic == null) continue;
      if (await _task(chapter.id) != null) {
        await cancel(chapter.id);
        continue;
      }
      await _deleteDir(_dirOf(comic.sourceId, comic.comicId, chapter.chapterId));
      await library.setDownloadState(chapter.id, 'none');
    }
  }

  Directory _dirOf(String sourceId, String comicId, String chapterId) =>
      paths.chapterDir(sourceId: sourceId, comicId: comicId, chapterId: chapterId);

  /// 已下载好的章节的图片文件（按页序）；没下载或文件不全时返回 null。
  Future<List<File>?> localPages(String sourceId, String comicId, String chapterId) async {
    final dir = _dirOf(sourceId, comicId, chapterId);
    final meta = File(p.join(dir.path, metaFile));
    if (!await meta.exists()) return null;
    try {
      final json = jsonDecode(await meta.readAsString());
      if (json is! Map || json['pages'] is! List) return null;
      final files = <File>[for (final name in json['pages'] as List<Object?>) File(p.join(dir.path, '$name'))];
      for (final file in files) {
        if (!await file.exists()) return null;
      }
      return files;
    } on FormatException {
      return null;
    }
  }

  // ─────────────── 队列执行 ───────────────

  void _pump() {
    if (_disposed || _paused) return;
    unawaited(_fill());
  }

  bool _filling = false;

  Future<void> _fill() async {
    if (_filling) return;
    _filling = true;
    try {
      final limit = settings.value.downloadConcurrency.clamp(1, 5);
      while (!_disposed && !_paused && _running.length < limit) {
        final next = await (db.select(db.downloadTasks)
              ..where((t) => t.state.equals(DownloadState.queued) & t.id.isNotIn(_running.keys))
              ..orderBy(<OrderClauseGenerator<$DownloadTasksTable>>[(t) => OrderingTerm.asc(t.sequence)])
              ..limit(1))
            .getSingleOrNull();
        if (next == null) break;
        if (settings.value.downloadWifiOnly && await bridge.isUnmeteredNetwork() == false) {
          // 不是 Wi-Fi：整个队列停下等用户处理。
          await _update(next.id, const DownloadTasksCompanion(error: Value('等待 Wi-Fi（可在设置里关闭“仅 Wi-Fi 下载”）')));
          _paused = true;
          break;
        }
        final token = CancelToken();
        _running[next.id] = token;
        unawaited(
          _download(next, token).whenComplete(() {
            _running.remove(next.id);
            _pump();
          }),
        );
      }
    } finally {
      _filling = false;
    }
  }

  Future<void> _download(DownloadTask task, CancelToken token) async {
    await _update(task.id, const DownloadTasksCompanion(state: Value(DownloadState.downloading), error: Value(null)));
    await library.setDownloadState(task.id, DownloadState.downloading);
    final dir = _dirOf(task.sourceId, task.comicId, task.chapterId);
    try {
      final source = await openSource(task.sourceId);
      final spec = await source.spec();
      final pages = await source.loadPages(task.comicId, task.chapterId);
      if (pages.isEmpty) throw StateError('这一话没有图片');
      await dir.create(recursive: true);
      await _update(task.id, DownloadTasksCompanion(totalPages: Value(pages.length)));
      final dio = await http.clientFor(
        task.sourceId,
        limiterKey: '${task.sourceId}#images',
        requestsPerSecond: ImageCacheService.imageRequestsPerSecond,
      );
      final slots = _slots.putIfAbsent(task.sourceId, () => Slots(_pagesPerSource));
      final existing = await _existingPages(dir);
      final names = List<String>.filled(pages.length, '');
      var done = 0;
      var bytes = 0;
      Future<void> fetch(int index, SourcePage original) async {
        if (token.isCancelled) throw StateError('已取消');
        final stem = (index + 1).toString().padLeft(4, '0');
        final saved = existing[stem];
        if (saved != null) {
          names[index] = p.basename(saved.path);
          // 先等到结果再累加：写成 bytes += await 会先取旧值，几页同时进行时少算。
          final length = await saved.length();
          bytes += length;
        } else {
          final page = spec.hasResolvePage ? await source.resolvePage(task.comicId, task.chapterId, original) : original;
          final response = await dio.get<List<int>>(
            page.url,
            cancelToken: token,
            options: Options(responseType: ResponseType.bytes, headers: page.headers),
          );
          final data = response.data ?? const <int>[];
          if (data.isEmpty) throw StateError('第 ${index + 1} 页是空的');
          final name = '$stem.${imageExtension(response.headers.value(Headers.contentTypeHeader), page.url)}';
          final temp = File(p.join(dir.path, '$name.part'));
          await temp.writeAsBytes(data, flush: true);
          await temp.rename(p.join(dir.path, name));
          names[index] = name;
          bytes += data.length;
        }
        done++;
        await _update(task.id, DownloadTasksCompanion(downloadedPages: Value(done), downloadedBytes: Value(bytes)));
      }

      // 出错或取消时也会等正在下的几页结束才往下走，之后重试或删目录不会和它们抢同一个文件。
      await forEachParallel(
        pages.indexed,
        _pagesPerChapter,
        (page) => slots.run(() => fetch(page.$1, page.$2)),
      );
      await File(p.join(dir.path, metaFile)).writeAsString(
        jsonEncode(<String, Object?>{
          'sourceId': task.sourceId,
          'comicId': task.comicId,
          'chapterId': task.chapterId,
          'comicKey': comicKey(task.sourceId, task.comicId),
          'comicTitle': task.comicTitle,
          'chapterName': task.chapterName,
          'pages': names,
          'bytes': bytes,
          'downloadedAt': DateTime.now().toIso8601String(),
        }),
      );
      await (db.delete(db.downloadTasks)..where((t) => t.id.equals(task.id))).go();
      await library.setDownloadState(task.id, 'downloaded');
      log.i('download', '已下载 ${task.comicTitle} ${task.chapterName}（${names.length} 页）');
    } catch (error) {
      if (token.isCancelled || (error is DioException && error.type == DioExceptionType.cancel)) {
        // 取消的任务已经被删掉；单个暂停的停在“已暂停”，全部暂停或退出的回到排队，继续时接着下。
        if (await _task(task.id) != null) {
          final state = token.cancelError?.error == _pauseOne ? DownloadState.paused : DownloadState.queued;
          await _update(task.id, DownloadTasksCompanion(state: Value(state)));
          await library.setDownloadState(task.id, DownloadState.queued);
        } else {
          // 取消时删过一次目录，那时可能还有几页正在写，这里都停下来了再删干净。
          await _deleteDir(dir);
        }
        return;
      }
      final message = switch (error) {
        DioException() => describeNetworkError(mapDioError(error)),
        StateError() => error.message,
        _ => '$error',
      };
      log.w('download', '下载失败 ${task.comicTitle} ${task.chapterName}: $message', error);
      final current = await _task(task.id);
      await _update(
        task.id,
        DownloadTasksCompanion(
          state: const Value(DownloadState.error),
          error: Value(message),
          attempts: Value((current?.attempts ?? 0) + 1),
        ),
      );
      await library.setDownloadState(task.id, DownloadState.error);
    }
  }

  /// 上次已经下好的页，按不带扩展名的文件名索引；没下完的 .part 不算。
  static Future<Map<String, File>> _existingPages(Directory dir) async {
    final found = <String, File>{};
    await for (final entity in dir.list()) {
      if (entity is File && p.extension(entity.path) != '.part') {
        found[p.basenameWithoutExtension(entity.path)] = entity;
      }
    }
    return found;
  }

  // ─────────────── 存储占用 ───────────────

  /// 已下载的漫画（按占用从大到小）。
  Future<List<DownloadedComic>> downloadedComics() async {
    final root = paths.downloads;
    if (!await root.exists()) return const <DownloadedComic>[];
    final out = <DownloadedComic>[];
    await for (final sourceDir in root.list()) {
      if (sourceDir is! Directory) continue;
      await for (final comicDir in sourceDir.list()) {
        if (comicDir is! Directory) continue;
        var bytes = 0;
        var chapters = 0;
        String? title;
        String? key;
        await for (final chapterDir in comicDir.list()) {
          if (chapterDir is! Directory) continue;
          final meta = File(p.join(chapterDir.path, metaFile));
          if (await meta.exists()) {
            chapters++;
            try {
              final json = jsonDecode(await meta.readAsString());
              if (json is Map) {
                title ??= json['comicTitle'] as String?;
                key ??= json['comicKey'] as String?;
              }
            } on FormatException {
              // 坏掉的 meta 只影响标题显示。
            }
          }
          await for (final file in chapterDir.list(recursive: true)) {
            if (file is File) bytes += await file.length();
          }
        }
        out.add(
          DownloadedComic(
            comicKey: key ?? '${p.basename(sourceDir.path)}/${p.basename(comicDir.path)}',
            title: title ?? p.basename(comicDir.path),
            chapters: chapters,
            bytes: bytes,
            directory: comicDir,
          ),
        );
      }
    }
    out.sort((a, b) => b.bytes.compareTo(a.bytes));
    return out;
  }

  /// 删除一部漫画的全部下载。
  Future<void> deleteComic(DownloadedComic comic) async {
    final chapters = await library.chapters(comic.comicKey);
    await _deleteDir(comic.directory);
    for (final chapter in chapters) {
      if (chapter.downloadState == 'downloaded') await library.setDownloadState(chapter.id, 'none');
    }
  }

  static Future<void> _deleteDir(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // 删不掉的留着，下次再试。
    }
  }

  void dispose() {
    _disposed = true;
    for (final token in _running.values) {
      token.cancel('disposed');
    }
    _running.clear();
  }
}

/// 根据 Content-Type 或网址猜图片扩展名。
String imageExtension(String? contentType, String url) {
  final type = (contentType ?? '').toLowerCase();
  if (type.contains('png')) return 'png';
  if (type.contains('webp')) return 'webp';
  if (type.contains('gif')) return 'gif';
  if (type.contains('avif')) return 'avif';
  if (type.contains('jpeg') || type.contains('jpg')) return 'jpg';
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
  for (final ext in const <String>['png', 'webp', 'gif', 'avif', 'jpeg', 'jpg']) {
    if (path.endsWith('.$ext')) return ext == 'jpeg' ? 'jpg' : ext;
  }
  return 'jpg';
}

final Provider<DownloadService> downloadServiceProvider = Provider<DownloadService>((ref) {
  final service = DownloadService(
    db: ref.watch(appDbProvider),
    library: ref.watch(libraryDaoProvider),
    paths: ref.watch(appPathsProvider),
    http: ref.watch(appHttpProvider),
    settings: ref.watch(settingsStoreProvider),
    bridge: ref.watch(systemBridgeProvider),
    log: ref.watch(loggerProvider),
    openSource: (id) async {
      await ref.read(sourcesReadyProvider.future);
      return ref.read(sourceManagerProvider).open(id);
    },
  );
  ref.onDispose(service.dispose);
  return service;
});

final StreamProvider<List<DownloadTask>> downloadQueueProvider = StreamProvider<List<DownloadTask>>(
  (ref) => ref.watch(downloadServiceProvider).watchQueue(),
);
