import '../search/title_index.dart';
import 'dart:math' as math;

import '../../core/database/daos/library_dao.dart';
import '../../core/storage/settings.dart';

/// 书架的三态筛选。
class LibraryFilter {
  const LibraryFilter({
    this.downloaded = TriState.ignore,
    this.unread = TriState.ignore,
    this.started = TriState.ignore,
    this.completed = TriState.ignore,
    this.tracked = TriState.ignore,
  });

  factory LibraryFilter.of(AppSettings settings) => LibraryFilter(
    downloaded: settings.filterDownloaded,
    unread: settings.filterUnread,
    started: settings.filterStarted,
    completed: settings.filterCompleted,
    tracked: settings.filterTracked,
  );

  final TriState downloaded;
  final TriState unread;
  final TriState started;
  final TriState completed;
  final TriState tracked;

  bool get isActive => <TriState>[downloaded, unread, started, completed, tracked].any((s) => s != TriState.ignore);

  static bool _check(TriState state, bool value) => switch (state) {
    TriState.ignore => true,
    TriState.include => value,
    TriState.exclude => !value,
  };

  bool matches(LibraryItem item) {
    final comic = item.comic;
    return _check(downloaded, comic.downloadedCount > 0) &&
        _check(unread, comic.unreadCount > 0) &&
        _check(started, comic.lastReadAt != null || comic.unreadCount < comic.totalCount) &&
        _check(completed, comic.status == 'completed') &&
        _check(tracked, item.tracked);
  }
}

/// 排序。随机排序用 [seed] 保证同一次会话里顺序稳定。
List<LibraryItem> sortLibrary(List<LibraryItem> items, LibrarySort sort, {bool ascending = true, int seed = 0}) {
  final list = <LibraryItem>[...items];
  if (sort == LibrarySort.random) {
    list.sort((a, b) => a.comic.id.compareTo(b.comic.id));
    list.shuffle(math.Random(seed));
    return list;
  }
  int byDate(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return -1;
    if (b == null) return 1;
    return a.compareTo(b);
  }

  int byTitle(LibraryItem a, LibraryItem b) => a.comic.title.toLowerCase().compareTo(b.comic.title.toLowerCase());

  int compare(LibraryItem a, LibraryItem b) {
    final x = a.comic;
    final y = b.comic;
    return switch (sort) {
      LibrarySort.title => byTitle(a, b),
      LibrarySort.totalCount => x.totalCount.compareTo(y.totalCount),
      LibrarySort.lastRead => byDate(x.lastReadAt, y.lastReadAt),
      LibrarySort.lastUpdated => byDate(x.lastUpdatedAt, y.lastUpdatedAt),
      LibrarySort.unreadCount => x.unreadCount.compareTo(y.unreadCount),
      LibrarySort.latestChapter => byDate(x.latestChapterAt, y.latestChapterAt),
      LibrarySort.fetchDate => byDate(x.lastFetchedAt, y.lastFetchedAt),
      LibrarySort.dateAdded => x.dateAdded.compareTo(y.dateAdded),
      LibrarySort.trackerScore => (a.trackScore ?? -1).compareTo(b.trackScore ?? -1),
      LibrarySort.random => 0,
    };
  }

  list.sort((a, b) {
    final result = ascending ? compare(a, b) : compare(b, a);
    // 相同时按标题排，保证顺序稳定。
    return result != 0 ? result : byTitle(a, b);
  });
  return list;
}

/// 书架某个页签里显示的漫画：[collectionId] 为 null 表示“默认”（不在任何收藏夹里的），
/// [allCollections] 为 false（没有收藏夹或关了页签）时显示全部。
List<LibraryItem> libraryView(
  List<LibraryItem> items, {
  required LibraryFilter filter,
  required LibrarySort sort,
  required bool ascending,
  int? collectionId,
  bool allCollections = false,
  String query = '',
  int seed = 0,
}) {
  final needle = query.trim().toLowerCase();
  final selected = <LibraryItem>[
    for (final item in items)
      if ((allCollections ||
              (collectionId == null ? item.collectionIds.isEmpty : item.collectionIds.contains(collectionId))) &&
          filter.matches(item) &&
          (needle.isEmpty ||
              matchesTitle(item.comic.title, needle) ||
              (item.comic.author?.toLowerCase().contains(needle) ?? false)))
        item,
  ];
  return sortLibrary(selected, sort, ascending: ascending, seed: seed);
}

String librarySortLabel(LibrarySort sort) => switch (sort) {
  LibrarySort.title => '标题',
  LibrarySort.totalCount => '总章节数',
  LibrarySort.lastRead => '最后阅读',
  LibrarySort.lastUpdated => '最后更新',
  LibrarySort.unreadCount => '未读数',
  LibrarySort.latestChapter => '最新章节',
  LibrarySort.fetchDate => '拉取时间',
  LibrarySort.dateAdded => '加入时间',
  LibrarySort.trackerScore => '追踪评分',
  LibrarySort.random => '随机',
};

String displayModeLabel(LibraryDisplayMode mode) => switch (mode) {
  LibraryDisplayMode.compactGrid => '紧凑网格',
  LibraryDisplayMode.comfortableGrid => '舒适网格',
  LibraryDisplayMode.coverOnlyGrid => '仅封面',
  LibraryDisplayMode.list => '列表',
};
