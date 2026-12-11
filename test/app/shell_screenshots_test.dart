import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/app/app.dart';
import 'package:mangaflow/app/providers.dart';
import 'package:mangaflow/core/database/app_db.dart';
import 'package:mangaflow/core/log/logger.dart';
import 'package:mangaflow/core/paths.dart';
import 'package:mangaflow/core/storage/settings.dart';
import 'package:mangaflow/core/storage/settings_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 把各页面渲染成 PNG 存到 build/screenshots/，供开发时肉眼检查布局。
///
/// 这不是像素级回归测试：断言只保证页面能正常渲染出内容，
/// 截图总是用最新结果覆盖旧图，由人（或智能体）看图确认。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final rootKey = GlobalKey();

  setUpAll(() async {
    await _loadFonts();
    // dynamic_color 在测试环境里没有原生实现，统一返回 null 表示“不支持”。
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dynamic_color/colors'),
          (call) async => null,
        );
  });

  Future<CoreServices> pumpApp(WidgetTester tester) async {
    // testWidgets 的测试体跑在假异步环境里，真实的文件 IO 在那里永远不会完成，
    // 所以准备阶段的 IO 必须放进 runAsync。
    final core = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final paths = await AppPaths.temporary();
      return CoreServices(
        paths: paths,
        logger: Logger(echo: false),
        settings: SettingsStore(prefs),
        db: AppDb.inMemory(),
      );
    }))!;
    addTearDown(() async {
      await core.db.close();
      core.settings.dispose();
      await core.logger.close();
      // 清理用同步 IO，避免再落进假异步环境。
      try {
        core.paths.support.parent.deleteSync(recursive: true);
      } on FileSystemException {
        // 临时目录已被系统清掉，忽略。
      }
    });

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    // 模拟手机的状态栏和手势导航条。
    tester.view.padding = const FakeViewPadding(top: 30, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 30, bottom: 24);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPathsProvider.overrideWithValue(core.paths),
          loggerProvider.overrideWithValue(core.logger),
          settingsStoreProvider.overrideWithValue(core.settings),
          appDbProvider.overrideWithValue(core.db),
        ],
        child: RepaintBoundary(key: rootKey, child: const MangaFlowApp()),
      ),
    );
    await tester.pumpAndSettle();
    return core;
  }

  Future<void> screenshot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final boundary =
          rootKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('build/screenshots/$name.png')
        ..createSync(recursive: true);
      file.writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('四个主页签和设置页', (tester) async {
    await pumpApp(tester);

    expect(find.text('书架'), findsWidgets);
    await screenshot(tester, 'p1_library');

    await tapAndSettle(tester, find.text('探索'));
    expect(find.text('内容源正在接入'), findsOneWidget);
    await screenshot(tester, 'p1_explore');

    await tapAndSettle(tester, find.text('动态'));
    expect(find.text('还没有新章节'), findsOneWidget);
    await screenshot(tester, 'p1_activity');

    await tapAndSettle(tester, find.text('我的'));
    expect(find.text('外观'), findsOneWidget);
    await screenshot(tester, 'p1_me');

    await tapAndSettle(tester, find.text('外观'));
    expect(find.text('主题模式'), findsOneWidget);
    await screenshot(tester, 'p1_appearance');

    // material_ui 的返回按钮不是框架里的 BackButton，tester.pageBack 找不到它。
    await tapAndSettle(tester, find.byType(BackButton));
    await tapAndSettle(tester, find.text('关于 MangaFlow'));
    expect(find.text('免责声明'), findsOneWidget);
    await screenshot(tester, 'p1_about');
  });

  testWidgets('深色主题', (tester) async {
    final core = await pumpApp(tester);
    await core.settings.update(
      (current) => current.copyWith(
        themeMode: AppThemeMode.dark,
        useDynamicColor: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('书架'), findsWidgets);
    await screenshot(tester, 'p1_library_dark');

    await tapAndSettle(tester, find.text('我的'));
    await tapAndSettle(tester, find.text('外观'));
    expect(find.text('主题模式'), findsOneWidget);
    await screenshot(tester, 'p1_appearance_dark');
  });
}

/// 加载真实的中文和图标字体，否则测试里文字会渲染成方块。
Future<void> _loadFonts() async {
  const cjkFont = r'C:\Windows\Fonts\msyh.ttc';
  final file = File(cjkFont);
  if (file.existsSync()) {
    final bytes = ByteData.sublistView(file.readAsBytesSync());
    // 分别注册成默认字体族和 Roboto，保证不同主题写法下都能命中。
    await (FontLoader('Roboto')..addFont(Future<ByteData>.value(bytes))).load();
    await (FontLoader('sans-serif')..addFont(Future<ByteData>.value(bytes)))
        .load();
  }
  final icons = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
  await (FontLoader('MaterialIcons')..addFont(Future<ByteData>.value(icons)))
      .load();
}
