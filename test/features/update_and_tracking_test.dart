import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/source/api/manga_source.dart';
import 'package:hako/source/api/models.dart';
import 'package:hako/source/api/source_spec.dart';
import 'package:hako/features/tracking/tracking_service.dart';
import 'package:hako/features/updates/update_service.dart';

import '../support/fake_source.dart';
import '../support/harness.dart';

/// 三部作品的假源，每次拉详情都要等 [ready]，并记下同时在查几部。
class _TimedSource extends FakeSource {
  _TimedSource(String id, this.ready)
    : super(
        id: id,
        details: <String, SourceComicDetails>{for (final c in <String>['c1', 'c2', 'c3']) c: sampleDetails(c, chapters: 2)},
      );

  final Future<void> ready;
  int _running = 0;
  int peak = 0;

  @override
  Future<SourceComicDetails> loadInfo(String comicId) async {
    if (++_running > peak) peak = _running;
    await ready;
    _running--;
    return super.loadInfo(comicId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() async => h.dispose());

  group('检查更新', () {
    late FakeSource source;
    late UpdateChecker checker;
    final now = DateTime.utc(2026, 12, 12, 8);

    setUp(() async {
      source = FakeSource(
        details: <String, SourceComicDetails>{
          'c1': sampleDetails('c1', chapters: 2),
          'c2': sampleDetails('c2', chapters: 1, title: '第二部'),
        },
      );
      checker = UpdateChecker(
        library: h.library,
        activity: h.activity,
        kv: h.db.sourceKvDao,
        log: h.log,
        openSource: (_) async => source,
        isSourceUsable: (id) async => id == 'fake',
      );
      await h.library.saveDetails('fake', source.details['c1']!, favorite: true);
      await h.library.saveDetails('fake', source.details['c2']!, favorite: true);
      await h.library.saveDetails('off', sampleDetails('x'), favorite: true);
      // 不在书架上的漫画不检查。
      await h.library.saveDetails('fake', sampleDetails('c3'), favorite: false);
    });

    test('新章节写进更新列表，记下检查时间，停用的源跳过', () async {
      source.details['c1'] = sampleDetails('c1', chapters: 4);
      final progress = <UpdateStatus>[];
      final result = await checker.run(now: now, onProgress: progress.add);

      expect(result.total, 2);
      expect(result.newChapters, 2);
      expect(result.errors, isEmpty);
      expect(result.running, isFalse);
      expect(progress.first.running, isTrue);
      expect(source.calls.where((c) => c.startsWith('loadInfo')), <String>['loadInfo:c1', 'loadInfo:c2']);

      final updates = await h.activity.watchUpdates().first;
      expect(updates.map((u) => u.chapterName), unorderedEquals(<String>['第 3 话', '第 4 话']));
      expect(updates.every((u) => !u.seen && u.comicTitle == '测试漫画'), isTrue);
      expect((await h.library.comic('fake/c1'))!.lastUpdatedAt, isNotNull);
      expect(await checker.lastCheck(), now);
      expect(await checker.isDue(const Duration(hours: 6), now: now.add(const Duration(hours: 5))), isFalse);
      expect(await checker.isDue(const Duration(hours: 6), now: now.add(const Duration(hours: 6))), isTrue);
    });

    test('一部失败不影响其他，只查指定的几部', () async {
      source.details.remove('c2');
      source.details['c1'] = sampleDetails('c1', chapters: 3);
      final result = await checker.run(now: now);
      expect(result.newChapters, 1);
      expect(result.errors.single, startsWith('第二部'));

      source.calls.clear();
      await checker.run(keys: <String>['fake/c1'], now: now);
      expect(source.calls.where((c) => c.startsWith('loadInfo')), <String>['loadInfo:c1']);
    });
  });

  test('检查更新：几个源同时查，同一个源一部接一部，慢的源不拖住别的源', () async {
    final slow = Completer<void>();
    final sources = <String, _TimedSource>{
      for (final id in <String>['a', 'b', 'c', 'd', 'e'])
        id: _TimedSource(id, id == 'a' ? slow.future : Future<void>.delayed(Duration.zero)),
    };
    for (final source in sources.values) {
      for (final details in source.details.values) {
        await h.library.saveDetails(source.id, details, favorite: true);
      }
      source.details['c1'] = sampleDetails('c1', chapters: 3);
    }
    final progress = <UpdateStatus>[];
    final checker = UpdateChecker(
      library: h.library,
      activity: h.activity,
      kv: h.db.sourceKvDao,
      log: h.log,
      openSource: (id) async => sources[id]!,
      isSourceUsable: (_) async => true,
    );
    final running = checker.run(onProgress: progress.add);
    // 源 a 一直不返回，其他四个源也能全部查完。
    await waitFor(() => progress.isNotEmpty && progress.last.done == 12);
    slow.complete();
    final result = await running;
    expect(result.total, 15);
    expect(result.newChapters, 5);
    expect(result.errors, isEmpty);
    expect(sources.values.map((source) => source.peak), everyElement(1));
    final done = progress.map((status) => status.done).toList();
    expect(done, orderedEquals(done.toList()..sort()));
    expect(progress.last.done, 15);
    expect(progress.last.running, isFalse);
    expect((await h.activity.watchUpdates().first).length, 5);
  });

  group('追踪', () {
    late FakeSource tracker;
    late TrackingService service;
    const statuses = <TrackStatusSpec>[
      TrackStatusSpec(1, '想读'),
      TrackStatusSpec(2, '读过'),
      TrackStatusSpec(3, '在读'),
    ];

    setUp(() async {
      tracker = FakeSource(
        id: 'bgm',
        capabilities: const <String>['tracking'],
        trackStatuses: statuses,
        comics: const <SourceComic>[SourceComic(id: '42', title: '测试漫画 远端')],
      );
      service = TrackingService(
        tracks: h.tracks,
        library: h.library,
        settings: h.settings,
        log: h.log,
        openSource: (_) async => tracker,
      );
      await h.library.saveDetails('fake', sampleDetails('c1', chapters: 5), favorite: true);
    });

    test('按文字认出“在读”“读过”', () {
      expect(readingStatusOf(statuses), 3);
      expect(completedStatusOf(statuses), 2);
      expect(readingStatusOf(const <TrackStatusSpec>[TrackStatusSpec(9, 'Reading')]), 9);
      expect(readingStatusOf(const <TrackStatusSpec>[]), isNull);
    });

    test('绑定时本地读得更多就把进度推上去，并设为在读', () async {
      await h.library.markRead(<String>['fake/c1/c1', 'fake/c1/c2'], true);
      final candidate = (await service.search('bgm', '测试漫画')).single;
      final item = await service.bind('fake/c1', 'bgm', candidate);
      expect(item.remoteTitle, '测试漫画 远端');
      expect(item.progress, 2);
      expect(item.status, 3);
      expect(tracker.remoteTracks['42']!.progress, 2);
      expect(tracker.remoteTracks['42']!.status, 3);
    });

    test('绑定时远端进度更多就用远端的', () async {
      tracker.remoteTracks['42'] = const RemoteTrackState(status: 1, progress: 4, score: 7);
      final item = await service.bind('fake/c1', 'bgm', const TrackCandidate(id: '42', title: '远端'));
      expect(item.progress, 4);
      expect(item.status, 1);
      expect(item.score, 7);
      expect(tracker.calls.where((c) => c.startsWith('trackPush')), isEmpty);
    });

    test('读完一话后自动同步；全部读完且已完结时设为读过；关掉开关就不推', () async {
      final item = await service.bind('fake/c1', 'bgm', const TrackCandidate(id: '42', title: '远端'));
      expect(item.progress, 0);

      await h.library.markRead(<String>['fake/c1/c1'], true);
      await service.syncAfterRead('fake/c1');
      expect(tracker.remoteTracks['42']!.progress, 1);
      expect(tracker.remoteTracks['42']!.status, 3);

      await h.settings.update((s) => s.copyWith(autoSyncTracking: false));
      await h.library.markRead(<String>['fake/c1/c2'], true);
      await service.syncAfterRead('fake/c1');
      expect(tracker.remoteTracks['42']!.progress, 1);

      await h.settings.update((s) => s.copyWith(autoSyncTracking: true));
      final completed = sampleDetails('c1', chapters: 5);
      await h.library.saveDetails(
        'fake',
        SourceComicDetails(id: 'c1', title: completed.title, status: 'completed', chapters: completed.chapters),
      );
      await h.library.markComicRead('fake/c1', true);
      await service.syncAfterRead('fake/c1');
      expect(tracker.remoteTracks['42']!.progress, 5);
      expect(tracker.remoteTracks['42']!.status, 2);
      final stored = (await h.tracks.find('fake/c1', 'bgm'))!;
      expect(stored.progress, 5);
      expect(stored.lastSyncedAt, isNotNull);
    });

    test('拉取远端覆盖本地，手动改评分推送', () async {
      final item = await service.bind('fake/c1', 'bgm', const TrackCandidate(id: '42', title: '远端'));
      tracker.remoteTracks['42'] = const RemoteTrackState(status: 2, progress: 9, score: 6);
      final pulled = await service.pull(item);
      expect(pulled.progress, 9);
      expect(pulled.status, 2);
      final scored = await service.update(pulled, score: 10);
      expect(scored.score, 10);
      expect(tracker.remoteTracks['42']!.score, 10);
      expect(tracker.remoteTracks['42']!.progress, 9);
    });
  });
}
