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
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) => m.createAll(),
    onUpgrade: (Migrator m, int from, int to) async {
      // 首个正式版本发布之前表结构还会调整，升级时直接重建。
      // TODO(p8): v0.1.0 发布后改成真正的增量迁移，不再清数据。
      for (final table in allTables) {
        await m.deleteTable(table.actualTableName);
      }
      await m.createAll();
    },
  );
}
