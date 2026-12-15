import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/app_db.dart';
import '../core/database/daos/activity_dao.dart';
import '../core/database/daos/library_dao.dart';
import '../core/database/daos/track_dao.dart';
import '../core/database/daos/source_kv_dao.dart';
import '../core/image/image_cache.dart';
import '../core/log/logger.dart';
import '../core/network/client.dart';
import '../core/network/proxy.dart';
import '../core/network/rate_limiter.dart';
import '../core/paths.dart';
import '../core/platform/system_bridge.dart';
import '../core/storage/settings.dart';
import '../core/storage/settings_store.dart';
import '../source/host/source_host.dart';

/// 应用目录。启动时通过 `overrideWithValue` 注入。
final Provider<AppPaths> appPathsProvider = Provider<AppPaths>((ref) {
  throw UnimplementedError('appPathsProvider 必须在启动时注入');
});

/// 日志。启动时注入，因为文件落盘目录要等 AppPaths 解析完。
final Provider<Logger> loggerProvider = Provider<Logger>((ref) {
  throw UnimplementedError('loggerProvider 必须在启动时注入');
});

/// 全部 HTTP 请求的记录总线。
final Provider<RequestLog> requestLogProvider = Provider<RequestLog>(
  (ref) => RequestLog(),
);

/// 设置存储。启动时注入。
final Provider<SettingsStore> settingsStoreProvider =
    Provider<SettingsStore>((ref) {
      throw UnimplementedError('settingsStoreProvider 必须在启动时注入');
    });

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final store = ref.watch(settingsStoreProvider);
    void onChanged() => state = store.value;
    store.addListener(onChanged);
    ref.onDispose(() => store.removeListener(onChanged));
    return store.value;
  }

  Future<void> update(
    AppSettings Function(AppSettings current) mutate,
  ) => ref.read(settingsStoreProvider).update(mutate);
}

/// 当前设置。`ref.watch(settingsProvider).themeMode` 即可订阅某一项。
final NotifierProvider<SettingsNotifier, AppSettings> settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// 数据库。启动时注入。
final Provider<AppDb> appDbProvider = Provider<AppDb>((ref) {
  throw UnimplementedError('appDbProvider 必须在启动时注入');
});

final Provider<SourceKvDao> sourceKvDaoProvider = Provider<SourceKvDao>(
  (ref) => ref.watch(appDbProvider).sourceKvDao,
);

final Provider<LibraryDao> libraryDaoProvider = Provider<LibraryDao>(
  (ref) => LibraryDao(ref.watch(appDbProvider)),
);

final Provider<ActivityDao> activityDaoProvider = Provider<ActivityDao>(
  (ref) => ActivityDao(ref.watch(appDbProvider)),
);

final Provider<TrackDao> trackDaoProvider = Provider<TrackDao>(
  (ref) => TrackDao(ref.watch(appDbProvider)),
);

/// 原生小功能（选文件、存文件、常亮屏……），测试里可以换成假的。
final Provider<SystemBridge> systemBridgeProvider = Provider<SystemBridge>(
  (ref) => const SystemBridge(),
);

final Provider<RateLimiterRegistry> rateLimitersProvider =
    Provider<RateLimiterRegistry>((ref) => RateLimiterRegistry());

/// 系统代理读取器，测试里可以换成假的。
final Provider<SystemProxyReader> systemProxyReaderProvider =
    Provider<SystemProxyReader>((ref) => MethodChannelSystemProxyReader());

final Provider<ProxyResolver> proxyResolverProvider = Provider<ProxyResolver>(
  (ref) => ProxyResolver(reader: ref.watch(systemProxyReaderProvider)),
);

/// HTTP 客户端工厂。
final Provider<AppHttpClient> appHttpProvider = Provider<AppHttpClient>((
  ref,
) {
  final db = ref.watch(appDbProvider);
  final client = AppHttpClient(
    settings: ref.watch(settingsStoreProvider),
    kv: ref.watch(sourceKvDaoProvider),
    log: ref.watch(loggerProvider),
    requestLog: ref.watch(requestLogProvider),
    limiters: ref.watch(rateLimitersProvider),
    proxyResolver: ref.watch(proxyResolverProvider),
    sourceUserAgent: (sourceId) async {
      final row = await (db.select(db.installedSources)..where((t) => t.id.equals(sourceId))).getSingleOrNull();
      if (row == null) return null;
      final manifest = jsonDecode(row.manifest);
      return manifest is Map && manifest['userAgent'] is String ? manifest['userAgent'] as String : null;
    },
  );
  ref.onDispose(client.dispose);
  return client;
});

/// 图片磁盘缓存。
final Provider<ImageCacheService> imageCacheProvider =
    Provider<ImageCacheService>((ref) {
      final kv = ref.watch(sourceKvDaoProvider);
      final cache = ImageCacheService(
        directory: ref.watch(appPathsProvider).images,
        http: ref.watch(appHttpProvider),
        log: ref.watch(loggerProvider),
        sourceHeaders: (sourceId, url) async =>
            SourceHost.imageHeadersFor(await kv.read(sourceId, SourceHost.imageHeadersKey), url),
        maxBytes: ref.watch(
          settingsProvider.select(
            (settings) => settings.imageCacheLimitMB * 1024 * 1024,
          ),
        ),
      );
      return cache;
    });
