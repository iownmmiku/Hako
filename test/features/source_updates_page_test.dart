import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/app_info.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/features/settings/backup_service.dart';
import 'package:hako/features/sources/sources_page.dart';
import 'package:hako/features/updates/app_updates.dart';
import 'package:hako/source/loader/source_manager.dart';
import 'package:hako/source/loader/source_repository.dart';
import 'package:hako/source/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/harness.dart';

Map<String, Uint8List> _files(String version) => <String, Uint8List>{
  'manifest.json': Uint8List.fromList(
    utf8.encode(
      jsonEncode(<String, Object?>{
        'id': 'demo',
        'name': '示例源',
        'version': version,
        'minAppVersion': '0.1.0',
        'capabilities': <String>['search', 'read'],
      }),
    ),
  ),
  'main.js': Uint8List.fromList(utf8.encode('class Demo extends Source {} // $version')),
};

Uint8List _zip(Map<String, Uint8List> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

/// 数据库读写需要真实的异步，交替推进真实时间和界面，直到 [finder] 出现。
Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final scenario in ['wrong-id', 'wrong-version', 'manual', 'uninstall', 'switch', 'mid-download', 'wrong-min']) {
    test(scenario, () async {
      final h = await Harness.create();
      addTearDown(h.dispose);
      final manager = SourceManager(
        db: h.db,
        sourcesDir: h.paths.sources,
        loadAsset: (key) => File(key).readAsString(),
        createSource: (m, s) => throw UnimplementedError(),
        appVersion: appVersion,
        log: h.log,
      );
      await manager.installFiles(_files('0.1.0'));
      final files = _files(scenario == 'wrong-version' ? '0.0.1' : '0.2.0');
      if (scenario == 'wrong-id') {
        files['manifest.json'] = utf8.encode(utf8.decode(files['manifest.json']!).replaceAll('demo', 'other'));
      }
      if (scenario == 'wrong-min') {
        files['manifest.json'] = utf8.encode(utf8.decode(files['manifest.json']!).replaceAll('0.1.0', '0.1.1'));
      }
      final bytes = _zip(files);
      final index = jsonEncode([
        {
          'id': 'demo',
          'version': '0.2.0',
          'minAppVersion': '0.1.0',
          'url': 'demo.zip',
          'sha256': sha256.convert(bytes).toString(),
        },
      ]);
      final requests = <Uri>[];
      final repo = SourceRepository((url) async {
        requests.add(url);
        if (scenario == 'mid-download' && url.path.endsWith('.zip')) await manager.installFiles(_files('0.3.0'));
        return url.path.endsWith('.json') ? utf8.encode(index) : bytes;
      });
      final c = ProviderContainer(
        overrides: [
          appDbProvider.overrideWithValue(h.db),
          sourceManagerProvider.overrideWithValue(manager),
          sourceRepositoryProvider.overrideWithValue(repo),
          sourcesReadyProvider.overrideWith((ref) async {}),
        ],
      );
      addTearDown(c.dispose);
      final n = c.read(updateHintsProvider.notifier);
      await n.checkSources();
      if (scenario == 'manual') await manager.installFiles(_files('0.3.0'));
      if (scenario == 'uninstall') await manager.uninstall('demo');
      if (scenario == 'switch') await h.db.sourceKvDao.write('_app', 'repoUrl', 'https://example.org/index.json');
      final result = await n.installSources(c.read(updateHintsProvider).sources);
      expect(result, hasLength(1));
      expect(await manager.find('other'), isNull);
      expect((await manager.find('demo'))?.version, switch (scenario) {
        'manual' || 'mid-download' => '0.3.0',
        'uninstall' => null,
        _ => '0.1.0',
      });
      if (['manual', 'uninstall', 'switch'].contains(scenario)) {
        expect(requests, hasLength(1));
        expect(c.read(updateHintsProvider).sources, isEmpty);
      }
    });
  }
  test('切换仓库后迟到的启动检查不会把旧提示写回来', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    final manager = SourceManager(
      db: h.db,
      sourcesDir: h.paths.sources,
      loadAsset: (key) => File(key).readAsString(),
      createSource: (m, s) => throw UnimplementedError(),
      appVersion: appVersion,
      log: h.log,
    );
    await manager.installFiles(_files('0.1.0'));
    final started = Completer<void>();
    final slow = Completer<Uint8List>();
    final repo = SourceRepository((url) {
      started.complete();
      return slow.future;
    });
    final c = ProviderContainer(
      overrides: [
        appDbProvider.overrideWithValue(h.db),
        sourceManagerProvider.overrideWithValue(manager),
        sourceRepositoryProvider.overrideWithValue(repo),
        sourcesReadyProvider.overrideWith((ref) async {}),
      ],
    );
    addTearDown(c.dispose);
    final n = c.read(updateHintsProvider.notifier);
    final pending = n.checkSources();
    await started.future;
    final entry = RepoEntry(id: 'demo', name: 'demo', version: '0.4.0', url: Uri.parse('https://new.example/demo.zip'));
    await n.selectRepository('https://new.example/index.json', [entry], () => true);
    slow.complete(
      utf8.encode(
        jsonEncode([
          {'id': 'demo', 'version': '0.2.0', 'url': 'demo.zip', 'sha256': 'a' * 64},
        ]),
      ),
    );
    await pending;
    expect(c.read(updateHintsProvider).sources.single, entry);
    expect(await h.db.sourceKvDao.read('_app', 'repoUrl'), 'https://new.example/index.json');
  });

  test('跨目录恢复后启动保留较新的内置源', () async {
    final first = await Harness.create();
    final second = await Harness.create();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    SourceManager manager(Harness h, AppDb db) => SourceManager(
      db: db,
      sourcesDir: h.paths.sources,
      loadAsset: (key) => File(key).readAsString(),
      createSource: (m, s) => throw UnimplementedError(),
      appVersion: appVersion,
      log: h.log,
    );
    BackupService backup(Harness h) =>
        BackupService(db: h.db, settings: h.settings, paths: h.paths, appVersion: appVersion, log: h.log);
    final a = manager(first, first.db);
    await a.installBuiltins();
    final files = _files('0.9.9');
    files['manifest.json'] = utf8.encode(utf8.decode(files['manifest.json']!).replaceAll('demo', 'mangadex'));
    await a.installFiles(files);
    final zip = await backup(first).createBackup();
    expect(
      ZipDecoder().decodeBytes(await zip.readAsBytes()).files.any((file) => file.name.contains('.versions/')),
      isFalse,
    );
    await backup(second).restoreFile(zip);
    await BackupService.applyPendingRestore(second.paths);
    await first.paths.sources.rename('${first.paths.support.path}/moved');
    final db = AppDb.open(second.paths.database);
    addTearDown(db.close);
    final b = manager(second, db);
    expect(await b.readScript('mangadex'), contains('0.9.9'));
    await b.installBuiltins();
    final row = (await b.find('mangadex'))!;
    expect(row.version, '0.9.9');
    expect(row.entryPath, startsWith(second.paths.sources.path));
    expect(await b.readScript('mangadex'), contains('0.9.9'));
  });

  testWidgets('内容源页：官方仓库有新版本时提示，可以一次全部更新', (tester) async {
    final zip = _zip(_files('0.2.0'));
    final index = jsonEncode(<String, Object?>{
      'sources': <Object?>[
        <String, Object?>{'id': 'demo', 'name': '示例源', 'version': '0.2.0', 'url': 'demo-0.2.0.zip', 'sha256': sha256.convert(zip).toString()},
      ],
    });
    final requested = <String>[];
    final repo = SourceRepository((url) async {
      requested.add(url.toString());
      return url.path.endsWith('index.json') ? Uint8List.fromList(utf8.encode(index)) : zip;
    });

    final (h, manager) = (await tester.runAsync(() async {
      final h = await Harness.create();
      final manager = SourceManager(
        db: h.db,
        sourcesDir: h.paths.sources,
        loadAsset: (key) => File(key).readAsString(),
        createSource: (manifest, script) => throw UnsupportedError('测试里不加载脚本'),
        appVersion: appVersion,
        log: h.log,
      );
      await manager.installFiles(_files('0.1.0'));
      return (h, manager);
    }))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDbProvider.overrideWithValue(h.db),
          settingsStoreProvider.overrideWithValue(h.settings),
          loggerProvider.overrideWithValue(h.log),
          sourceManagerProvider.overrideWithValue(manager),
          sourceRepositoryProvider.overrideWithValue(repo),
          sourcesReadyProvider.overrideWith((ref) async {}),
        ],
        child: const MaterialApp(home: SourcesPage()),
      ),
    );

    try {
      await _pumpUntil(tester, find.text('示例源'));
      expect(find.textContaining('有新版本'), findsNothing);

      final container = ProviderScope.containerOf(tester.element(find.byType(SourcesPage)));
      final pending = (await tester.runAsync(() => container.read(updateHintsProvider.notifier).checkSources()))!;
      expect(pending.single.version, '0.2.0');
      // 没填过仓库地址时查的是官方仓库。
      expect(requested.single, officialRepoUrls.first);

      await _pumpUntil(tester, find.text('1 个源有新版本'));
      expect(find.text('示例源 v0.2.0'), findsOneWidget);

      await tester.tap(find.text('全部更新'));
      await _pumpUntil(tester, find.text('已更新 1 个源'));
      expect((await tester.runAsync(() => manager.find('demo')))!.version, '0.2.0');
      expect(requested.last, 'https://gcore.jsdelivr.net/gh/iownmmiku/Hako@main/repo/demo-0.2.0.zip');
      expect(container.read(updateHintsProvider).sources, isEmpty);
      await tester.pump();
      expect(find.text('1 个源有新版本'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox());
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.runAsync(h.dispose);
    }
  });
}
