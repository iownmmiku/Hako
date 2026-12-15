import 'package:drift/drift.dart';

import '../app_db.dart';

/// “动态”页的数据：阅读历史、追更发现的新章节，以及搜索历史。
class ActivityDao {
  ActivityDao(this.db);

  final AppDb db;

  /// 搜索历史最多保留的条数。
  static const int maxSearchHistory = 30;

  // ─────────────── 阅读历史 ───────────────

  Stream<List<HistoryEntry>> watchHistory() {
    return (db.select(db.historyEntries)
          ..orderBy(<OrderClauseGenerator<$HistoryEntriesTable>>[(t) => OrderingTerm.desc(t.readAt)]))
        .watch();
  }

  Future<HistoryEntry?> history(String comicKey) =>
      (db.select(db.historyEntries)..where((t) => t.comicId.equals(comicKey))).getSingleOrNull();

  Future<void> recordHistory({
    required String comicKey,
    required String sourceId,
    required String title,
    String? cover,
    String? author,
    required String chapterId,
    required String chapterName,
    required int page,
    required int pageCount,
    DateTime? now,
  }) {
    return db.into(db.historyEntries).insertOnConflictUpdate(
      HistoryEntriesCompanion.insert(
        comicId: comicKey,
        sourceId: sourceId,
        title: title,
        cover: Value(cover),
        author: Value(author),
        chapterId: Value(chapterId),
        chapterName: Value(chapterName),
        page: Value(page),
        pageCount: Value(pageCount),
        readAt: now ?? DateTime.now(),
      ),
    );
  }

  Future<void> removeHistory(String comicKey) =>
      (db.delete(db.historyEntries)..where((t) => t.comicId.equals(comicKey))).go();

  Future<void> clearHistory() => db.delete(db.historyEntries).go();

  // ─────────────── 更新 ───────────────

  Stream<List<UpdateEntry>> watchUpdates() {
    return (db.select(db.updateEntries)
          ..orderBy(<OrderClauseGenerator<$UpdateEntriesTable>>[(t) => OrderingTerm.desc(t.fetchedAt)])
          ..limit(500))
        .watch();
  }

  Future<void> addUpdates(Iterable<UpdateEntriesCompanion> entries) async {
    await db.batch((batch) {
      batch.insertAll(db.updateEntries, entries.toList(), mode: InsertMode.insertOrReplace);
    });
  }

  Future<void> markUpdatesSeen({Set<String>? chapterIds}) {
    final query = db.update(db.updateEntries)..where((t) => t.seen.equals(false));
    if (chapterIds != null) query.where((t) => t.chapterId.isIn(chapterIds));
    return query.write(
      const UpdateEntriesCompanion(seen: Value(true)),
    );
  }

  Future<void> clearUpdates() => db.delete(db.updateEntries).go();

  Stream<int> watchUnseenUpdateCount() {
    final count = db.updateEntries.chapterId.count();
    final query = db.selectOnly(db.updateEntries)
      ..addColumns(<Expression<Object>>[count])
      ..where(db.updateEntries.seen.equals(false));
    return query.map((row) => row.read(count) ?? 0).watchSingle();
  }

  // ─────────────── 搜索历史 ───────────────

  Stream<List<String>> watchSearchHistory() {
    return (db.select(db.searchHistory)
          ..orderBy(<OrderClauseGenerator<$SearchHistoryTable>>[(t) => OrderingTerm.desc(t.searchedAt)])
          ..limit(maxSearchHistory))
        .map((row) => row.query)
        .watch();
  }

  Future<void> addSearch(String query, {DateTime? now}) async {
    final text = query.trim();
    if (text.isEmpty) return;
    await db.into(db.searchHistory).insertOnConflictUpdate(
      SearchHistoryCompanion.insert(query: text, searchedAt: now ?? DateTime.now()),
    );
    // 只留最近的若干条。
    final rows = await (db.select(db.searchHistory)
          ..orderBy(<OrderClauseGenerator<$SearchHistoryTable>>[(t) => OrderingTerm.desc(t.searchedAt)]))
        .get();
    for (final old in rows.skip(maxSearchHistory)) {
      await (db.delete(db.searchHistory)..where((t) => t.query.equals(old.query))).go();
    }
  }

  Future<void> removeSearch(String query) =>
      (db.delete(db.searchHistory)..where((t) => t.query.equals(query))).go();

  Future<void> clearSearchHistory() => db.delete(db.searchHistory).go();
}
