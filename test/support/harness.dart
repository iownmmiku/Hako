import 'dart:async';
import 'dart:io';

import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/database/daos/activity_dao.dart';
import 'package:hako/core/database/daos/library_dao.dart';
import 'package:hako/core/database/daos/track_dao.dart';
import 'package:hako/core/log/logger.dart';
import 'package:hako/core/network/client.dart';
import 'package:hako/core/network/proxy.dart';
import 'package:hako/core/paths.dart';
import 'package:hako/core/storage/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NoProxyReader implements SystemProxyReader {
  @override
  Future<SystemProxy?> read() async => null;
}

/// 服务层测试共用的环境：内存数据库、临时目录、设置、不走代理的 HTTP 客户端。
class Harness {
  Harness._(this.db, this.paths, this.settings, this.log, this.http);

  static Future<Harness> create() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final settings = SettingsStore(await SharedPreferences.getInstance());
    final db = AppDb.inMemory();
    final log = Logger(echo: false);
    final http = AppHttpClient(
      settings: settings,
      kv: db.sourceKvDao,
      log: log,
      requestLog: RequestLog(),
      proxyResolver: ProxyResolver(reader: NoProxyReader()),
    );
    return Harness._(db, await AppPaths.temporary(), settings, log, http);
  }

  final AppDb db;
  late final LibraryDao library = LibraryDao(db);
  late final ActivityDao activity = ActivityDao(db);
  late final TrackDao tracks = TrackDao(db);
  final AppPaths paths;
  final SettingsStore settings;
  final Logger log;
  final AppHttpClient http;

  Future<void> dispose() async {
    await db.close();
    await log.close();
    settings.dispose();
    try {
      await paths.support.parent.delete(recursive: true);
    } on FileSystemException {
      // Windows 上偶尔有文件还被占着，留给系统清理。
    }
  }
}

/// 反复检查 [condition] 直到成立；超时抛错，免得测试卡死。
Future<void> waitFor(FutureOr<bool> Function() condition, {Duration timeout = const Duration(seconds: 10)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!await condition()) {
    if (DateTime.now().isAfter(deadline)) throw TimeoutException('条件一直没有满足', timeout);
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
