import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/database/app_db.dart';
import '../../core/storage/source_files.dart';
import '../../core/log/logger.dart';
import '../api/manga_source.dart';
import 'manifest.dart';
import 'source_repository.dart';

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
    'kuaikan',
    'mkzhan',
    'kanman',
    'weebcentral',
    'flamecomics',
    'tapas',
    'ganganonline',
    'theduck',
    'comicfury',
    'sundaywebry',
    'comicdays',
    'kuragebunch',
    'comicwalker',
    'shonenjumpplus',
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

  // 文件切换、数据库更新和卸载按顺序进行，避免多个页面同时替换同一个源。
  Future<T> _serial<T>(Future<T> Function() action) => SourceFiles.write(sourcesDir, action);

  Directory _target(String id) => Directory(p.join(sourcesDir.path, id));
  Directory _versions(String id) => Directory(p.join(sourcesDir.path, '.versions', id));
  Directory _previous(String id) => Directory(p.join(_versions(id).path, 'previous'));

  Future<void> _recover(String id) async {
    if (!SourceManifest.idPattern.hasMatch(id)) throw const ManifestException('源 ID 无效');
    final dir = _versions(id);
    final old = Directory(p.join(dir.path, 'old'));
    final target = _target(id);
    if (!await old.exists()) return;
    final row = await find(id);
    final current = File(p.join(target.path, 'manifest.json'));
    // 数据库提交是切换完成的标志。提交前断电时优先恢复原目录。
    String? version;
    if (await current.exists()) {
      try {
        version = SourceManifest.parse(await current.readAsString()).version;
      } on ManifestException {
        // 新目录损坏，改用切换前的完整目录。
      }
    }
    if (row != null && version == row.version && await File(p.join(target.path, 'main.js')).exists()) {
      final previous = _previous(id);
      if (await previous.exists()) await previous.delete(recursive: true);
      await old.rename(previous.path);
    } else {
      if (await target.exists()) await target.delete(recursive: true);
      await old.rename(target.path);
    }
  }

  Future<String?> previousVersion(String id) async {
    final file = File(p.join(_previous(id).path, 'manifest.json'));
    if (!await file.exists()) return null;
    final manifest = SourceManifest.parse(await file.readAsString());
    final row = await find(id);
    if (row == null ||
        manifest.id != id ||
        !manifest.supportsApp(appVersion) ||
        Version.parse(manifest.version) >= Version.parse(row.version)) {
      return null;
    }
    return manifest.version;
  }

  Future<InstalledSource> rollback(String id, String version) => _serial(() async {
    await _recover(id);
    if (await previousVersion(id) != version) throw const ManifestException('上一个版本已变化，请刷新');
    final previous = _previous(id);
    final files = <String, Uint8List>{};
    await for (final entity in previous.list(recursive: true, followLinks: false)) {
      if (entity is File) files[p.relative(entity.path, from: previous.path)] = await entity.readAsBytes();
    }
    if (!files.containsKey('main.js')) throw const ManifestException('上一个版本的脚本不完整');
    final manifest = SourceManifest.parse(utf8.decode(files['manifest.json']!));
    final row = (await find(id))!;
    return _install(manifest, files, builtin: row.isBuiltin, rollbackFrom: row.version);
  });

  /// 安装或升级内置源。已装的版本不低于内置版本时跳过；用户自己的停用设置保留。
  Future<void> installBuiltins() => _serial(() async {
    for (final row in await all()) {
      try {
        await _recover(row.id);
        final path = _scriptFile(row).path;
        if (row.entryPath != path) {
          await (db.update(
            db.installedSources,
          )..where((t) => t.id.equals(row.id))).write(InstalledSourcesCompanion(entryPath: Value(path)));
        }
      } catch (error, stack) {
        log.e('source', '恢复内容源失败', error, stack);
      }
    }
    for (final (index, id) in builtinIds.indexed) {
      try {
        final manifestText = await loadAsset('assets/sources/$id/manifest.json');
        final manifest = SourceManifest.parse(manifestText);
        final existing = await find(id);
        if (existing != null &&
            (Version.parse(existing.version) >= Version.parse(manifest.version) ||
                await db.sourceKvDao.read(id, 'rollbackFrom') == manifest.version) &&
            _scriptFile(existing).existsSync()) {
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
  });

  /// 从 zip 安装或更新一个源。zip 里可以直接放文件，也可以多套一层文件夹。
  Future<InstalledSource> installZip(
    Uint8List bytes, {
    RepoEntry? expected,
    bool updateOnly = false,
    Future<bool> Function()? stillCurrent,
  }) async {
    if (expected != null) {
      SourceRepository.verify(bytes, expected.sha256);
    }
    final Archive archive;
    try {
      final decoder = ZipDecoder();
      archive = decoder.decodeBytes(bytes);
      if (archive.files.length != decoder.directory.fileHeaders.length) throw const ManifestException('源包包含重复文件');
    } catch (error) {
      throw ManifestException('不是有效的 zip 文件：$error');
    }
    final files = <String, Uint8List>{};
    var total = 0;
    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll('\\', '/');
      if (name.startsWith('/') ||
          name.contains(':') ||
          name.split('/').any((v) => v.isEmpty || v == '.' || v == '..') ||
          files.containsKey(name)) {
        throw ManifestException('源包里有不安全的路径：$name');
      }
      if (entry.size > maxPackageBytes - total) throw const ManifestException('源包太大（解压后超过 20MB）');
      final content = entry.content as List<int>;
      if (content.length != entry.size || getCrc32(content) != entry.crc32) throw const ManifestException('源包文件校验失败');
      total += content.length;
      if (total > maxPackageBytes) {
        throw const ManifestException('源包太大（解压后超过 20MB）');
      }
      files[name] = Uint8List.fromList(content);
    }
    return installFiles(
      _stripCommonFolder(files),
      expected: expected,
      updateOnly: updateOnly,
      stillCurrent: stillCurrent,
    );
  }

  /// 从一组文件（相对路径 → 内容）安装。必须包含 manifest.json 和 main.js。
  Future<InstalledSource> installFiles(
    Map<String, Uint8List> files, {
    RepoEntry? expected,
    bool updateOnly = false,
    Future<bool> Function()? stillCurrent,
  }) => _serial(() async {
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
    if (expected != null &&
        (manifest.id != expected.id ||
            manifest.version != expected.version ||
            (expected.minAppVersion != null && expected.minAppVersion != manifest.minAppVersion) ||
            !expected.supportsApp(appVersion))) {
      throw const ManifestException('源包的 ID、版本或应用要求与仓库索引不符');
    }
    await _recover(manifest.id);
    final existing = await find(manifest.id);
    if (updateOnly && existing == null) throw const ManifestException('源已卸载，已取消更新');
    if (existing != null && Version.parse(existing.version) >= Version.parse(manifest.version)) {
      throw const ManifestException('已安装同版或更高版本，如需回退请使用源详情页');
    }

    final builtin = existing?.isBuiltin ?? false;
    if (builtin) {
      // 同 id 的包覆盖内置源（通常是从官方源仓库更新）。仍算内置源：不能卸载，
      // 之后应用自带的版本更高时才会再换回来。
      log.i('source', '用安装包覆盖内置源 ${manifest.id}');
    }
    return _install(manifest, files, builtin: builtin, stillCurrent: stillCurrent);
  });

  Future<InstalledSource> _install(
    SourceManifest manifest,
    Map<String, Uint8List> files, {
    required bool builtin,
    int? sortOrder,
    String? rollbackFrom,
    Future<bool> Function()? stillCurrent,
  }) async {
    final id = manifest.id;
    final target = _target(id);
    final dir = _versions(id);
    final staging = Directory(p.join(dir.path, 'new'));
    final old = Directory(p.join(dir.path, 'old'));
    if (await staging.exists()) await staging.delete(recursive: true);
    await staging.create(recursive: true);
    final existing = await find(id);
    var moved = false;
    var published = false;
    try {
      for (final entry in files.entries) {
        final file = File(p.join(staging.path, p.normalize(entry.key)));
        if (!p.isWithin(staging.path, file.path)) throw const ManifestException('源文件路径无效');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(entry.value, flush: true);
      }
      if (stillCurrent != null && !await stillCurrent()) throw const ManifestException('仓库或安装状态已变化，请刷新');
      await _closeSource(id);
      if (await target.exists()) {
        await target.rename(old.path);
        moved = true;
      }
      await staging.rename(target.path);
      published = true;
      final now = DateTime.now();
      await db.transaction(() async {
        if (stillCurrent != null && !await stillCurrent()) throw const ManifestException('仓库已切换，已取消更新');
        await db
            .into(db.installedSources)
            .insertOnConflictUpdate(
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
        if (rollbackFrom != null) {
          await db.sourceKvDao.write(id, 'rollbackFrom', rollbackFrom);
        } else if (existing != null) {
          await db.sourceKvDao.remove(id, 'rollbackFrom');
        }
      });
    } catch (_) {
      if (published) await target.delete(recursive: true);
      if (moved) await old.rename(target.path);
      rethrow;
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
    if (moved) {
      try {
        await _recover(id);
      } on FileSystemException catch (e) {
        log.w('source', '下次启动整理上一版本', e);
      }
    }
    return (await find(id))!;
  }

  Future<int> _nextSortOrder() async {
    final rows = await all();
    return rows.fold<int>(0, (max, row) => row.sortOrder >= max ? row.sortOrder + 1 : max);
  }

  /// 卸载一个源：删文件、删数据库记录和它的全部私有数据（设置、账号、Cookie）。
  /// 内置源不能卸载，只能停用。
  Future<void> uninstall(String id) => _serial(() async {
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
    final history = _versions(id);
    if (await history.exists()) await history.delete(recursive: true);
  });

  Future<void> setEnabled(String id, bool enabled) => SourceFiles.read(sourcesDir, () async {
    await (db.update(db.installedSources)..where((tbl) => tbl.id.equals(id))).write(
      InstalledSourcesCompanion(enabled: Value(enabled), updatedAt: Value(DateTime.now())),
    );
    if (!enabled) await _closeSource(id);
  });

  /// 取出加载好的源。同一个源只加载一次；安装新版本或停用后会重新加载。
  Future<MangaSource> open(String id) => SourceFiles.read(sourcesDir, () => _openSource(id));

  Future<MangaSource> _openSource(String id) {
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
  Future<String> readScript(String id) => SourceFiles.read(sourcesDir, () async {
    final row = await find(id);
    if (row == null) throw StateError('没有安装内容源 $id');
    return _scriptFile(row).readAsString();
  });

  // 备份中的绝对路径属于原设备，所有读取均以本机目录为准。
  File _scriptFile(InstalledSource row) => File(p.join(sourcesDir.path, row.id, 'main.js'));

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
