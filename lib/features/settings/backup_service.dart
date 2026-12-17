import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../core/database/app_db.dart';
import '../../core/log/logger.dart';
import '../../core/paths.dart';
import '../../core/storage/settings.dart';
import '../../core/storage/source_files.dart';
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
enum RestorePart { settings, sources, database }

class BackupService {
  final Future<int?> Function()? freeSpace;
  Future<void> checkSpace(int requiredBytes) async {
    final available = await freeSpace?.call();
    if (available != null && available < requiredBytes + 8 * 1024 * 1024) {
      throw const BackupException('剩余存储空间不足，请先清理缓存');
    }
  }

  BackupService({
    this.freeSpace,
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
  Future<void> writeBackup(File out, DateTime time) =>
      SourceFiles.snapshot(paths.sources, () => _writeBackup(out, time));

  Future<void> _writeBackup(File out, DateTime time) async {
    if (freeSpace != null) {
      final row = await db
          .customSelect('SELECT page_count * page_size AS bytes FROM pragma_page_count, pragma_page_size')
          .getSingle();
      var bytes = row.read<int>('bytes') * 2;
      if (await paths.sources.exists()) {
        await for (final item in paths.sources.list(recursive: true, followLinks: false)) {
          if (item is File) bytes += await item.length();
        }
      }
      await checkSpace(bytes);
    }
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
    final output = OutputFileStream(out.path);
    final encoder = ZipEncoder()..startEncode(output);
    final digests = <String, String>{};
    void add(String name, List<int> bytes) {
      digests[name] = sha256.convert(bytes).toString();
      encoder.addFile(_bytes(name, bytes));
    }

    // 先把大文件流式压缩到临时文件，再交给 ZIP 编码器原样写入。
    // archive 3 的默认压缩路径会把整个输入读进内存。
    Future<void> addFile(String name, File file) async {
      final temp = File(p.join(snapshot.parent.path, 'compressed'));
      int crc = 0;
      int size = 0;
      final input = file.openRead().map((bytes) {
        crc = getCrc32(bytes, crc);
        size += bytes.length;
        return bytes;
      });
      await ZLibCodec(raw: true, level: 1).encoder.bind(input).pipe(temp.openWrite());
      digests[name] = (await sha256.bind(file.openRead()).first).toString();
      if (size == 0) {
        encoder.addFile(_bytes(name, const []));
      } else {
        final stream = InputFileStream(temp.path);
        try {
          encoder.addFile(ArchiveFile(name, size, stream, ArchiveFile.DEFLATE)..crc32 = crc, autoClose: false);
        } finally {
          await stream.close();
        }
      }
    }

    try {
      add(marker, utf8.encode(metadata));
      await addFile(dbEntry, snapshot);
      await snapshot.delete();
      add(settingsEntry, settingsBytes);
      if (await sources.exists()) {
        await for (final entity in sources.list(recursive: true, followLinks: false)) {
          if (entity is! File) continue;
          final relative = p.relative(entity.path, from: sources.path).replaceAll('\\', '/');
          if (relative.startsWith('.versions/')) continue;
          await addFile('$sourcesPrefix$relative', entity);
        }
      }
      encoder.addFile(_text('checksums.json', jsonEncode(digests)));
      encoder.endEncode();
    } finally {
      await output.close();
    }
  }

  Future<void> restore(Uint8List bytes) => _restore(null, bytes);
  Future<void> restoreFile(File file, {Set<RestorePart>? parts}) => _restore(file, null, parts);

  Future<void> _restore(File? file, Uint8List? bytes, [Set<RestorePart>? parts]) async {
    final selected = Set<RestorePart>.of(parts ?? RestorePart.values);
    if (selected.isEmpty) throw const BackupException('请至少选择一项');
    try {
      await paths.support.create(recursive: true);
      final work = await paths.support.createTemp('restore-');
      try {
        final input = file ?? await File(p.join(work.path, 'input.zip')).writeAsBytes(bytes!);
        final stage = File(p.join(work.path, dbEntry));
        final schema = db.schemaVersion;
        final (files, restored) = await _verifyInBackground(input, stage, schema, await freeSpace?.call());
        await SourceFiles.write(paths.sources, () => _applyRestore(files, restored, stage, work, selected));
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

  // 单独创建闭包，避免把文件操作队列里的数据库连接传给后台 isolate。
  static Future<(Map<String, File>, AppSettings)> _verifyInBackground(File input, File stage, int schema, int? space) =>
      Isolate.run(() => _verify(input, stage, schema, space));

  // 仅按序号写入临时目录，校验全部完成之前不触碰应用设置、数据库和源。
  static Future<(Map<String, File>, AppSettings)> _verify(File zip, File stage, int schemaVersion, [int? space]) async {
    final input = InputFileStream(zip.path);
    final files = <String, File>{};
    try {
      final decoder = ZipDecoder();
      final archive = decoder.decodeBuffer(input);
      if (space != null && archive.files.fold<int>(8388608, (n, e) => n + e.size) > space) {
        throw const BackupException('剩余存储空间不足，无法解压备份');
      }
      if (archive.files.length != decoder.directory.fileHeaders.length) throw const BackupException('备份包含重复文件');
      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        if (files.containsKey(entry.name)) throw const BackupException('备份包含重复文件');
        if ((entry.name == marker || entry.name == settingsEntry || entry.name == 'checksums.json') &&
            entry.size > 8 * 1024 * 1024) {
          throw const BackupException('备份元数据过大');
        }
        if (entry.name.startsWith(sourcesPrefix) && entry.size > 20 * 1024 * 1024) {
          throw const BackupException('备份中有源文件超过 20 MB');
        }
        final file = File(p.join(stage.parent.path, 'entry-${files.length}'));
        files[entry.name] = file;
        final raw = entry.rawContent!;
        Stream<List<int>> chunks() async* {
          while (raw.length > 0) {
            yield raw.readBytes(raw.length.clamp(1, 65536)).toUint8List();
          }
        }

        final stream = switch (entry.compressionType) {
          ArchiveFile.DEFLATE => ZLibCodec(raw: true).decoder.bind(chunks()),
          ArchiveFile.STORE => chunks(),
          _ => throw const BackupException('不支持的备份压缩格式'),
        };
        int size = 0;
        int crc = 0;
        await stream
            .map((bytes) {
              size += bytes.length;
              if (size > entry.size) throw const BackupException('备份文件大小异常');
              crc = getCrc32(bytes, crc);
              return bytes;
            })
            .pipe(file.openWrite());
        if (size != entry.size || crc != entry.crc32) throw const BackupException('备份校验失败');
      }
    } finally {
      await input.close();
    }
    final markerFile = files[marker];
    if (markerFile == null) throw const BackupException('不是次元匣的备份文件');
    final meta = jsonDecode(await markerFile.readAsString());
    if (meta is! Map || (meta['app'] != _app && meta['app'] != _legacyApp)) {
      throw const BackupException('不是次元匣的备份文件');
    }
    final schema = meta['schemaVersion'];
    if (schema is int && schema > schemaVersion) {
      throw const BackupException('备份来自更新版本的次元匣，请先升级应用');
    }
    if (schema != schemaVersion || meta['appVersion'] is! String || DateTime.tryParse('${meta["createdAt"]}') == null) {
      throw const BackupException('备份版本或元数据无效');
    }
    final names = files.keys.toSet();
    for (final name in names.where((n) => n.startsWith(sourcesPrefix))) {
      final relative = name.substring(sourcesPrefix.length);
      if (relative.contains('\\') ||
          relative.contains(':') ||
          relative.startsWith('.versions/') ||
          relative.split('/').any((part) => part.isEmpty || part == '.' || part == '..')) {
        throw const BackupException('备份中的源文件名无效');
      }
    }
    if (meta['format'] != null || names.contains('checksums.json')) {
      if (meta['format'] != 2) throw const BackupException('不支持的备份格式');
      final digests = jsonDecode(await files['checksums.json']!.readAsString()) as Map;
      if (digests.length != files.length - 1) throw const BackupException('备份文件数量不符');
      for (final entry in files.entries) {
        if (entry.key == 'checksums.json') continue;
        if (digests[entry.key] != (await sha256.bind(entry.value.openRead()).first).toString()) {
          throw const BackupException('备份校验失败，现有数据未更改');
        }
      }
    }
    final config = jsonDecode(await files[settingsEntry]!.readAsString()) as Map<String, dynamic>;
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
    final dbFile = files[dbEntry] ?? files[_legacyDbEntry];
    if (dbFile == null) throw const BackupException('备份里缺少数据库');

    await dbFile.rename(stage.path);
    await validate(stage);
    return (files, restored);
  }

  Future<void> _applyRestore(
    Map<String, File> files,
    AppSettings restored,
    File stage,
    Directory rollback,
    Set<RestorePart> selected,
  ) async {
    final original = settings.value;
    final previous = <String, File?>{};
    try {
      if (selected.contains(RestorePart.settings)) await settings.update((_) => restored);
      if (selected.contains(RestorePart.sources)) {
        for (final file in files.entries) {
          if (!file.key.startsWith(sourcesPrefix)) continue;
          final relative = file.key.substring(sourcesPrefix.length);
          if (relative.isEmpty || relative.split('/').contains('..')) continue;
          final target = File(p.join(paths.sources.path, relative));
          if (!p.isWithin(paths.sources.path, p.normalize(target.path)) || previous.containsKey(target.path)) {
            throw const BackupException('源目录无效');
          }
          await target.parent.create(recursive: true);
          previous[target.path] = await target.exists()
              ? await target.copy(p.join(rollback.path, previous.length.toString()))
              : null;
          await file.value.rename(target.path);
        }
      }
      if (!selected.contains(RestorePart.database)) return;
      final pending = File(p.join(paths.support.path, pendingName));
      await stage.rename(pending.path);
    } catch (_) {
      if (selected.contains(RestorePart.settings)) await settings.update((_) => original);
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
          await _verify(temp, stage, schema);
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
    for (final file in <File>[paths.legacySnapshot, for (final old in previous.skip(_keepCount - 1)) old.file]) {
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
