part of 'comic_page.dart';

// 详情页上半部分：头图、操作按钮、简介和跨源搜索。

class _Header extends StatelessWidget {
  const _Header({
    required this.sourceId,
    required this.sourceName,
    required this.kind,
    required this.title,
    required this.cover,
    required this.author,
    required this.status,
    required this.score,
    required this.rank,
    required this.nsfw,
    required this.tags,
    required this.onTag,
  });

  final String sourceId, sourceName;
  final MediaKind kind;
  final String title;
  final String? cover;
  final String? author;
  final String? status;
  final double? score;
  final int? rank;
  final bool nsfw;
  final List<String> tags;
  final ValueChanged<String> onTag;

  static const Color _muted = Color(0xFFD6D8E4);

  @override
  Widget build(BuildContext context) {
    final statusText = switch (status) {
      'ongoing' => '连载中',
      'completed' => '已完结',
      'hiatus' => '休刊',
      'cancelled' => '已腰斩',
      null || 'unknown' => null,
      final other => other,
    };
    final meta = <String>[
      if (author case final a? when a.isNotEmpty) a,
      ?statusText,
      sourceName,
    ].join(' · ');
    // 底部多留出操作卡压进来的高度，封面下沿不被卡片挡住。
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 46),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
            ),
            child: SizedBox(
              width: 104,
              height: 150,
              child: ComicCover(
                sourceId: sourceId,
                url: cover,
                nsfw: nsfw,
                targetWidth: 360,
                borderRadius: 10,
                placeholderTitle: title,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                KindTag(kind, fontSize: 11),
                const SizedBox(height: 6),
                SelectableText(
                  title,
                  style: const TextStyle(fontSize: 21, height: 1.3, fontWeight: FontWeight.w700, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  meta,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: _muted),
                ),
                if (tags.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  // 标签看起来是小胶囊，点按区域撑到 44 高，行距由点按区域留出。
                  Wrap(
                    spacing: 6,
                    children: <Widget>[
                      for (final tag in tags)
                        Semantics(
                          button: true,
                          label: '搜索标签 $tag',
                          excludeSemantics: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => onTag(tag),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: Center(
                                widthFactor: 1,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                                  ),
                                  child: Text(tag, style: const TextStyle(fontSize: 12, color: Colors.white)),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (score != null || rank != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: <Widget>[
                      if (score case final s?)
                        Text(
                          s.toStringAsFixed(1),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                      const SizedBox(width: 6),
                      Text(
                        <String>[
                          sourceId == 'bangumi' ? 'Bangumi 评分' : '评分',
                          if (rank case final r?) '排名 #$r',
                        ].join(' · '),
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 头图下方浮起的一张卡片：书架、追踪、下载、换源。
class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.favorite,
    required this.onFavorite,
    required this.onTrack,
    required this.download,
    required this.onSwitch,
    required this.switchLabel,
  });

  final bool favorite;
  final VoidCallback? onFavorite;
  final VoidCallback onTrack;

  /// 能下载时是一个带菜单的按钮。
  final Widget? download;
  final VoidCallback? onSwitch;
  final String switchLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: _Action(
                icon: favorite ? Icons.favorite : Icons.favorite_border,
                label: favorite ? '在书架' : '加入书架',
                active: favorite,
                onTap: onFavorite,
              ),
            ),
            Expanded(child: _Action(icon: Icons.sync, label: '追踪', onTap: onTrack)),
            if (download != null) Expanded(child: download!),
            if (onSwitch != null)
              Expanded(child: _Action(icon: Icons.swap_horiz, label: switchLabel, onTap: onSwitch)),
          ],
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, this.onTap, this.active = false});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = active ? scheme.primary : scheme.onSurface;
    final content = SizedBox(
      height: 56,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, color: color),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: color, fontSize: 12)),
        ],
      ),
    );
    // 下载按钮外面已经有菜单按钮处理点击。
    if (onTap == null) return content;
    return InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap, child: content);
  }
}

class _About extends StatefulWidget {
  const _About({
    required this.description,
    required this.tags,
    required this.info,
    required this.altTitles,
    required this.onTag,
  });

  final String? description;
  final Map<String, List<String>> tags;
  final List<SourceInfoItem> info;
  final List<String> altTitles;
  final ValueChanged<String> onTag;

  @override
  State<_About> createState() => _AboutState();
}

class _AboutState extends State<_About> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final description = widget.description?.trim();
    final hasMore = widget.info.isNotEmpty || widget.altTitles.isNotEmpty || widget.tags.values.any((t) => t.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (description != null && description.isNotEmpty)
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  description,
                  maxLines: _expanded ? null : 3,
                  overflow: _expanded ? null : TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.6, color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          // 头图里只放了前几个标签，完整的分组标签收在「更多资料」里。
          if (_expanded)
          for (final entry in widget.tags.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  if (entry.key.isNotEmpty) Text('${entry.key}：', style: theme.textTheme.labelMedium),
                  for (final tag in entry.value)
                    ActionChip(
                      label: Text(tag),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => widget.onTag(tag),
                    ),
                ],
              ),
            ),
          if (hasMore)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                // 左边不留内边距，图标和上面的简介对齐。
                style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 12), minimumSize: const Size(0, 44)),
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                label: Text(_expanded ? '收起资料' : '更多资料'),
              ),
            ),
          if (_expanded && hasMore) ...<Widget>[
            if (widget.altTitles.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: SelectableText('别名：${widget.altTitles.join(' / ')}', style: theme.textTheme.bodySmall),
              ),
            for (final item in widget.info)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(width: 88, child: Text(item.key, style: theme.textTheme.labelMedium)),
                    Expanded(child: SelectableText(item.value, style: theme.textTheme.bodySmall)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// 目录型源（例如 Bangumi）的条目：去能阅读的源里找同名作品。
class _CrossSearchCard extends StatelessWidget {
  const _CrossSearchCard({required this.details});

  final SourceComicDetails details;

  @override
  Widget build(BuildContext context) {
    final names = <String>{
      if (details.extra['crossSearch'] case final List<Object?> list)
        for (final name in list)
          if (name is String && name.isNotEmpty) name,
      details.title,
      ...details.altTitles.take(2),
    };
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('这个源只提供作品资料', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            const Text('可以用下面的名字去能阅读的内容源里查找，也可以把它绑定为追踪条目。'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                for (final name in names)
                  ActionChip(
                    avatar: const Icon(Icons.travel_explore, size: 18),
                    label: Text(name),
                    onPressed: () => context.push(AppRoutes.search(query: name, readableOnly: true)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
