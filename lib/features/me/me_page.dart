import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../app/app.dart';

/// “我的”：设置、工具和关于的入口。
class MePage extends StatelessWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: <Widget>[
          const _SectionHeader('设置'),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('外观'),
            subtitle: const Text('主题模式、动态取色、主题色'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(AppRoutes.appearance),
          ),
          const _SectionHeader('关于'),
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('诊断'),
            subtitle: const Text('查看运行日志'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(AppRoutes.diagnostics),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('关于 MangaFlow'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(AppRoutes.about),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}
