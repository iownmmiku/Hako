import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/routes.dart';
import '../../shared/error_view.dart';
import '../hub.dart';
import 'anime_garden.dart';
import 'anime_sources.dart';
import 'magnet.dart';
import 'media_server.dart';
import 'mikan.dart';
import 'play_common.dart';
import 'rss_source.dart';
import 'web_source.dart';

Duration? _noRetry(int count, Object error) => null;

/// 网页源搜索结果。键是（源的键，搜索用的名字）。
final _webSubjectsProvider = FutureProvider.autoDispose.family<List<WebSubject>, (String, String)>((ref, args) async {
  final (key, title) = args;
  final config = (await _webSource(ref, key)).config;
  return _engine(ref, config).search(config, title);
}, retry: _noRetry);

/// 网页源条目页的线路和剧集。键是（源的键，条目地址）。
final _webChannelsProvider = FutureProvider.autoDispose.family<List<WebChannel>, (String, String)>((ref, args) async {
  final (key, url) = args;
  final config = (await _webSource(ref, key)).config;
  return _engine(ref, config).channels(config, url);
}, retry: _noRetry);

WebSourceEngine _engine(Ref ref, WebSourceConfig config) => WebSourceEngine(
  animeFetcher(ref.read(appHttpProvider), _host(config.baseUrl), intervalMs: config.requestIntervalMs),
  run: <R>(R Function() task) => Isolate.run(task),
);

Future<WebSource> _webSource(Ref ref, String key) async {
  final settings = await ref.watch(animeSourcesProvider.future);
  for (final (subscription, source) in settings.enabledWebSources) {
    if (subscription.keyOf(source) == key) return source;
  }
  throw StateError('这个网页源已经被删除或关闭');
}

String _host(String url) => Uri.tryParse(url)?.host ?? url;

Future<MediaServer> _server(Ref ref, String id) async {
  final settings = await ref.watch(animeSourcesProvider.future);
  return settings.servers.firstWhere((s) => s.id == id, orElse: () => throw StateError('这台服务器已经被移除'));
}

/// 媒体服务器搜索结果。键是（服务器 id，名字）。
final _serverItemsProvider = FutureProvider.autoDispose.family<List<ServerItem>, (String, String)>((ref, args) async {
  final (id, title) = args;
  final server = await _server(ref, id);
  final client = MediaServerClient(animeFetcher(ref.read(appHttpProvider), _host(server.server)));
  final keyword = searchKeyword(title);
  final items = await client.search(server, keyword);
  final ranked = rankSubjects(<WebSubject>[for (final item in items) WebSubject(item.name, item.id)], title);
  return <ServerItem>[for (final subject in ranked) items.firstWhere((item) => item.id == subject.url)];
}, retry: _noRetry);

/// 媒体服务器上一部作品的剧集。键是（服务器 id，作品 id，是否剧集）。
final _serverEpisodesProvider = FutureProvider.autoDispose.family<List<ServerEpisode>, (String, String, String, bool)>((
  ref,
  args,
) async {
  final (id, itemId, name, series) = args;
  final server = await _server(ref, id);
  final client = MediaServerClient(animeFetcher(ref.read(appHttpProvider), _host(server.server)));
  return client.episodes(server, ServerItem(id: itemId, name: name, type: series ? 'Series' : 'Movie'));
}, retry: _noRetry);

/// 蜜柑计划搜索结果。键是（域名，名字）。
final _mikanProvider = FutureProvider.autoDispose.family<List<MikanRelease>, (String, String)>((ref, args) async {
  final (host, title) = args;
  final body = await animeFetcher(
    ref.read(appHttpProvider),
    host,
  ).get(Uri.parse(mikanSearchUrl(host, searchKeyword(title))));
  return Isolate.run(() => parseMikanRss(body));
}, retry: _noRetry);

/// 动漫花园镜像（AnimeGarden）的搜索结果。键是（名字，筛选条件）。
final _gardenProvider = FutureProvider.autoDispose.family<List<GardenRelease>, (String, GardenFilter)>((ref, args) async {
  final (title, filter) = args;
  final body = await animeFetcher(
    ref.read(appHttpProvider),
    animeGardenHost,
  ).get(Uri.parse(animeGardenSearchUrl(searchKeyword(title), fansub: filter.fansub)));
  return Isolate.run(() => filterGardenReleases(parseAnimeGarden(body), filter));
}, retry: _noRetry);

/// 订阅里的 RSS 源。键是（订阅里的源键，搜索用的名字）。
final _rssProvider = FutureProvider.autoDispose.family<List<GardenRelease>, (String, String)>((ref, args) async {
  final (key, title) = args;
  final source = await _rssSource(ref, key);
  final url = source.searchUri(searchKeyword(title));
  final body = await animeFetcher(ref.read(appHttpProvider), url.host).get(url);
  return Isolate.run(() => parseRssReleases(body));
}, retry: _noRetry);

Future<RssSource> _rssSource(Ref ref, String key) async {
  final settings = await ref.watch(animeSourcesProvider.future);
  for (final (subscription, source) in settings.enabledRssSources) {
    if (subscription.keyOfRss(source) == key) return source;
  }
  throw StateError('这个 RSS 源已经被删除或关闭');
}

/// 为一部番找能播放的地方：同时问所有启用的网页源、媒体服务器和蜜柑计划。
class PlaySourcesPage extends ConsumerStatefulWidget {
  const PlaySourcesPage({super.key, required this.subjectId, required this.title, this.names = const <String>[]});

  final String subjectId, title;

  /// 其他可以拿来搜索的名字（原名等）。
  final List<String> names;

  @override
  ConsumerState<PlaySourcesPage> createState() => _PlaySourcesPageState();
}

class _PlaySourcesPageState extends ConsumerState<PlaySourcesPage> {
  late String _query = widget.title;
  int _episode = 1;

  @override
  void initState() {
    super.initState();
    nextEpisode(ref, widget.subjectId).then((value) {
      if (mounted) setState(() => _episode = value);
    }, onError: (_) {});
  }

  Future<void> _editQuery() async {
    final choices = <String>{widget.title, ...widget.names}.where((n) => n.trim().isNotEmpty).toList();
    final controller = TextEditingController(text: _query);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('搜索用的名字'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: controller,
              autofocus: true,
              onSubmitted: (value) => Navigator.pop(ctx, value.trim()),
            ),
            if (choices.length > 1) ...<Widget>[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  for (final name in choices)
                    ActionChip(label: Text(name), onPressed: () => Navigator.pop(ctx, name)),
                ],
              ),
            ],
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('搜索')),
        ],
      ),
    ).whenComplete(controller.dispose);
    if (result != null && result.isNotEmpty && mounted) setState(() => _query = result);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(animeSourcesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('找播放源'),
        actions: <Widget>[
          IconButton(
            tooltip: '管理番剧源',
            icon: const Icon(Icons.tune),
            onPressed: () => context.push(AppRoutes.animeSources),
          ),
        ],
      ),
      body: settings.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(error: error, onRetry: () => ref.invalidate(animeSourcesProvider)),
        data: (s) {
          if (s.isEmpty) return _Empty(onSetup: () => context.push(AppRoutes.animeSources));
          final play = _Player(ref, context, widget.subjectId, widget.title);
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              ListTile(
                title: Text(_query, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: const Text('点名字可以换一个再搜'),
                onTap: _editQuery,
                trailing: _EpisodeStepper(
                  value: _episode,
                  onChanged: (value) => setState(() => _episode = value),
                ),
              ),
              const Divider(height: 1),
              for (final (subscription, source) in s.enabledWebSources)
                _WebSourceCard(
                  key: ValueKey(subscription.keyOf(source)),
                  sourceKey: subscription.keyOf(source),
                  source: source,
                  query: _query,
                  episode: _episode,
                  play: play,
                ),
              for (final server in s.servers)
                _ServerCard(key: ValueKey(server.id), server: server, query: _query, episode: _episode, play: play),
              for (final (subscription, source) in s.enabledRssSources)
                _RssCard(
                  key: ValueKey(subscription.keyOfRss(source)),
                  sourceKey: subscription.keyOfRss(source),
                  name: source.name,
                  query: _query,
                  episode: _episode,
                  play: play,
                ),
              if (s.mikan) _MikanCard(host: s.mikanHost, query: _query, episode: _episode, play: play),
              if (s.animeGarden) _GardenCard(query: _query, episode: _episode, play: play),
            ],
          );
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onSetup});

  final VoidCallback onSetup;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.video_library_outlined, size: 48),
          const SizedBox(height: 12),
          const Text('还没有可用的番剧源', textAlign: TextAlign.center),
          const SizedBox(height: 4),
          const Text('添加网页源订阅、Jellyfin / Emby 服务器，或打开蜜柑计划', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: onSetup, child: const Text('添加番剧源')),
        ],
      ),
    ),
  );
}

class _EpisodeStepper extends StatelessWidget {
  const _EpisodeStepper({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      IconButton(
        tooltip: '上一集',
        icon: const Icon(Icons.remove),
        onPressed: value > 1 ? () => onChanged(value - 1) : null,
      ),
      Text('第 $value 集'),
      IconButton(tooltip: '下一集', icon: const Icon(Icons.add), onPressed: () => onChanged(value + 1)),
    ],
  );
}

/// 打开原生播放器，并把这次用的平台记进追番记录。
class _Player {
  const _Player(this.ref, this.context, this.subjectId, this.title);

  final WidgetRef ref;
  final BuildContext context;
  final String subjectId, title;

  static int? _whole(double? number) =>
      number != null && number >= 1 && number == number.truncateToDouble() ? number.toInt() : null;

  Future<void> web(WebSource source, WebEpisode episode) async {
    final number = _whole(episode.number);
    await _open(
      source.name,
      () => ref
          .read(systemBridgeProvider)
          .openMedia(
            episode.url,
            'sniff',
            // 认不出集号时不关联条目，免得记错进度。
            subjectId: number == null ? null : subjectId,
            subjectTitle: title,
            firstEpisode: number,
            headers: source.config.videoHeaders,
            sniff: source.config.sniffRules,
          ),
    );
  }

  /// 从 [episodes] 的第 [start] 集开始连播到最后。
  Future<void> server(MediaServer server, List<ServerEpisode> episodes, int start) async {
    final queue = episodes.sublist(start);
    final client = MediaServerClient(animeFetcher(ref.read(appHttpProvider), _host(server.server)));
    final numbers = <int>[for (final e in queue) ?e.number];
    final numbered = numbers.length == queue.length && numbers.first >= 1;
    await _open(
      server.title,
      () => ref
          .read(systemBridgeProvider)
          .openMedia(
            queue.map((e) => client.streamUrl(server, e.id)).join('\n'),
            'video',
            subjectId: numbered ? subjectId : null,
            subjectTitle: title,
            firstEpisode: numbered ? numbers.first : null,
            episodes: numbered ? numbers : const <int>[],
            headers: server.headers,
          ),
    );
  }

  /// 磁力链接边下边播。[episodes] 是这条资源包含的集数，只有单独一集时才关联条目、记进度。
  Future<void> torrent(String magnet, {required String platform, EpisodeRange? episodes}) async {
    final bridge = ref.read(systemBridgeProvider);
    if (!await confirmTorrentData(context, bridge)) return;
    final number = episodes != null && episodes.single ? _whole(episodes.first) : null;
    await _open(
      platform,
      () => bridge.openMedia(
        magnet,
        'torrent',
        subjectId: number == null ? null : subjectId,
        subjectTitle: title,
        firstEpisode: number,
      ),
    );
  }

  Future<void> _open(String platform, Future<bool> Function() open) async {
    var opened = false;
    try {
      opened = await open();
    } catch (_) {
      opened = false;
    }
    if (opened) {
      await saveWatch(ref, subjectId, title, platform: platform);
    } else if (context.mounted) {
      showMessage(context, '当前设备不支持应用内播放');
    }
  }
}

/// 一个来源的卡片外壳：标题、状态和内容。
class _SourceCard extends StatelessWidget {
  const _SourceCard({required this.icon, required this.title, this.subtitle, this.trailing, this.children = const []});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: trailing,
        ),
        ...children,
      ],
    ),
  );
}

/// 加载中、失败、没结果三种状态的卡片。
Widget _stateCard(IconData icon, String title, AsyncValue<Object?> value, VoidCallback retry) {
  if (value.hasError) {
    return _SourceCard(
      icon: icon,
      title: title,
      subtitle: describeError(value.error!),
      trailing: IconButton(tooltip: '重试', icon: const Icon(Icons.refresh), onPressed: retry),
    );
  }
  if (value.isLoading || !value.hasValue) {
    return _SourceCard(
      icon: icon,
      title: title,
      subtitle: '正在找…',
      trailing: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }
  return _SourceCard(icon: icon, title: title, subtitle: '没找到');
}

class _WebSourceCard extends ConsumerStatefulWidget {
  const _WebSourceCard({
    super.key,
    required this.sourceKey,
    required this.source,
    required this.query,
    required this.episode,
    required this.play,
  });

  final String sourceKey;
  final WebSource source;
  final String query;
  final int episode;
  final _Player play;

  @override
  ConsumerState<_WebSourceCard> createState() => _WebSourceCardState();
}

class _WebSourceCardState extends ConsumerState<_WebSourceCard> {
  WebSubject? _chosen;

  @override
  void didUpdateWidget(covariant _WebSourceCard old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _chosen = null;
  }

  Future<void> _choose(List<WebSubject> subjects) async {
    final picked = await showModalBottomSheet<WebSubject>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            for (final subject in subjects)
              ListTile(
                title: Text(subject.name),
                subtitle: Text(subject.url, maxLines: 1, overflow: TextOverflow.ellipsis),
                selected: subject == (_chosen ?? subjects.first),
                onTap: () => Navigator.pop(ctx, subject),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _chosen = picked);
  }

  @override
  Widget build(BuildContext context) {
    final args = (widget.sourceKey, widget.query);
    final subjects = ref.watch(_webSubjectsProvider(args));
    final list = subjects.value;
    if (list == null || list.isEmpty || subjects.isLoading) {
      return _stateCard(Icons.public, widget.source.name, subjects, () => ref.invalidate(_webSubjectsProvider(args)));
    }
    final subject = list.contains(_chosen) ? _chosen! : list.first;
    final channelArgs = (widget.sourceKey, subject.url);
    final channels = ref.watch(_webChannelsProvider(channelArgs));
    return _SourceCard(
      icon: Icons.public,
      title: widget.source.name,
      subtitle: list.length > 1 ? '${subject.name} · 共 ${list.length} 个结果，点这里换' : subject.name,
      trailing: list.length > 1
          ? IconButton(tooltip: '换一个', icon: const Icon(Icons.swap_horiz), onPressed: () => _choose(list))
          : null,
      children: <Widget>[
        ...channels.when(
          loading: () => const <Widget>[LinearProgressIndicator()],
          error: (error, _) => <Widget>[
            ListTile(
              dense: true,
              title: Text('剧集列表加载失败：${describeError(error)}'),
              trailing: IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(_webChannelsProvider(channelArgs)),
              ),
            ),
          ],
          data: (items) => items.isEmpty
              ? const <Widget>[ListTile(dense: true, title: Text('条目页里没找到剧集，可能是规则过期了'))]
              : <Widget>[
                  for (final channel in items)
                    _EpisodeRow(
                      label: channel.name.isEmpty ? '播放列表' : channel.name,
                      names: <String>[for (final e in channel.episodes) episodeLabel(e.number, e.name)],
                      target: channel.episodes.indexWhere((e) => e.number == widget.episode),
                      episode: widget.episode,
                      onPlay: (i) => widget.play.web(widget.source, channel.episodes[i]),
                    ),
                ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// 一条线路：直接播放目标集的按钮，以及打开完整选集的按钮。
class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({
    required this.label,
    required this.names,
    required this.target,
    required this.episode,
    required this.onPlay,
  });

  final String label;
  final List<String> names;

  /// 目标集在列表里的位置，没有时为 -1。
  final int target;
  final int episode;
  final ValueChanged<int> onPlay;

  Future<void> _all(BuildContext context) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('$label · ${names.length} 集', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final (i, name) in names.indexed)
                    ChoiceChip(
                      label: Text(name),
                      selected: i == target,
                      onSelected: (_) => Navigator.pop(ctx, i),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) onPlay(picked);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
    child: Row(
      children: <Widget>[
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        if (target >= 0)
          FilledButton.tonalIcon(
            icon: const Icon(Icons.play_arrow),
            label: Text('第 $episode 集'),
            onPressed: () => onPlay(target),
          )
        else
          Text('没有第 $episode 集', style: Theme.of(context).textTheme.bodySmall),
        TextButton(onPressed: () => _all(context), child: Text('选集 ${names.length}')),
      ],
    ),
  );
}

class _ServerCard extends ConsumerStatefulWidget {
  const _ServerCard({super.key, required this.server, required this.query, required this.episode, required this.play});

  final MediaServer server;
  final String query;
  final int episode;
  final _Player play;

  @override
  ConsumerState<_ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends ConsumerState<_ServerCard> {
  ServerItem? _chosen;

  @override
  void didUpdateWidget(covariant _ServerCard old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _chosen = null;
  }

  Future<void> _choose(List<ServerItem> items) async {
    final picked = await showModalBottomSheet<ServerItem>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            for (final item in items)
              ListTile(
                title: Text(item.name),
                subtitle: Text(<String>[item.isSeries ? '剧集' : '电影', if (item.year != null) '${item.year}'].join(' · ')),
                selected: item.id == (_chosen ?? items.first).id,
                onTap: () => Navigator.pop(ctx, item),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _chosen = picked);
  }

  @override
  Widget build(BuildContext context) {
    final server = widget.server;
    final title = '${server.title} · ${server.kind.label}';
    final args = (server.id, widget.query);
    final items = ref.watch(_serverItemsProvider(args));
    final list = items.value;
    if (list == null || list.isEmpty || items.isLoading) {
      return _stateCard(Icons.dns_outlined, title, items, () => ref.invalidate(_serverItemsProvider(args)));
    }
    final item = list.where((i) => i.id == _chosen?.id).firstOrNull ?? list.first;
    final episodeArgs = (server.id, item.id, item.name, item.isSeries);
    final episodes = ref.watch(_serverEpisodesProvider(episodeArgs));
    return _SourceCard(
      icon: Icons.dns_outlined,
      title: title,
      subtitle: list.length > 1 ? '${item.name} · 共 ${list.length} 个结果，点这里换' : item.name,
      trailing: list.length > 1
          ? IconButton(tooltip: '换一个', icon: const Icon(Icons.swap_horiz), onPressed: () => _choose(list))
          : null,
      children: <Widget>[
        ...episodes.when(
          loading: () => const <Widget>[LinearProgressIndicator()],
          error: (error, _) => <Widget>[
            ListTile(
              dense: true,
              title: Text('剧集列表加载失败：${describeError(error)}'),
              trailing: IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(_serverEpisodesProvider(episodeArgs)),
              ),
            ),
          ],
          data: (all) {
            final seasons = <String, List<ServerEpisode>>{};
            for (final e in all) {
              (seasons[e.season] ??= <ServerEpisode>[]).add(e);
            }
            return <Widget>[
              for (final MapEntry(key: season, value: list) in seasons.entries)
                _EpisodeRow(
                  label: season.isEmpty ? (item.isSeries ? '剧集' : '电影') : season,
                  names: <String>[for (final e in list) e.number?.toString() ?? e.name],
                  target: list.indexWhere((e) => e.number == widget.episode),
                  episode: widget.episode,
                  onPlay: (i) => widget.play.server(server, list, i),
                ),
            ];
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _MikanCard extends ConsumerStatefulWidget {
  const _MikanCard({required this.host, required this.query, required this.episode, required this.play});

  final String host, query;
  final int episode;
  final _Player play;

  @override
  ConsumerState<_MikanCard> createState() => _MikanCardState();
}

class _MikanCardState extends ConsumerState<_MikanCard> {
  bool _all = false;

  Future<void> _open(MikanRelease release) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(release.title, style: Theme.of(ctx).textTheme.bodyMedium),
            ),
            ListTile(
              leading: const Icon(Icons.play_circle_outline),
              title: const Text('边下边播'),
              subtitle: const Text('在应用里用 BT 下载，下到哪里播到哪里；退出播放后删除缓存'),
              onTap: () => Navigator.pop(ctx, 'stream'),
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('用下载器打开'),
              subtitle: const Text('迅雷、PikPak、qBittorrent 等能处理磁力链接的应用'),
              onTap: () => Navigator.pop(ctx, 'magnet'),
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('复制磁力链接'),
              onTap: () => Navigator.pop(ctx, 'copy'),
            ),
            if (release.torrent.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: const Text('在浏览器里下载种子'),
                onTap: () => Navigator.pop(ctx, 'torrent'),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    final bridge = ref.read(systemBridgeProvider);
    switch (action) {
      case 'stream':
        await widget.play.torrent(release.magnet, platform: '蜜柑计划', episodes: release.episodes);
      case 'magnet':
        if (!await bridge.openUrl(release.magnet)) {
          await Clipboard.setData(ClipboardData(text: release.magnet));
          if (mounted) showMessage(context, '没有能打开磁力链接的应用，已复制链接');
        }
      case 'copy':
        await Clipboard.setData(ClipboardData(text: release.magnet));
        if (mounted) showMessage(context, '已复制磁力链接');
      case 'torrent':
        if (!await bridge.openUrl(release.torrent) && mounted) showMessage(context, '无法打开浏览器');
    }
  }

  @override
  Widget build(BuildContext context) {
    const title = '蜜柑计划';
    final args = (widget.host, widget.query);
    final releases = ref.watch(_mikanProvider(args));
    final list = releases.value;
    if (list == null || list.isEmpty || releases.isLoading) {
      return _stateCard(Icons.travel_explore, title, releases, () => ref.invalidate(_mikanProvider(args)));
    }
    final episode = widget.episode.toDouble();
    final matching = <MikanRelease>[
      for (final r in list)
        if (r.episodes?.contains(episode) ?? false) r,
    ];
    final shown = _all ? list : matching;
    final visible = shown.take(_all ? 60 : 12).toList();
    return _SourceCard(
      icon: Icons.travel_explore,
      title: title,
      subtitle: _all
          ? '最近 ${list.length} 条资源'
          : matching.isEmpty
          ? '最近 ${list.length} 条资源里没有标明第 ${widget.episode} 集的'
          : '${matching.length} 条资源包含第 ${widget.episode} 集',
      trailing: TextButton(
        onPressed: () => setState(() => _all = !_all),
        child: Text(_all ? '只看本集' : '看全部'),
      ),
      children: <Widget>[
        for (final release in visible)
          ListTile(
            dense: true,
            title: Text(release.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              <String>[
                if (release.episodes != null) release.episodes.toString(),
                ...release.tags,
                if (release.size > 0) formatSize(release.size),
                if (release.published != null) _date(release.published!),
              ].join(' · '),
            ),
            onTap: () => _open(release),
          ),
        if (shown.length > visible.length)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('还有 ${shown.length - visible.length} 条没显示，换个更准确的名字再搜'),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// 订阅里的 RSS 源（动漫花园、nyaa、AnimeGarden 的 feed）：每条是 BT 资源。
class _RssCard extends ConsumerStatefulWidget {
  const _RssCard({
    super.key,
    required this.sourceKey,
    required this.name,
    required this.query,
    required this.episode,
    required this.play,
  });

  final String sourceKey, name, query;
  final int episode;
  final _Player play;

  @override
  ConsumerState<_RssCard> createState() => _RssCardState();
}

class _RssCardState extends ConsumerState<_RssCard> {
  bool _all = false;

  Future<void> _open(GardenRelease release) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(release.title, style: Theme.of(ctx).textTheme.bodyMedium),
            ),
            if (release.magnet.isNotEmpty) ...<Widget>[
              ListTile(
                leading: const Icon(Icons.play_circle_outline),
                title: const Text('边下边播'),
                subtitle: const Text('在应用里用 BT 下载，下到哪里播到哪里；退出播放后删除缓存'),
                onTap: () => Navigator.pop(ctx, 'stream'),
              ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('用下载器打开'),
                subtitle: const Text('迅雷、PikPak、qBittorrent 等能处理磁力链接的应用'),
                onTap: () => Navigator.pop(ctx, 'magnet'),
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('复制磁力链接'),
                onTap: () => Navigator.pop(ctx, 'copy'),
              ),
            ],
            if (release.page.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.public),
                title: const Text('打开资源页面'),
                onTap: () => Navigator.pop(ctx, 'page'),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    final bridge = ref.read(systemBridgeProvider);
    switch (action) {
      case 'stream':
        await widget.play.torrent(release.magnet, platform: widget.name, episodes: release.episodes);
      case 'magnet':
        if (!await bridge.openUrl(release.magnet)) {
          await Clipboard.setData(ClipboardData(text: release.magnet));
          if (mounted) showMessage(context, '没有能打开磁力链接的应用，已复制链接');
        }
      case 'copy':
        await Clipboard.setData(ClipboardData(text: release.magnet));
        if (mounted) showMessage(context, '已复制磁力链接');
      case 'page':
        if (!await bridge.openUrl(release.page) && mounted) showMessage(context, '无法打开浏览器');
    }
  }

  @override
  Widget build(BuildContext context) {
    final args = (widget.sourceKey, widget.query);
    final releases = ref.watch(_rssProvider(args));
    final list = releases.value;
    if (list == null || list.isEmpty || releases.isLoading) {
      return _stateCard(Icons.rss_feed, widget.name, releases, () => ref.invalidate(_rssProvider(args)));
    }
    final episode = widget.episode.toDouble();
    final matching = <GardenRelease>[
      for (final release in list)
        if (release.episodes?.contains(episode) ?? false) release,
    ];
    final shown = _all ? list : matching;
    final visible = shown.take(_all ? 60 : 12).toList();
    return _SourceCard(
      icon: Icons.rss_feed,
      title: widget.name,
      subtitle: _all
          ? '${list.length} 条资源'
          : matching.isEmpty
          ? '${list.length} 条资源里没有标明第 ${widget.episode} 集的'
          : '${matching.length} 条资源包含第 ${widget.episode} 集',
      trailing: TextButton(
        onPressed: () => setState(() => _all = !_all),
        child: Text(_all ? '只看本集' : '看全部'),
      ),
      children: <Widget>[
        for (final release in visible)
          ListTile(
            dense: true,
            title: Text(release.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              <String>[
                if (release.episodes != null) release.episodes.toString(),
                ...release.tags,
                if (release.size > 0) formatSize(release.size),
                if (release.published != null) _date(release.published!),
              ].join(' · '),
            ),
            onTap: () => _open(release),
          ),
        if (shown.length > visible.length)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('还有 ${shown.length - visible.length} 条没显示，换个更准确的名字再搜'),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// 动漫花园镜像的 BT 资源。和蜜柑计划一样只给磁力链接，播放交给下载器。
class _GardenCard extends ConsumerStatefulWidget {
  const _GardenCard({required this.query, required this.episode, required this.play});

  final String query;
  final int episode;
  final _Player play;

  @override
  ConsumerState<_GardenCard> createState() => _GardenCardState();
}

class _GardenCardState extends ConsumerState<_GardenCard> {
  bool _all = false;
  GardenFilter _filter = const GardenFilter();

  /// 最近一次没按字幕组筛的结果里出现过的字幕组。
  List<String> _fansubs = const <String>[];

  @override
  void didUpdateWidget(covariant _GardenCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 换了搜索名，旧的字幕组名单就不适用了。
    if (oldWidget.query != widget.query) _fansubs = const <String>[];
  }

  /// 筛选面板：合集、本季、字幕组。
  Future<void> _editFilter() async {
    var draft = _filter;
    final fansubs = _fansubs.take(12).toList();
    if (_filter.fansub.isNotEmpty && !fansubs.contains(_filter.fansub)) fansubs.insert(0, _filter.fansub);
    final applied = await showModalBottomSheet<GardenFilter>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text('筛选 BT 资源', style: Theme.of(ctx).textTheme.titleMedium),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('只看合集'),
                  subtitle: const Text('标题里写着一整季，例如 [01-12]'),
                  value: draft.collectionsOnly,
                  onChanged: (value) => setSheetState(() => draft = draft.copyWith(collectionsOnly: value)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('只看本季'),
                  subtitle: Text('${animeSeasonStart(DateTime.now()).year} 年 '
                      '${animeSeasonStart(DateTime.now()).month} 月之后发布的'),
                  value: draft.thisSeason,
                  onChanged: (value) => setSheetState(() => draft = draft.copyWith(thisSeason: value)),
                ),
                const SizedBox(height: 8),
                const Text('字幕组'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ChoiceChip(
                      label: const Text('全部'),
                      selected: draft.fansub.isEmpty,
                      onSelected: (_) => setSheetState(() => draft = draft.copyWith(fansub: '')),
                    ),
                    for (final name in fansubs)
                      ChoiceChip(
                        label: Text(name),
                        selected: draft.fansub == name,
                        onSelected: (_) => setSheetState(() => draft = draft.copyWith(fansub: name)),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    TextButton(
                      onPressed: () => setSheetState(() => draft = const GardenFilter()),
                      child: const Text('清除'),
                    ),
                    FilledButton(onPressed: () => Navigator.pop(ctx, draft), child: const Text('确定')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (applied != null && mounted) setState(() => _filter = applied);
  }

  Future<void> _open(GardenRelease release) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(release.title, style: Theme.of(ctx).textTheme.bodyMedium),
            ),
            if (release.magnet.isNotEmpty) ...<Widget>[
              ListTile(
                leading: const Icon(Icons.play_circle_outline),
                title: const Text('边下边播'),
                subtitle: const Text('在应用里用 BT 下载，下到哪里播到哪里；退出播放后删除缓存'),
                onTap: () => Navigator.pop(ctx, 'stream'),
              ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('用下载器打开'),
                subtitle: const Text('迅雷、PikPak、qBittorrent 等能处理磁力链接的应用'),
                onTap: () => Navigator.pop(ctx, 'magnet'),
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('复制磁力链接'),
                onTap: () => Navigator.pop(ctx, 'copy'),
              ),
            ],
            if (release.page.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.public),
                title: const Text('打开资源页面'),
                subtitle: const Text('在浏览器里看发布信息、字幕和评论'),
                onTap: () => Navigator.pop(ctx, 'page'),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    final bridge = ref.read(systemBridgeProvider);
    switch (action) {
      case 'stream':
        await widget.play.torrent(release.magnet, platform: '动漫花园', episodes: release.episodes);
      case 'magnet':
        if (!await bridge.openUrl(release.magnet)) {
          await Clipboard.setData(ClipboardData(text: release.magnet));
          if (mounted) showMessage(context, '没有能打开磁力链接的应用，已复制链接');
        }
      case 'copy':
        await Clipboard.setData(ClipboardData(text: release.magnet));
        if (mounted) showMessage(context, '已复制磁力链接');
      case 'page':
        if (!await bridge.openUrl(release.page) && mounted) showMessage(context, '无法打开浏览器');
    }
  }

  @override
  Widget build(BuildContext context) {
    const title = '动漫花园镜像';
    final args = (widget.query, _filter);
    final releases = ref.watch(_gardenProvider(args));
    final list = releases.value;
    if (list == null || releases.isLoading || (list.isEmpty && _filter.isEmpty)) {
      return _stateCard(Icons.cloud_download_outlined, title, releases, () => ref.invalidate(_gardenProvider(args)));
    }
    // 字幕组名单只从没按字幕组筛过的结果里记，选中一组后其他组仍然留在面板里可以直接换。
    if (_filter.fansub.isEmpty && list.isNotEmpty) _fansubs = gardenFansubs(list);
    final active = <String>[
      if (_filter.fansub.isNotEmpty) _filter.fansub,
      if (_filter.collectionsOnly) '只看合集',
      if (_filter.thisSeason) '只看本季',
    ];
    final filterButton = IconButton(
      tooltip: _filter.isEmpty ? '筛选' : '筛选（已生效）',
      icon: Icon(_filter.isEmpty ? Icons.filter_alt_outlined : Icons.filter_alt),
      onPressed: _editFilter,
    );
    if (list.isEmpty) {
      // 筛选后一条都没有：留着筛选按钮，否则只能退出页面才能改条件。
      return _SourceCard(
        icon: Icons.cloud_download_outlined,
        title: title,
        subtitle: '${active.join(' · ')}：没有资源，换个筛选试试',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            filterButton,
            TextButton(
              onPressed: () => setState(() => _filter = const GardenFilter()),
              child: const Text('清除筛选'),
            ),
          ],
        ),
      );
    }
    final episode = widget.episode.toDouble();
    final matching = <GardenRelease>[
      for (final release in list)
        if (release.episodes?.contains(episode) ?? false) release,
    ];
    final shown = _all ? list : matching;
    final visible = shown.take(_all ? 60 : 12).toList();
    return _SourceCard(
      icon: Icons.cloud_download_outlined,
      title: title,
      subtitle: _all
          ? '${list.length} 条资源${active.isEmpty ? '' : ' · ${active.join(' · ')}'}'
          : matching.isEmpty
          ? '${list.length} 条资源里没有标明第 ${widget.episode} 集的${active.isEmpty ? '' : ' · ${active.join(' · ')}'}'
          : '${matching.length} 条资源包含第 ${widget.episode} 集${active.isEmpty ? '' : ' · ${active.join(' · ')}'}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          filterButton,
          TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? '只看本集' : '看全部'),
          ),
        ],
      ),
      children: <Widget>[
        for (final release in visible)
          ListTile(
            dense: true,
            title: Text(release.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              <String>[
                if (release.episodes != null) release.episodes.toString(),
                if (release.fansub.isNotEmpty) release.fansub,
                ...release.tags,
                if (release.size > 0) formatSize(release.size),
                if (release.published != null) _date(release.published!),
              ].join(' · '),
            ),
            onTap: () => _open(release),
          ),
        if (shown.length > visible.length)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('还有 ${shown.length - visible.length} 条没显示，换个更准确的名字再搜'),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

String _date(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
