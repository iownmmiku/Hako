import 'dart:async';
import 'dart:ui';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/database/app_db.dart';
import '../core/log/logger.dart';
import '../core/paths.dart';
import '../core/storage/settings.dart';
import '../core/storage/settings_store.dart';
import '../features/activity/activity_page.dart';
import '../features/comic/comic_page.dart';
import '../features/downloads/download_service.dart';
import '../features/downloads/downloads_page.dart';
import '../features/explore/category_pages.dart';
import '../features/explore/explore_page.dart';
import '../features/library/library_page.dart';
import '../features/me/about_page.dart';
import '../features/me/diagnostics_page.dart';
import '../features/me/me_page.dart';
import '../features/media/hub.dart';
import '../features/media/play/anime_sources_page.dart';
import '../features/media/play/play_sources_page.dart';
import '../features/reader/reader_page.dart';
import '../features/search/search_page.dart';
import '../features/settings/appearance_page.dart';
import '../features/settings/backup_service.dart';
import '../features/settings/data_page.dart';
import '../features/settings/settings_pages.dart';
import '../features/shared/desktop_input.dart';
import '../features/shell/main_shell_page.dart';
import '../features/sources/source_debugger_page.dart';
import '../features/sources/source_detail_page.dart';
import '../features/sources/source_repo_page.dart';
import '../features/sources/sources_page.dart';
import '../features/updates/app_updates.dart';
import '../features/updates/update_service.dart';
import '../source/api/models.dart';
import '../source/providers.dart';
import 'providers.dart';
import 'routes.dart';
import 'theme.dart';

export 'routes.dart';

/// 盖在主页签之上的页面（不显示底部导航）。
GoRoute _page(GlobalKey<NavigatorState> rootKey, String path, Widget Function(Map<String, String> query, Object? extra) build) {
  return GoRoute(
    parentNavigatorKey: rootKey,
    path: path,
    builder: (context, state) => build(state.uri.queryParameters, state.extra),
  );
}

/// 缺参数的链接（比如手动输错）给一个提示页，而不是崩溃。
Widget _missing(String what) => Scaffold(
  appBar: AppBar(),
  body: Center(child: Text('链接缺少$what')),
);

final Provider<GoRouter> routerProvider = Provider<GoRouter>((ref) {
  final rootKey = GlobalKey<NavigatorState>(debugLabel: 'rootNavigator');
  final router = GoRouter(
    navigatorKey: rootKey,
    initialLocation: AppRoutes.library,
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShellPage(navigationShell: navigationShell),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.library,
                builder: (context, state) => const LibraryPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.explore,
                builder: (context, state) => const ExplorePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.activity,
                builder: (context, state) => const ActivityPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.me,
                builder: (context, state) => const MePage(),
              ),
            ],
          ),
        ],
      ),
      // 详情类页面盖在主页签之上，不显示底部导航。
      _page(rootKey, AppRoutes.appearance, (q, e) => const AppearancePage()),
      _page(rootKey, AppRoutes.readerSettings, (q, e) => const ReaderSettingsPage()),
      _page(rootKey, AppRoutes.librarySettings, (q, e) => const LibrarySettingsPage()),
      _page(rootKey, AppRoutes.networkSettings, (q, e) => const NetworkSettingsPage()),
      _page(rootKey, AppRoutes.trackingSettings, (q, e) => const TrackingSettingsPage()),
      _page(rootKey, AppRoutes.dataSettings, (q, e) => const DataSettingsPage()),
      _page(rootKey, AppRoutes.diagnostics, (q, e) => const DiagnosticsPage()),
      _page(rootKey, AppRoutes.about, (q, e) => const AboutPage()),
      _page(rootKey, AppRoutes.downloads, (q, e) => const DownloadsPage()),
      _page(rootKey, AppRoutes.animeSources, (q, e) => const AnimeSourcesPage()),
      _page(rootKey, AppRoutes.animePlayPath, (q, e) {
        final subject = q['subject'];
        if (subject == null || subject.isEmpty) return _missing('条目');
        return PlaySourcesPage(
          subjectId: subject,
          title: q['title'] ?? '',
          names: (q['names'] ?? '').split('\n').where((n) => n.trim().isNotEmpty).toList(),
        );
      }),
      _page(rootKey, AppRoutes.sources, (q, e) => const SourcesPage()),
      _page(rootKey, AppRoutes.sourceRepo, (q, e) => const SourceRepoPage()),
      _page(rootKey, AppRoutes.sourceDetailPath, (q, e) {
        final id = q['id'];
        return id == null ? _missing('内容源') : SourceDetailPage(sourceId: id);
      }),
      _page(rootKey, AppRoutes.debuggerPath, (q, e) => SourceDebuggerPage(initialSourceId: q['source'])),
      _page(
        rootKey,
        AppRoutes.searchPath,
        (q, e) => SearchPage(initialSourceId: q['source'], initialQuery: q['q'], readableOnly: q['readable'] == '1'),
      ),
      _page(rootKey, AppRoutes.comicPath, (q, e) {
        final source = q['source'];
        final id = q['id'];
        if (source == null || id == null) return _missing('漫画');
        return ComicPage(sourceId: source, comicId: id, preview: e is SourceComic ? e : null);
      }),
      _page(rootKey, AppRoutes.readerPath, (q, e) {
        final source = q['source'];
        final comic = q['comic'];
        final chapter = q['chapter'];
        if (source == null || comic == null || chapter == null) return _missing('章节');
        return ReaderPage(
          key: ValueKey<String>('$source/$comic/$chapter'),
          sourceId: source,
          comicId: comic,
          chapterId: chapter,
          initialPage: int.tryParse(q['page'] ?? ''),
        );
      }),
      _page(rootKey, AppRoutes.categoryPath, (q, e) {
        final source = q['source'];
        return source == null ? _missing('内容源') : CategoryPage(sourceId: source);
      }),
      _page(rootKey, AppRoutes.categoryComicsPath, (q, e) {
        final source = q['source'];
        final category = q['category'];
        if (source == null || category == null) return _missing('分类');
        return CategoryComicsPage(sourceId: source, category: category, param: q['param']);
      }),
      _page(rootKey, AppRoutes.rankingPath, (q, e) {
        final source = q['source'];
        return source == null ? _missing('内容源') : RankingPage(sourceId: source);
      }),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('页面不存在')),
      body: Center(child: Text(state.error?.toString() ?? '未知路由')),
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});

/// 启动后加载内容源、检查自动备份、继续没下完的下载、按间隔检查追更，
/// 开了自动检查时再查次元匣新版本和内容源更新。
/// 每一步失败只记日志，不影响打开应用。
Future<void> startBackgroundWork(WidgetRef ref) async {
  final log = ref.read(loggerProvider);
  final backup = ref.read(backupServiceProvider);
  try {
    await ref.read(sourcesReadyProvider.future);
  } catch (error, stack) {
    log.e('startup', '内容源初始化失败', error, stack);
    return;
  } finally {
    // 等内置源安装结束再读取源目录。初始化失败也要检查备份。
    unawaited(backup.daily());
  }
  if (ref.read(settingsProvider).autoCheckUpdates) {
    unawaited(ref.read(updateHintsProvider.notifier).checkAll());
    unawaited(refreshAirtimesIfFollowing(ref));
  }
  try {
    await ref.read(downloadServiceProvider).resumeOnLaunch();
  } catch (error, stack) {
    log.e('startup', '恢复下载队列失败', error, stack);
  }
  try {
    await ref.read(updateStatusProvider.notifier).checkIfDue();
  } catch (error, stack) {
    log.e('startup', '自动检查更新失败', error, stack);
  }
}

/// 应用根组件：根据设置组装主题和路由。
class HakoApp extends ConsumerStatefulWidget {
  const HakoApp({super.key, this.backgroundWork = true});

  /// 测试里关掉，避免启动时去加载真实的内容源。
  final bool backgroundWork;

  @override
  ConsumerState<HakoApp> createState() => _HakoAppState();
}

class _HakoAppState extends ConsumerState<HakoApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    if (widget.backgroundWork) {
      WidgetsBinding.instance.addObserver(this);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(startBackgroundWork(ref));
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(ref.read(backupServiceProvider).daily());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(routerProvider);
    final seedValue = settings.seedColorValue;
    final seed = seedValue == null ? null : Color(seedValue);
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final light = AppTheme.scheme(
          brightness: Brightness.light,
          seed: seed,
          dynamicScheme: settings.useDynamicColor ? lightDynamic : null,
        );
        final dark = AppTheme.scheme(
          brightness: Brightness.dark,
          seed: seed,
          dynamicScheme: settings.useDynamicColor ? darkDynamic : null,
        );
        return MaterialApp.router(
          title: '次元匣',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.build(light),
          darkTheme: AppTheme.build(dark),
          themeMode: switch (settings.themeMode) {
            AppThemeMode.system => ThemeMode.system,
            AppThemeMode.light => ThemeMode.light,
            AppThemeMode.dark => ThemeMode.dark,
          },
          locale: const Locale('zh', 'CN'),
          supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          routerConfig: router,
          scrollBehavior: const AppScrollBehavior(),
          builder: (context, child) {
            var content = child!;
            // 播放器记下的分集在启动和回到前台时应用，提示显示在当前页面。
            if (widget.backgroundWork) {
              content = WatchEventsListener(onOpenSubject: (id, title) => pushAnime(router, id, title), child: content);
            }
            return DesktopShortcuts(onBack: router.routerDelegate.popRoute, child: content);
          },
        );
      },
    );
  }
}

/// 启动阶段准备好的各个服务。[main] 用它们生成 Riverpod 的 override。
class CoreServices {
  const CoreServices({
    required this.paths,
    required this.logger,
    required this.settings,
    required this.db,
  });

  final AppPaths paths;
  final Logger logger;
  final SettingsStore settings;
  final AppDb db;
}

Future<CoreServices> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerNativeLicenses();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final paths = await AppPaths.resolve();
  final logger = Logger()..attachFileSink(paths.logs);

  // 框架错误和未捕获异常都记进日志，诊断页才看得到。
  FlutterError.onError = (details) {
    logger.e(
      'flutter',
      details.exceptionAsString(),
      details.exception,
      details.stack,
    );
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logger.e('uncaught', error.toString(), error, stack);
    return kDebugMode;
  };

  // 阅读器里连续滚动的大图很多，给解码后的图片多留一些内存。
  PaintingBinding.instance.imageCache.maximumSizeBytes = (PlatformDispatcher.instance.views.first.physicalSize.longestSide < 2200 ? 96 : 160) * 1024 * 1024;

  // 上次“从备份恢复”留下的数据库要在打开数据库之前换上。
  try {
    if (await BackupService.applyPendingRestore(paths)) logger.i('backup', '已从备份恢复数据库');
  } catch (error, stack) {
    logger.e('backup', '恢复数据库失败', error, stack);
  }

  final prefs = await SharedPreferences.getInstance();
  return CoreServices(
    paths: paths,
    logger: logger,
    settings: SettingsStore(prefs),
    db: AppDb.open(paths.database),
  );
}

/// 鼠标也能拖动列表：电脑上横向的推荐栏只靠竖向滚轮是翻不动的。
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{...super.dragDevices, PointerDeviceKind.mouse};
}
