import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../source/api/models.dart';
import '../app_db.dart';

/// 漫画在本地的 id：`<sourceId>/<comicId>`。
String comicKey(String sourceId, String comicId) => '$sourceId/$comicId';

/// 章节在本地的 id：`<sourceId>/<comicId>/<chapterId>`。
String chapterKey(String sourceId, String comicId, String chapterId) => '$sourceId/$comicId/$chapterId';

/// 书架里的一部漫画，带上它所在的收藏夹。
class LibraryItem {
  const LibraryItem({required this.comic, required this.collectionIds, this.trackScore, this.tracked = false});

  final LibraryComic comic;
  final Set<int> collectionIds;

  /// 绑定的追踪条目里的评分（用于“按追踪评分”排序）。
  final int? trackScore;

  /// 至少绑定了一个追踪条目。
  final bool tracked;
}

/// 同步章节列表的结果。
class ChapterSyncResult {
  const ChapterSyncResult({required this.comic, required this.newChapters, required this.isFirstSync});

  final LibraryComic comic;

  /// 这次新出现的章节（第一次同步时也会包含全部章节，见 [isFirstSync]）。
  final List<Chapter> newChapters;

  /// 本地原来一个章节都没有。这时的“新章节”不应该算作更新。
  final bool isFirstSync;
}

/// 漫画、章节、收藏夹的读写。
class LibraryDao {
  LibraryDao(this.db);

  final AppDb db;

  // ─────────────── 漫画 ───────────────

  Future<LibraryComic?> comic(String key) =>
      (db.select(db.libraryComics)..where((t) => t.id.equals(key))).getSingleOrNull();

  Stream<LibraryComic?> watchComic(String key) =>
      (db.select(db.libraryComics)..where((t) => t.id.equals(key))).watchSingleOrNull();

  /// 书架：收藏的漫画，带上收藏夹和追踪评分。
  Stream<List<LibraryItem>> watchLibrary() {
    final comics = db.select(db.libraryComics)..where((t) => t.favorite.equals(true));
    return comics.watch().asyncMap((rows) async {
      final links = await db.select(db.comicCollections).get();
      final byComic = <String, Set<int>>{};
      for (final link in links) {
        byComic.putIfAbsent(link.comicId, () => <int>{}).add(link.collectionId);
      }
      final tracks = await db.select(db.trackItems).get();
      final scores = <String, int>{};
      final tracked = <String>{};
      for (final track in tracks) {
        final comicId = track.comicId;
        if (comicId == null) continue;
        tracked.add(comicId);
        if (track.score != null) scores[comicId] = track.score!;
      }
      return <LibraryItem>[
        for (final row in rows)
          LibraryItem(
            comic: row,
            collectionIds: byComic[row.id] ?? const <int>{},
            trackScore: scores[row.id],
            tracked: tracked.contains(row.id),
          ),
      ];
    });
  }

  /// 记下源返回的详情：没有记录就新建，有就更新基本信息；然后同步章节列表。
  Future<ChapterSyncResult> saveDetails(
    String sourceId,
    SourceComicDetails details, {
    bool? favorite,
    bool nsfw = false,
    DateTime? now,
  }) {
    final time = now ?? DateTime.now();
    final key = comicKey(sourceId, details.id);
    return db.transaction(() async {
      final existing = await comic(key);
      final tags = <String>[for (final group in details.tags.values) ...group];
      final companion = LibraryComicsCompanion(
        id: Value(key),
        sourceId: Value(sourceId),
        comicId: Value(details.id),
        title: Value(details.title),
        cover: Value(details.cover),
        author: Value(details.authors.isEmpty ? null : details.authors.join(' / ')),
        description: Value(details.description),
        status: Value(details.status ?? 'unknown'),
        tags: Value(tags),
        url: Value(details.url),
        isNsfw: Value(nsfw),
        extra: Value(details.extra.isEmpty ? null : jsonEncode(details.extra)),
      );
      if (existing == null) {
        await db.into(db.libraryComics).insert(
          companion.copyWith(
            favorite: Value(favorite ?? false),
            dateAdded: Value(time),
          ),
        );
      } else {
        await (db.update(db.libraryComics)..where((t) => t.id.equals(key))).write(
          companion.copyWith(
            favorite: favorite == null ? const Value.absent() : Value(favorite),
            dateAdded: favorite == true && !existing.favorite ? Value(time) : const Value.absent(),
          ),
        );
      }
      final result = await _syncChapters(key, sourceId, details, time);
      await refreshCounts(key, fetchedAt: time);
      return ChapterSyncResult(
        comic: (await comic(key))!,
        newChapters: result.$1,
        isFirstSync: result.$2,
      );
    });
  }

  /// 按源给出的章节列表更新本地章节：新增的插入，已有的更新信息（保留阅读进度），
  /// 源上已经没有的删掉（下载过的保留）。返回新增的章节和“是不是第一次同步”。
  Future<(List<Chapter>, bool)> _syncChapters(
    String key,
    String sourceId,
    SourceComicDetails details,
    DateTime now,
  ) async {
    if (!details.readable) return (const <Chapter>[], false);
    final existing = {
      for (final chapter in await chapters(key)) chapter.chapterId: chapter,
    };
    final isFirst = existing.isEmpty;
    final seen = <String>{};
    final added = <Chapter>[];
    for (final (position, chapter) in details.chapters.indexed) {
      if (!seen.add(chapter.id)) continue;
      final id = chapterKey(sourceId, details.id, chapter.id);
      final companion = ChaptersCompanion(
        id: Value(id),
        comicId: Value(key),
        chapterId: Value(chapter.id),
        name: Value(chapter.title),
        volume: Value(chapter.volume),
        number: Value(chapter.number),
        position: Value(position),
        scanlator: Value(chapter.scanlator),
        language: Value(chapter.language),
        url: Value(chapter.url),
        externalUrl: Value(chapter.externalUrl),
        pageCount: Value(chapter.pageCount),
        publishedAt: Value(chapter.publishedAt),
        extra: Value(chapter.extra.isEmpty ? null : jsonEncode(chapter.extra)),
      );
      if (existing.containsKey(chapter.id)) {
        await (db.update(db.chapters)..where((t) => t.id.equals(id))).write(companion);
      } else {
        final row = companion.copyWith(fetchedAt: Value(now));
        await db.into(db.chapters).insert(row);
        added.add((await (db.select(db.chapters)..where((t) => t.id.equals(id))).getSingle()));
      }
    }
    for (final old in existing.values) {
      if (!seen.contains(old.chapterId) && old.downloadState != 'downloaded') {
        await (db.delete(db.chapters)..where((t) => t.id.equals(old.id))).go();
      }
    }
    return (added, isFirst);
  }

  /// 重新计算书架上显示的各种计数和时间。
  Future<void> refreshCounts(String key, {DateTime? fetchedAt}) async {
    final list = await chapters(key);
    DateTime? latest;
    final languages = <String, int>{};
    for (final chapter in list) {
      final published = chapter.publishedAt;
      if (published != null && (latest == null || published.isAfter(latest))) latest = published;
      final language = chapter.language;
      if (language != null) languages[language] = (languages[language] ?? 0) + 1;
    }
    String? language;
    if (languages.isNotEmpty) {
      language = (languages.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    }
    await (db.update(db.libraryComics)..where((t) => t.id.equals(key))).write(
      LibraryComicsCompanion(
        totalCount: Value(list.length),
        unreadCount: Value(list.where((c) => c.readAt == null).length),
        downloadedCount: Value(list.where((c) => c.downloadState == 'downloaded').length),
        latestChapterAt: Value(latest),
        language: Value(language),
        lastFetchedAt: fetchedAt == null ? const Value.absent() : Value(fetchedAt),
      ),
    );
  }

  Future<void> setFavorite(String key, bool favorite, {DateTime? now}) async {
    await (db.update(db.libraryComics)..where((t) => t.id.equals(key))).write(
      LibraryComicsCompanion(
        favorite: Value(favorite),
        dateAdded: favorite ? Value(now ?? DateTime.now()) : const Value.absent(),
      ),
    );
    if (!favorite) {
      await (db.delete(db.comicCollections)..where((t) => t.comicId.equals(key))).go();
    }
  }

  /// 从书架移除一批漫画（阅读记录保留）。
  Future<void> removeFromLibrary(Iterable<String> keys) async {
    await db.transaction(() async {
      for (final key in keys) {
        await setFavorite(key, false);
      }
    });
  }

  /// 本作专用的阅读器设置；传 null 表示恢复跟随全局。
  Future<void> setReaderPrefs(String key, {required String? readingMode, required String? orientation}) {
    return (db.update(db.libraryComics)..where((t) => t.id.equals(key))).write(
      LibraryComicsCompanion(readingMode: Value(readingMode), orientation: Value(orientation)),
    );
  }

  Future<void> markUpdatedNow(String key, {DateTime? now}) {
    return (db.update(db.libraryComics)..where((t) => t.id.equals(key))).write(
      LibraryComicsCompanion(lastUpdatedAt: Value(now ?? DateTime.now())),
    );
  }

  // ─────────────── 章节 ───────────────

  /// 按源给出的顺序（position 升序）。
  Future<List<Chapter>> chapters(String key) {
    return (db.select(db.chapters)
          ..where((t) => t.comicId.equals(key))
          ..orderBy(<OrderClauseGenerator<$ChaptersTable>>[(t) => OrderingTerm.asc(t.position)]))
        .get();
  }

  Stream<List<Chapter>> watchChapters(String key) {
    return (db.select(db.chapters)
          ..where((t) => t.comicId.equals(key))
          ..orderBy(<OrderClauseGenerator<$ChaptersTable>>[(t) => OrderingTerm.asc(t.position)]))
        .watch();
  }

  Future<Chapter?> chapter(String id) =>
      (db.select(db.chapters)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// 把一批章节标成已读或未读。已读时阅读进度清零，未读时也清零。
  Future<void> markRead(Iterable<String> chapterIds, bool read, {DateTime? now}) async {
    final ids = chapterIds.toList();
    if (ids.isEmpty) return;
    final comics = <String>{};
    await db.transaction(() async {
      for (final id in ids) {
        final row = await chapter(id);
        if (row == null) continue;
        comics.add(row.comicId);
        await (db.update(db.chapters)..where((t) => t.id.equals(id))).write(
          ChaptersCompanion(
            readAt: Value(read ? (row.readAt ?? now ?? DateTime.now()) : null),
            lastPageRead: const Value(0),
          ),
        );
      }
    });
    for (final key in comics) {
      await refreshCounts(key);
    }
  }

  /// 把整部漫画标成全部已读或全部未读。
  Future<void> markComicRead(String key, bool read) async {
    final list = await chapters(key);
    await markRead(list.map((c) => c.id), read);
  }

  /// 记录阅读进度：漫画层面的“读到哪了”和章节自己的页码。
  Future<void> saveProgress({
    required String comicKey,
    required String chapterId,
    required String chapterName,
    required int page,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now();
    await db.transaction(() async {
      await (db.update(db.libraryComics)..where((t) => t.id.equals(comicKey))).write(
        LibraryComicsCompanion(
          lastReadAt: Value(time),
          lastReadChapterId: Value(chapterId),
          lastReadChapterName: Value(chapterName),
          lastReadPage: Value(page),
        ),
      );
      await (db.update(db.chapters)..where((t) => t.id.equals(chapterId))).write(
        ChaptersCompanion(lastPageRead: Value(page)),
      );
    });
  }

  /// 给一批章节加上或去掉书签。
  Future<void> setBookmarked(Iterable<String> chapterIds, bool bookmarked) async {
    await db.transaction(() async {
      for (final id in chapterIds) {
        await (db.update(db.chapters)..where((t) => t.id.equals(id))).write(
          ChaptersCompanion(bookmarked: Value(bookmarked)),
        );
      }
    });
  }

  Future<void> setDownloadState(String chapterId, String state) async {
    final row = await chapter(chapterId);
    if (row == null) return;
    await (db.update(db.chapters)..where((t) => t.id.equals(chapterId))).write(
      ChaptersCompanion(downloadState: Value(state)),
    );
    await refreshCounts(row.comicId);
  }

  // ─────────────── 收藏夹 ───────────────

  Stream<List<Collection>> watchCollections() {
    return (db.select(db.collections)
          ..orderBy(<OrderClauseGenerator<$CollectionsTable>>[
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .watch();
  }

  Future<List<Collection>> collections() => watchCollections().first;

  Future<int> createCollection(String name, {DateTime? now}) async {
    final existing = await collections();
    final order = existing.fold<int>(0, (max, row) => row.sortOrder >= max ? row.sortOrder + 1 : max);
    return db.into(db.collections).insert(
      CollectionsCompanion.insert(name: name.trim(), sortOrder: Value(order), createdAt: now ?? DateTime.now()),
    );
  }

  Future<void> renameCollection(int id, String name) {
    return (db.update(db.collections)..where((t) => t.id.equals(id))).write(
      CollectionsCompanion(name: Value(name.trim())),
    );
  }

  Future<void> deleteCollection(int id) async {
    await db.transaction(() async {
      await (db.delete(db.comicCollections)..where((t) => t.collectionId.equals(id))).go();
      await (db.delete(db.collections)..where((t) => t.id.equals(id))).go();
    });
  }

  /// 按给出的顺序重排收藏夹。
  Future<void> reorderCollections(List<int> ids) async {
    await db.transaction(() async {
      for (final (index, id) in ids.indexed) {
        await (db.update(db.collections)..where((t) => t.id.equals(id))).write(
          CollectionsCompanion(sortOrder: Value(index)),
        );
      }
    });
  }

  /// 每个收藏夹各自记忆排序方式。
  Future<void> setCollectionSort(int id, String sortType, bool ascending) {
    return (db.update(db.collections)..where((t) => t.id.equals(id))).write(
      CollectionsCompanion(sortType: Value(sortType), sortAscending: Value(ascending)),
    );
  }

  /// 把一批漫画放进指定的收藏夹（覆盖它们原来所在的收藏夹）。
  Future<void> setComicCollections(Iterable<String> keys, Set<int> collectionIds) async {
    await db.transaction(() async {
      for (final key in keys) {
        await (db.delete(db.comicCollections)..where((t) => t.comicId.equals(key))).go();
        for (final id in collectionIds) {
          await db.into(db.comicCollections).insert(
            ComicCollectionsCompanion.insert(comicId: key, collectionId: id),
            mode: InsertMode.insertOrIgnore,
          );
        }
      }
    });
  }

  Future<Set<int>> collectionsOf(String key) async {
    final rows = await (db.select(db.comicCollections)..where((t) => t.comicId.equals(key))).get();
    return {for (final row in rows) row.collectionId};
  }
}
