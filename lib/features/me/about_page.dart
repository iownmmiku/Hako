import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../../app/app_info.dart';

/// 打包进安卓原生代码的第三方库。Flutter 的许可页只会自动列出 Dart 包，这些要自己登记。
void registerNativeLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final name in <String>['libtorrent4j', 'libtorrent']) {
      yield LicenseEntryWithLineBreaks(<String>[name], await rootBundle.loadString('assets/licenses/$name.txt'));
    }
  });
}

/// 关于页：应用信息、致谢和免责声明。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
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
          const SizedBox(height: 32),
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
