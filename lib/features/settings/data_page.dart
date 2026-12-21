import 'dart:io';
import 'dart:convert';
import '../../core/log/logger.dart';
import 'secure_backup.dart';
import 'webdav.dart';
import '../media/media_data.dart';
import '../media/text_reader.dart';
import '../media/hub.dart';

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
    freeSpace: ref.watch(systemBridgeProvider).freeSpace,
    db: ref.watch(appDbProvider),
    settings: ref.watch(settingsStoreProvider),
    paths: ref.watch(appPathsProvider),
    appVersion: appVersion,
    log: ref.watch(loggerProvider),
  );
});

/// 把生成的文件交给用户：安卓和 Windows 上弹系统的“另存为”，其他平台复制到文档目录。返回给用户看的位置，取消时返回 null。
Future<String?> exportFile(SystemBridge bridge, AppPaths paths, File file, {required String mimeType}) async {
  final name = p.basename(file.path);
  if (SystemBridge.fileDialogs) {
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
    await for (final entity in paths.logs.list(followLinks: false)) {
      if (entity is! File) continue;
      final bytes = utf8.encode(redactLog(utf8.decode(await entity.readAsBytes(), allowMalformed: true)));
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

  Future<void> _encrypted() async {
    final pass = await promptText(context, title: "加密备份（密码无法找回）", hint: "至少 8 位密码", obscure: true);
    if (pass == null || !mounted) return;
    if (pass.length < 8) {
      showMessage(context, "请至少输入 8 位");
      return;
    }
    final repeat = await promptText(context, title: "确认密码", hint: "再输入一次", obscure: true);
    if (!mounted || repeat == null) return;
    if (repeat != pass) {
      showMessage(context, "两次密码不一致");
      return;
    }
    await _backup(pass);
  }

  Future<void> _backup([String? password]) => _run(() async {
    final file = await ref.read(backupServiceProvider).createBackup();
    final encrypted = File('${file.path}.hako');
    try {
      if (password != null) {
        await ref.read(backupServiceProvider).checkSpace(await file.length());
        await transformBackup(file, encrypted, password, decrypt: false);
      }
      final where = await exportFile(
        ref.read(systemBridgeProvider),
        ref.read(appPathsProvider),
        password == null ? file : encrypted,
        mimeType: password == null ? 'application/zip' : 'application/octet-stream',
      );
      if (where != null && mounted) showMessage(context, '备份已保存：$where');
    } finally {
      if (password != null && await encrypted.exists()) await encrypted.delete();
      if (await file.exists()) await file.delete();
    }
  });

  Future<void> _sync() async {
    final path = await promptText(context, title: 'WebDAV 同步文件', hint: 'https://dav.example.com/hako.json');
    if (path == null || !mounted) return;
    final user = await promptText(context, title: 'WebDAV 用户名');
    if (user == null || !mounted) return;
    final password = await promptText(context, title: 'WebDAV 应用密码', obscure: true);
    if (password == null || !mounted) return;
    if (!await confirm(
          context,
          title: '同步到 ${Uri.tryParse(path)?.host ?? ""}？',
          message: '收藏合并，进度按时间更新。云端 JSON 含作品名称和历史，未加密。不上传小说正文或登录信息，不同步删除操作。',
          action: '同步',
        ) ||
        !mounted) {
      return;
    }
    await _run(() async {
      try {
        final n = await syncDav(ref.read(appDbProvider), Uri.parse(path), user, password);
        if (!mounted) return;
        ref.invalidate(watchListProvider);
        ref.invalidate(novelHistoryProvider);
        ref.invalidate(savedBooksProvider);
        showMessage(context, '同步完成，共 $n 条记录');
      } on HttpException catch (e) {
        if (mounted) showMessage(context, e.message);
      } on FormatException catch (e) {
        if (mounted) showMessage(context, e.message.startsWith('服务器') ? e.message : '请检查同步地址和文件格式');
      } catch (_) {
        if (mounted) showMessage(context, '同步未完成，请检查网络、证书和同步文件');
      }
    });
  }

  Future<void> _restore() async {
    File? file;
    if (SystemBridge.fileDialogs) {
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
                backup.isLegacy ? '${_time(backup.createdAt)} · ${humanBytes(backup.size)}' : humanBytes(backup.size),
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
    final parts = RestorePart.values.toSet();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, refresh) => AlertDialog(
          title: Text(createdAt == null ? '从备份恢复？' : '恢复 ${_time(createdAt)} 的备份？'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final part in RestorePart.values)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: parts.contains(part),
                    title: Text(['设置', '源文件', '书架、进度、历史和追踪记录'][part.index]),
                    onChanged: (v) => refresh(() {
                      if (v == true) {
                        parts.add(part);
                      } else {
                        parts.remove(part);
                      }
                    }),
                  ),
                const Text('设置和源文件立即写入，数据库将在下次启动时替换并保留旧副本。仅恢复可信的备份。'),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(onPressed: parts.isEmpty ? null : () => Navigator.pop(ctx, true), child: const Text('恢复')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() async {
      final service = ref.read(backupServiceProvider);
      if (await encryptedBackup(file)) {
        if (!mounted) return;
        final password = await promptText(context, title: '解密备份', hint: '备份密码', obscure: true);
        if (password == null) return;
        await service.checkSpace(await file.length());
        final work = await service.paths.support.createTemp('decrypt-');
        try {
          final zip = File(p.join(work.path, 'backup.zip'));
          await transformBackup(file, zip, password, decrypt: true);
          await service.restoreFile(zip, parts: parts);
        } finally {
          await work.delete(recursive: true);
        }
      } else {
        await service.restoreFile(file, parts: parts);
      }
      if (!parts.contains(RestorePart.database)) {
        if (mounted) showMessage(context, '已恢复所选内容');
        return;
      }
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
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('WebDAV 手动同步'),
              subtitle: const Text('收藏、阅读进度和追番记录 · 不保存密码'),
              onTap: _sync,
            ),
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('加密备份'),
              subtitle: const Text('使用密码保护手动导出的备份'),
              onTap: _encrypted,
            ),
            for (final (key, icon, title) in const <(String, IconData, String)>[
              ('novels', Icons.book_outlined, '清除小说离线缓存'),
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
