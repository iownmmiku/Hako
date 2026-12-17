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

part 'play_web_cards.dart';
part 'play_bt_cards.dart';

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
final _gardenProvider = FutureProvider.autoDispose.family<List<GardenRelease>, (String, GardenFilter)>((
  ref,
  args,
) async {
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
                  for (final name in choices) ActionChip(label: Text(name), onPressed: () => Navigator.pop(ctx, name)),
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
                trailing: _EpisodeStepper(value: _episode, onChanged: (value) => setState(() => _episode = value)),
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

  Future<void> web(WebSource source, WebEpisode episode, List<WebChannel> channels) async {
    final number = _whole(episode.number);
    await _open(
      source.name,
      () => ref
          .read(systemBridgeProvider)
          .openMedia(
            episode.url,
            'sniff',
            alternatives: {
              if (number != null)
                for (final (i, channel) in channels.indexed)
                  for (final e in channel.episodes)
                    if (e.number == number) '线路 ${i + 1} · ${channel.name}': e.url,
            },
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
