import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/platform/system_bridge.dart';
import '../../source/loader/manifest.dart';
import '../../source/providers.dart';
import '../shared/error_view.dart';
import '../updates/app_updates.dart';
import '../../source/loader/source_repository.dart';

/// 安装一个源包（zip 字节），成功后提示，失败时弹出原因。返回是否成功。
Future<bool> installSourcePackage(
  BuildContext context,
  WidgetRef ref,
  Uint8List bytes, {
  RepoEntry? expected,
  bool updateOnly = false,
  Future<bool> Function()? stillCurrent,
}) async {
  try {
    final updates = ref.read(updateHintsProvider.notifier);
    final row = await ref
        .read(sourceManagerProvider)
        .installZip(bytes, expected: expected, updateOnly: updateOnly, stillCurrent: stillCurrent);
    await updates.installedChanged(row.id);
    if (context.mounted) {
      // 成人向源装好后默认停用，提示一下去哪里打开。
      final hint = !row.enabled && (manifestOf(row)?.nsfw ?? false) ? '，成人向源默认停用，可在内容源里启用' : '';
      showMessage(context, '已安装 ${row.name} v${row.version}$hint');
    }
    return true;
  } on ManifestException catch (error) {
    if (context.mounted) await showErrorDialog(context, '安装失败', error.message);
  } catch (error) {
    if (context.mounted) await showErrorDialog(context, '安装失败', describeError(error));
  }
  return false;
}

/// 从本地文件安装：安卓和 Windows 上用系统文件选择器，其他平台手填路径。
Future<void> installSourceFromFile(BuildContext context, WidgetRef ref) async {
  File? file;
  if (SystemBridge.fileDialogs) {
    file = await ref.read(systemBridgeProvider).pickFile(mimeTypes: const <String>['application/zip', 'application/octet-stream']);
  } else {
    final path = await promptText(context, title: '源包路径', hint: r'例如 D:\sources\demo.zip');
    if (path != null && path.isNotEmpty) file = File(path);
  }
  if (file == null || !context.mounted) return;
  try {
    final bytes = await file.readAsBytes();
    if (context.mounted) await installSourcePackage(context, ref, bytes);
  } on FileSystemException catch (error) {
    if (context.mounted) await showErrorDialog(context, '读取文件失败', error.message);
  }
}

/// 从链接下载源包安装。
Future<void> installSourceFromUrl(BuildContext context, WidgetRef ref) async {
  final url = await promptText(context, title: '从链接安装', hint: 'https://example.com/source.zip');
  if (url == null || url.isEmpty || !context.mounted) return;
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
    await showErrorDialog(context, '链接无效', '请填写 http 或 https 开头的地址');
    return;
  }
  showMessage(context, '正在下载…');
  try {
    final bytes = await ref.read(downloadBytesProvider)(uri);
    if (context.mounted) await installSourcePackage(context, ref, bytes);
  } catch (error) {
    if (context.mounted) await showErrorDialog(context, '下载失败', describeError(error));
  }
}

Future<void> showErrorDialog(BuildContext context, String title, String message) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SelectableText(message),
      actions: <Widget>[TextButton(onPressed: () => Navigator.pop(context), child: const Text('好'))],
    ),
  );
}

/// 弹出单行输入框。取消返回 null。
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? hint,
  String initial = '',
  bool obscure = false,
  TextInputType? keyboardType,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        obscureText: obscure,
        keyboardType: keyboardType,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (value) => Navigator.pop(context, value.trim()),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('确定')),
      ],
    ),
  ).whenComplete(controller.dispose);
}

/// 二次确认。
Future<bool> confirm(BuildContext context, {required String title, String? message, String action = '确定', bool destructive = false}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return result ?? false;
}
