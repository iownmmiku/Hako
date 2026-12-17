import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../source/providers.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../updates/app_updates.dart';
import 'nsfw_access.dart';
import 'source_health.dart';
import 'source_install.dart';

/// 内容源管理：已安装的源、启用开关、安装入口。
class SourcesPage extends ConsumerWidget {
  const SourcesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(installedSourcesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('内容源'),
        actions: <Widget>[
          IconButton(
            tooltip: '源健康检测',
            icon: const Icon(Icons.monitor_heart_outlined),
            onPressed: () => showSources(context),
          ),
          IconButton(
            tooltip: '源仓库',
            onPressed: () => context.push(AppRoutes.sourceRepo),
            icon: const Icon(Icons.storefront_outlined),
          ),
          PopupMenuButton<String>(
            onSelected: (value) => switch (value) {
              'file' => installSourceFromFile(context, ref),
              'url' => installSourceFromUrl(context, ref),
              _ => context.push(AppRoutes.debugger()),
            },
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem(value: 'file', child: Text('从文件安装')),
              PopupMenuItem(value: 'url', child: Text('从链接安装')),
              PopupMenuItem(value: 'debug', child: Text('源调试台')),
            ],
          ),
        ],
      ),
      body: sources.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(error: error, onRetry: () => ref.invalidate(installedSourcesProvider)),
        data: (rows) => rows.isEmpty
            ? EmptyState(
                icon: Icons.extension_outlined,
                title: '还没有安装内容源',
                message: '可以从源仓库挑选，也可以在右上角菜单里从文件或链接安装。',
                action: FilledButton(onPressed: () => context.push(AppRoutes.sourceRepo), child: const Text('打开源仓库')),
              )
            : ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: <Widget>[
                  const _UpdatesCard(),
                  for (final row in rows) _SourceTile(row: row),
                ],
              ),
      ),
    );
  }
}

/// 官方源仓库（或用户填的仓库）里有新版本时，在列表顶上提示，可以一次全部更新。
class _UpdatesCard extends ConsumerStatefulWidget {
  const _UpdatesCard();

  @override
  ConsumerState<_UpdatesCard> createState() => _UpdatesCardState();
}

class _UpdatesCardState extends ConsumerState<_UpdatesCard> {
  bool _updating = false;

  Future<void> _updateAll() async {
    final entries = ref.read(updateHintsProvider).sources;
    setState(() => _updating = true);
    final failures = await ref.read(updateHintsProvider.notifier).installSources(entries);
    if (!mounted) return;
    setState(() => _updating = false);
    if (failures.isEmpty) {
      showMessage(context, '已更新 ${entries.length} 个源');
    } else {
      await showErrorDialog(context, '有 ${failures.length} 个源没更新成功', failures.join('\n'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final updates = ref.watch(updateHintsProvider.select((hints) => hints.sources));
    if (updates.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: ListTile(
        leading: const Icon(Icons.system_update_alt),
        title: Text('${updates.length} 个源有新版本'),
        subtitle: Text(<String>[for (final entry in updates) '${entry.name} v${entry.version}'].join('、')),
        trailing: _updating
            ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
            : FilledButton.tonal(onPressed: _updateAll, child: const Text('全部更新')),
      ),
    );
  }
}

class _SourceTile extends ConsumerWidget {
  const _SourceTile({required this.row});

  final InstalledSource row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final manifest = manifestOf(row);
    final nsfw = manifest?.nsfw ?? false;
    final showNsfw = ref.watch(settingsProvider.select((settings) => settings.showNsfw));
    final scheme = Theme.of(context).colorScheme;
    final tags = <String>[
      'v${row.version}',
      if (ref.watch(prioritySourceProvider).value == row.id) '优先',
      if (row.isBuiltin) '内置',
      ?manifest?.lang,
      // 「显示 NSFW 内容」关着时，成人向源启用了也不会出现在发现和搜索里。
      if (nsfw) showNsfw ? 'NSFW' : 'NSFW（发现和搜索中隐藏）',
      if (manifest != null && !manifest.canRead) '仅目录',
    ];
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: row.enabled ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        child: Text(row.name.characters.first.toUpperCase()),
      ),
      title: Text(row.name),
      subtitle: Text(tags.join(' · ')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopupMenuButton<String>(
            onSelected: (choice) async {
              try {
                if (choice == 'priority') {
                  final dao = ref.read(sourceKvDaoProvider);
                  if (ref.read(prioritySourceProvider).value == row.id) {
                    await dao.remove('_app', 'prioritySource');
                  } else {
                    await dao.write('_app', 'prioritySource', row.id);
                  }
                  if (context.mounted) ref.invalidate(prioritySourceProvider);
                  return;
                }
                final source = await ref.read(mangaSourceProvider(row.id).future);
                final spec = await source.spec();
                final clock = Stopwatch()..start();
                if (spec.explore.isNotEmpty) {
                  await source.explore(0, 1).timeout(const Duration(seconds: 12));
                }
                if (context.mounted) {
                  showMessage(
                    context,
                    spec.explore.isEmpty ? '脚本可加载，没有可测试的探索页' : '探索页可用 · ${clock.elapsedMilliseconds} ms',
                  );
                }
              } catch (e) {
                if (context.mounted) showMessage(context, describeError(e));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'priority',
                child: Text(ref.read(prioritySourceProvider).value == row.id ? '取消优先' : '优先展示'),
              ),
              PopupMenuItem(value: 'test', enabled: row.enabled, child: const Text('测试探索页')),
            ],
          ),
          Switch(
            value: row.enabled,
            onChanged: (value) async {
              await ref.read(sourceManagerProvider).setEnabled(row.id, value);
              ref.invalidate(mangaSourceProvider(row.id));
              if (value && nsfw && context.mounted) await offerShowNsfw(context, ref, row.name);
            },
          ),
        ],
      ),
      onTap: () => context.push(AppRoutes.sourceDetail(row.id)),
    );
  }
}
