part of 'play_sources_page.dart';

// 网页源和 Jellyfin / Emby 服务器的播放源卡片。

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
