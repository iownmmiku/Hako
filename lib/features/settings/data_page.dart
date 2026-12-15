import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/app_info.dart';
import '../../app/providers.dart';
import '../../core/paths.dart';
import '../../core/platform/system_bridge.dart';
import '../downloads/downloads_page.dart' show humanBytes;
import '../shared/error_view.dart';
import '../shared/section_header.dart';
import '../sources/source_install.dart';
import 'backup_service.dart';

final Provider<BackupService> backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    db: ref.watch(appDbProvider),
    settings: ref.watch(settingsStoreProvider),
    paths: ref.watch(appPathsProvider),
    appVersion: appVersion,
    log: ref.watch(loggerProvider),
  );
});

/// 把生成的文件交给用户：安卓上弹系统的“另存为”，其他平台复制到文档目录。返回给用户看的位置，取消时返回 null。
Future<String?> exportFile(SystemBridge bridge, AppPaths paths, File file, {required String mimeType}) async {
  final name = p.basename(file.path);
  if (SystemBridge.supported) {
    return await bridge.saveFile(file, name: name, mimeType: mimeType) ? name : null;
  }
  final target = File(p.join(paths.documents.path, name));
  await target.parent.create(recursive: true);
  await file.copy(target.path);
  return target.path;
}

/// 把日志目录打成 zip，供“诊断 → 导出日志”使用。
Future<File> packLogs(AppPaths paths, {DateTime? now}) async {
  final archive = Archive();
  if (await paths.logs.exists()) {
    await for (final entity in paths.logs.list()) {
      if (entity is! File) continue;
      final bytes = await entity.readAsBytes();
      archive.addFile(ArchiveFile(p.basename(entity.path), bytes.length, bytes));
    }
  }
  final time = now ?? DateTime.now();
  await paths.temp.create(recursive: true);
  final out = File(p.join(paths.temp.path, 'Hako-logs-${time.millisecondsSinceEpoch}.zip'));
  await out.writeAsBytes(ZipEncoder().encode(archive)!, flush: true);
  return out;
}

/// 设置 → 数据：备份恢复、缓存。
class DataSettingsPage extends ConsumerStatefulWidget {
  const DataSettingsPage({super.key});

  @override
  ConsumerState<DataSettingsPage> createState() => _DataSettingsPageState();
}

class _DataSettingsPageState extends ConsumerState<DataSettingsPage> {
  bool _busy = false;
  late Future<int> _cacheSize = ref.read(imageCacheProvider).computeSize();

  /// 评分短评缓存（bangumi）和导入临时文件（picked）各占多大。放在状态里算一次，
  /// 不在 build 里现算，否则每次重建都重新遍历目录，数字还会闪一下 0 B。
  final Map<String, Future<int>> _dirSizes = <String, Future<int>>{};

  Directory _cacheDir(String key) => Directory(p.join(ref.read(appPathsProvider).cache.path, key));

  Future<int> _dirSize(String key) => _dirSizes[key] ??= () async {
    var bytes = 0;
    final dir = _cacheDir(key);
    if (await dir.exists()) {
      await for (final f in dir.list()) {
        if (f is File) bytes += await f.length();
      }
    }
    return bytes;
  }();

  Future<void> _clearDir(String key) => _run(() async {
    final dir = _cacheDir(key);
    if (await dir.exists()) await dir.delete(recursive: true);
    _dirSizes.remove(key);
    if (mounted) showMessage(context, '已清除');
  });

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) await showErrorDialog(context, '操作失败', describeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backup() => _run(() async {
    final file = await ref.read(backupServiceProvider).createBackup();
    try {
      final where = await exportFile(
        ref.read(systemBridgeProvider),
        ref.read(appPathsProvider),
        file,
        mimeType: 'application/zip',
      );
      if (where != null && mounted) showMessage(context, '备份已保存：$where');
    } finally {
      if (await file.exists()) await file.delete();
    }
  });

  Future<void> _restore() async {
    File? file;
    if (SystemBridge.supported) {
      file = await ref
          .read(systemBridgeProvider)
          .pickFile(mimeTypes: const <String>['application/zip', 'application/octet-stream']);
    } else {
      final path = await promptText(context, title: '备份文件路径', hint: r'D:\Hako-backup-20261212-0930.zip');
      if (path != null && path.trim().isNotEmpty) file = File(path.trim());
    }
    if (file == null || !mounted) return;
    await _restoreZip(file);
  }

  String _time(DateTime date) => date.toLocal().toString().split('.').first;

  Future<void> _restoreAutomatic() async {
    final List<AutomaticBackup> backups;
    try {
      backups = await ref.read(backupServiceProvider).automaticBackups();
    } catch (error) {
      if (mounted) await showErrorDialog(context, '读取自动备份失败', describeError(error));
      return;
    }
    if (!mounted) return;
    if (backups.isEmpty) {
      showMessage(context, '暂时没有可用的自动备份');
      return;
    }
    final selected = await showDialog<AutomaticBackup>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('选择自动备份'),
        children: <Widget>[
          for (final backup in backups)
            ListTile(
              title: Text(backup.isLegacy ? '旧版数据库快照' : _time(backup.createdAt)),
              subtitle: Text(
                backup.isLegacy
                    ? '${_time(backup.createdAt)} · ${humanBytes(backup.size)}'
                    : humanBytes(backup.size),
              ),
              onTap: () => Navigator.pop(context, backup),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    if (selected.isLegacy) {
      await _snapshot(selected.file);
    } else {
      await _restoreZip(selected.file, createdAt: selected.createdAt);
    }
  }

  Future<void> _restoreZip(File file, {DateTime? createdAt}) async {
    final ok = await confirm(
      context,
      title: createdAt == null ? '从备份恢复？' : '恢复 ${_time(createdAt)} 的备份？',
      message: '设置和源文件会立即写入。书架、进度、历史和追踪记录会在下次启动时替换，当前数据库会留一份 .bak。',
      action: '恢复',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run(() async {
      await ref.read(backupServiceProvider).restore(await file.readAsBytes());
      if (mounted) {
        await showErrorDialog(context, '备份已读入', '请完全关闭并重新打开次元匣，书架等数据会在启动时换成备份里的内容。');
      }
    });
  }

  Future<void> _snapshot(File file) async {
    if (!await file.exists()) {
      if (mounted) showMessage(context, '暂时没有可用快照');
      return;
    }
    final modified = await file.lastModified();
    if (!mounted ||
        !await confirm(
          context,
          title: '恢复本地数据库？',
          message: '下次启动时将使用 ${modified.toLocal().toString().split(".").first} 的快照。当前设置和源文件不变。',
          action: '恢复',
        )) {
      return;
    }
    if (!mounted) return;
    await _run(() async {
      await ref.read(backupServiceProvider).restoreSnapshot(file);
      if (mounted) showMessage(context, '请完全关闭后重新启动应用');
    });
  }

  Future<void> _clearCache() async {
    final ok = await confirm(context, title: '清除图片缓存？', message: '封面和看过的页面需要重新下载。已下载的章节不受影响。', action: '清除');
    if (!ok) return;
    await _run(() async {
      await ref.read(imageCacheProvider).clear();
      setState(() => _cacheSize = ref.read(imageCacheProvider).computeSize());
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final service = ref.watch(backupServiceProvider);
    final off = service.paths.dailyOff;
    // 每一行都带图标，左边对齐成一条线；分「备份」「缓存」两组。
    return Scaffold(
      appBar: AppBar(
        title: const Text('数据'),
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(4), child: LinearProgressIndicator()) : null,
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            const SectionHeader('备份'),
            ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: const Text('创建备份'),
              subtitle: const Text('书架、收藏夹、阅读进度、历史、追踪、设置、内容源及其设置和登录信息'),
              onTap: _backup,
            ),
            ListTile(
              leading: const Icon(Icons.settings_backup_restore),
              title: const Text('从备份恢复'),
              subtitle: const Text('选择之前导出的备份文件'),
              onTap: _restore,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.event_repeat_outlined),
              title: const Text('每日自动完整备份'),
              subtitle: const Text('启动或切到后台时检查，距上次备份满 24 小时才生成，保留最近 5 份。'),
              value: !off.existsSync(),
              onChanged: (on) => _run(() async {
                if (on) {
                  if (await off.exists()) await off.delete();
                  await service.daily();
                } else {
                  await off.create(recursive: true);
                }
              }),
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('恢复自动备份'),
              subtitle: const Text('自动备份保存在应用内部，卸载应用会一并删除，重要数据请手动导出。'),
              onTap: _restoreAutomatic,
            ),
            ListTile(
              leading: const Icon(Icons.undo),
              title: const Text('回滚上次数据库恢复'),
              subtitle: const Text('换回恢复备份之前的书架、进度和历史'),
              onTap: () => _snapshot(File('${service.paths.database.path}.bak')),
            ),
            const SectionHeader('缓存'),
            FutureBuilder<int>(
              future: _cacheSize,
              builder: (context, snapshot) => ListTile(
                leading: const Icon(Icons.image_outlined),
                title: const Text('清除图片缓存'),
                subtitle: Text(snapshot.hasData ? '已用 ${humanBytes(snapshot.data!)}' : '正在计算…'),
                onTap: _clearCache,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.data_usage),
              title: Text('图片缓存上限 ${settings.imageCacheLimitMB} MB'),
              subtitle: Slider(
                value: settings.imageCacheLimitMB.toDouble().clamp(100, 4000),
                min: 100,
                max: 4000,
                divisions: 39,
                label: '${settings.imageCacheLimitMB} MB',
                onChanged: (value) =>
                    ref.read(settingsProvider.notifier).update((s) => s.copyWith(imageCacheLimitMB: value.round())),
              ),
            ),
            for (final (key, icon, title) in const <(String, IconData, String)>[
              ('bangumi', Icons.reviews_outlined, '清除评分和短评缓存'),
              ('picked', Icons.folder_delete_outlined, '清除导入临时文件'),
            ])
              FutureBuilder<int>(
                future: _dirSize(key),
                builder: (_, size) => ListTile(
                  leading: Icon(icon),
                  title: Text(title),
                  subtitle: Text(size.hasData ? '已用 ${humanBytes(size.data!)}' : '正在计算…'),
                  onTap: () => _clearDir(key),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
