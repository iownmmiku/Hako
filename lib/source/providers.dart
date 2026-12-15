import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import '../app/app_info.dart';
import '../app/providers.dart';
import '../core/database/app_db.dart';
import '../core/network/client.dart';
import 'api/manga_source.dart';
import 'api/source_spec.dart';
import 'engine/flutter_js_engine.dart';
import 'engine/source_runtime.dart';
import 'host/source_host.dart';
import 'js_source.dart';
import 'loader/manifest.dart';
import 'loader/source_manager.dart';
import 'loader/source_repository.dart';

/// 全部源的 console 输出。
final Provider<SourceConsoleLog> sourceConsoleProvider = Provider<SourceConsoleLog>((ref) => SourceConsoleLog());

/// 预置脚本（Source SDK）。所有源共用，只读一次。
final FutureProvider<String> sourcePreludeProvider = FutureProvider<String>(
  (ref) => rootBundle.loadString('assets/source_sdk/prelude.js'),
);

final Provider<SourceManager> sourceManagerProvider = Provider<SourceManager>((ref) {
  final db = ref.watch(appDbProvider);
  final logger = ref.watch(loggerProvider);
  final manager = SourceManager(
    db: db,
    sourcesDir: ref.watch(appPathsProvider).sources,
    loadAsset: rootBundle.loadString,
    appVersion: appVersion,
    log: logger,
    createSource: (manifest, script) {
      final host = SourceHost(
        manifest: manifest,
        http: ref.read(appHttpProvider),
        kv: db.sourceKvDao,
        log: logger,
        console: ref.read(sourceConsoleProvider),
      );
      // 预置脚本在 sourcesReadyProvider 里已经读好了，这里一定有值。
      final prelude = ref.read(sourcePreludeProvider).requireValue;
      return JsSource(
        manifest: manifest,
        appVersion: appVersion,
        host: host,
        runtime: SourceRuntime(
          prelude: prelude,
          sourceCode: script,
          bridge: host.handle,
          createEngine: (bridge, onWarning) => FlutterJsEngine(bridge: bridge, onWarning: onWarning),
          onWarning: (message) => logger.w('source:${manifest.id}', message),
        ),
      );
    },
  );
  ref.onDispose(manager.dispose);
  return manager;
});

/// 内容源系统准备就绪：预置脚本已读入、内置源已安装或升级。用到源的页面先等它。
final FutureProvider<void> sourcesReadyProvider = FutureProvider<void>((ref) async {
  await ref.watch(sourcePreludeProvider.future);
  await ref.watch(sourceManagerProvider).installBuiltins();
});

/// 已安装的源（含停用的）。
final StreamProvider<List<InstalledSource>> installedSourcesProvider = StreamProvider<List<InstalledSource>>((
  ref,
) async* {
  await ref.watch(sourcesReadyProvider.future);
  yield* ref.watch(sourceManagerProvider).watchAll();
});

final prioritySourceProvider = FutureProvider<String?>(
  (ref) => ref.watch(sourceKvDaoProvider).read('_app', 'prioritySource'),
);

/// 已启用、且按 NSFW 开关过滤后的源，带上解析好的清单。探索、搜索页用它。
final Provider<AsyncValue<List<SourceManifest>>> enabledSourcesProvider = Provider<AsyncValue<List<SourceManifest>>>((
  ref,
) {
  final showNsfw = ref.watch(settingsProvider.select((settings) => settings.showNsfw));
  final priority = ref.watch(prioritySourceProvider).value;
  return ref
      .watch(installedSourcesProvider)
      .whenData(
        (rows) => <SourceManifest>[
          for (final row in [...rows.where((r) => r.id == priority), ...rows.where((r) => r.id != priority)])
            if (row.enabled)
              if (manifestOf(row) case final manifest? when showNsfw || !manifest.nsfw) manifest,
        ],
      );
});

/// 数据库里存的清单原文解析成对象；坏掉的返回 null。
SourceManifest? manifestOf(InstalledSource row) {
  try {
    return SourceManifest.parse(row.manifest);
  } on ManifestException {
    return null;
  }
}

/// 加载好的源。源的版本或启用状态变化后会自动换成新实例。
final FutureProviderFamily<MangaSource, String> mangaSourceProvider = FutureProvider.family<MangaSource, String>((
  ref,
  id,
) async {
  final rows = await ref.watch(installedSourcesProvider.future);
  final row = rows.where((row) => row.id == id).firstOrNull;
  if (row == null) throw StateError('没有安装内容源 $id');
  if (!row.enabled) throw StateError('内容源 ${row.name} 已停用');
  return ref.watch(sourceManagerProvider).open(id);
});

/// 源声明的区块。
final FutureProviderFamily<SourceSpec, String> sourceSpecProvider = FutureProvider.family<SourceSpec, String>((
  ref,
  id,
) async {
  final source = await ref.watch(mangaSourceProvider(id).future);
  return source.spec();
});

/// 下载任意地址的全部内容（源包、仓库索引）。不带任何源的 Cookie。
final Provider<Future<Uint8List> Function(Uri url)> downloadBytesProvider =
    Provider<Future<Uint8List> Function(Uri url)>((ref) {
      final http = ref.watch(appHttpProvider);
      return (url) async {
        final dio = await http.clientFor('_app');
        try {
          final response = await dio.getUri<List<int>>(url, options: Options(responseType: ResponseType.bytes));
          return Uint8List.fromList(response.data ?? const <int>[]);
        } on DioException catch (error) {
          throw mapDioError(error, url: url.toString());
        }
      };
    });

final Provider<SourceRepository> sourceRepositoryProvider = Provider<SourceRepository>(
  (ref) => SourceRepository(ref.watch(downloadBytesProvider)),
);
