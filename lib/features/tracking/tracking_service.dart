import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../core/database/daos/library_dao.dart';
import '../../core/database/daos/track_dao.dart';
import '../../core/log/logger.dart';
import '../../core/storage/settings_store.dart';
import '../../source/api/manga_source.dart';
import '../../source/api/source_spec.dart';
import '../../source/loader/manifest.dart';
import '../../source/providers.dart';

/// 一个可用的追踪源（提供 tracking 区块的内容源，例如 Bangumi）。
class TrackerInfo {
  const TrackerInfo({required this.manifest, required this.statuses, required this.loggedIn});

  final SourceManifest manifest;
  final List<TrackStatusSpec> statuses;
  final bool loggedIn;

  String get id => manifest.id;
  String get name => manifest.name;

  String statusText(int value) => statuses.where((s) => s.value == value).firstOrNull?.text ?? '未设置';
}

/// 按状态的文字猜它的含义（追踪源各自编号，只有文字可以对照）。
int? findStatus(List<TrackStatusSpec> statuses, List<String> words) {
  for (final status in statuses) {
    final text = status.text.toLowerCase();
    if (words.any(text.contains)) return status.value;
  }
  return null;
}

int? readingStatusOf(List<TrackStatusSpec> statuses) => findStatus(statuses, const <String>['在读', 'reading', 'watching']);
int? completedStatusOf(List<TrackStatusSpec> statuses) => findStatus(statuses, const <String>['读过', 'completed', '看过']);

/// 本地读到第几话：读过的章节里最大的话号；章节没有话号时按读过的数量算。
int localProgress(List<Chapter> chapters) {
  var best = 0.0;
  var count = 0;
  var numbered = true;
  for (final chapter in chapters) {
    if (chapter.readAt == null) continue;
    count++;
    final number = chapter.number;
    if (number == null) {
      numbered = false;
    } else if (number > best) {
      best = number;
    }
  }
  return numbered ? best.floor() : count;
}

/// 追踪：搜索绑定、推送状态、拉取远端、读完一话后自动同步。
class TrackingService {
  TrackingService({
    required this.tracks,
    required this.library,
    required this.settings,
    required this.log,
    required this.openSource,
  });

  final TrackDao tracks;
  final LibraryDao library;
  final SettingsStore settings;
  final Logger log;
  final Future<MangaSource> Function(String id) openSource;

  Future<List<TrackCandidate>> search(String trackerId, String keyword) async {
    return (await openSource(trackerId)).trackSearch(keyword);
  }

  /// 绑定一个远端条目：先拉远端状态；本地读得更多时把本地进度推上去。
  Future<TrackItem> bind(String comicKey, String trackerId, TrackCandidate candidate, {String? remoteUrl}) async {
    final source = await openSource(trackerId);
    final spec = await source.spec();
    final remote = await source.trackPull(candidate.id);
    final local = localProgress(await library.chapters(comicKey));
    final reading = readingStatusOf(spec.trackStatuses ?? const <TrackStatusSpec>[]);
    final item = await tracks.bind(
      comicKey: comicKey,
      trackerId: trackerId,
      remoteId: candidate.id,
      remoteTitle: candidate.title,
      remoteCover: candidate.cover,
      remoteUrl: remoteUrl,
      status: remote?.status ?? (local > 0 ? reading ?? 0 : 0),
      progress: remote?.progress.toDouble() ?? 0,
      score: remote == null || remote.score == 0 ? null : remote.score,
    );
    if (local > (remote?.progress ?? 0)) {
      return update(item, progress: local.toDouble(), status: remote == null || remote.status == 0 ? reading : null);
    }
    return item;
  }

  /// 改状态、进度或评分，并推送到远端。
  Future<TrackItem> update(TrackItem item, {int? status, double? progress, int? score}) async {
    final next = RemoteTrackState(
      status: status ?? item.status,
      progress: (progress ?? item.progress).floor(),
      score: score ?? item.score ?? 0,
    );
    final source = await openSource(item.trackerId);
    await source.trackPush(item.remoteId, next);
    await tracks.updateState(item.id, status: status, progress: progress, score: score, syncedAt: DateTime.now());
    return (await tracks.find(item.comicId!, item.trackerId))!;
  }

  /// 用远端的状态覆盖本地记录。
  Future<TrackItem> pull(TrackItem item) async {
    final remote = await (await openSource(item.trackerId)).trackPull(item.remoteId);
    if (remote != null) {
      await tracks.updateState(
        item.id,
        status: remote.status,
        progress: remote.progress.toDouble(),
        score: remote.score,
        syncedAt: DateTime.now(),
      );
    }
    return (await tracks.find(item.comicId!, item.trackerId))!;
  }

  /// 读完一话后：本地进度超过追踪记录时自动推送（全局开关和每个条目的开关都要开着）。
  Future<void> syncAfterRead(String comicKey) async {
    if (!settings.value.autoSyncTracking) return;
    final items = await tracks.forComic(comicKey);
    if (items.isEmpty) return;
    final chapters = await library.chapters(comicKey);
    final progress = localProgress(chapters);
    final comic = await library.comic(comicKey);
    for (final item in items) {
      if (!item.autoSync || progress <= item.progress) continue;
      try {
        final spec = await (await openSource(item.trackerId)).spec();
        final statuses = spec.trackStatuses ?? const <TrackStatusSpec>[];
        final completed = completedStatusOf(statuses);
        final reading = readingStatusOf(statuses);
        final allRead = chapters.isNotEmpty && chapters.every((c) => c.readAt != null);
        int? status;
        if (allRead && comic?.status == 'completed' && completed != null) {
          status = completed;
        } else if (item.status != reading && item.status != completed && reading != null) {
          status = reading;
        }
        await update(item, progress: progress.toDouble(), status: status);
        log.i('tracking', '已同步 ${item.remoteTitle} 到第 $progress 话');
      } catch (error) {
        log.w('tracking', '自动同步 ${item.remoteTitle} 失败', error);
      }
    }
  }
}

final Provider<TrackingService> trackingServiceProvider = Provider<TrackingService>((ref) {
  return TrackingService(
    tracks: ref.watch(trackDaoProvider),
    library: ref.watch(libraryDaoProvider),
    settings: ref.watch(settingsStoreProvider),
    log: ref.watch(loggerProvider),
    openSource: (id) async {
      await ref.read(sourcesReadyProvider.future);
      return ref.read(sourceManagerProvider).open(id);
    },
  );
});

/// 启用的源里能做追踪的那些，带登录状态。
final FutureProvider<List<TrackerInfo>> trackersProvider = FutureProvider<List<TrackerInfo>>((ref) async {
  final rows = await ref.watch(installedSourcesProvider.future);
  final out = <TrackerInfo>[];
  for (final row in rows) {
    final manifest = row.enabled ? manifestOf(row) : null;
    if (manifest == null || !manifest.canTrack) continue;
    try {
      final source = await ref.watch(mangaSourceProvider(manifest.id).future);
      final spec = await source.spec();
      if (!spec.canTrack) continue;
      out.add(TrackerInfo(manifest: manifest, statuses: spec.trackStatuses!, loggedIn: await source.account() != null));
    } catch (_) {
      // 加载失败的源不列出来。
    }
  }
  return out;
});

final StreamProviderFamily<List<TrackItem>, String> comicTracksProvider = StreamProvider.family<List<TrackItem>, String>(
  (ref, key) => ref.watch(trackDaoProvider).watchForComic(key),
);
