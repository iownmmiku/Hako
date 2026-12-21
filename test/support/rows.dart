import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/database/daos/library_dao.dart';

/// 测试用的书架行和章节行，只填关心的字段。
LibraryComic comicRow(
  String comicId, {
  String sourceId = 'fake',
  String? title,
  String status = 'ongoing',
  DateTime? dateAdded,
  DateTime? lastReadAt,
  DateTime? lastUpdatedAt,
  DateTime? latestChapterAt,
  DateTime? lastFetchedAt,
  String? lastReadChapterId,
  String? author,
  int totalCount = 0,
  int unreadCount = 0,
  int downloadedCount = 0,
}) {
  return LibraryComic(
    id: '$sourceId/$comicId',
    sourceId: sourceId,
    comicId: comicId,
    title: title ?? comicId,
    author: author,
    status: status,
    tags: const <String>[],
    isNsfw: false,
    favorite: true,
    dateAdded: dateAdded ?? DateTime.utc(2026),
    lastReadAt: lastReadAt,
    lastReadChapterId: lastReadChapterId,
    lastReadPage: 0,
    lastUpdatedAt: lastUpdatedAt,
    latestChapterAt: latestChapterAt,
    lastFetchedAt: lastFetchedAt,
    totalCount: totalCount,
    unreadCount: unreadCount,
    downloadedCount: downloadedCount,
  );
}

LibraryItem itemOf(LibraryComic comic, {Set<int> collections = const <int>{}, int? score, bool tracked = false}) =>
    LibraryItem(comic: comic, collectionIds: collections, trackScore: score, tracked: tracked);

Chapter chapterRow(
  String chapterId, {
  String comicKey = 'fake/c1',
  int position = 0,
  double? number,
  DateTime? readAt,
  int lastPageRead = 0,
  bool bookmarked = false,
  String downloadState = 'none',
  String? language,
  String? scanlator,
  String? externalUrl,
}) {
  return Chapter(
    id: '$comicKey/$chapterId',
    comicId: comicKey,
    chapterId: chapterId,
    name: '第 $chapterId 话',
    number: number,
    position: position,
    readAt: readAt,
    lastPageRead: lastPageRead,
    bookmarked: bookmarked,
    downloadState: downloadState,
    language: language,
    externalUrl: externalUrl,
    scanlator: scanlator,
  );
}
