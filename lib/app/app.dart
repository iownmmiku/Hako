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
import '../features/explore/explore_page.dart';
import '../features/library/library_page.dart';
import '../features/me/about_page.dart';
import '../features/me/diagnostics_page.dart';
import '../features/me/me_page.dart';
import '../features/shell/main_shell_page.dart';
import '../features/settings/appearance_page.dart';
import 'providers.dart';
import 'theme.dart';

/// 路由路径集中在这里，避免散落在各处的字符串拼错。
abstract final class AppRoutes {
  AppRoutes._();

  static const String library = '/library';
  static const String explore = '/explore';
  static const String activity = '/activity';
  static const String me = '/me';

  static const String appearance = '/settings/appearance';
  static const String diagnostics = '/settings/diagnostics';
  static const String about = '/settings/about';
}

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
      GoRoute(
        parentNavigatorKey: rootKey,
        path: AppRoutes.appearance,
        builder: (context, state) => const AppearancePage(),
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: AppRoutes.diagnostics,
        builder: (context, state) => const DiagnosticsPage(),
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: AppRoutes.about,
        builder: (context, state) => const AboutPage(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('页面不存在')),
      body: Center(child: Text(state.error?.toString() ?? '未知路由')),
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});

/// 应用根组件：根据设置组装主题和路由。
class MangaFlowApp extends ConsumerWidget {
  const MangaFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          title: 'MangaFlow',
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
  PaintingBinding.instance.imageCache.maximumSizeBytes = 256 * 1024 * 1024;

  final prefs = await SharedPreferences.getInstance();
  return CoreServices(
    paths: paths,
    logger: logger,
    settings: SettingsStore(prefs),
    db: AppDb.open(paths.database),
  );
}
