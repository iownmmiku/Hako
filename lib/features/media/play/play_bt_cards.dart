part of 'play_sources_page.dart';

// 蜜柑计划、RSS 和动漫花园镜像这几种 BT 资源卡片。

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
