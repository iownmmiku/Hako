import 'package:drift/drift.dart';

import '../app_db.dart';

/// 追踪条目的读写。一部漫画在每个追踪源上最多绑定一个条目。
class TrackDao {
  TrackDao(this.db);

  final AppDb db;

  Stream<List<TrackItem>> watchForComic(String comicKey) =>
      (db.select(db.trackItems)..where((t) => t.comicId.equals(comicKey))).watch();

  Future<List<TrackItem>> forComic(String comicKey) =>
      (db.select(db.trackItems)..where((t) => t.comicId.equals(comicKey))).get();

  Future<TrackItem?> find(String comicKey, String trackerId) {
    return (db.select(db.trackItems)
          ..where((t) => t.comicId.equals(comicKey) & t.trackerId.equals(trackerId)))
        .getSingleOrNull();
  }

  Stream<List<TrackItem>> watchAll() => db.select(db.trackItems).watch();

  /// 绑定（或换绑）一个远端条目。
  Future<TrackItem> bind({
    required String comicKey,
    required String trackerId,
    required String remoteId,
    required String remoteTitle,
    String? remoteCover,
    String? remoteUrl,
    int status = 0,
    double progress = 0,
    int? score,
    int? remoteTotal,
    DateTime? now,
  }) async {
    await (db.delete(db.trackItems)
          ..where((t) => t.comicId.equals(comicKey) & t.trackerId.equals(trackerId)))
        .go();
    await db.into(db.trackItems).insert(
      TrackItemsCompanion.insert(
        comicId: Value(comicKey),
        trackerId: trackerId,
        remoteId: remoteId,
        remoteTitle: remoteTitle,
        remoteCover: Value(remoteCover),
        remoteUrl: Value(remoteUrl),
        status: Value(status),
        progress: Value(progress),
        score: Value(score),
        remoteTotal: Value(remoteTotal),
        createdAt: now ?? DateTime.now(),
      ),
    );
    return (await find(comicKey, trackerId))!;
  }

  Future<void> updateState(
    int id, {
    int? status,
    double? progress,
    int? score,
    bool? autoSync,
    DateTime? syncedAt,
  }) {
    return (db.update(db.trackItems)..where((t) => t.id.equals(id))).write(
      TrackItemsCompanion(
        status: status == null ? const Value.absent() : Value(status),
        progress: progress == null ? const Value.absent() : Value(progress),
        score: score == null ? const Value.absent() : Value(score),
        autoSync: autoSync == null ? const Value.absent() : Value(autoSync),
        lastSyncedAt: syncedAt == null ? const Value.absent() : Value(syncedAt),
      ),
    );
  }

  Future<void> unbind(int id) => (db.delete(db.trackItems)..where((t) => t.id.equals(id))).go();
}
