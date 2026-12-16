import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_info.dart';
import '../../app/providers.dart';
import '../shared/error_view.dart';
import '../updates/app_updates.dart';

/// 打包进安卓原生代码的第三方库。Flutter 的许可页只会自动列出 Dart 包，这些要自己登记。
void registerNativeLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final name in <String>['libtorrent4j', 'libtorrent']) {
      yield LicenseEntryWithLineBreaks(<String>[name], await rootBundle.loadString('assets/licenses/$name.txt'));
    }
  });
}

/// 关于页：应用信息、检查新版本、致谢和免责声明。
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final autoCheck = ref.watch(settingsProvider.select((settings) => settings.autoCheckUpdates));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        children: <Widget>[
          Center(
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                Icons.auto_stories_rounded,
                size: 48,
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              '次元匣 Hako',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'v$appVersion 开发版 · 漫画、番剧、小说与视频',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 24),
          const _UpdateTile(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.update),
            title: const Text('自动检查更新'),
            subtitle: const Text('启动时检查次元匣新版本和内容源更新'),
            value: autoCheck,
            onChanged: (value) => ref.read(settingsProvider.notifier).update((c) => c.copyWith(autoCheckUpdates: value)),
          ),
          const SizedBox(height: 24),
          const _SectionTitle('设计参考'),
          const Text(
            '交互与架构上参考了两个开源项目：Venera（Flutter，JS 内容源体系）和 '
            'Mihon（Android，书架、阅读器与追踪的设计）。本项目从零实现，未包含它们的代码。',
          ),
          const SizedBox(height: 24),
          const _SectionTitle('免责声明'),
          const Text(
            '次元匣不提供漫画、小说或视频资源。在线内容来自你选择的内容源或第三方平台。'
            '请遵守所在地区法律与各站点的使用条款，并支持正版。',
          ),
          const SizedBox(height: 24),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.article_outlined),
            title: const Text('开源许可'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showLicensePage(
              context: context,
              applicationName: '次元匣',
              applicationIcon: Icon(
                Icons.auto_stories_rounded,
                size: 40,
                color: scheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 检查新版本：有新版本时弹出更新说明，可以去 GitHub 下载。
class _UpdateTile extends ConsumerStatefulWidget {
  const _UpdateTile();

  @override
  ConsumerState<_UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends ConsumerState<_UpdateTile> {
  bool _checking = false;
  String? _status;

  Future<void> _check() async {
    final known = ref.read(updateHintsProvider).release;
    if (known != null) return _show(known);
    setState(() {
      _checking = true;
      _status = null;
    });
    try {
      final release = await ref.read(updateHintsProvider.notifier).checkApp();
      if (!mounted) return;
      if (release.isNewerThan(appVersion)) {
        await _show(release);
      } else {
        _status = '已是最新版本';
      }
    } catch (error) {
      _status = '检查失败：${describeError(error)}';
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _show(AppRelease release) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('次元匣 ${release.version}'),
        content: SingleChildScrollView(child: SelectableText(release.notes ?? '新版本已经发布，可以到 GitHub 下载。')),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('以后再说')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('去下载')),
        ],
      ),
    );
    if (open != true || !mounted) return;
    final url = release.page.toString();
    if (!await ref.read(systemBridgeProvider).openUrl(url) && mounted) {
      showMessage(context, '无法打开浏览器，下载地址：$url');
    }
  }

  @override
  Widget build(BuildContext context) {
    final release = ref.watch(updateHintsProvider.select((hints) => hints.release));
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Badge(isLabelVisible: release != null, child: const Icon(Icons.system_update_alt)),
      title: Text(release == null ? '检查新版本' : '发现新版本 ${release.version}'),
      subtitle: Text(_status ?? '当前 v$appVersion'),
      trailing: _checking ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)) : null,
      onTap: _checking ? null : _check,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}
