import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import 'reading_report.dart';
import '../../app/providers.dart';
import '../downloads/download_service.dart';
import '../updates/app_updates.dart';

/// “我的”：设置、工具和关于的入口。
class MePage extends ConsumerWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final queue = ref.watch(downloadQueueProvider).value?.length ?? 0;
    final hints = ref.watch(updateHintsProvider);
    Widget entry(IconData icon, String title, String route, {String? subtitle, bool highlight = false}) => ListTile(
      leading: Badge(isLabelVisible: highlight, child: Icon(icon)),
      title: Text(title),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: highlight ? TextStyle(color: Theme.of(context).colorScheme.primary) : null),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(route),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: <Widget>[
          entry(
            Icons.extension_outlined,
            '内容源',
            AppRoutes.sources,
            subtitle: hints.sources.isEmpty ? '安装、启用、设置、登录' : '${hints.sources.length} 个源有新版本',
            highlight: hints.sources.isNotEmpty,
          ),
          entry(Icons.video_library_outlined, '番剧源', AppRoutes.animeSources, subtitle: '网页源订阅、Jellyfin / Emby、蜜柑计划'),
          entry(
            Icons.download_outlined,
            '下载',
            AppRoutes.downloads,
            subtitle: queue == 0 ? '下载队列与存储占用' : '$queue 话正在排队',
          ),
          const _SectionHeader('设置'),
          entry(Icons.palette_outlined, '外观', AppRoutes.appearance, subtitle: '主题模式、动态取色、主题色、成人内容'),
          entry(Icons.collections_bookmark_outlined, '书架', AppRoutes.librarySettings, subtitle: '显示方式、检查更新'),
          entry(Icons.chrome_reader_mode_outlined, '阅读器', AppRoutes.readerSettings, subtitle: '阅读模式、点击区域、滤镜'),
          entry(Icons.sync_outlined, '追踪', AppRoutes.trackingSettings, subtitle: 'Bangumi 等进度同步、追番更新提醒'),
          entry(Icons.public, '网络', AppRoutes.networkSettings, subtitle: '代理、超时'),
          entry(Icons.storage_outlined, '数据', AppRoutes.dataSettings, subtitle: '备份与恢复、缓存'),
          const _SectionHeader('关于'),
          if (settings.developerMode) entry(Icons.terminal, '内容源调试台', AppRoutes.debugger(), subtitle: '调用源的方法、查看请求和日志'),
          ListTile(
            leading: const Icon(Icons.bar_chart),
            title: const Text('阅读统计与追番日历'),
            onTap: () => Navigator.of(
              context,
              rootNavigator: true,
            ).push(MaterialPageRoute(builder: (_) => const ReadingReport())),
          ),
          entry(Icons.bug_report_outlined, '诊断', AppRoutes.diagnostics, subtitle: '查看和导出运行日志'),
          entry(
            Icons.info_outline,
            '关于次元匣',
            AppRoutes.about,
            subtitle: hints.release == null ? null : '有新版本 ${hints.release!.version}',
            highlight: hints.release != null,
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
      child: Text(title, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
    );
  }
}
