import 'package:drift/drift.dart';

import '../app_db.dart';

part 'source_kv_dao.g.dart';

/// 源私有存储的读写。键名按用途加前缀区分：`cookie:` Cookie 罐、
/// `storage:` 源脚本自己存的数据、`settings:` 用户在设置页填写的值、
/// `account:` 账号元信息。
///
/// 方法名用 `read/remove` 而不是 `delete`，因为 `delete(table)` 是 drift 基类已有的方法。
@DriftAccessor(tables: <Type>[SourceKv])
class SourceKvDao extends DatabaseAccessor<AppDb> with _$SourceKvDaoMixin {
  SourceKvDao(super.db);

  Future<String?> read(String sourceId, String key) async {
    final query = select(sourceKv)
      ..where(
        (tbl) => tbl.sourceId.equals(sourceId) & tbl.key.equals(key),
      );
    final row = await query.getSingleOrNull();
    return row?.value;
  }

  /// 某个源下所有以 [prefix] 开头的键值，键里去掉了前缀。[prefix] 里不能含 LIKE 通配符。
  Future<Map<String, String>> readWithPrefix(String sourceId, String prefix) async {
    final rows = await (select(sourceKv)
          ..where(
            (tbl) => tbl.sourceId.equals(sourceId) & tbl.key.like('$prefix%'),
          ))
        .get();
    return <String, String>{
      for (final row in rows) row.key.substring(prefix.length): row.value,
    };
  }

  Future<void> write(String sourceId, String key, String value) {
    return into(sourceKv).insertOnConflictUpdate(
      SourceKvCompanion.insert(
        sourceId: sourceId,
        key: key,
        value: value,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> remove(String sourceId, String key) {
    return (delete(sourceKv)
          ..where(
            (tbl) => tbl.sourceId.equals(sourceId) & tbl.key.equals(key),
          ))
        .go();
  }

  /// 删除某个源下所有以 [prefix] 开头的键。[prefix] 里不能含 LIKE 通配符（% 和 _）。
  Future<void> removeWithPrefix(String sourceId, String prefix) {
    return (delete(sourceKv)
          ..where(
            (tbl) =>
                tbl.sourceId.equals(sourceId) & tbl.key.like('$prefix%'),
          ))
        .go();
  }

  /// 卸载源时清掉它的全部数据。
  Future<void> removeSource(String sourceId) {
    return (delete(sourceKv)..where((tbl) => tbl.sourceId.equals(sourceId)))
        .go();
  }
}
