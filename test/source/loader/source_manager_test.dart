import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/log/logger.dart';
import 'package:hako/source/loader/manifest.dart';
import 'package:hako/source/loader/source_manager.dart';

import '../../support/fake_source.dart';

Uint8List _zip(Map<String, String> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

String _manifest(String id, String version, {String? minApp, bool nsfw = false}) => jsonEncode(<String, Object?>{
  'id': id,
  'name': '源 $id',
  'version': version,
  'minAppVersion': ?minApp,
  'nsfw': nsfw,
});

void main() {
  late AppDb db;
  late Directory dir;
  late SourceManager manager;
  late Map<String, String> assets;
  late List<FakeSource> created;

  setUp(() async {
    db = AppDb.inMemory();
    dir = await Directory.systemTemp.createTemp('hako_sources_');
    created = <FakeSource>[];
    // 内置源直接读工程里的真实资源文件。
    assets = <String, String>{};
    manager = SourceManager(
      db: db,
      sourcesDir: dir,
      loadAsset: (key) async => assets[key] ?? File(key).readAsStringSync(),
      appVersion: '0.1.0',
      log: Logger(echo: false),
      createSource: (manifest, script) {
        final source = FakeSource(id: manifest.id, name: manifest.name);
        created.add(source);
        return source;
      },
    );
  });

  tearDown(() async {
    await manager.dispose();
    await db.close();
    await dir.delete(recursive: true);
  });

  test('首次启动安装全部内置源，再次启动不重复安装', () async {
    await manager.installBuiltins();
    final rows = await manager.all();
    expect(rows.map((r) => r.id), <String>[
      'mangadex',
      'zaimanhua',
      'dongmanmanhua',
      'dm5',
      'kkk',
      'kuaikan',
      'mkzhan',
      'kanman',
      'weebcentral',
      'flamecomics',
      'tapas',
      'ganganonline',
      'theduck',
      'comicfury',
      'sundaywebry',
      'comicdays',
      'kuragebunch',
      'comicwalker',
      'shonenjumpplus',
      'manwaba',
      'komga',
      'lanraragi',
      'bangumi',
    ]);
    expect(rows.every((r) => r.isBuiltin), true);
    // 成人向的漫蛙、要先填服务器的 Komga 和 LANraragi 默认停用。
    expect(<String, bool>{for (final r in rows) r.id: r.enabled}, <String, bool>{
      'mangadex': true,
      'zaimanhua': true,
      'dongmanmanhua': true,
      'dm5': true,
      'kkk': true,
      'kuaikan': true,
      'mkzhan': true,
      'kanman': true,
      'weebcentral': true,
      'flamecomics': true,
      'tapas': true,
      'ganganonline': true,
      'theduck': true,
      'comicfury': true,
      'sundaywebry': true,
      'comicdays': true,
      'kuragebunch': true,
      'comicwalker': true,
      'shonenjumpplus': true,
      'manwaba': false,
      'komga': false,
      'lanraragi': false,
      'bangumi': true,
    });
    expect(File(rows.first.entryPath).readAsStringSync(), contains('registerSource(MangaDex)'));

    final installedAt = rows.first.updatedAt;
    await manager.installBuiltins();
    expect((await manager.find('mangadex'))!.updatedAt, installedAt);
  });

  test('两款内置源从改名前的版本升级，保留用户的停用设置', () async {
    assets['assets/sources/mangadex/manifest.json'] = _manifest('mangadex', '0.1.0');
    assets['assets/sources/bangumi/manifest.json'] = _manifest('bangumi', '0.3.1');
    await manager.installBuiltins();
    await manager.setEnabled('bangumi', false);
    assets.clear();

    await manager.installBuiltins();
    final dex = SourceManifest.parse((await manager.find('mangadex'))!.manifest);
    final bangumi = (await manager.find('bangumi'))!;
    final bgm = SourceManifest.parse(bangumi.manifest);
    expect(Version.parse(dex.version) > Version.parse('0.1.0'), isTrue);
    expect(Version.parse(bgm.version) > Version.parse('0.3.1'), isTrue);
    expect(dex.author, 'Hako');
    expect(bgm.author, 'Hako');
    expect(dex.userAgent, 'Hako/0.1.0');
    expect(bgm.userAgent, 'Hako/0.1.0 (Android media app)');
    expect(bangumi.enabled, isFalse);
  });

  test('内置源版本更高时升级，保留用户的停用设置', () async {
    await manager.installBuiltins();
    await manager.setEnabled('mangadex', false);
    final original = File('assets/sources/mangadex/manifest.json').readAsStringSync();
    final bumped = (jsonDecode(original) as Map<String, Object?>)..['version'] = '9.0.0';
    assets['assets/sources/mangadex/manifest.json'] = jsonEncode(bumped);
    await manager.installBuiltins();
    final row = (await manager.find('mangadex'))!;
    expect(row.version, '9.0.0');
    expect(row.enabled, false);
  });

  test('用同 id 的源包更新内置源，仍算内置源，应用自带的旧版本不会换回来', () async {
    await manager.installBuiltins();
    final original = File('assets/sources/dm5/manifest.json').readAsStringSync();
    final bumped = (jsonDecode(original) as Map<String, Object?>)..['version'] = '9.0.0';
    final row = await manager.installZip(
      _zip(<String, String>{'manifest.json': jsonEncode(bumped), 'main.js': 'registerSource(class extends Source {});'}),
    );
    expect(row.version, '9.0.0');
    expect(row.isBuiltin, isTrue);
    await expectLater(manager.uninstall('dm5'), throwsStateError);

    await manager.installBuiltins();
    expect((await manager.find('dm5'))!.version, '9.0.0');
  });

  test('从 zip 安装，多套一层文件夹也能认出来', () async {
    final row = await manager.installZip(
      _zip(<String, String>{
        'my-source/manifest.json': _manifest('my.source', '1.0.0'),
        'my-source/main.js': 'registerSource(class extends Source {});',
        'my-source/README.md': '说明',
      }),
    );
    expect(row.id, 'my.source');
    expect(row.isBuiltin, false);
    expect(File('${dir.path}/my.source/README.md').existsSync(), true);
  });

  test('源包不合规时拒绝安装', () async {
    await expectLater(
      manager.installZip(Uint8List.fromList(<int>[1, 2, 3])),
      throwsA(isA<ManifestException>().having((e) => e.message, 'message', contains('zip'))),
    );
    await expectLater(
      manager.installZip(_zip(<String, String>{'main.js': ''})),
      throwsA(isA<ManifestException>().having((e) => e.message, 'message', contains('manifest.json'))),
    );
    await expectLater(
      manager.installZip(_zip(<String, String>{'manifest.json': _manifest('a', '1.0.0')})),
      throwsA(isA<ManifestException>().having((e) => e.message, 'message', contains('main.js'))),
    );
    await expectLater(
      manager.installZip(
        _zip(<String, String>{'manifest.json': _manifest('a', '1.0.0', minApp: '5.0.0'), 'main.js': ''}),
      ),
      throwsA(isA<ManifestException>().having((e) => e.message, 'message', contains('5.0.0'))),
    );
    await expectLater(
      manager.installZip(
        _zip(<String, String>{'manifest.json': _manifest('a', '1.0.0'), 'main.js': '', '../evil.txt': 'x'}),
      ),
      throwsA(isA<ManifestException>().having((e) => e.message, 'message', contains('不安全'))),
    );
    expect(await manager.all(), isEmpty);
  });

  test('NSFW 源装上后默认停用', () async {
    final row = await manager.installZip(
      _zip(<String, String>{'manifest.json': _manifest('adult', '1.0.0', nsfw: true), 'main.js': ''}),
    );
    expect(row.enabled, false);
  });

  test('open 只加载一次；停用、重装、重载后会丢弃旧实例', () async {
    await manager.installBuiltins();
    final a = await manager.open('mangadex');
    expect(identical(a, await manager.open('mangadex')), true);
    expect(created, hasLength(1));

    await manager.reload('mangadex');
    expect((a as FakeSource).disposed, true);
    final b = await manager.open('mangadex');
    expect(identical(a, b), false);

    await manager.setEnabled('mangadex', false);
    expect((b as FakeSource).disposed, true);
    await expectLater(manager.open('mangadex'), throwsStateError);
    // 加载失败的不缓存，重新启用后可以再开。
    await manager.setEnabled('mangadex', true);
    expect(await manager.open('mangadex'), isA<FakeSource>());
  });

  test('卸载删除文件和私有数据；内置源不能卸载', () async {
    await manager.installBuiltins();
    await expectLater(manager.uninstall('mangadex'), throwsStateError);

    await manager.installZip(_zip(<String, String>{'manifest.json': _manifest('third', '1.0.0'), 'main.js': ''}));
    await db.sourceKvDao.write('third', 'settings:x', '1');
    await manager.uninstall('third');
    expect(await manager.find('third'), isNull);
    expect(Directory('${dir.path}/third').existsSync(), false);
    expect(await db.sourceKvDao.read('third', 'settings:x'), isNull);
  });

  test('更新失败不改脚本，手动回退保留开关和设置，重启不会重新覆盖', () async {
    assets['assets/sources/dm5/manifest.json'] = _manifest('dm5', '0.1.0');
    await manager.installBuiltins();
    final original = await manager.readScript('dm5');
    await manager.setEnabled('dm5', false);
    await db.sourceKvDao.write('dm5', 'settings:demo', 'keep');
    await db.customStatement(
      "CREATE TRIGGER rejectUpdate BEFORE UPDATE ON installed_sources BEGIN SELECT RAISE(ABORT,'fail'); END",
    );
    await expectLater(
      manager.installZip(_zip({'manifest.json': _manifest('dm5', '0.1.1'), 'main.js': 'new'})),
      throwsA(anything),
    );
    expect(await manager.readScript('dm5'), original);
    expect((await manager.find('dm5'))!.version, '0.1.0');
    await db.customStatement('DROP TRIGGER rejectUpdate');
    assets.clear();
    await manager.installBuiltins();
    expect(await manager.previousVersion('dm5'), '0.1.0');
    await manager.rollback('dm5', '0.1.0');
    await manager.installBuiltins();
    final row = (await manager.find('dm5'))!;
    expect(row.version, '0.1.0');
    expect(row.enabled, isFalse);
    expect(row.isBuiltin, isTrue);
    expect(await db.sourceKvDao.read('dm5', 'settings:demo'), 'keep');
  });
  test('目录已切换但数据库未提交，重启找回原脚本', () async {
    await manager.installZip(_zip({'manifest.json': _manifest('demo', '1.0.0'), 'main.js': 'old'}));
    final target = Directory('${dir.path}/demo');
    await target.rename('${dir.path}/.versions/demo/old');
    await target.create();
    await File('${target.path}/main.js').writeAsString('new');
    await File('${target.path}/manifest.json').writeAsString(_manifest('demo', '2.0.0'));
    await manager.installBuiltins();
    expect(await manager.readScript('demo'), 'old');
  });
}
