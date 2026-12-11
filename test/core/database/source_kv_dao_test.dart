import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/core/database/app_db.dart';
import 'package:mangaflow/core/database/daos/source_kv_dao.dart';

void main() {
  late AppDb db;
  late SourceKvDao kv;

  setUp(() {
    db = AppDb.inMemory();
    kv = db.sourceKvDao;
  });
  tearDown(() => db.close());

  test('写入后能读回', () async {
    await kv.write('mangadex', 'settings:lang', '"zh"');
    expect(await kv.read('mangadex', 'settings:lang'), '"zh"');
    expect(await kv.read('mangadex', 'settings:missing'), isNull);
  });

  test('同一个键再次写入会覆盖', () async {
    await kv.write('bangumi', 'storage:token', 'a');
    await kv.write('bangumi', 'storage:token', 'b');
    expect(await kv.read('bangumi', 'storage:token'), 'b');
  });

  test('不同源之间互相隔离', () async {
    await kv.write('a', 'cookie:example.com', 'A 的 Cookie');
    await kv.write('b', 'cookie:example.com', 'B 的 Cookie');
    expect(await kv.read('a', 'cookie:example.com'), 'A 的 Cookie');
    expect(await kv.read('b', 'cookie:example.com'), 'B 的 Cookie');
  });

  test('按前缀删除只影响指定源和指定前缀', () async {
    await kv.write('a', 'cookie:one', '1');
    await kv.write('a', 'cookie:two', '2');
    await kv.write('a', 'storage:keep', '3');
    await kv.write('b', 'cookie:other', '4');

    await kv.removeWithPrefix('a', 'cookie:');

    expect(await kv.read('a', 'cookie:one'), isNull);
    expect(await kv.read('a', 'cookie:two'), isNull);
    expect(await kv.read('a', 'storage:keep'), '3');
    expect(await kv.read('b', 'cookie:other'), '4');
  });

  test('删除单个键与整个源', () async {
    await kv.write('a', 'x', '1');
    await kv.write('a', 'y', '2');
    await kv.write('b', 'x', '3');

    await kv.remove('a', 'x');
    expect(await kv.read('a', 'x'), isNull);
    expect(await kv.read('a', 'y'), '2');

    await kv.removeSource('a');
    expect(await kv.read('a', 'y'), isNull);
    expect(await kv.read('b', 'x'), '3');
  });

  test('全部表都能创建', () async {
    final rows = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
        .get();
    final names = rows.map((row) => row.read<String>('name')).toSet();
    expect(
      names,
      containsAll(<String>[
        'library_comics',
        'chapters',
        'collections',
        'comic_collections',
        'history_entries',
        'download_tasks',
        'track_items',
        'installed_sources',
        'source_kv',
        'comic_details_cache',
        'update_entries',
      ]),
    );
  });
}
