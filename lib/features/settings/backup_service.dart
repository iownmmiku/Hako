import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../core/database/app_db.dart';
import '../../core/log/logger.dart';
import '../../core/paths.dart';
import '../../core/storage/settings.dart';
import '../../core/storage/settings_store.dart';

/// 备份文件不对时抛出。
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => 'BackupException: $message';
}

/// 自动备份列表只读取文件信息，选中恢复时才解包校验。
class AutomaticBackup {
  const AutomaticBackup(this.file, this.createdAt, this.size, {this.isLegacy = false});

  final File file;
  final DateTime createdAt;
  final int size;
  final bool isLegacy;
}

/// 备份与恢复：一个 zip，里面是数据库快照（书架、进度、历史、追踪、源的设置和账号）、
/// 应用设置，以及用户自己安装的源包文件。
///
/// 恢复时设置立即生效；数据库不能在打开状态下替换，所以先放到一边，下次启动时再换上。
class BackupService {
  BackupService({
    required this.db,
    required this.settings,
    required this.paths,
    required this.appVersion,
    required this.log,
  });

  static const String marker = 'backup.json';
  static const String _app = 'Hako';
  static const String _legacyApp = 'MangaFlow';
  static const String dbEntry = 'hako.db';
  static const String _legacyDbEntry = 'mangaflow.db';
  static const String settingsEntry = 'settings.json';
  static const String sourcesPrefix = 'sources/';
  static const String pendingName = 'restore-pending.db';
  static const int _keepCount = 5;
  static final RegExp _autoName = RegExp(r'^Hako-auto-\d{8}-\d{6}\.zip$');
  static final Map<String, Future<void>> _dailyTasks = <String, Future<void>>{};

  final AppDb db;
  final SettingsStore settings;
  final AppPaths paths;
  final String appVersion;
  final Logger log;

  /// 生成备份文件（放在缓存目录里，由调用方另存）。
  Future<File> createBackup({DateTime? now}) async {
    final time = now ?? DateTime.now();
    final out = File(p.join(paths.temp.path, 'Hako-backup-${_stamp(time)}.zip'));
    await writeBackup(out, time);
    return out;
  }

  /// 手动导出与自动备份共用同一份格式。每次单独创建快照，避免同时导出时相互覆盖。
  Future<void> writeBackup(File out, DateTime time) async {
    await out.parent.create(recursive: true);
    final work = await out.parent.createTemp('snapshot-');
    try {
      final snapshot = File(p.join(work.path, dbEntry));
      await db.customStatement('VACUUM INTO ?', <Object?>[snapshot.path]);
      final sources = paths.sources;
      final settingsBytes = utf8.encode(jsonEncode(settings.value.toJson()));
      final metadata = jsonEncode(<String, Object?>{
        'app': _app,
        'appVersion': appVersion,
        'schemaVersion': db.schemaVersion,
        'createdAt': time.toIso8601String(),
        'format': 2,
      });
      // 只传文件和已序列化的数据，压缩与摘要计算不阻塞界面。
      await Isolate.run(() => _encode(out, snapshot, sources, metadata, settingsBytes));
    } finally {
      await work.delete(recursive: true);
    }
  }

  static Future<void> _encode(
    File out,
    File snapshot,
    Directory sources,
    String metadata,
    List<int> settingsBytes,
  ) async {
    final archive = Archive()
      ..addFile(_text(marker, metadata))
      ..addFile(_bytes(dbEntry, await snapshot.readAsBytes()))
      ..addFile(_bytes(settingsEntry, settingsBytes));
    if (await sources.exists()) {
      await for (final entity in sources.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final relative = p.relative(entity.path, from: sources.path).replaceAll('\\', '/');
        archive.addFile(_bytes('$sourcesPrefix$relative', await entity.readAsBytes()));
      }
    }
    final digests = <String, String>{
      for (final file in archive.files) file.name: sha256.convert(file.content as List<int>).toString(),
    };
    archive.addFile(_text('checksums.json', jsonEncode(digests)));
    await out.writeAsBytes(ZipEncoder().encode(archive)!, flush: true);
  }

  /// 读入备份：设置马上生效，源包文件写回，数据库等下次启动时替换。
  Future<void> restore(Uint8List bytes) async {
    try {
      await paths.support.create(recursive: true);
      final work = await paths.support.createTemp('restore-');
      try {
        final stage = File(p.join(work.path, dbEntry));
        final (archive, restored) = await _verify(bytes, stage, db.schemaVersion);
        await _applyRestore(archive, restored, stage, work);
      } finally {
        await work.delete(recursive: true);
      }
    } on BackupException {
      rethrow;
    } on FileSystemException {
      rethrow;
    } catch (_) {
      throw const BackupException('备份内容损坏或不完整');
    }
  }

  /// 只在调用方的临时目录解出数据库。自动备份也做同样的校验，不触发恢复。
  static Future<(Archive, AppSettings)> _verify(Uint8List bytes, File stage, int schemaVersion) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: true);
    } catch (_) {
      throw const BackupException('不是有效的备份文件');
    }
    ArchiveFile? find(String name) => archive.files.where((f) => f.isFile && f.name == name).firstOrNull;
    final markerFile = find(marker);
    if (markerFile == null) throw const BackupException('不是次元匣的备份文件');
    final meta = jsonDecode(utf8.decode(markerFile.content as List<int>));
    if (meta is! Map || (meta['app'] != _app && meta['app'] != _legacyApp)) {
      throw const BackupException('不是次元匣的备份文件');
    }
    final schema = meta['schemaVersion'];
    if (schema is int && schema > schemaVersion) {
      throw const BackupException('备份来自更新版本的次元匣，请先升级应用');
    }
    if (schema != schemaVersion ||
        meta['appVersion'] is! String ||
        DateTime.tryParse('${meta["createdAt"]}') == null) {
      throw const BackupException('备份版本或元数据无效');
    }
    final entries = archive.files.where((f) => f.isFile).toList();
    final names = <String>{};
    for (final f in entries) {
      if (!names.add(f.name)) throw const BackupException('备份包含重复文件');
      if (f.name.startsWith(sourcesPrefix)) {
        final relative = f.name.substring(sourcesPrefix.length);
        if (relative.contains('\\') ||
            relative.contains(':') ||
            relative.split('/').any((part) => part.isEmpty || part == '.' || part == '..')) {
          throw const BackupException('备份中的源文件名无效');
        }
      }
    }
    if (meta['format'] != null || names.contains('checksums.json')) {
      if (meta['format'] != 2) throw const BackupException('不支持的备份格式');
      final digests = jsonDecode(utf8.decode(find('checksums.json')!.content as List<int>)) as Map;
      if (digests.length != entries.length - 1) throw const BackupException('备份文件数量不符');
      for (final f in entries) {
        if (f.name != 'checksums.json' && digests[f.name] != sha256.convert(f.content as List<int>).toString()) {
          throw const BackupException('备份校验失败，现有数据未更改');
        }
      }
    }
    final config = jsonDecode(utf8.decode(find(settingsEntry)!.content as List<int>)) as Map<String, dynamic>;
    final restored = AppSettings.fromJson(config);
    final normalized = restored.toJson();
    if (config.isEmpty ||
        !config.keys.toSet().containsAll(<String>['themeMode', 'readingMode']) ||
        config.entries.any(
          (e) => normalized.containsKey(e.key) && jsonEncode(normalized[e.key]) != jsonEncode(e.value),
        )) {
      throw const BackupException('设置内容无效');
    }
    // 摘要使用包内原名。校验完成后才选择数据库，避免两个条目同时存在时误选。
    if (names.contains(dbEntry) && names.contains(_legacyDbEntry)) {
      throw const BackupException('备份包含多个数据库');
    }
    final dbFile = find(dbEntry) ?? find(_legacyDbEntry);
    if (dbFile == null) throw const BackupException('备份里缺少数据库');

    await stage.writeAsBytes(dbFile.content as List<int>, flush: true);
    await validate(stage);
    return (archive, restored);
  }

  Future<void> _applyRestore(Archive archive, AppSettings restored, File stage, Directory rollback) async {
    final original = settings.value;
    final previous = <String, File?>{};
    try {
      await settings.update((_) => restored);
      for (final file in archive.files) {
        if (!file.isFile || !file.name.startsWith(sourcesPrefix)) continue;
        final relative = file.name.substring(sourcesPrefix.length);
        if (relative.isEmpty || relative.split('/').contains('..')) continue;
        final target = File(p.join(paths.sources.path, relative));
        if (!p.isWithin(paths.sources.path, p.normalize(target.path)) || previous.containsKey(target.path)) {
          throw const BackupException('源目录无效');
        }
        await target.parent.create(recursive: true);
        previous[target.path] = await target.exists()
            ? await target.copy(p.join(rollback.path, previous.length.toString()))
            : null;
        await target.writeAsBytes(file.content as List<int>, flush: true);
      }
      final pending = File(p.join(paths.support.path, pendingName));
      await stage.rename(pending.path);
    } catch (_) {
      await settings.update((_) => original);
      for (final entry in previous.entries) {
        if (entry.value != null) {
          await entry.value!.copy(entry.key);
        } else if (await File(entry.key).exists()) {
          await File(entry.key).delete();
        }
      }
      rethrow;
    }
  }

  /// 在独立 isolate 校验快照，不打开或迁移当前数据库。
  static Future<void> validate(File file) async {
    final path = file.path;
    await Isolate.run(() async {
      try {
        final sql = sqlite3.open(path, mode: OpenMode.readOnly);
        try {
          if (sql.select('PRAGMA integrity_check').single.values.first != 'ok' ||
              sql.select('PRAGMA user_version').single.values.first != 2) {
            throw const BackupException('数据库版本或完整性检查失败');
          }
          final tables = sql.select("SELECT name FROM sqlite_master WHERE type='table'").map((r) => r['name']).toSet();
          final model = AppDb.inMemory();
          try {
            for (final table in model.allTables) {
              final name = table.actualTableName;
              final columns = sql.select('PRAGMA table_info("$name")').map((row) => row['name']).toSet();
              if (!tables.contains(name) || !columns.containsAll(table.$columns.map((col) => col.$name))) {
                throw const BackupException('备份数据库结构不完整');
              }
            }
          } finally {
            await model.close();
          }
        } finally {
          sql.close();
        }
      } catch (_) {
        throw const BackupException('数据库损坏或不兼容，已保留原数据');
      }
    });
  }

  /// 从新到旧列出已发布的备份。旧版快照只在还没有完整备份时显示。
  Future<List<AutomaticBackup>> automaticBackups() async {
    final dir = paths.autoBackups;
    final backups = <AutomaticBackup>[];
    if (await dir.exists()) {
      await for (final file in dir.list(followLinks: false)) {
        if (file is! File || !_autoName.hasMatch(p.basename(file.path))) continue;
        final stat = await file.stat();
        if (stat.type == FileSystemEntityType.file) {
          backups.add(AutomaticBackup(file, stat.modified, stat.size));
        }
      }
    }
    if (backups.isEmpty) {
      final legacy = paths.legacySnapshot;
      final stat = await legacy.stat();
      if (stat.type == FileSystemEntityType.file) {
        backups.add(AutomaticBackup(legacy, stat.modified, stat.size, isLegacy: true));
      }
    }
    backups.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return backups;
  }

  /// 按私有目录复用任务，即使服务在写入期间重建，也不会同时操作同一个临时目录。
  Future<void> daily({DateTime? now}) {
    final key = paths.autoBackups.path;
    return _dailyTasks[key] ??= _runDaily(now ?? DateTime.now()).whenComplete(() {
      _dailyTasks.remove(key);
    });
  }

  Future<void> _runDaily(DateTime time) async {
    try {
      if (await paths.dailyOff.exists()) return;
      final previous = await automaticBackups();
      final latest = previous.firstOrNull;
      if (latest != null && !latest.isLegacy && time.difference(latest.createdAt) < const Duration(hours: 24)) {
        return;
      }

      final name = 'Hako-auto-${_stamp(time)}${_two(time.second)}.zip';
      final target = File(p.join(paths.autoBackups.path, name));
      if (await target.exists()) return;
      // 临时文件与成品在同一文件系统内。即使系统中断进程，下次也能复用并清理此目录。
      final work = Directory(p.join(paths.autoBackups.path, '.pending'));
      await work.create(recursive: true);
      try {
        final temp = File(p.join(work.path, 'backup.zip.tmp'));
        await writeBackup(temp, time);
        final stage = File(p.join(work.path, dbEntry));
        final schema = db.schemaVersion;
        await Isolate.run(() async {
          await _verify(await temp.readAsBytes(), stage, schema);
        });
        if (await paths.dailyOff.exists()) return;
        // 记录本次快照时间，跨时区或夏令时切换时仍按实际经过的时长计算。
        await temp.setLastModified(time);
        await temp.rename(target.path);
      } finally {
        try {
          await work.delete(recursive: true);
        } on FileSystemException catch (error, stack) {
          log.e('backup', '清理自动备份临时文件失败', error, stack);
        }
      }
      await _prune(previous);
    } catch (error, stack) {
      log.e('backup', '自动完整备份失败', error, stack);
    }
  }

  /// 新文件已就位，只需保留最近的四份旧备份。逐个处理清理失败的文件。
  Future<void> _prune(List<AutomaticBackup> previous) async {
    for (final file in <File>[
      paths.legacySnapshot,
      for (final old in previous.skip(_keepCount - 1)) old.file,
    ]) {
      try {
        if (await file.exists()) await file.delete();
      } on FileSystemException catch (error, stack) {
        log.e('backup', '清理旧备份失败', error, stack);
      }
    }
  }

  Future<void> restoreSnapshot(File file) async {
    await validate(file);
    final pending = File(p.join(paths.support.path, pendingName));
    final stage = await file.copy('${pending.path}.new');
    await stage.rename(pending.path);
  }

  static Future<bool> applyPendingRestore(AppPaths paths) async {
    final pending = File(p.join(paths.support.path, pendingName));
    final current = paths.database;
    final backup = File('${current.path}.bak');
    if (!await pending.exists()) return false;
    await validate(pending);
    final moved = <String, String>{};
    try {
      for (final suffix in <String>['-wal', '-shm', '-journal', '']) {
        final file = File('${current.path}$suffix');
        if (await file.exists()) {
          final dest = '${backup.path}$suffix';
          await file.rename(dest);
          moved[file.path] = dest;
        }
      }
      await pending.rename(current.path);
      return true;
    } catch (_) {
      for (final item in moved.entries.toList().reversed) {
        await File(item.value).rename(item.key);
      }
      rethrow;
    }
  }

  static ArchiveFile _text(String name, String text) => _bytes(name, utf8.encode(text));

  static ArchiveFile _bytes(String name, List<int> bytes) => ArchiveFile(name, bytes.length, bytes);

  static String _stamp(DateTime time) =>
      '${time.year}${_two(time.month)}${_two(time.day)}-${_two(time.hour)}${_two(time.minute)}';

  static String _two(int value) => value.toString().padLeft(2, '0');
}
