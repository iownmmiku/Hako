import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/app_info.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/features/settings/appearance_page.dart';
import 'package:hako/features/sources/sources_page.dart';
import 'package:hako/source/loader/source_manager.dart';
import 'package:hako/source/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/harness.dart';

/// 装一个标为成人向的源。成人向源装好后默认停用。
Future<void> _installAdult(SourceManager manager) async {
  final manifest = jsonEncode(<String, Object?>{
    'id': 'adult',
    'name': '成人源',
    'version': '0.1.0',
    'minAppVersion': '0.1.0',
    'lang': 'zh',
    'nsfw': true,
    'capabilities': <String>['search', 'read'],
  });
  await manager.installFiles(<String, Uint8List>{
    'manifest.json': Uint8List.fromList(utf8.encode(manifest)),
    'main.js': Uint8List.fromList(utf8.encode('class Adult extends Source {}')),
  });
}

/// 数据库读写需要真实的异步，交替推进真实时间和界面，直到 [finder] 出现。
Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

Future<(Harness, SourceManager)> _host(WidgetTester tester, Widget page) async {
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
    await _installAdult(manager);
    return (h, manager);
  }))!;
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appDbProvider.overrideWithValue(h.db),
        settingsStoreProvider.overrideWithValue(h.settings),
        loggerProvider.overrideWithValue(h.log),
        sourceManagerProvider.overrideWithValue(manager),
        sourcesReadyProvider.overrideWith((ref) async {}),
      ],
      child: MaterialApp(home: page),
    ),
  );
  return (h, manager);
}

/// 搭好页面跑 [body]，最后先卸载页面、让 drift 的收尾计时器跑完，再关数据库。
Future<void> _run(WidgetTester tester, Widget page, Future<void> Function(Harness h, SourceManager manager) body) async {
  final (h, manager) = await _host(tester, page);
  try {
    await body(h, manager);
  } finally {
    await tester.pumpWidget(const SizedBox());
    // 页面里发起的数据库操作要真实的异步才能跑完，跑完才能关库。
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.runAsync(h.dispose);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('内容源页：成人向源标出被隐藏；启用时可以顺手打开「显示 NSFW 内容」', (tester) async {
    await _run(tester, const SourcesPage(), (h, manager) async {
      await _pumpUntil(tester, find.textContaining('NSFW（发现和搜索中隐藏）'));
      expect((await tester.runAsync(() => manager.find('adult')))!.enabled, isFalse);

      await tester.tap(find.byType(Switch));
      await _pumpUntil(tester, find.text('在发现和搜索里显示？'));
      await tester.tap(find.text('打开显示'));
      await _pumpUntil(tester, find.text('v0.1.0 · zh · NSFW'));

      expect(h.settings.value.showNsfw, isTrue);
      expect((await tester.runAsync(() => manager.find('adult')))!.enabled, isTrue);
      expect(find.textContaining('隐藏'), findsNothing);
    });
  });

  testWidgets('内容源页：启用成人向源时选「暂不」，只启用、不改显示开关', (tester) async {
    await _run(tester, const SourcesPage(), (h, manager) async {
      await _pumpUntil(tester, find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await _pumpUntil(tester, find.text('暂不'));
      await tester.tap(find.text('暂不'));
      await tester.pump();

      expect(h.settings.value.showNsfw, isFalse);
      expect((await tester.runAsync(() => manager.find('adult')))!.enabled, isTrue);
    });
  });

  testWidgets('外观页：打开「显示 NSFW 内容」时，提示启用还停用着的成人向源', (tester) async {
    await _run(tester, const AppearancePage(), (h, manager) async {
      await tester.scrollUntilVisible(find.text('显示 NSFW 内容'), 200);
      await tester.tap(find.text('显示 NSFW 内容'));
      await _pumpUntil(tester, find.text('启用成人向内容源？'));
      expect(find.textContaining('成人源'), findsOneWidget);
      await tester.tap(find.text('启用'));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }

      expect(h.settings.value.showNsfw, isTrue);
      expect((await tester.runAsync(() => manager.find('adult')))!.enabled, isTrue);
    });
  });

  testWidgets('外观页：没有停用的成人向源时，打开开关不弹窗', (tester) async {
    await _run(tester, const AppearancePage(), (h, manager) async {
      await tester.runAsync(() => manager.setEnabled('adult', true));
      await tester.scrollUntilVisible(find.text('显示 NSFW 内容'), 200);
      await tester.tap(find.text('显示 NSFW 内容'));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }

      expect(h.settings.value.showNsfw, isTrue);
      expect(find.text('启用成人向内容源？'), findsNothing);
    });
  });
}
