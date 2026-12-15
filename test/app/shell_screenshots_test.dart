import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/app.dart';
import 'package:hako/features/media/media_data.dart';
import 'package:hako/features/media/text_reader.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/database/daos/activity_dao.dart';
import 'package:hako/core/database/daos/library_dao.dart';
import 'package:hako/core/log/logger.dart';
import 'package:hako/core/paths.dart';
import 'package:hako/core/storage/settings.dart';
import 'package:hako/core/storage/settings_store.dart';
import 'package:hako/source/api/models.dart';
import 'package:hako/source/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_source.dart';

/// 截图用的假源：没有封面（测试里不联网），有几部漫画和一份带章节的详情。
FakeSource _source() => FakeSource(
  comics: <SourceComic>[for (var i = 1; i <= 6; i++) SourceComic(id: 'c$i', title: '示例漫画 $i', subtitle: '作者 $i')],
  details: <String, SourceComicDetails>{
    for (var i = 1; i <= 6; i++)
      'c$i': SourceComicDetails(
        id: 'c$i',
        title: '示例漫画 $i',
        authors: const <String>['作者甲'],
        description: '一段用来看排版的简介。主角踏上旅途，遇到了各种各样的人。',
        tags: const <String, List<String>>{
          '类型': <String>['冒险', '奇幻', '日常'],
        },
        status: 'ongoing',
        chapters: <SourceChapter>[
          for (var n = 1; n <= 12; n++)
            SourceChapter(id: 'ch$n', title: '第 $n 话', number: n.toDouble(), publishedAt: DateTime.utc(2026, 1, n)),
        ],
      ),
  },
);

InstalledSource _row(FakeSource source) => InstalledSource(
  id: source.id,
  name: source.name,
  version: '1.0.0',
  enabled: true,
  isBuiltin: false,
  sortOrder: 0,
  entryPath: '',
  manifest: jsonEncode(<String, Object?>{
    'id': source.id,
    'name': source.name,
    'version': '1.0.0',
    'capabilities': source.manifest.capabilities,
  }),
  installedAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dynamic_color/colors'),
      (call) async => null,
    );
  });

  /// 让真实 IO（数据库、文件）有机会完成，再推进几帧。不用 pumpAndSettle：
  /// 加载中的转圈动画永远不会“停下”。
  Future<void> settle(WidgetTester tester, {int rounds = 8}) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<CoreServices> pumpApp(WidgetTester tester, {bool seed = false}) async {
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
    final source = _source();
    if (seed) {
      await tester.runAsync(() async {
        final library = LibraryDao(core.db);
        final activity = ActivityDao(core.db);
        final shelf = await library.createCollection('在追');
        for (var i = 1; i <= 5; i++) {
          final details = source.details['c$i']!;
          await library.saveDetails('fake', details, favorite: true);
          if (i <= 2) await library.setComicCollections(<String>['fake/c$i'], <int>{shelf});
          if (i.isOdd) {
            await library.markRead(<String>['fake/c$i/ch1', 'fake/c$i/ch2'], true);
            await library.saveProgress(comicKey: 'fake/c$i', chapterId: 'fake/c$i/ch3', chapterName: '第 3 话', page: 4);
          }
        }
        await activity.addUpdates(<UpdateEntriesCompanion>[
          for (var i = 1; i <= 3; i++)
            UpdateEntriesCompanion.insert(
              chapterId: 'fake/c$i/ch12',
              comicId: 'fake/c$i',
              comicTitle: '示例漫画 $i',
              chapterName: '第 12 话',
              fetchedAt: DateTime.now(),
            ),
        ]);
      });
    }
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
          // 不加载真实的内容源（QuickJS），换成内存里的假源。
          sourcesReadyProvider.overrideWith((ref) async {}),
          installedSourcesProvider.overrideWith(
            (ref) => Stream<List<InstalledSource>>.value(<InstalledSource>[_row(source)]),
          ),
          animeIndexProvider.overrideWith(
            (ref) async => {
              '42': Anime([
                '42',
                ['示例动画'],
                '2026-04-01',
                'tv',
                {'哔哩哔哩': 'https://www.bilibili.com/', '腾讯视频': 'https://v.qq.com/'},
              ]),
            },
          ),
          bookFeedProvider.overrideWith(
            (ref, feed) async => [(name: '示例轻小说', url: 'https://book.sfacg.com/Novel/21/')],
          ),
          mangaSourceProvider.overrideWith((ref, id) async => source),
        ],
        child: RepaintBoundary(key: rootKey, child: const HakoApp(backgroundWork: false)),
      ),
    );
    await settle(tester);
    return core;
  }

  Future<void> screenshot(WidgetTester tester, String name) async {
    await settle(tester, rounds: 4);
    await tester.runAsync(() async {
      final boundary = rootKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('build/screenshots/$name.png')..createSync(recursive: true);
      file.writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await settle(tester);
  }

  // 在测试时钟仍有效时取消 Drift 订阅，推进一帧让它的零延迟清理任务完成。
  void screenTest(String description, WidgetTesterCallback body) {
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      }
    });
  }

  screenTest('动漫选站、网络小说收藏和本地章节续读', (tester) async {
    final core = await pumpApp(tester);
    await tester.runAsync(() async {
      final book = await File('${core.paths.cache.path}/远行.txt').create(recursive: true);
      await book.writeAsString('第一章 车站\n列车缓缓出发。\n第二章 海岸\n终点站到了。');
      await importNovel(core.db.sourceKvDao, book);
    });
    // 测试里直接写库导入，书架上已经读过的列表要手动刷新（应用里由导入按钮刷新）。
    ProviderScope.containerOf(tester.element(find.byType(HakoApp))).invalidate(textShelfProvider);
    await tapAndSettle(tester, find.text('发现'));
    await tapAndSettle(tester, find.text('番剧'));
    expect(find.text('番剧库'), findsOneWidget);
    await tapAndSettle(tester, find.byTooltip('选择播放平台').first);
    expect(find.textContaining('地区限制'), findsOneWidget);
    await screenshot(tester, 'anime_platforms');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tapAndSettle(tester, find.text('小说'));
    expect(find.text('示例轻小说'), findsOneWidget);
    await tapAndSettle(tester, find.byTooltip('收藏到我的小说').first);

    // 收藏的网络小说和导入的 TXT 都出现在书架「全部」里，和漫画混排。
    await tapAndSettle(tester, find.text('书架'));
    expect(find.text('本地导入'), findsOneWidget);
    await screenshot(tester, 'p1_library_mixed');
    await tapAndSettle(tester, find.widgetWithText(ChoiceChip, '小说'));
    expect(find.text('在线收藏'), findsOneWidget);
    await tapAndSettle(tester, find.text('远行'));
    await settle(tester, rounds: 14);
    expect(find.text('1 / 2'), findsOneWidget);
    await tapAndSettle(tester, find.byTooltip('下一章'));
    await screenshot(tester, 'novel_reader');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tapAndSettle(tester, find.text('远行'));
    await settle(tester, rounds: 14);
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    // 读过的小说出现在书架「继续」和动态「历史」里，历史记录可以单独删掉。
    await tapAndSettle(tester, find.widgetWithText(ChoiceChip, '全部'));
    expect(find.text('读到第 2 章'), findsOneWidget);
    expect(find.text('共 2 章'), findsOneWidget);
    await tapAndSettle(tester, find.text('动态'));
    await tapAndSettle(tester, find.text('历史'));
    await tapAndSettle(tester, find.widgetWithText(ChoiceChip, '小说'));
    expect(find.text('读到第 2 章 · 共 2 章'), findsOneWidget);
    await screenshot(tester, 'p5_history_novel');
    await tapAndSettle(tester, find.byTooltip('删除记录'));
    await settle(tester);
    expect(find.text('读到第 2 章 · 共 2 章'), findsNothing);
    expect(find.text('还没有阅读记录'), findsOneWidget);
  });

  screenTest('空书架和空动态', (tester) async {
    await pumpApp(tester);
    expect(find.text('书架还是空的'), findsOneWidget);
    await screenshot(tester, 'p1_library_empty');

    await tapAndSettle(tester, find.text('动态'));
    expect(find.text('还没有新章节'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    await screenshot(tester, 'p1_activity_empty');
  });

  screenTest('四个主页签和设置页', (tester) async {
    await pumpApp(tester, seed: true);

    // 「全部」：继续阅读的卡片 + 混排的收藏。
    expect(find.text('继续'), findsOneWidget);
    expect(find.text('示例漫画 3'), findsWidgets);
    await screenshot(tester, 'p5_library');

    // 「漫画」里有收藏夹时显示页签：默认 + 在追。
    await tapAndSettle(tester, find.widgetWithText(ChoiceChip, '漫画'));
    expect(find.text('在追'), findsOneWidget);
    await tapAndSettle(tester, find.text('在追'));
    expect(find.text('示例漫画 1'), findsWidgets);
    await screenshot(tester, 'p5_library_collection');

    await tapAndSettle(tester, find.byTooltip('筛选与显示'));
    expect(find.text('已下载'), findsOneWidget);
    await screenshot(tester, 'p5_library_filter');
    await tester.tapAt(const Offset(200, 80));
    await settle(tester);

    await tapAndSettle(tester, find.text('发现'));
    expect(find.text('最近更新'), findsOneWidget);
    expect(find.text('示例漫画 6'), findsWidgets);
    await screenshot(tester, 'p3_explore');

    await tapAndSettle(tester, find.text('示例漫画 6').last);
    expect(find.text('第 12 话'), findsOneWidget);
    expect(find.text('加入书架'), findsOneWidget);
    await screenshot(tester, 'p3_comic');
    await tapAndSettle(tester, find.byType(BackButton));

    await tapAndSettle(tester, find.text('动态'));
    expect(find.text('第 12 话'), findsNWidgets(3));
    await screenshot(tester, 'p5_activity');

    await tapAndSettle(tester, find.text('我的'));
    expect(find.text('外观'), findsOneWidget);
    await screenshot(tester, 'p1_me');

    await tapAndSettle(tester, find.text('内容源'));
    expect(find.text('测试源'), findsOneWidget);
    await screenshot(tester, 'p2_sources');
    await tapAndSettle(tester, find.byType(BackButton));

    await tapAndSettle(tester, find.text('阅读器'));
    expect(find.text('阅读模式'), findsWidgets);
    await screenshot(tester, 'p8_reader_settings');
    await tapAndSettle(tester, find.byType(BackButton));

    await tapAndSettle(tester, find.text('数据'));
    expect(find.text('创建备份'), findsOneWidget);
    expect(find.text('缓存'), findsOneWidget);
    await screenshot(tester, 'p8_data');
    await tapAndSettle(tester, find.byType(BackButton));

    await tapAndSettle(tester, find.text('外观'));
    expect(find.text('主题模式'), findsOneWidget);
    await screenshot(tester, 'p1_appearance');

    // material_ui 的返回按钮不是框架里的 BackButton，tester.pageBack 找不到它。
    await tapAndSettle(tester, find.byType(BackButton));
    await tapAndSettle(tester, find.text('关于次元匣'));
    expect(find.text('次元匣 Hako'), findsOneWidget);
    expect(find.text('免责声明'), findsOneWidget);
    await screenshot(tester, 'p1_about');
  });

  screenTest('动态角标只在查看更新后消失', (tester) async {
    final core = await pumpApp(tester, seed: true);
    final dao = ActivityDao(core.db);
    expect(find.text('3'), findsWidgets);
    await tapAndSettle(tester, find.text('动态'));
    await tapAndSettle(tester, find.text('我的'));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('3'), findsWidgets);
    await tapAndSettle(tester, find.text('动态'));
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(find.text('3'), findsNothing);
    await tester.runAsync(() async {
      expect(await dao.watchUnseenUpdateCount().first, 0);
    });
  });

  screenTest('管理收藏夹并保留原有漫画', (tester) async {
    final core = await pumpApp(tester, seed: true);
    final dao = LibraryDao(core.db);
    await tapAndSettle(tester, find.widgetWithText(ChoiceChip, '漫画'));
    await tapAndSettle(tester, find.byTooltip('管理收藏夹'));
    await tapAndSettle(tester, find.text('新建收藏夹'));
    await tester.enterText(find.byType(TextFormField), ' 在追 ');
    await tapAndSettle(tester, find.text('确定'));
    expect(find.text('这个名称已被使用'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), ' 稍后读 ');
    await tapAndSettle(tester, find.text('确定'));
    await tapAndSettle(tester, find.text('稍后读'));
    await tester.enterText(find.byType(TextFormField), '周末');
    await tapAndSettle(tester, find.text('确定'));
    await tapAndSettle(tester, find.byTooltip('管理 周末'));
    await tapAndSettle(tester, find.text('上移'));
    expect(tester.getTopLeft(find.text('周末')).dy, lessThan(tester.getTopLeft(find.text('在追')).dy));
    await tapAndSettle(tester, find.byTooltip('管理 在追'));
    await tapAndSettle(tester, find.text('删除'));
    await tapAndSettle(tester, find.text('删除'));
    expect(find.text('在追'), findsNothing);
    await tester.runAsync(() async {
      expect(await dao.collectionsOf('fake/c1'), isEmpty);
      expect(await dao.comic('fake/c1'), isNotNull);
    });
  });

  screenTest('深色主题', (tester) async {
    final core = await pumpApp(tester, seed: true);
    await core.settings.update((current) => current.copyWith(themeMode: AppThemeMode.dark, useDynamicColor: false));
    await settle(tester);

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
    await (FontLoader('sans-serif')..addFont(Future<ByteData>.value(bytes))).load();
    // 小说阅读默认用 serif，测试机上没有宋体，借雅黑代替以便看清排版。
    await (FontLoader('serif')..addFont(Future<ByteData>.value(bytes))).load();
  }
  final icons = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
  await (FontLoader('MaterialIcons')..addFont(Future<ByteData>.value(icons))).load();
}
