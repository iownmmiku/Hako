import 'dart:io';

import 'package:flutter/services.dart';

/// 和 Android 原生代码（MainActivity.kt）打交道的几件小事：选文件、存文件、打开网页、
/// 屏幕常亮、判断是否 Wi-Fi。
///
/// 这些能力都很小，直接写在应用自己的通道里，省得为每一项引入一个插件。
/// 在没有实现的平台上（桌面、测试）调用不会抛异常，而是返回“做不到”。
class SystemBridge {
  const SystemBridge([this._channel = const MethodChannel('mangaflow/system')]);

  final MethodChannel _channel;

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    }
  }

  /// 让用户选一个文件，复制到应用的缓存目录后返回它。用户取消时返回 null。
  /// [mimeTypes] 例如 `['application/zip']`；不给表示任意类型。
  Future<File?> pickFile({List<String> mimeTypes = const <String>[]}) async {
    final path = await _invoke<String>('pickFile', <String, Object?>{'mimeTypes': mimeTypes});
    return path == null ? null : File(path);
  }

  /// 让用户选一个位置，把 [source] 另存过去。返回是否保存成功（用户取消算失败）。
  Future<bool> saveFile(File source, {required String name, String mimeType = 'application/octet-stream'}) async {
    final ok = await _invoke<bool>('saveFile', <String, Object?>{
      'path': source.path,
      'name': name,
      'mimeType': mimeType,
    });
    return ok ?? false;
  }

  /// 用系统浏览器打开网址。
  Future<bool> openUrl(String url) async => await _invoke<bool>('openUrl', <String, Object?>{'url': url}) ?? false;

  /// 阅读时保持屏幕常亮。
  Future<void> setKeepScreenOn(bool on) => _invoke<void>('setKeepScreenOn', <String, Object?>{'on': on});

  /// 当前网络是否是不计流量的网络（Wi-Fi、有线）。拿不到时返回 null，调用方按“允许”处理。
  Future<bool?> isUnmeteredNetwork() => _invoke<bool>('isUnmetered');

  /// 这个功能在当前平台上可用吗（桌面和测试里不可用）。
  static bool get supported => Platform.isAndroid;
}
