import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/app_info.dart' as app;
import 'package:hako/app/providers.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/log/logger.dart';
import 'package:hako/features/settings/backup_service.dart';
import 'package:hako/features/settings/data_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../support/harness.dart';

BackupService _service(Harness h) => BackupService(
  db: h.db,
  settings: h.settings,
  paths: h.paths,
  appVersion: app.appVersion,
  log: h.log,
);

/// 分别模拟写到一半抛错，以及写入成功但回读时发现摘要不符。
class _BrokenWriter extends BackupService {
  _BrokenWriter(Harness h, {required this.interrupt})
    : super(db: h.db, settings: h.settings, paths: h.paths, appVersion: app.appVersion, log: h.log);

  final bool interrupt;

  @override
  Future<void> writeBackup(File out, DateTime time) async {
    if (interrupt) {
      await out.writeAsString('只写入了一部分');
      throw const FileSystemException('模拟写入中断');
    }
    await super.writeBackup(out, time);
    final archive = Archive();
    for (final entry in ZipDecoder().decodeBytes(await out.readAsBytes()).files) {
      final bytes = List<int>.of(entry.content as List<int>);
      // 多出的空格不影响 JSON 解析，只有重新检查 SHA-256 才能发现。
      if (entry.name == BackupService.settingsEntry) bytes.add(32);
      archive.addFile(ArchiveFile(entry.name, bytes.length, bytes));
    }
    await out.writeAsBytes(ZipEncoder().encode(archive)!, flush: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('自动完整备份', _serviceTests);

  testWidgets('数据页显示旧版快照和完整备份的时间与大小，选中后可取消恢复', (tester) async {
    final h = (await tester.runAsync(Harness.create))!;
    try {
      final time = DateTime(2026, 12, 12, 23, 5, 1);
      await tester.runAsync(() async {
        final legacy = h.paths.legacySnapshot;
        await legacy.create(recursive: true);
        await legacy.writeAsBytes(List<int>.filled(1024, 0));
        await legacy.setLastModified(time);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            appPathsProvider.overrideWithValue(h.paths),
            appDbProvider.overrideWithValue(h.db),
            settingsStoreProvider.overrideWithValue(h.settings),
            loggerProvider.overrideWithValue(h.log),
          ],
          child: const MaterialApp(home: DataSettingsPage()),
        ),
      );
      expect(find.text('每日自动完整备份'), findsOneWidget);
      expect(find.textContaining('卸载应用会一并删除'), findsOneWidget);

      // 列目录和读取快照时间都需要真实文件 IO，完成后再推进弹窗动画。
      Future<void> tapAndWait(String label, String title) async {
        await tester.tap(find.text(label));
        for (var attempt = 0; attempt < 100 && find.text(title).evaluate().isEmpty; attempt++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
      }

      await tapAndWait('恢复自动备份', '旧版数据库快照');
      expect(find.text('2026-12-12 23:05:01 · 1.0 KB'), findsOneWidget);
      await tapAndWait('旧版数据库快照', '恢复本地数据库？');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        final zip = File(p.join(h.paths.autoBackups.path, 'Hako-auto-20261212-230501.zip'));
        await zip.create(recursive: true);
        await zip.writeAsBytes(List<int>.filled(2048, 0));
        await zip.setLastModified(time);
      });
      await tapAndWait('恢复自动备份', '2026-12-12 23:05:01');
      expect(find.text('旧版数据库快照'), findsNothing);
      expect(find.text('2.0 KB'), findsOneWidget);
      await tapAndWait('2026-12-12 23:05:01', '恢复 2026-12-12 23:05:01 的备份？');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      final pending = File(p.join(h.paths.support.path, BackupService.pendingName));
      expect(await tester.runAsync(pending.exists), isFalse);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(h.dispose);
    }
  });
}

void _serviceTests() {
  test('大于 1 MiB 的不规则长度源文件和空文件均能流式导出恢复', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    final script = File(p.join(h.paths.sources.path, 'demo', 'main.js'));
    await script.create(recursive: true);
    final random = Random(42);
    final data = List<int>.generate(2400137, (_) => random.nextInt(256));
    await script.writeAsBytes(data);
    final empty = File(p.join(script.parent.path, 'empty.txt'));
    await empty.create();
    final service = _service(h);
    final zip = await service.createBackup();
    await script.writeAsString('changed');
    await empty.delete();
    await service.restoreFile(zip);
    expect((await sha256.bind(script.openRead()).first).toString(), sha256.convert(data).toString());
    expect(await empty.length(), 0);
  });
  final start = DateTime(2026, 12, 12, 23, 5, 1);
  late Harness h;
  late BackupService service;

  setUp(() async {
    h = await Harness.create();
    service = _service(h);
  });
  tearDown(() => h.dispose());

  test('首次自动备份与手动导出格式一致，恢复设置和源文件后重启切换数据库', () async {
    await h.db.sourceKvDao.write('demo', 'key', '备份值');
    await h.settings.update((s) => s.copyWith(portraitColumns: 4));
    final script = File(p.join(h.paths.sources.path, 'demo', 'main.js'));
    await script.create(recursive: true);
    await script.writeAsString('// 备份脚本');
    expect(await service.automaticBackups(), isEmpty);

    await service.daily(now: start);
    final entry = (await service.automaticBackups()).single;
    expect(entry.file.path, p.join(h.paths.support.path, 'auto-backups', 'Hako-auto-20261212-230501.zip'));
    expect(entry.size, await entry.file.length());
    expect(entry.createdAt, start);
    expect(entry.isLegacy, isFalse);
    expect(await BackupService.applyPendingRestore(h.paths), isFalse);
    expect(await h.paths.documents.exists(), isFalse);

    final bytes = await entry.file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    final marker = archive.files.singleWhere((f) => f.name == BackupService.marker);
    final meta = jsonDecode(utf8.decode(marker.content as List<int>)) as Map<String, dynamic>;
    expect(meta['format'], 2);
    final manual = await service.createBackup(now: start);
    final exported = ZipDecoder().decodeBytes(await manual.readAsBytes());
    expect(archive.files.map((f) => f.name), unorderedEquals(exported.files.map((f) => f.name)));
    final checksums = archive.files.singleWhere((f) => f.name == 'checksums.json');
    final digests = jsonDecode(utf8.decode(checksums.content as List<int>)) as Map<String, dynamic>;
    expect(digests.keys, unorderedEquals(<String>['backup.json', 'hako.db', 'settings.json', 'sources/demo/main.js']));
    for (final file in archive.files.where((f) => f.name != 'checksums.json')) {
      expect(digests[file.name], sha256.convert(file.content as List<int>).toString());
      // 两次独立的数据库快照只要求能恢复出相同数据，其他条目逐字节比对。
      if (file.name != BackupService.dbEntry) {
        expect(file.content, exported.files.singleWhere((f) => f.name == file.name).content);
      }
    }

    await h.settings.update((s) => s.copyWith(portraitColumns: 2));
    await script.delete();
    await h.db.sourceKvDao.write('demo', 'key', '当前值');
    await service.restore(bytes);
    expect(h.settings.value.portraitColumns, 4);
    expect(await script.readAsString(), '// 备份脚本');
    expect(await h.db.sourceKvDao.read('demo', 'key'), '当前值');
    expect(await BackupService.applyPendingRestore(h.paths), isTrue);
    final reopened = AppDb.open(h.paths.database);
    addTearDown(reopened.close);
    expect(await reopened.sourceKvDao.read('demo', 'key'), '备份值');
  });

  test('跨日重建服务后仍以最近的 ZIP 为准，差一秒跳过，满 24 小时生成', () async {
    await service.daily(now: start);
    final next = start.add(const Duration(hours: 24));
    await _service(h).daily(now: next.subtract(const Duration(seconds: 1)));
    expect((await service.automaticBackups()).single.createdAt, start);
    await _service(h).daily(now: next);
    expect((await service.automaticBackups()).map((item) => item.createdAt), <DateTime>[next, start]);
  });

  test('第六次写入中断不提前轮换，成功后仅删除最旧的一份', () async {
    for (var day = 0; day < 5; day++) {
      await service.daily(now: start.add(Duration(days: day)));
    }
    final dir = h.paths.autoBackups;
    final unrelated = File(p.join(dir.path, 'other.zip'));
    await unrelated.writeAsString('无关文件');
    final before = await service.automaticBackups();
    expect(before, hasLength(5));
    final original = <String, List<int>>{
      for (final item in before) item.file.path: await item.file.readAsBytes(),
    };
    final next = start.add(const Duration(days: 5));
    await _BrokenWriter(h, interrupt: true).daily(now: next);
    expect(h.log.entries.last.level, LogLevel.error);
    expect(h.log.entries.last.error, isA<FileSystemException>());
    expect(await dir.list().map((f) => f.path).toList(), unorderedEquals(<String>[...original.keys, unrelated.path]));
    for (final old in original.entries) {
      expect(await File(old.key).readAsBytes(), old.value);
    }

    await service.daily(now: next);
    expect(await before.last.file.exists(), isFalse);
    expect(await unrelated.readAsString(), '无关文件');
    expect(
      (await service.automaticBackups()).map((item) => item.createdAt),
      <DateTime>[for (var day = 5; day >= 1; day--) start.add(Duration(days: day))],
    );
  });

  test('临时 ZIP 摘要不符时不发布，保留旧版快照且可再次尝试', () async {
    final legacy = h.paths.legacySnapshot;
    await legacy.create(recursive: true);
    await legacy.writeAsString('旧快照');
    await _BrokenWriter(h, interrupt: false).daily(now: start);
    expect(h.log.entries.last.tag, 'backup');
    expect(h.log.entries.last.error, isA<BackupException>());
    expect(await h.paths.autoBackups.list().toList(), isEmpty);
    expect(await legacy.readAsString(), '旧快照');
    expect(await BackupService.applyPendingRestore(h.paths), isFalse);
    await service.daily(now: start);
    expect((await service.automaticBackups()).single.isLegacy, isFalse);
  });

  test('并发触发复用同一个任务，只生成首次调用的备份', () async {
    final first = service.daily(now: start);
    final second = service.daily(now: start.add(const Duration(days: 1)));
    expect(second, same(first));
    expect(_service(h).daily(now: start), same(first));
    await Future.wait<void>(<Future<void>>[first, second]);
    expect((await service.automaticBackups()).single.createdAt, start);
    expect(await h.paths.autoBackups.list().length, 1);
  });

  test('daily.off 存在时连备份目录也不创建，重新开启后可正常备份', () async {
    final off = File(p.join(h.paths.support.path, 'daily.off'));
    await off.create(recursive: true);
    await service.daily(now: start);
    expect(await h.paths.autoBackups.exists(), isFalse);
    await off.delete();
    await service.daily(now: start);
    expect(await service.automaticBackups(), hasLength(1));
    await off.create();
    await service.daily(now: start.add(const Duration(days: 2)));
    expect((await service.automaticBackups()).single.createdAt, start);
  });

  test('无 ZIP 时列出旧版数据库快照，首次完整备份清理旧文件并保留待恢复库', () async {
    final legacy = File(p.join(h.paths.support.path, 'daily.db'));
    await legacy.parent.create(recursive: true);
    await h.db.customStatement('VACUUM INTO ?', <Object?>[legacy.path]);
    await legacy.setLastModified(start);
    final snapshot = (await service.automaticBackups()).single;
    expect(snapshot.isLegacy, isTrue);
    expect(snapshot.file.path, legacy.path);
    expect(snapshot.createdAt, start);
    expect(snapshot.size, await legacy.length());

    await h.settings.update((s) => s.copyWith(portraitColumns: 5));
    await service.restoreSnapshot(snapshot.file);
    expect(h.settings.value.portraitColumns, 5);
    final original = await legacy.readAsBytes();
    await h.db.sourceKvDao.write('demo', 'key', '新数据');
    await service.daily(now: start);
    expect(await legacy.exists(), isFalse);
    expect((await service.automaticBackups()).single.isLegacy, isFalse);
    expect(await File(p.join(h.paths.support.path, BackupService.pendingName)).readAsBytes(), original);
    // 即使旧版快照因清理失败重新出现，列表也只展示完整备份。
    await legacy.writeAsBytes(original);
    expect((await service.automaticBackups()).single.isLegacy, isFalse);
  });
}
