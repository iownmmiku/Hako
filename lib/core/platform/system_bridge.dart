import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

typedef WatchEvent = ({String subjectId, String title, int episode, int time});

/// 和原生代码打交道的几件小事：选文件、存文件、打开网页、屏幕常亮、判断是否 Wi-Fi。
/// 安卓上由 MainActivity.kt 实现；Windows 上由 windows/runner/system_channel.cpp 实现其中
/// 桌面能做的部分（打开链接和视频、文件对话框、系统代理、剩余空间、亮屏、朗读、窗口全屏）。
///
/// 这些能力都很小，直接写在应用自己的通道里，省得为每一项引入一个插件。
/// 在没有实现的平台或方法上（其他桌面系统、测试）调用不会抛异常，而是返回“做不到”。
class SystemBridge {
  const SystemBridge([this._channel = const MethodChannel('hako/system')]);

  final MethodChannel _channel;

  /// 读取原图的 [top, bottom) 行，返回缩放后的预乘 RGBA 像素。
  Future<Uint8List?> readImageRegion(String path, int top, int bottom, int width, int height) => _invoke<Uint8List>(
    'readImageRegion',
    <String, Object>{'path': path, 'top': top, 'bottom': bottom, 'width': width, 'height': height},
  );

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    }
  }

  /// 让用户选一个文件并返回它（安卓上先复制到应用的缓存目录）。用户取消时返回 null。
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

  Future<int?> freeSpace() => _invoke<int>('freeSpace');
  Future<bool> readAloud(String text) async => await _invoke<bool>('readAloud', {'text': text}) ?? false;
  Future<void> stopReading() => _invoke<void>('stopReading');

  Future<bool> openMedia(
    String url,
    String mode, {
    Map<String, String> alternatives = const <String, String>{},
    String? subjectId,
    String? subjectTitle,
    int? firstEpisode,
    Map<String, String> headers = const <String, String>{},
    List<int> episodes = const <int>[],
    Map<String, String> sniff = const <String, String>{},
  }) async =>
      await _invoke<bool>('openMedia', <String, Object>{
        'url': url,
        'mode': mode,
        if (alternatives.isNotEmpty) 'alternatives': alternatives,
        'subjectId': ?subjectId,
        'subjectTitle': ?subjectTitle,
        'firstEpisode': ?firstEpisode,
        if (headers.isNotEmpty) 'headers': headers,
        if (episodes.isNotEmpty) 'episodes': episodes,
        if (sniff.isNotEmpty) 'sniff': sniff,
      }) ??
      false;

  /// 读取原生播放器尚未确认的分集记录。旧版通道没有这个方法。
  Future<List<WatchEvent>> pendingWatchEvents() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return const <WatchEvent>[];
    final rows = await _invoke<List<Object?>>('pendingWatchEvents');
    return <WatchEvent>[
      for (final row in rows ?? const <Object?>[])
        if (row case {
          'subjectId': String id,
          'title': String title,
          'episode': int n,
          'time': int time,
        } when id.isNotEmpty && n > 0)
          (subjectId: id, title: title, episode: n, time: time),
    ];
  }

  Future<void> ackWatchEvent(WatchEvent event) => _invoke<void>('ackWatchEvent', <String, Object>{
    'subjectId': event.subjectId,
    'episode': event.episode,
    'time': event.time,
  });

  /// 替换系统里定时的追番提醒，空列表表示全部取消。
  Future<void> setReminders(List<({String id, String name, String title, String text, DateTime at})> reminders) =>
      _invoke<void>('setReminders', <String, Object>{
        'items': <Map<String, Object>>[
          for (final r in reminders)
            <String, Object>{
              'id': r.id,
              'name': r.name,
              'title': r.title,
              'text': r.text,
              'at': r.at.millisecondsSinceEpoch,
            },
        ],
      });

  /// 申请通知权限，已经有了就直接返回 true。
  Future<bool> requestNotifications() async => await _invoke<bool>('requestNotifications') ?? false;

  Future<bool> notificationsAllowed() async => await _invoke<bool>('notificationsAllowed') ?? false;

  /// 打开系统里次元匣的通知设置。
  Future<void> openNotificationSettings() => _invoke<void>('openNotificationSettings');

  /// 从追番提醒点进来时对应的 Bangumi 条目，只返回一次。
  Future<({String id, String title})?> takeOpenSubject() async =>
      switch (await _invoke<Map<Object?, Object?>>('takeOpenSubject')) {
        {'id': final String id, 'title': final String title} => (id: id, title: title),
        _ => null,
      };

  /// 用系统浏览器打开网址。
  Future<bool> openUrl(String url) async => await _invoke<bool>('openUrl', <String, Object?>{'url': url}) ?? false;

  /// 阅读时保持屏幕常亮。
  Future<void> setKeepScreenOn(bool on) => _invoke<void>('setKeepScreenOn', <String, Object?>{'on': on});

  /// 电脑版进入或退出窗口全屏，返回切换后是不是全屏。不支持的平台返回 false。
  Future<bool> setFullScreen(bool on) async =>
      await _invoke<bool>('setFullScreen', <String, Object?>{'on': on}) ?? false;

  /// 当前网络是否是不计流量的网络（Wi-Fi、有线）。拿不到时返回 null，调用方按“允许”处理。
  Future<bool?> isUnmeteredNetwork() => _invoke<bool>('isUnmetered');

  /// 安卓独有的原生功能（分块解码大图等）在当前平台上可用吗（桌面和测试里不可用）。
  static bool get supported => Platform.isAndroid;

  /// 能弹系统的选文件和另存为对话框吗。安卓和 Windows 可以，其他平台让用户手填路径。
  static bool get fileDialogs => Platform.isAndroid || Platform.isWindows;
}
