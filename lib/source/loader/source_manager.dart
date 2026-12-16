import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/database/app_db.dart';
import '../../core/log/logger.dart';
import '../api/manga_source.dart';
import 'manifest.dart';

/// 读取打包进应用的资源文件（rootBundle.loadString），测试里换成直接读磁盘。
typedef AssetLoader = Future<String> Function(String key);

/// 由清单和脚本造出一个可调用的源。
typedef SourceFactory = MangaSource Function(SourceManifest manifest, String script);

/// 管理已安装的内容源：内置源的安装与升级、从 zip 安装、卸载、启用停用，
/// 以及按 id 取出加载好的 [MangaSource]。
class SourceManager {
  SourceManager({
    required this.db,
    required this.sourcesDir,
    required this.loadAsset,
    required this.createSource,
    required this.appVersion,
    required this.log,
  });

  /// 随应用发布的内置源，位于 `assets/sources/<id>/`。
  static const List<String> builtinIds = <String>[
    'mangadex',
    'zaimanhua',
    'dongmanmanhua',
    'dm5',
    'kkk',
    'weebcentral',
    'flamecomics',
    'manwaba',
    'komga',
    'lanraragi',
    'bangumi',
  ];

  /// 单个源包解压后的大小上限。
  static const int maxPackageBytes = 20 * 1024 * 1024;

  final AppDb db;
  final Directory sourcesDir;
  final AssetLoader loadAsset;
  final SourceFactory createSource;
  final String appVersion;
  final Logger log;

  final Map<String, Future<MangaSource>> _open = <String, Future<MangaSource>>{};

  Stream<List<InstalledSource>> watchAll() {
    final query = db.select(db.installedSources)
      ..orderBy(<OrderClauseGenerator<$InstalledSourcesTable>>[
        (tbl) => OrderingTerm.asc(tbl.sortOrder),
        (tbl) => OrderingTerm.asc(tbl.name),
      ]);
    return query.watch();
  }

  Future<List<InstalledSource>> all() => watchAll().first;

  Future<InstalledSource?> find(String id) {
    return (db.select(db.installedSources)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  /// 安装或升级内置源。已装的版本不低于内置版本时跳过；用户自己的停用设置保留。
  Future<void> installBuiltins() async {
    for (final (index, id) in builtinIds.indexed) {
      try {
        final manifestText = await loadAsset('assets/sources/$id/manifest.json');
        final manifest = SourceManifest.parse(manifestText);
        final existing = await find(id);
        if (existing != null &&
            Version.parse(existing.version) >= Version.parse(manifest.version) &&
            File(existing.entryPath).existsSync()) {
          continue;
        }
        final script = await loadAsset('assets/sources/$id/main.js');
        await _install(
          manifest,
          <String, Uint8List>{
            'manifest.json': utf8.encode(manifestText),
            'main.js': utf8.encode(script),
          },
          builtin: true,
          sortOrder: index,
        );
        log.i('source', '内置源 $id 已安装 ${manifest.version}');
      } catch (error, stack) {
        // 一个内置源坏了不能拖垮整个应用。
        log.e('source', '安装内置源 $id 失败', error, stack);
      }
    }
  }

  /// 从 zip 安装或更新一个源。zip 里可以直接放文件，也可以多套一层文件夹。
  Future<InstalledSource> installZip(Uint8List bytes) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (error) {
      throw ManifestException('不是有效的 zip 文件：$error');
    }
    final files = <String, Uint8List>{};
    var total = 0;
    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll('\\', '/');
      if (name.startsWith('/') || name.split('/').contains('..')) {
        throw ManifestException('源包里有不安全的路径：$name');
      }
      final content = entry.content as List<int>;
      total += content.length;
      if (total > maxPackageBytes) {
        throw const ManifestException('源包太大（解压后超过 20MB）');
      }
      files[name] = Uint8List.fromList(content);
    }
    return installFiles(_stripCommonFolder(files));
  }

  /// 从一组文件（相对路径 → 内容）安装。必须包含 manifest.json 和 main.js。
  Future<InstalledSource> installFiles(Map<String, Uint8List> files) async {
    final manifestBytes = files['manifest.json'];
    if (manifestBytes == null) {
      throw const ManifestException('源包里没有 manifest.json');
    }
    if (!files.containsKey('main.js')) {
      throw const ManifestException('源包里没有 main.js');
    }
    final manifest = SourceManifest.parse(utf8.decode(manifestBytes, allowMalformed: true));
    if (!manifest.supportsApp(appVersion)) {
      throw ManifestException('这个源需要次元匣 ${manifest.minAppVersion} 或更高版本');
    }
    final existing = await find(manifest.id);
    final builtin = existing?.isBuiltin ?? false;
    if (builtin) {
      // 同 id 的包覆盖内置源（通常是从官方源仓库更新）。仍算内置源：不能卸载，
      // 之后应用自带的版本更高时才会再换回来。
      log.i('source', '用安装包覆盖内置源 ${manifest.id}');
    }
    return _install(manifest, files, builtin: builtin);
  }

  Future<InstalledSource> _install(
    SourceManifest manifest,
    Map<String, Uint8List> files, {
    required bool builtin,
    int? sortOrder,
  }) async {
    final target = Directory(p.join(sourcesDir.path, manifest.id));
    final staging = Directory('${target.path}.installing');
    if (staging.existsSync()) await staging.delete(recursive: true);
    await staging.create(recursive: true);
    for (final entry in files.entries) {
      final file = File(p.join(staging.path, p.normalize(entry.key)));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(entry.value, flush: true);
    }
    await _closeSource(manifest.id);
    if (target.existsSync()) await target.delete(recursive: true);
    await staging.rename(target.path);

    final existing = await find(manifest.id);
    final now = DateTime.now();
    await db.into(db.installedSources).insertOnConflictUpdate(
      InstalledSourcesCompanion.insert(
        id: manifest.id,
        name: manifest.name,
        version: manifest.version,
        enabled: Value(existing?.enabled ?? (manifest.enabledByDefault && !manifest.nsfw)),
        isBuiltin: Value(builtin),
        sortOrder: Value(existing?.sortOrder ?? sortOrder ?? (await _nextSortOrder())),
        entryPath: p.join(target.path, 'main.js'),
        manifest: manifest.encode(),
        installedAt: existing?.installedAt ?? now,
        updatedAt: now,
      ),
    );
    return (await find(manifest.id))!;
  }

  Future<int> _nextSortOrder() async {
    final rows = await all();
    return rows.fold<int>(0, (max, row) => row.sortOrder >= max ? row.sortOrder + 1 : max);
  }

  /// 卸载一个源：删文件、删数据库记录和它的全部私有数据（设置、账号、Cookie）。
  /// 内置源不能卸载，只能停用。
  Future<void> uninstall(String id) async {
    final existing = await find(id);
    if (existing == null) return;
    if (existing.isBuiltin) {
      throw StateError('内置源不能卸载，可以停用');
    }
    await _closeSource(id);
    final dir = Directory(p.join(sourcesDir.path, id));
    if (dir.existsSync()) await dir.delete(recursive: true);
    await (db.delete(db.installedSources)..where((tbl) => tbl.id.equals(id))).go();
    await db.sourceKvDao.removeSource(id);
  }

  Future<void> setEnabled(String id, bool enabled) async {
    await (db.update(db.installedSources)..where((tbl) => tbl.id.equals(id))).write(
      InstalledSourcesCompanion(enabled: Value(enabled), updatedAt: Value(DateTime.now())),
    );
    if (!enabled) await _closeSource(id);
  }

  /// 取出加载好的源。同一个源只加载一次；安装新版本或停用后会重新加载。
  Future<MangaSource> open(String id) {
    final cached = _open[id];
    if (cached != null) return cached;
    final loading = _load(id);
    _open[id] = loading;
    loading.then<void>(
      (_) {},
      onError: (Object _) {
        // 失败的不缓存，下次重新试。错误本身由调用方处理。
        if (identical(_open[id], loading)) _open.remove(id);
      },
    );
    return loading;
  }

  Future<MangaSource> _load(String id) async {
    final row = await find(id);
    if (row == null) throw StateError('没有安装内容源 $id');
    if (!row.enabled) throw StateError('内容源 ${row.name} 已停用');
    final script = await _scriptFile(row).readAsString();
    return createSource(SourceManifest.parse(row.manifest), script);
  }

  /// 已安装的源的脚本原文，调试台展示用。
  Future<String> readScript(String id) async {
    final row = await find(id);
    if (row == null) throw StateError('没有安装内容源 $id');
    return _scriptFile(row).readAsString();
  }

  /// 源脚本文件。从备份恢复到另一台设备时记录里的绝对路径会失效，这时到源目录里找。
  File _scriptFile(InstalledSource row) {
    final recorded = File(row.entryPath);
    if (recorded.existsSync()) return recorded;
    return File(p.join(sourcesDir.path, row.id, 'main.js'));
  }

  /// 丢掉已加载的源，下次 [open] 时重新读脚本。调试台“重载”用。
  Future<void> reload(String id) => _closeSource(id);

  Future<void> _closeSource(String id) async {
    final pending = _open.remove(id);
    if (pending == null) return;
    try {
      (await pending).dispose();
    } catch (_) {
      // 加载失败的不需要释放。
    }
  }

  Future<void> dispose() async {
    for (final id in _open.keys.toList()) {
      await _closeSource(id);
    }
  }

  /// zip 里所有文件都在同一个顶层文件夹下时，去掉这一层。
  static Map<String, Uint8List> _stripCommonFolder(Map<String, Uint8List> files) {
    if (files.containsKey('manifest.json') || files.isEmpty) return files;
    final firstSegments = files.keys.map((name) => name.split('/').first).toSet();
    if (firstSegments.length != 1) return files;
    final prefix = '${firstSegments.single}/';
    if (!files.keys.every((name) => name.startsWith(prefix))) return files;
    return <String, Uint8List>{
      for (final entry in files.entries) entry.key.substring(prefix.length): entry.value,
    };
  }
}
