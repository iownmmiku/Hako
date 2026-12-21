import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../core/storage/settings.dart';
import '../library/library_settings_sheet.dart';
import '../library/collections_page.dart';
import '../reader/reader_settings_sheet.dart';
import '../tracking/tracking_service.dart';
import '../updates/update_service.dart';

/// 设置 → 阅读器：全局默认值（每部漫画还可以单独改阅读模式和方向）。
class ReaderSettingsPage extends StatelessWidget {
  const ReaderSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('阅读器'),
          bottom: const TabBar(tabs: <Widget>[Tab(text: '阅读模式'), Tab(text: '通用'), Tab(text: '滤镜')]),
        ),
        body: const TabBarView(
          children: <Widget>[ReaderModeSettings(), ReaderGeneralSettings(), ReaderFilterSettings()],
        ),
      ),
    );
  }
}

/// 设置 → 书架：显示方式和自动检查更新。
class LibrarySettingsPage extends ConsumerWidget {
  const LibrarySettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final update = ref.read(settingsProvider.notifier).update;
    final checker = ref.watch(updateCheckerProvider);
    const intervals = <int>[0, 6, 12, 24, 48, 168];
    String intervalLabel(int hours) => switch (hours) {
      0 => '从不',
      168 => '每周',
      48 => '每 2 天',
      24 => '每天',
      _ => '每 $hours 小时',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('书架')),
      body: ListView(
        children: <Widget>[
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: const Text('管理收藏夹'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openCollections(context),
          ),
          const _Header('检查更新'),
          ListTile(
            title: const Text('自动检查间隔'),
            subtitle: Text(intervalLabel(settings.updateIntervalHours)),
            trailing: DropdownButton<int>(
              value: intervals.contains(settings.updateIntervalHours) ? settings.updateIntervalHours : 6,
              underline: const SizedBox.shrink(),
              items: <DropdownMenuItem<int>>[
                for (final hours in intervals) DropdownMenuItem(value: hours, child: Text(intervalLabel(hours))),
              ],
              onChanged: (value) => update((s) => s.copyWith(updateIntervalHours: value)),
            ),
          ),
          SwitchListTile(
            title: const Text('启动时检查'),
            subtitle: const Text('打开应用时，距上次检查超过间隔就自动检查'),
            value: settings.updateOnLaunch,
            onChanged: settings.updateIntervalHours == 0 ? null : (value) => update((s) => s.copyWith(updateOnLaunch: value)),
          ),
          FutureBuilder<DateTime?>(
            future: checker.lastCheck(),
            builder: (context, snapshot) => ListTile(
              title: const Text('立即检查'),
              subtitle: Text(
                snapshot.data == null ? '还没有检查过' : '上次检查：${snapshot.data!.toLocal().toString().substring(0, 16)}',
              ),
              trailing: const Icon(Icons.refresh),
              onTap: () => ref.read(updateStatusProvider.notifier).check(),
            ),
          ),
          const _Header('显示'),
          const SizedBox(height: 600, child: LibraryDisplaySettings()),
        ],
      ),
    );
  }
}

/// 设置 → 网络：代理和超时。
class NetworkSettingsPage extends ConsumerStatefulWidget {
  const NetworkSettingsPage({super.key});

  @override
  ConsumerState<NetworkSettingsPage> createState() => _NetworkSettingsPageState();
}

class _NetworkSettingsPageState extends ConsumerState<NetworkSettingsPage> {
  late final TextEditingController _host = TextEditingController(text: ref.read(settingsProvider).proxyHost);
  late final TextEditingController _port = TextEditingController(
    text: ref.read(settingsProvider).proxyPort == 0 ? '' : '${ref.read(settingsProvider).proxyPort}',
  );

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _saveManual() async {
    final port = int.tryParse(_port.text.trim()) ?? 0;
    final host = _host.text.trim();
    if (host.isEmpty || port <= 0 || port > 65535) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写有效的主机和端口')));
      return;
    }
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(proxyHost: host, proxyPort: port));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('代理已保存，新的请求会走这个代理')));
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final update = ref.read(settingsProvider.notifier).update;
    return Scaffold(
      appBar: AppBar(title: const Text('网络')),
      body: ListView(
        children: <Widget>[
          const _Header('代理'),
          RadioGroup<ProxyModeSetting>(
            groupValue: settings.proxyMode,
            onChanged: (value) => update((s) => s.copyWith(proxyMode: value)),
            child: const Column(
              children: <Widget>[
                RadioListTile<ProxyModeSetting>(
                  value: ProxyModeSetting.direct,
                  title: Text('不使用代理'),
                  subtitle: Text('忽略系统和 VPN 的代理设置，总是直连'),
                ),
                RadioListTile<ProxyModeSetting>(
                  value: ProxyModeSetting.system,
                  title: Text('跟随系统'),
                  subtitle: Text('系统或 VPN 应用设了 HTTP 代理就用它，没设就直连'),
                ),
                RadioListTile<ProxyModeSetting>(value: ProxyModeSetting.manual, title: Text('手动设置')),
              ],
            ),
          ),
          if (settings.proxyMode == ProxyModeSetting.manual)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _host,
                      decoration: const InputDecoration(labelText: '主机', hintText: '127.0.0.1', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _port,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: '端口', hintText: '7890', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _saveManual, child: const Text('保存')),
                ],
              ),
            ),
          const _Header('请求'),
          ListTile(
            title: Text('超时：${settings.requestTimeoutSeconds} 秒'),
            subtitle: Slider(
              value: settings.requestTimeoutSeconds.toDouble().clamp(5, 120),
              min: 5,
              max: 120,
              divisions: 23,
              label: '${settings.requestTimeoutSeconds} 秒',
              onChanged: (value) => update((s) => s.copyWith(requestTimeoutSeconds: value.round())),
            ),
          ),
          const _Header('开发'),
          SwitchListTile(
            title: const Text('开发者模式'),
            subtitle: const Text('在“我的”里显示内容源调试台'),
            value: settings.developerMode,
            onChanged: (value) => update((s) => s.copyWith(developerMode: value)),
          ),
        ],
      ),
    );
  }
}

/// 设置 → 追踪：自动同步开关和已登录的追踪源。
class TrackingSettingsPage extends ConsumerWidget {
  const TrackingSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final trackers = ref.watch(trackersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('追踪')),
      body: ListView(
        children: <Widget>[
          SwitchListTile(
            title: const Text('读完一话后自动同步进度'),
            subtitle: const Text('只同步已绑定的条目；在漫画详情页的“追踪”里绑定'),
            value: settings.autoSyncTracking,
            onChanged: (value) => ref.read(settingsProvider.notifier).update((s) => s.copyWith(autoSyncTracking: value)),
          ),
          // 追番提醒靠安卓的定时通知，电脑版没有。
          if (defaultTargetPlatform == TargetPlatform.android) const _AnimeReminderTile(),
          const _Header('追踪源'),
          ...trackers.when(
            loading: () => const <Widget>[ListTile(title: Text('正在加载…'))],
            error: (error, _) => <Widget>[ListTile(title: Text('加载失败：$error'))],
            data: (list) => list.isEmpty
                ? <Widget>[
                    ListTile(
                      title: const Text('没有启用的追踪源'),
                      subtitle: const Text('在内容源里启用 Bangumi 等提供追踪的源'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push(AppRoutes.sources),
                    ),
                  ]
                : <Widget>[
                    for (final tracker in list)
                      ListTile(
                        leading: Icon(tracker.loggedIn ? Icons.check_circle : Icons.login),
                        title: Text(tracker.name),
                        subtitle: Text(tracker.loggedIn ? '已登录' : '未登录'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push(AppRoutes.sourceDetail(tracker.id)),
                      ),
                  ],
          ),
        ],
      ),
    );
  }
}

class _AnimeReminderTile extends ConsumerStatefulWidget {
  const _AnimeReminderTile();

  @override
  ConsumerState<_AnimeReminderTile> createState() => _AnimeReminderTileState();
}

class _AnimeReminderTileState extends ConsumerState<_AnimeReminderTile> with WidgetsBindingObserver {
  /// 系统是否允许通知；还没查到时为 null。
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  // 用户可能刚从系统设置里改完权限回来。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _check() async {
    final allowed = await ref.read(systemBridgeProvider).notificationsAllowed();
    if (mounted) setState(() => _allowed = allowed);
  }

  Future<void> _set(bool on) async {
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(animeReminder: on));
    if (!on || !mounted) return;
    final allowed = await ref.read(systemBridgeProvider).requestNotifications();
    if (mounted) setState(() => _allowed = allowed);
  }

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(settingsProvider.select((s) => s.animeReminder));
    final blocked = on && _allowed == false;
    return Column(
      children: <Widget>[
        SwitchListTile(
          title: const Text('追番更新提醒'),
          subtitle: const Text('追着的番到播出时间时弹系统通知。时间和集数按放送表推算，停播时会不准'),
          value: on,
          onChanged: _set,
        ),
        if (blocked)
          ListTile(
            leading: Icon(Icons.notifications_off_outlined, color: Theme.of(context).colorScheme.error),
            title: const Text('系统没有允许次元匣发通知'),
            subtitle: const Text('点这里去系统设置里打开'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ref.read(systemBridgeProvider).openNotificationSettings(),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(title, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
    );
  }
}
