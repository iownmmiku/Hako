import 'package:material_ui/material_ui.dart';

import '../../../core/platform/system_bridge.dart';

/// 磁力链接：`magnet:?` 开头，带 BitTorrent 的 info hash（v1 的 btih 或 v2 的 btmh），中间没有空白。
bool isMagnetLink(String text) => RegExp(
  r'^magnet:\?\S*\bxt=urn:bt(ih:([0-9a-f]{40}|[a-z2-7]{32})|mh:[0-9a-f]{68})(&\S*)?$',
  caseSensitive: false,
).hasMatch(text.trim());

/// 用移动数据边下边播前先确认；Wi-Fi 下或拿不到网络类型时直接放行。
Future<bool> confirmTorrentData(BuildContext context, SystemBridge bridge) async {
  if (await bridge.isUnmeteredNetwork() != false) return true;
  if (!context.mounted) return false;
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('正在用移动数据'),
      content: const Text('BT 边下边播一集动画通常要几百 MB 到 1 GB 以上的流量，确定继续吗？'),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('继续播放')),
      ],
    ),
  );
  return go ?? false;
}
