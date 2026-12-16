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
