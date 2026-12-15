import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/network/client.dart';
import '../../shared/error_view.dart';
import '../../sources/source_install.dart';
import 'anime_sources.dart';
import 'media_server.dart';
import 'mikan.dart';

/// 番剧源管理：网页源订阅、自建媒体服务器、蜜柑计划。
class AnimeSourcesPage extends ConsumerWidget {
  const AnimeSourcesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(animeSourcesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('番剧源')),
      body: settings.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(error: error, onRetry: () => ref.invalidate(animeSourcesProvider)),
        data: (s) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                '在番剧条目里点「找播放源」时，会同时在这里启用的来源里找。'
                '网页源和 Animeko 的数据源订阅通用；应用自带一份「内置番剧源」（嘀嗒影视、MiFun 两个网页源加动漫花园 RSS），可以单独关掉，也可以删掉后自己加订阅地址。',
              ),
            ),
            const _Header('网页源订阅'),
            for (final subscription in s.subscriptions) _SubscriptionTile(subscription, s),
            ListTile(
              leading: const Icon(Icons.add_link),
              title: const Text('添加订阅地址'),
              onTap: () => _addSubscription(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.content_paste),
              title: const Text('粘贴配置'),
              subtitle: const Text('导出的单个源或整份订阅内容'),
              onTap: () => _pasteConfig(context, ref),
            ),
            const _Header('媒体服务器'),
            for (final server in s.servers)
              ListTile(
                leading: const Icon(Icons.dns_outlined),
                title: Text(server.title),
                subtitle: Text('${server.kind.label} · ${server.username} · ${server.server}'),
                trailing: IconButton(
                  tooltip: '移除',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _removeServer(context, ref, server),
                ),
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('添加 Jellyfin / Emby'),
              subtitle: const Text('局域网里的 http 地址也可以'),
              onTap: () => _addServer(context, ref),
            ),
            const _Header('BT 资源'),
            SwitchListTile(
              secondary: const Icon(Icons.travel_explore),
              title: const Text('蜜柑计划'),
              subtitle: const Text('按番名找字幕组发布的资源，交给迅雷、PikPak 等下载器打开'),
              value: s.mikan,
              onChanged: (value) => _update(ref, (store) => store.setMikan(enabled: value)),
            ),
            if (s.mikan)
              ListTile(
                leading: const SizedBox(width: 24),
                title: const Text('域名'),
                subtitle: Text(s.mikanHost),
                onTap: () => _chooseMikanHost(context, ref, s.mikanHost),
              ),
            SwitchListTile(
              secondary: const Icon(Icons.cloud_download_outlined),
              title: const Text('动漫花园镜像'),
              subtitle: const Text('AnimeGarden 汇总动漫花园等站的 BT 资源，国内可直连，蜜柑连不上时用它'),
              value: s.animeGarden,
              onChanged: (value) => _update(ref, (store) => store.setAnimeGarden(enabled: value)),
            ),
          ],
        ),
      ),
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
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(title, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
    );
  }
}

class _SubscriptionTile extends ConsumerWidget {
  const _SubscriptionTile(this.subscription, this.settings);

  final AnimeSubscription subscription;
  final AnimeSourceSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = subscription.content;
    final enabled =
        content.sources.where((s) => !settings.disabled.contains(subscription.keyOf(s))).length +
        content.rssSources.where((s) => !settings.disabled.contains(subscription.keyOfRss(s))).length;
    final total = content.sources.length + content.rssSources.length;
    final date = subscription.updatedAt;
    final parts = <String>[
      '$enabled/$total 个源启用',
      '更新于 ${date.year}-${_two(date.month)}-${_two(date.day)}',
      if (content.skipped > 0) '跳过 ${content.skipped} 个不支持的',
    ];
    return ExpansionTile(
      leading: const Icon(Icons.rss_feed),
      title: Text(subscription.title),
      subtitle: Text(parts.join(' · ')),
      children: <Widget>[
        if (content.description.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(content.description, style: Theme.of(context).textTheme.bodySmall),
          ),
        for (final source in content.sources)
          SwitchListTile(
            dense: true,
            title: Text(source.name),
            subtitle: Text(
              source.description.isNotEmpty ? source.description : Uri.tryParse(source.config.baseUrl)?.host ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            value: !settings.disabled.contains(subscription.keyOf(source)),
            onChanged: (value) => _update(ref, (store) => store.setEnabled(subscription.keyOf(source), value)),
          ),
        for (final source in content.rssSources)
          SwitchListTile(
            dense: true,
            title: Text(source.name),
            subtitle: Text(
              source.description.isNotEmpty ? source.description : 'RSS 资源',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            value: !settings.disabled.contains(subscription.keyOfRss(source)),
            onChanged: (value) => _update(ref, (store) => store.setEnabled(subscription.keyOfRss(source), value)),
          ),
        OverflowBar(
          alignment: MainAxisAlignment.end,
          children: <Widget>[
            if (!subscription.pasted && !subscription.builtin)
              TextButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('更新'),
                onPressed: () => _addSubscription(context, ref, url: subscription.url),
              ),
            TextButton.icon(
              icon: const Icon(Icons.delete_outline),
              label: const Text('删除'),
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: '删除「${subscription.title}」？',
                  message: '订阅里的 $total 个源会一起移除。',
                  action: '删除',
                  destructive: true,
                );
                if (ok) await _update(ref, (store) => store.removeSubscription(subscription.url));
              },
            ),
          ],
        ),
      ],
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

Future<void> _update(WidgetRef ref, Future<void> Function(AnimeSourceStore store) change) async {
  await change(AnimeSourceStore(ref.read(sourceKvDaoProvider)));
  ref.invalidate(animeSourcesProvider);
}

/// 显示一个转圈的对话框，等 [task] 完成后关掉。
Future<T> _withProgress<T>(BuildContext context, String label, Future<T> task) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: <Widget>[
            const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 20),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    ),
  );
  try {
    return await task;
  } finally {
    navigator.pop();
  }
}

Future<void> _addSubscription(BuildContext context, WidgetRef ref, {String? url}) async {
  final input = url ?? await promptText(context, title: '添加订阅地址', hint: 'https://…/subscription.json');
  if (input == null || input.isEmpty || !context.mounted) return;
  final uri = Uri.tryParse(input);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty) {
    showMessage(context, '请输入以 http 或 https 开头的订阅地址');
    return;
  }
  final store = AnimeSourceStore(ref.read(sourceKvDaoProvider));
  final fetcher = AppTextFetcher(ref.read(appHttpProvider), '_anime.subscription');
  try {
    final content = await _withProgress(
      context,
      url == null ? '正在获取订阅…' : '正在更新订阅…',
      fetcher.get(uri).then((text) => store.putSubscription(input, text)),
    );
    ref.invalidate(animeSourcesProvider);
    if (context.mounted) {
      final skipped = content.skipped > 0 ? '，跳过 ${content.skipped} 个不支持的' : '';
      showMessage(context, '${url == null ? '已添加' : '已更新'} ${content.sources.length} 个网页源$skipped');
    }
  } catch (error) {
    if (context.mounted) showMessage(context, '订阅获取失败：${_describe(error)}');
  }
}

Future<void> _pasteConfig(BuildContext context, WidgetRef ref) async {
  final controller = TextEditingController();
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('粘贴配置'),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: 8,
        minLines: 4,
        decoration: const InputDecoration(hintText: '{"mediaSources": [...]}', border: OutlineInputBorder()),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('导入')),
      ],
    ),
  ).whenComplete(controller.dispose);
  if (text == null || text.isEmpty || !context.mounted) return;
  try {
    final store = AnimeSourceStore(ref.read(sourceKvDaoProvider));
    final content = await store.putSubscription('paste:${DateTime.now().millisecondsSinceEpoch}', text);
    ref.invalidate(animeSourcesProvider);
    if (context.mounted) showMessage(context, '已导入 ${content.sources.length} 个网页源');
  } catch (error) {
    if (context.mounted) showMessage(context, '导入失败：${_describe(error)}');
  }
}

String _describe(Object error) => switch (error) {
  FormatException(:final message) => message,
  NetworkException(statusCode: 401 || 403) => '用户名或密码错误',
  _ => describeError(error),
};

Future<void> _removeServer(BuildContext context, WidgetRef ref, MediaServer server) async {
  final ok = await confirm(
    context,
    title: '移除「${server.title}」？',
    message: '只是不再从这台服务器找播放源，服务器上的内容不受影响。',
    action: '移除',
    destructive: true,
  );
  if (ok) await _update(ref, (store) => store.removeServer(server.id));
}

Future<void> _addServer(BuildContext context, WidgetRef ref) async {
  final server = TextEditingController();
  final user = TextEditingController();
  final password = TextEditingController();
  var kind = ServerKind.jellyfin;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('添加媒体服务器'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SegmentedButton<ServerKind>(
                segments: <ButtonSegment<ServerKind>>[
                  for (final k in ServerKind.values) ButtonSegment<ServerKind>(value: k, label: Text(k.label)),
                ],
                selected: <ServerKind>{kind},
                onSelectionChanged: (value) => setState(() => kind = value.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: server,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: '服务器地址', hintText: 'http://192.168.1.10:8096'),
              ),
              TextField(controller: user, decoration: const InputDecoration(labelText: '用户名')),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: '密码', helperText: '只用来换取登录令牌，不会保存'),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('登录')),
        ],
      ),
    ),
  );
  final address = normalizeServerUrl(server.text);
  final username = user.text.trim();
  final secret = password.text;
  server.dispose();
  user.dispose();
  password.dispose();
  if (confirmed != true || !context.mounted) return;
  if (address == null || username.isEmpty) {
    showMessage(context, '请填写服务器地址和用户名');
    return;
  }
  final client = MediaServerClient(AppTextFetcher(ref.read(appHttpProvider), '_anime.server'));
  try {
    final account = await _withProgress(context, '正在登录…', client.login(kind, address, username, secret));
    await _update(ref, (store) => store.putServer(account));
    if (context.mounted) showMessage(context, '已添加 ${account.title}');
  } catch (error) {
    if (context.mounted) showMessage(context, '登录失败：${_describe(error)}');
  }
}

Future<void> _chooseMikanHost(BuildContext context, WidgetRef ref, String current) async {
  final host = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('蜜柑计划域名'),
      children: <Widget>[
        for (final h in mikanHosts)
          ListTile(
            leading: Icon(h == current ? Icons.radio_button_checked : Icons.radio_button_unchecked),
            title: Text(h),
            subtitle: Text(h == 'mikanime.tv' ? '国内镜像，可以直连' : '主站，中国大陆需要代理'),
            onTap: () => Navigator.pop(ctx, h),
          ),
      ],
    ),
  );
  if (host != null && host != current) await _update(ref, (store) => store.setMikan(host: host));
}
