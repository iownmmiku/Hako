import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../source/providers.dart';

/// 成人向内容源要同时满足两件事才会出现在发现和搜索里：源已启用，「显示 NSFW 内容」已打开。
/// 成人向源安装后默认停用，只做其中一步时源还是看不到，这里在两处补上另一步的询问。

/// 刚启用成人向源 [name]，而「显示 NSFW 内容」关着时，问要不要一起打开。
Future<void> offerShowNsfw(BuildContext context, WidgetRef ref, String name) async {
  if (ref.read(settingsProvider).showNsfw) return;
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('在发现和搜索里显示？'),
      content: Text('$name 标为成人向。「显示 NSFW 内容」关着时，它不会出现在发现和搜索里。'),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('暂不')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('打开显示')),
      ],
    ),
  );
  if (yes == true) {
    await ref.read(settingsProvider.notifier).update((current) => current.copyWith(showNsfw: true));
  }
}

/// 已安装但停用的成人向源。
List<InstalledSource> disabledNsfwSources(List<InstalledSource> rows) => <InstalledSource>[
  for (final row in rows)
    if (!row.enabled && (manifestOf(row)?.nsfw ?? false)) row,
];

/// 刚打开「显示 NSFW 内容」，还有停用的成人向源时，问要不要一起启用。
Future<void> offerEnableNsfwSources(BuildContext context, WidgetRef ref) async {
  final List<InstalledSource> rows;
  try {
    // 直接查库：这个页面没有订阅源列表，读没人监听的 StreamProvider 可能一直等不到值。
    rows = disabledNsfwSources(await ref.read(sourceManagerProvider).all());
  } catch (_) {
    // 源列表读不出来时不打扰，内容源页里也能手动启用。
    return;
  }
  if (rows.isEmpty || !context.mounted) return;
  final names = rows.map((row) => row.name).join('、');
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('启用成人向内容源？'),
      content: Text('这些源已安装但没有启用：$names。启用后才会出现在发现和搜索里。'),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('暂不')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('启用')),
      ],
    ),
  );
  if (yes != true) return;
  final manager = ref.read(sourceManagerProvider);
  for (final row in rows) {
    await manager.setEnabled(row.id, true);
    ref.invalidate(mangaSourceProvider(row.id));
  }
}
