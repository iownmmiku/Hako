import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/database/daos/library_dao.dart';
import 'package:hako/core/storage/settings.dart';
import 'package:hako/features/comic/chapter_logic.dart';
import 'package:hako/features/library/library_logic.dart';
import 'package:hako/features/tracking/tracking_service.dart';

import '../support/rows.dart';

void main() {
  final a = itemOf(
    comicRow('a', title: 'Alpha', totalCount: 10, unreadCount: 0, downloadedCount: 3, status: 'completed',
        lastReadAt: DateTime.utc(2026, 3), dateAdded: DateTime.utc(2026, 1)),
    collections: <int>{1},
    score: 8,
    tracked: true,
  );
  final b = itemOf(
    comicRow('b', title: 'beta', totalCount: 30, unreadCount: 5, lastUpdatedAt: DateTime.utc(2026, 5),
        dateAdded: DateTime.utc(2026, 2), author: '作者乙'),
  );
  final c = itemOf(
    comicRow('c', title: 'Gamma', totalCount: 20, unreadCount: 20, dateAdded: DateTime.utc(2026, 3)),
    collections: <int>{2},
    score: 6,
  );
  final items = <LibraryItem>[a, b, c];

  List<String> ids(List<LibraryItem> list) => <String>[for (final item in list) item.comic.comicId];

  group('书架排序', () {
    test('标题忽略大小写，降序反过来', () {
      expect(ids(sortLibrary(items, LibrarySort.title)), <String>['a', 'b', 'c']);
      expect(ids(sortLibrary(items, LibrarySort.title, ascending: false)), <String>['c', 'b', 'a']);
    });

    test('按数字和日期排，没有日期的排在最前（升序）', () {
      expect(ids(sortLibrary(items, LibrarySort.totalCount)), <String>['a', 'c', 'b']);
      expect(ids(sortLibrary(items, LibrarySort.unreadCount, ascending: false)), <String>['c', 'b', 'a']);
      expect(ids(sortLibrary(items, LibrarySort.lastRead)), <String>['b', 'c', 'a']);
      expect(ids(sortLibrary(items, LibrarySort.lastUpdated, ascending: false)), <String>['b', 'a', 'c']);
      expect(ids(sortLibrary(items, LibrarySort.dateAdded, ascending: false)), <String>['c', 'b', 'a']);
      expect(ids(sortLibrary(items, LibrarySort.trackerScore, ascending: false)), <String>['a', 'c', 'b']);
    });

    test('随机排序同一个种子结果相同', () {
      final first = ids(sortLibrary(items, LibrarySort.random, seed: 42));
      expect(ids(sortLibrary(items.reversed.toList(), LibrarySort.random, seed: 42)), first);
      expect(first.toSet(), <String>{'a', 'b', 'c'});
    });
  });

  group('书架筛选', () {
    test('三态：只看与排除', () {
      expect(ids(items.where(const LibraryFilter(unread: TriState.include).matches).toList()), <String>['b', 'c']);
      expect(ids(items.where(const LibraryFilter(unread: TriState.exclude).matches).toList()), <String>['a']);
      expect(ids(items.where(const LibraryFilter(downloaded: TriState.include).matches).toList()), <String>['a']);
      expect(ids(items.where(const LibraryFilter(completed: TriState.exclude).matches).toList()), <String>['b', 'c']);
      expect(ids(items.where(const LibraryFilter(tracked: TriState.include).matches).toList()), <String>['a']);
      // 已开始：读过或者不是全部未读。
      expect(ids(items.where(const LibraryFilter(started: TriState.include).matches).toList()), <String>['a', 'b']);
      expect(const LibraryFilter().isActive, isFalse);
      expect(const LibraryFilter(started: TriState.exclude).isActive, isTrue);
    });

    test('收藏夹页签、搜索和筛选组合', () {
      List<String> view({int? collection, bool all = false, String query = '', LibraryFilter filter = const LibraryFilter()}) =>
          ids(libraryView(items, filter: filter, sort: LibrarySort.title, ascending: true, collectionId: collection, allCollections: all, query: query));
      expect(view(), <String>['b'], reason: '默认页签只放不在任何收藏夹里的');
      expect(view(collection: 1), <String>['a']);
      expect(view(all: true), <String>['a', 'b', 'c']);
      expect(view(all: true, query: 'MM'), <String>['c']);
      expect(view(all: true, query: '作者乙'), <String>['b']);
      expect(view(all: true, filter: const LibraryFilter(unread: TriState.include)), <String>['b', 'c']);
    });
  });

  group('章节', () {
    final chapters = <Chapter>[
      chapterRow('1', position: 0, number: 1, readAt: DateTime.utc(2026), language: 'zh', scanlator: 'A'),
      chapterRow('2', position: 1, number: 2, lastPageRead: 4, bookmarked: true, language: 'zh', scanlator: 'B'),
      chapterRow('3', position: 2, number: 3, downloadState: 'downloaded', language: 'en'),
    ];
    List<String> cids(List<Chapter> list) => <String>[for (final c in list) c.chapterId];

    test('默认最新的在上，筛选条件叠加', () {
      expect(cids(const ChapterFilter().apply(chapters)), <String>['3', '2', '1']);
      expect(cids(const ChapterFilter(descending: false, unreadOnly: true).apply(chapters)), <String>['2', '3']);
      expect(cids(const ChapterFilter(downloadedOnly: true).apply(chapters)), <String>['3']);
      expect(cids(const ChapterFilter(bookmarkedOnly: true).apply(chapters)), <String>['2']);
      expect(cids(const ChapterFilter(language: 'zh', scanlator: 'A').apply(chapters)), <String>['1']);
      expect(languagesOf(chapters), <String>{'zh', 'en'});
      expect(scanlatorsOf(chapters), <String>{'A', 'B'});
    });

    test('继续阅读：上次那话没读完接着读，读完了往后找，全读完回第一话', () {
      final comic = comicRow('c1', lastReadChapterId: 'fake/c1/2');
      expect(continueTarget(comic, chapters)?.chapter.chapterId, '2');
      expect(continueTarget(comic, chapters)?.page, 4);
      final afterFirst = comicRow('c1', lastReadChapterId: 'fake/c1/1');
      expect(continueTarget(afterFirst, chapters)?.chapter.chapterId, '2');
      expect(continueTarget(null, chapters)?.chapter.chapterId, '2');
      final allRead = <Chapter>[for (final c in chapters) c.copyWith(readAt: Value(DateTime.utc(2026)))];
      expect(continueTarget(null, allRead)?.chapter.chapterId, '1');
      expect(continueTarget(null, allRead)?.page, 0);
      expect(continueTarget(null, const <Chapter>[]), isNull);
      expect(hasStarted(null, chapters), isTrue);
      expect(hasStarted(null, <Chapter>[chapterRow('9')]), isFalse);
    });

    test('追踪进度：读过的最大话号，没有话号时按读过的数量', () {
      expect(localProgress(chapters), 1);
      expect(
        localProgress(<Chapter>[
          chapterRow('1', number: 1, readAt: DateTime.utc(2026)),
          chapterRow('2', number: 12.5, readAt: DateTime.utc(2026)),
          chapterRow('3', number: 13),
        ]),
        12,
      );
      expect(
        localProgress(<Chapter>[
          chapterRow('x', readAt: DateTime.utc(2026)),
          chapterRow('y', readAt: DateTime.utc(2026)),
          chapterRow('z'),
        ]),
        2,
      );
    });
  });
}
