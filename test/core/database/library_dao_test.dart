import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/core/database/app_db.dart';
import 'package:mangaflow/core/database/daos/activity_dao.dart';
import 'package:mangaflow/core/database/daos/library_dao.dart';
import 'package:mangaflow/core/database/daos/track_dao.dart';
import 'package:mangaflow/source/api/models.dart';

import '../../support/fake_source.dart';

void main() {
  late AppDb db;
  late LibraryDao library;
  late ActivityDao activity;
  late TrackDao tracks;
  final t0 = DateTime(2026, 3, 1, 12);

  setUp(() {
    db = AppDb.inMemory();
    library = LibraryDao(db);
    activity = ActivityDao(db);
    tracks = TrackDao(db);
  });

  tearDown(() => db.close());

  group('LibraryDao', () {
    test('第一次保存：建档、章节入库、计数和语言', () async {
      final result = await library.saveDetails('demo', sampleDetails('a', chapters: 3), now: t0);
      expect(result.isFirstSync, isTrue);
      expect(result.newChapters, hasLength(3));
      final comic = result.comic;
      expect(comic.id, 'demo/a');
      expect(comic.favorite, isFalse);
      expect(comic.totalCount, 3);
      expect(comic.unreadCount, 3);
      expect(comic.language, 'zh');
      expect(comic.latestChapterAt!.toUtc(), DateTime.utc(2026, 1, 3));
      expect(comic.tags, <String>['冒险', '奇幻']);
      expect(comic.author, '作者甲');
      final chapters = await library.chapters('demo/a');
      expect(chapters.map((c) => c.id), <String>['demo/a/c1', 'demo/a/c2', 'demo/a/c3']);
      expect(chapters.first.fetchedAt, t0);
    });

    test('再次同步：只报新增章节，已读状态保留，源上消失的删掉（已下载的保留）', () async {
      await library.saveDetails('demo', sampleDetails('a', chapters: 3), favorite: true, now: t0);
      await library.markRead(<String>['demo/a/c1'], true, now: t0);
      await library.setDownloadState('demo/a/c2', 'downloaded');

      // 源上 c2、c3 没了，多了 c4、c5。
      final details = sampleDetails('a', chapters: 5);
      final next = SourceComicDetails(
        id: details.id,
        title: '改过的标题',
        readable: true,
        chapters: <SourceChapter>[details.chapters[0], details.chapters[3], details.chapters[4]],
      );
      final result = await library.saveDetails('demo', next, now: t0.add(const Duration(days: 1)));
      expect(result.isFirstSync, isFalse);
      expect(result.newChapters.map((c) => c.chapterId), <String>['c4', 'c5']);
      expect(result.comic.title, '改过的标题');
      expect(result.comic.favorite, isTrue, reason: '没传 favorite 时保持原样');

      final ids = (await library.chapters('demo/a')).map((c) => c.chapterId).toSet();
      expect(ids, <String>{'c1', 'c2', 'c4', 'c5'});
      expect((await library.chapter('demo/a/c1'))!.readAt, isNotNull);
      final comic = (await library.comic('demo/a'))!;
      expect(comic.totalCount, 4);
      expect(comic.unreadCount, 3);
      expect(comic.downloadedCount, 1);
    });

    test('不可阅读的详情不动章节', () async {
      final result = await library.saveDetails('cat', sampleDetails('x', readable: false), now: t0);
      expect(result.newChapters, isEmpty);
      expect(await library.chapters('cat/x'), isEmpty);
    });

    test('书架只含收藏，带收藏夹和追踪评分；取消收藏时退出收藏夹', () async {
      await library.saveDetails('demo', sampleDetails('a'), favorite: true, now: t0);
      await library.saveDetails('demo', sampleDetails('b'), now: t0);
      final shelf = await library.createCollection('  在追  ', now: t0);
      await library.setComicCollections(<String>['demo/a'], <int>{shelf});
      await tracks.bind(comicKey: 'demo/a', trackerId: 'bangumi', remoteId: '1', remoteTitle: 'A', score: 8, now: t0);

      final items = await library.watchLibrary().first;
      expect(items.map((it) => it.comic.id), <String>['demo/a']);
      expect(items.single.collectionIds, <int>{shelf});
      expect(items.single.trackScore, 8);
      expect((await library.collections()).single.name, '在追');

      await library.removeFromLibrary(<String>['demo/a']);
      expect(await library.watchLibrary().first, isEmpty);
      expect(await library.collectionsOf('demo/a'), isEmpty);
      expect(await library.comic('demo/a'), isNotNull, reason: '记录保留，阅读历史还用得到');
    });

    test('收藏夹：新建排在最后、重排、删除', () async {
      final a = await library.createCollection('A', now: t0);
      final b = await library.createCollection('B', now: t0);
      final c = await library.createCollection('C', now: t0);
      expect((await library.collections()).map((x) => x.id), <int>[a, b, c]);
      await library.reorderCollections(<int>[c, a, b]);
      expect((await library.collections()).map((x) => x.id), <int>[c, a, b]);
      await library.renameCollection(a, 'A2');
      await library.setCollectionSort(a, 'title', true);
      final renamed = (await library.collections()).firstWhere((x) => x.id == a);
      expect(renamed.name, 'A2');
      expect(renamed.sortType, 'title');
      expect(renamed.sortAscending, isTrue);
      await library.deleteCollection(b);
      expect((await library.collections()).map((x) => x.id), <int>[c, a]);
    });

    test('阅读进度、标记已读和阅读器偏好', () async {
      await library.saveDetails('demo', sampleDetails('a', chapters: 2), now: t0);
      await library.saveProgress(comicKey: 'demo/a', chapterId: 'demo/a/c2', chapterName: '第 2 话', page: 7, now: t0);
      var comic = (await library.comic('demo/a'))!;
      expect(comic.lastReadChapterId, 'demo/a/c2');
      expect(comic.lastReadPage, 7);
      expect((await library.chapter('demo/a/c2'))!.lastPageRead, 7);

      await library.markComicRead('demo/a', true);
      comic = (await library.comic('demo/a'))!;
      expect(comic.unreadCount, 0);
      expect((await library.chapter('demo/a/c2'))!.lastPageRead, 0);
      await library.markRead(<String>['demo/a/c1'], false);
      expect((await library.comic('demo/a'))!.unreadCount, 1);

      await library.setReaderPrefs('demo/a', readingMode: 'webtoon', orientation: null);
      expect((await library.comic('demo/a'))!.readingMode, 'webtoon');
    });
  });

  group('ActivityDao', () {
    test('阅读历史每部漫画一条，最新的在前', () async {
      Future<void> read(String key, int minutes, int page) => activity.recordHistory(
        comicKey: key,
        sourceId: 'demo',
        title: key,
        chapterId: '$key/c1',
        chapterName: '第 1 话',
        page: page,
        pageCount: 20,
        now: t0.add(Duration(minutes: minutes)),
      );
      await read('demo/a', 0, 1);
      await read('demo/b', 1, 1);
      await read('demo/a', 2, 5);
      final list = await activity.watchHistory().first;
      expect(list.map((h) => h.comicId), <String>['demo/a', 'demo/b']);
      expect(list.first.page, 5);
      await activity.removeHistory('demo/a');
      expect((await activity.watchHistory().first).map((h) => h.comicId), <String>['demo/b']);
      await activity.clearHistory();
      expect(await activity.watchHistory().first, isEmpty);
    });

    test('更新列表和未读计数', () async {
      UpdateEntriesCompanion entry(String id, int minutes) => UpdateEntriesCompanion.insert(
        chapterId: id,
        comicId: 'demo/a',
        comicTitle: 'A',
        chapterName: id,
        fetchedAt: t0.add(Duration(minutes: minutes)),
      );
      await activity.addUpdates(<UpdateEntriesCompanion>[entry('demo/a/c1', 0), entry('demo/a/c2', 1)]);
      expect((await activity.watchUpdates().first).map((u) => u.chapterId), <String>['demo/a/c2', 'demo/a/c1']);
      expect(await activity.watchUnseenUpdateCount().first, 2);
      await activity.markUpdatesSeen();
      expect(await activity.watchUnseenUpdateCount().first, 0);
      // 同一章节再报一次只是覆盖。
      await activity.addUpdates(<UpdateEntriesCompanion>[entry('demo/a/c2', 5).copyWith(seen: const Value(false))]);
      expect(await activity.watchUpdates().first, hasLength(2));
      expect(await activity.watchUnseenUpdateCount().first, 1);
    });

    test('搜索历史去重、去空白、只留 30 条', () async {
      await activity.addSearch('  ', now: t0);
      await activity.addSearch(' 海贼王 ', now: t0);
      await activity.addSearch('火影', now: t0.add(const Duration(seconds: 1)));
      await activity.addSearch('海贼王', now: t0.add(const Duration(seconds: 2)));
      expect(await activity.watchSearchHistory().first, <String>['海贼王', '火影']);
      for (var i = 0; i < 40; i++) {
        await activity.addSearch('q$i', now: t0.add(Duration(minutes: i + 1)));
      }
      final list = await activity.watchSearchHistory().first;
      expect(list, hasLength(ActivityDao.maxSearchHistory));
      expect(list.first, 'q39');
      await activity.removeSearch('q39');
      expect((await activity.watchSearchHistory().first).first, 'q38');
      await activity.clearSearchHistory();
      expect(await activity.watchSearchHistory().first, isEmpty);
    });
  });

  group('TrackDao', () {
    test('同一追踪源换绑会替换旧条目；状态更新；解绑', () async {
      final first = await tracks.bind(comicKey: 'demo/a', trackerId: 'bangumi', remoteId: '1', remoteTitle: '旧', now: t0);
      final second = await tracks.bind(
        comicKey: 'demo/a',
        trackerId: 'bangumi',
        remoteId: '2',
        remoteTitle: '新',
        remoteTotal: 100,
        now: t0,
      );
      expect(second.id, isNot(first.id));
      expect(await tracks.forComic('demo/a'), hasLength(1));
      expect((await tracks.find('demo/a', 'bangumi'))!.remoteId, '2');

      await tracks.updateState(second.id, status: 3, progress: 12, score: 9, syncedAt: t0);
      final updated = (await tracks.find('demo/a', 'bangumi'))!;
      expect(updated.status, 3);
      expect(updated.progress, 12);
      expect(updated.score, 9);
      expect(updated.lastSyncedAt, t0);
      expect(updated.remoteTotal, 100);

      await tracks.unbind(second.id);
      expect(await tracks.forComic('demo/a'), isEmpty);
    });
  });
}
