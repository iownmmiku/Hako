import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import 'daos/source_kv_dao.dart';
import 'tables.dart';

export 'tables.dart';

part 'app_db.g.dart';

@DriftDatabase(
  tables: <Type>[
    LibraryComics,
    Chapters,
    Collections,
    ComicCollections,
    HistoryEntries,
    DownloadTasks,
    TrackItems,
    InstalledSources,
    SourceKv,
    ComicDetailsCache,
    UpdateEntries,
    SearchHistory,
  ],
  daos: <Type>[SourceKvDao],
)
class AppDb extends _$AppDb {
  AppDb(super.executor);

  /// 打开磁盘数据库。SQLite 跑在后台 isolate 里，不占用界面线程。
  factory AppDb.open(File file) {
    return AppDb(
      LazyDatabase(() async {
        await file.parent.create(recursive: true);
        return NativeDatabase.createInBackground(file);
      }),
    );
  }

  /// 内存库，给测试用。
  factory AppDb.inMemory() => AppDb(NativeDatabase.memory());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) => m.createAll(),
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        // 版本 1 只出现在 v0.1.0 之前的开发包里，那时还没有书架数据，直接重建。
        for (final table in allTables) {
          await m.deleteTable(table.actualTableName);
        }
        await m.createAll();
        return;
      }
      // v0.1.0（版本 2）起的结构变化都在这里按版本逐步迁移，不能再清数据。
    },
  );
}
