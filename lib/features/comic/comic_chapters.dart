part of 'comic_page.dart';

// 详情页的章节列表：表头、筛选排序面板和章节行。

class _ChapterHeader extends StatelessWidget {
  const _ChapterHeader({
    required this.count,
    required this.unread,
    required this.shown,
    required this.filter,
    required this.languages,
    required this.scanlators,
    required this.onChanged,
  });

  final int count;
  final int unread;
  final int shown;
  final ChapterFilter filter;
  final Set<String> languages;
  final Set<String> scanlators;
  final ValueChanged<ChapterFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 4, 0),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              <String>[
                '共 $count 话',
                if (unread > 0 && unread < count) '$unread 话未读',
                if (filter.isFiltering) '显示 $shown 话',
              ].join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          IconButton(
            tooltip: filter.descending ? '倒序' : '正序',
            onPressed: () => onChanged(filter.copyWith(descending: !filter.descending)),
            icon: Icon(filter.descending ? Icons.arrow_downward : Icons.arrow_upward),
          ),
          IconButton(
            tooltip: '筛选',
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              useRootNavigator: true,
              showDragHandle: true,
              builder: (context) => _ChapterFilterSheet(
                filter: filter,
                languages: languages,
                scanlators: scanlators,
                onChanged: onChanged,
              ),
            ),
            icon: Icon(Icons.filter_list, color: filter.isFiltering ? theme.colorScheme.primary : null),
          ),
        ],
      ),
    );
  }
}

class _ChapterFilterSheet extends StatefulWidget {
  const _ChapterFilterSheet({
    required this.filter,
    required this.languages,
    required this.scanlators,
    required this.onChanged,
  });

  final ChapterFilter filter;
  final Set<String> languages;
  final Set<String> scanlators;
  final ValueChanged<ChapterFilter> onChanged;

  @override
  State<_ChapterFilterSheet> createState() => _ChapterFilterSheetState();
}

class _ChapterFilterSheetState extends State<_ChapterFilterSheet> {
  late ChapterFilter _filter = widget.filter;

  void _set(ChapterFilter filter) {
    setState(() => _filter = filter);
    widget.onChanged(filter);
  }

  Widget _choices(String title, Set<String> values, String? current, ValueChanged<String?> onPick) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(title),
          ChoiceChip(label: const Text('全部'), selected: current == null, onSelected: (_) => onPick(null)),
          for (final value in values)
            ChoiceChip(label: Text(value), selected: current == value, onSelected: (_) => onPick(value)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CheckboxListTile(
              title: const Text('只看未读'),
              value: _filter.unreadOnly,
              onChanged: (value) => _set(_filter.copyWith(unreadOnly: value)),
            ),
            CheckboxListTile(
              title: const Text('只看已下载'),
              value: _filter.downloadedOnly,
              onChanged: (value) => _set(_filter.copyWith(downloadedOnly: value)),
            ),
            CheckboxListTile(
              title: const Text('只看书签'),
              value: _filter.bookmarkedOnly,
              onChanged: (value) => _set(_filter.copyWith(bookmarkedOnly: value)),
            ),
            if (widget.languages.length > 1)
              _choices('语言', widget.languages, _filter.language, (v) => _set(_filter.copyWith(language: () => v))),
            if (widget.scanlators.length > 1)
              _choices('汉化组', widget.scanlators, _filter.scanlator, (v) => _set(_filter.copyWith(scanlator: () => v))),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _ChapterTile extends StatelessWidget {
  const _ChapterTile({
    required this.chapter,
    required this.current,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final Chapter chapter;

  /// 继续阅读会打开的那一话。
  final bool current;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final read = chapter.readAt != null;
    final date = chapter.publishedAt?.toLocal();
    final subtitle = <String>[
      if (date != null) '${date.year}-${_two(date.month)}-${_two(date.day)}',
      ?chapter.scanlator,
      ?chapter.language,
      if (!read && chapter.lastPageRead > 0 && !current) '读到第 ${chapter.lastPageRead + 1} 页',
    ];
    final tile = ListTile(
      contentPadding: const EdgeInsets.only(left: 20, right: 16),
      selected: selected,
      selectedTileColor: scheme.secondaryContainer,
      leading: chapter.bookmarked ? Icon(Icons.bookmark, color: scheme.primary) : null,
      title: Row(
        children: <Widget>[
          Flexible(
            child: Text(
              chapter.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: read ? scheme.onSurfaceVariant : scheme.onSurface,
                fontWeight: read ? FontWeight.w400 : FontWeight.w500,
              ),
            ),
          ),
          if (current) ...<Widget>[
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: BoxDecoration(color: scheme.onSurface, borderRadius: BorderRadius.circular(4)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                child: Text(
                  chapter.lastPageRead > 0 ? '读到这里 · 第 ${chapter.lastPageRead + 1} 页' : '读到这里',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: scheme.surface),
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: subtitle.isEmpty
          ? null
          : Text(subtitle.join(' · '), style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      trailing: switch (chapter.downloadState) {
        'downloaded' => Icon(Icons.download_done, color: scheme.primary),
        'queued' ||
        'downloading' => const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        'error' => Icon(Icons.error_outline, color: scheme.error),
        _ when officialChapterUrl(chapter) != null => Tooltip(
          message: '到官网看',
          child: Icon(Icons.open_in_new, size: 18, color: scheme.onSurfaceVariant),
        ),
        _ => null,
      },
      onTap: onTap,
      onLongPress: onLongPress,
    );
    // 电脑上用鼠标右键代替长按。
    return GestureDetector(onSecondaryTap: onLongPress, child: tile);
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}
