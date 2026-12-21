import '../search/title_index.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/database/app_db.dart';
import '../../core/database/daos/library_dao.dart';
import '../../core/storage/settings.dart';
import '../comic/chapter_logic.dart';
import '../downloads/download_service.dart';
import '../media/airtime.dart';
import '../media/hub.dart';
import '../media/media_data.dart';
import '../media/text_reader.dart';
import '../shared/comic_cover.dart';
import '../shared/comic_tile.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../shared/media_kind.dart';
import '../sources/source_install.dart';
import '../updates/update_service.dart';
import 'collection_picker.dart';
import 'collections_page.dart';
import 'library_logic.dart';
import 'library_providers.dart';
import 'library_settings_sheet.dart';

/// 书架：按「全部 / 漫画 / 番剧 / 小说」分开。全部里是继续阅读和混排的收藏；
/// 漫画保留收藏夹页签、筛选排序、几种显示方式、多选操作、检查更新。
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> with TickerProviderStateMixin {
  final Set<String> _selected = <String>{};
  final TextEditingController _search = TextEditingController();
  bool _searching = false;
  TabController? _tabs;
  List<int?> _tabIds = const <int?>[];

  /// 当前类型，null 表示全部。
  MediaKind? _kind;

  /// 随机排序的种子，每次打开应用换一次。
  final int _seed = DateTime.now().millisecondsSinceEpoch;

  @override
  void dispose() {
    _tabs?.dispose();
    _search.dispose();
    super.dispose();
  }

  TabController _controllerFor(List<Collection?> tabs) {
    final ids = <int?>[for (final tab in tabs) tab?.id];
    final count = ids.length;
    if (_tabs == null || _tabIds.length != count || ids.indexed.any((pair) => pair.$2 != _tabIds[pair.$1])) {
      final old = _tabs;
      final previous = old == null ? -1 : ids.indexOf(_tabIds[old.index]);
      final index = previous < 0 ? (old?.index ?? 0).clamp(0, count - 1) : previous;
      _tabs = TabController(length: count, vsync: this, initialIndex: index);
      _tabIds = ids;
      WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    }
    return _tabs!;
  }

  Future<void> _refresh() async {
    final result = await ref.read(updateStatusProvider.notifier).check();
    if (!mounted || result == null) return;
    showMessage(
      context,
      result.newChapters > 0
          ? '发现 ${result.newChapters} 话新章节${result.errors.isEmpty ? '' : '，${result.errors.length} 部检查失败'}'
          : result.errors.isEmpty
          ? '没有新章节'
          : '${result.errors.length} 部检查失败，可在诊断页查看原因',
    );
  }

  Future<void> _continue(LibraryComic comic) async {
    final chapters = await ref.read(libraryDaoProvider).chapters(comic.id);
    final target = continueTarget(comic, chapters);
    if (!mounted) return;
    if (target == null) {
      context.push(AppRoutes.comic(comic.sourceId, comic.comicId));
      return;
    }
    context.push(AppRoutes.reader(comic.sourceId, comic.comicId, target.chapter.chapterId, page: target.page));
  }

  Future<void> _selectionAction(String action) async {
    final keys = _selected.toList();
    final dao = ref.read(libraryDaoProvider);
    switch (action) {
      case 'move':
        final collections = await dao.collections();
        if (!mounted) return;
        if (collections.isEmpty) {
          final id = await editCollection(context, dao, collections);
          if (id == null || !mounted) return;
          await dao.setComicCollections(keys, <int>{id});
          break;
        }
        final initial = keys.length == 1 ? await dao.collectionsOf(keys.single) : <int>{};
        if (!mounted) return;
        final picked = await pickCollections(context, collections, initial: initial);
        if (picked == null) return;
        await dao.setComicCollections(keys, picked);
      case 'read':
        for (final key in keys) {
          await dao.markComicRead(key, true);
        }
      case 'unread':
        for (final key in keys) {
          await dao.markComicRead(key, false);
        }
      case 'download':
        var count = 0;
        for (final key in keys) {
          final comic = await dao.comic(key);
          if (comic == null) continue;
          final chapters = (await dao.chapters(
            key,
          )).where((c) => c.readAt == null && c.downloadState == 'none').toList();
          count += chapters.length;
          await ref.read(downloadServiceProvider).enqueue(comic, chapters);
        }
        if (mounted) showMessage(context, '已加入 $count 话到下载队列');
      case 'update':
        await ref.read(updateStatusProvider.notifier).check(keys: keys);
      case 'remove':
        final ok = await confirm(
          context,
          title: '从书架移除 ${keys.length} 部漫画？',
          message: '阅读进度和下载的文件会保留。',
          action: '移除',
          destructive: true,
        );
        if (!ok) return;
        await dao.removeFromLibrary(keys);
    }
    if (mounted) setState(_selected.clear);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final library = ref.watch(libraryItemsProvider);
    final collections = ref.watch(collectionsProvider).value ?? const <Collection>[];
    final update = ref.watch(updateStatusProvider);
    final items = library.value ?? const <LibraryItem>[];
    final filter = LibraryFilter.of(settings);
    final comicMode = _kind == MediaKind.comic;
    final hasComics = _kind == null || comicMode;
    final showTabs = comicMode && settings.showCategoryTabs && collections.isNotEmpty;
    final hasUncategorized = items.any((item) => item.collectionIds.isEmpty);
    final tabs = <Collection?>[
      if (!showTabs || hasUncategorized || collections.isEmpty) null,
      if (showTabs) ...collections,
    ];
    final controller = showTabs ? _controllerFor(tabs) : null;
    final query = _searching ? _search.text : '';

    (LibrarySort, bool) sortOf(Collection? collection) {
      if (collection == null) return (settings.defaultLibrarySort, settings.defaultLibrarySortAscending);
      return (
        LibrarySort.values.asNameMap()[collection.sortType] ?? settings.defaultLibrarySort,
        collection.sortAscending,
      );
    }

    List<LibraryItem> viewOf(Collection? collection) {
      final (sort, ascending) = sortOf(collection);
      return libraryView(
        items,
        filter: filter,
        sort: sort,
        ascending: ascending,
        collectionId: collection?.id,
        allCollections: !showTabs,
        query: query,
        seed: _seed,
      );
    }

    final selecting = _selected.isNotEmpty;
    final bottom = _bottom(showTabs, controller, tabs, settings, viewOf);
    final appBar = selecting
        ? AppBar(
            leading: IconButton(onPressed: () => setState(_selected.clear), icon: const Icon(Icons.close)),
            title: Text('已选 ${_selected.length} 部'),
            actions: <Widget>[
              IconButton(
                tooltip: '全选',
                onPressed: () {
                  final current = showTabs ? tabs[controller!.index] : null;
                  setState(() => _selected.addAll(viewOf(current).map((item) => item.comic.id)));
                },
                icon: const Icon(Icons.select_all),
              ),
              IconButton(
                tooltip: '移到收藏夹',
                onPressed: () => _selectionAction('move'),
                icon: const Icon(Icons.drive_file_move_outline),
              ),
              PopupMenuButton<String>(
                onSelected: _selectionAction,
                itemBuilder: (context) => const <PopupMenuEntry<String>>[
                  PopupMenuItem(value: 'read', child: Text('标记为已读')),
                  PopupMenuItem(value: 'unread', child: Text('标记为未读')),
                  PopupMenuItem(value: 'download', child: Text('下载未读章节')),
                  PopupMenuItem(value: 'update', child: Text('检查更新')),
                  PopupMenuItem(value: 'remove', child: Text('移出书架')),
                ],
              ),
            ],
            bottom: bottom,
          )
        : AppBar(
            toolbarHeight: 64,
            title: _searching
                ? TextField(
                    controller: _search,
                    autofocus: true,
                    decoration: const InputDecoration(hintText: '搜索书架', border: InputBorder.none),
                    onChanged: (_) => setState(() {}),
                  )
                : Text('书架', style: AppTheme.pageTitle(context)),
            actions: <Widget>[
              IconButton(
                tooltip: _searching ? '关闭搜索' : '搜索书架',
                onPressed: () => setState(() {
                  _searching = !_searching;
                  _search.clear();
                }),
                icon: Icon(_searching ? Icons.close : Icons.search),
              ),
              if (hasComics)
                IconButton(
                  tooltip: '筛选与显示',
                  onPressed: () => showLibrarySettings(context, collection: showTabs ? tabs[controller!.index] : null),
                  icon: Icon(Icons.tune, color: filter.isActive ? Theme.of(context).colorScheme.primary : null),
                ),
              if (comicMode && !_searching)
                IconButton(
                  tooltip: '管理收藏夹',
                  onPressed: () => openCollections(context),
                  icon: const Icon(Icons.folder_outlined),
                ),
              if (hasComics)
                IconButton(
                  tooltip: '检查更新',
                  onPressed: update.running ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
            ],
            bottom: bottom,
          );

    final Widget body = switch (_kind) {
      MediaKind.anime => AnimeShelf(query: query),
      MediaKind.novel => TextShelf(query: query),
      MediaKind.comic => RefreshIndicator(
        onRefresh: _refresh,
        child: _comicBody(library, items, tabs, showTabs, controller, settings, filter, viewOf),
      ),
      null => RefreshIndicator(
        onRefresh: _refresh,
        child: library.isLoading && items.isEmpty
            ? const LoadingView()
            : library.hasError
            ? ErrorView(error: library.error!)
            : _Overview(
                comics: viewOf(null),
                settings: settings,
                query: query,
                selected: _selected,
                onOpen: _open,
                onSelect: _toggle,
                onResume: _continue,
              ),
      ),
    };

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: appBar,
        body: Column(
          children: <Widget>[
            if (update.running && hasComics)
              Column(
                children: <Widget>[
                  LinearProgressIndicator(value: update.total == 0 ? null : update.done / update.total),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Text(
                      '正在检查更新 ${update.done}/${update.total}${update.current == null ? '' : '：${update.current}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            Expanded(
              child: MediaQuery.sizeOf(context).width >= 940 && _kind == null && !selecting
                  ? Row(
                      children: [
                        Expanded(child: body),
                        const VerticalDivider(width: 1),
                        const SizedBox(width: 300, child: NovelHistory()),
                      ],
                    )
                  : body,
            ),
          ],
        ),
      ),
    );
  }

  /// 标题栏下方：类型切换，漫画下再加收藏夹页签。
  PreferredSizeWidget _bottom(
    bool showTabs,
    TabController? controller,
    List<Collection?> tabs,
    AppSettings settings,
    List<LibraryItem> Function(Collection?) viewOf,
  ) {
    final kinds = <MediaKind?>[null, ...MediaKind.values];
    return PreferredSize(
      preferredSize: Size.fromHeight(52 + (showTabs ? 46 : 0)),
      child: Column(
        children: <Widget>[
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              children: <Widget>[
                for (final kind in kinds)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(kind?.label ?? '全部'),
                      selected: _kind == kind,
                      onSelected: (_) => setState(() {
                        _kind = kind;
                        _selected.clear();
                      }),
                    ),
                  ),
              ],
            ),
          ),
          if (showTabs)
            SizedBox(
              height: 46,
              child: TabBar(
                controller: controller,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: <Widget>[
                  for (final collection in tabs)
                    Tab(
                      text: settings.showCategoryItemCount
                          ? '${collection?.name ?? '默认'} (${viewOf(collection).length})'
                          : collection?.name ?? '默认',
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _comicBody(
    AsyncValue<List<LibraryItem>> library,
    List<LibraryItem> items,
    List<Collection?> tabs,
    bool showTabs,
    TabController? controller,
    AppSettings settings,
    LibraryFilter filter,
    List<LibraryItem> Function(Collection?) viewOf,
  ) {
    if (library.isLoading && items.isEmpty) return const LoadingView();
    if (library.hasError) return ErrorView(error: library.error!);
    if (items.isEmpty) {
      return ListView(
        children: <Widget>[
          const SizedBox(height: 96),
          EmptyState(
            icon: Icons.collections_bookmark_outlined,
            title: '书架上还没有漫画',
            message: '在漫画详情页点「加入书架」，收藏的漫画会出现在这里。',
            action: FilledButton(onPressed: () => context.go(AppRoutes.explore), child: const Text('去发现')),
          ),
        ],
      );
    }
    if (showTabs) {
      return TabBarView(
        controller: controller,
        children: <Widget>[for (final collection in tabs) _grid(viewOf(collection), settings, filter)],
      );
    }
    return _grid(viewOf(null), settings, filter);
  }

  Widget _grid(List<LibraryItem> items, AppSettings settings, LibraryFilter filter) {
    if (items.isEmpty) {
      return ListView(
        children: <Widget>[
          const SizedBox(height: 120),
          EmptyState(
            icon: Icons.filter_alt_off_outlined,
            title: filter.isActive || _searching ? '没有符合条件的漫画' : '这个收藏夹是空的',
          ),
        ],
      );
    }
    final mode = settings.libraryDisplayMode;
    if (mode == LibraryDisplayMode.list) {
      return ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length,
        itemBuilder: (context, index) => _listTile(items[index], settings),
      );
    }
    final style = switch (mode) {
      LibraryDisplayMode.compactGrid => ComicTileStyle.compact,
      LibraryDisplayMode.coverOnlyGrid => ComicTileStyle.coverOnly,
      _ => ComicTileStyle.comfortable,
    };
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(11, 8, 11, 24),
      gridDelegate: gridDelegateFor(context, settings, style),
      itemCount: items.length,
      itemBuilder: (context, index) => _gridTile(items[index], settings, style),
    );
  }

  void _toggle(String key) {
    HapticFeedback.selectionClick();
    setState(() => _selected.contains(key) ? _selected.remove(key) : _selected.add(key));
  }

  void _open(LibraryComic comic) {
    if (_selected.isNotEmpty) {
      _toggle(comic.id);
    } else {
      context.push(AppRoutes.comic(comic.sourceId, comic.comicId));
    }
  }

  Widget _gridTile(LibraryItem item, AppSettings settings, ComicTileStyle style) {
    final comic = item.comic;
    return ComicTile(
      cover: ComicCover(sourceId: comic.sourceId, url: comic.cover, nsfw: comic.isNsfw, placeholderTitle: comic.title),
      title: comic.title,
      subtitle: comicSubtitle(comic),
      style: style,
      badges: comicBadges(comic, settings),
      selected: _selected.contains(comic.id),
      onTap: () => _open(comic),
      onLongPress: () => _toggle(comic.id),
      trailingAction: settings.showContinueReadingButton && comic.unreadCount > 0 && _selected.isEmpty
          ? IconButton.filledTonal(
              visualDensity: VisualDensity.compact,
              tooltip: '继续阅读',
              onPressed: () => _continue(comic),
              icon: const Icon(Icons.play_arrow, size: 18),
            )
          : null,
    );
  }

  Widget _listTile(LibraryItem item, AppSettings settings) {
    final comic = item.comic;
    final badges = comicBadges(comic, settings);
    final tile = ListTile(
      selected: _selected.contains(comic.id),
      leading: SizedBox(
        width: 44,
        height: 62,
        child: ComicCover(
          sourceId: comic.sourceId,
          url: comic.cover,
          nsfw: comic.isNsfw,
          borderRadius: 4,
          targetWidth: 120,
          placeholderTitle: comic.title,
        ),
      ),
      title: Text(comic.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        <String>[
          ?comic.author,
          if (comic.lastReadChapterName case final name?) '读到 $name',
          ...badges.map((b) => b.primary ? '未读 ${b.text}' : b.text),
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: settings.showContinueReadingButton && comic.unreadCount > 0 && _selected.isEmpty
          ? IconButton(tooltip: '继续阅读', onPressed: () => _continue(comic), icon: const Icon(Icons.play_arrow))
          : null,
      onTap: () => _open(comic),
      onLongPress: () => _toggle(comic.id),
    );
    // 电脑上用鼠标右键代替长按。
    return GestureDetector(onSecondaryTap: () => _toggle(comic.id), child: tile);
  }
}

/// 书架网格的列数：跟随设置，0 表示按屏幕宽度自动排。
SliverGridDelegate gridDelegateFor(BuildContext context, AppSettings settings, ComicTileStyle style) {
  final orientation = MediaQuery.orientationOf(context);
  final columns = orientation == Orientation.portrait ? settings.portraitColumns : settings.landscapeColumns;
  return columns > 0
      ? SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          childAspectRatio: ComicTile.childAspectRatio(style),
        )
      : SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 140,
          childAspectRatio: ComicTile.childAspectRatio(style),
        );
}

List<TileBadge> comicBadges(LibraryComic comic, AppSettings settings) => <TileBadge>[
  if (settings.downloadBadge && comic.downloadedCount > 0) TileBadge('${comic.downloadedCount}'),
  if (settings.unreadBadge && comic.unreadCount > 0) TileBadge('${comic.unreadCount}', primary: true),
  if (settings.languageBadge && comic.language != null) TileBadge(comic.language!.toUpperCase()),
];

/// 封面下的一行说明：有未读写未读数，否则写读到哪里。
String? comicSubtitle(LibraryComic comic) {
  if (comic.unreadCount > 0) return '${comic.unreadCount} 话未读';
  if (comic.lastReadChapterName case final name?) return '读到 $name';
  return comic.author;
}

/// 书架「全部」：继续阅读的一排卡片，下面是漫画、番剧、小说混排的收藏。
class _Overview extends ConsumerWidget {
  const _Overview({
    required this.comics,
    required this.settings,
    required this.query,
    required this.selected,
    required this.onOpen,
    required this.onSelect,
    required this.onResume,
  });

  final List<LibraryItem> comics;
  final AppSettings settings;
  final String query;
  final Set<String> selected;
  final ValueChanged<LibraryComic> onOpen;
  final ValueChanged<String> onSelect;
  final ValueChanged<LibraryComic> onResume;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = query.toLowerCase();
    bool match(String title) => matchesTitle(title, q);
    final watch = ref.watch(watchListProvider).value ?? const <Map<String, dynamic>>[];
    final local = ref.watch(textShelfProvider).value ?? const <String, String>{};
    final saved = ref.watch(savedBooksProvider).value ?? const <String, String>{};
    final anime = <Map<String, dynamic>>[
      for (final row in watch)
        if (row['follow'] == true && match('${row['title']}')) row,
    ];
    final novels = <NovelEntry>[
      for (final entry in local.entries)
        if (match(entry.value)) (id: entry.key, name: entry.value, url: null),
      for (final entry in saved.entries)
        if (entry.key.startsWith('https://') && feedFor(entry.key) != null && match(entry.value))
          (id: entry.key, name: entry.value, url: entry.key),
    ];
    final now = DateTime.now();
    final air = ref.watch(airtimeProvider).value ?? AirTable.empty;
    final tiles = <Widget Function()>[
      for (final item in comics)
        () => ComicTile(
          cover: ComicCover(
            sourceId: item.comic.sourceId,
            url: item.comic.cover,
            nsfw: item.comic.isNsfw,
            placeholderTitle: item.comic.title,
          ),
          title: item.comic.title,
          subtitle: comicSubtitle(item.comic),
          kind: MediaKind.comic,
          badges: <TileBadge>[
            if (settings.unreadBadge && item.comic.unreadCount > 0)
              TileBadge('${item.comic.unreadCount}', primary: true),
          ],
          selected: selected.contains(item.comic.id),
          onTap: () => onOpen(item.comic),
          onLongPress: () => onSelect(item.comic.id),
        ),
      for (final row in anime)
        () => ComicTile(
          cover: BangumiCover(id: row['id'], title: row['title']),
          title: row['title'],
          subtitle: followNote(air.items[row['id']], row['progress'], now),
          kind: MediaKind.anime,
          badges: <TileBadge>[
            if (settings.unreadBadge && hasNewEpisode(air.items[row['id']], row['time'], now))
              const TileBadge('新', primary: true),
          ],
          onTap: () => openAnime(context, row['id'], row['title']),
        ),
      for (final novel in novels)
        () => ComicTile(
          cover: TitleCover(title: novel.name),
          title: novel.name,
          subtitle: novel.url == null ? '本地导入' : feedFor(novel.url!)!.label,
          kind: MediaKind.novel,
          onTap: () => novel.url == null
              ? openNovel(context, novel)
              : readOnline(context, ref, (name: novel.name, url: novel.url!)),
        ),
    ];
    final continueRow = query.isEmpty ? _ContinueRow(comics: comics, onResume: onResume) : null;
    if (tiles.isEmpty && query.isEmpty) {
      return ListView(
        children: <Widget>[
          const SizedBox(height: 96),
          EmptyState(
            icon: Icons.collections_bookmark_outlined,
            title: '书架还是空的',
            message: '在详情页点「加入书架」、追番或收藏小说，都会出现在这里。',
            action: FilledButton(onPressed: () => context.go(AppRoutes.explore), child: const Text('去发现')),
          ),
        ],
      );
    }
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        if (continueRow != null) SliverToBoxAdapter(child: continueRow),
        SliverToBoxAdapter(
          child: SectionHeader(title: '收藏', note: '· ${tiles.length} 部'),
        ),
        if (tiles.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: 48),
              child: EmptyState(icon: Icons.filter_alt_off_outlined, title: '没有符合条件的作品'),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(11, 0, 11, 24),
            sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate((_, i) => tiles[i](), childCount: tiles.length),
              gridDelegate: gridDelegateFor(context, settings, ComicTileStyle.comfortable),
            ),
          ),
      ],
    );
  }
}

/// 「继续」：最近读过、看过的作品，点一下接着看。
class _ContinueRow extends ConsumerWidget {
  const _ContinueRow({required this.comics, required this.onResume});

  final List<LibraryItem> comics;
  final ValueChanged<LibraryComic> onResume;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final watch = ref.watch(watchListProvider).value ?? const <Map<String, dynamic>>[];
    final novels = ref.watch(novelRecentProvider).value ?? const <NovelRecent>[];
    final cards = <({DateTime time, _ContinueCard card})>[
      for (final item in comics)
        if (item.comic.lastReadAt case final time?)
          (
            time: time,
            card: _ContinueCard(
              kind: MediaKind.comic,
              title: item.comic.title,
              detail: '读到 ${item.comic.lastReadChapterName ?? '上次的位置'}',
              extra: item.comic.unreadCount > 0 ? '还有 ${item.comic.unreadCount} 话未读' : '已读完',
              progress: item.comic.totalCount > 0
                  ? (item.comic.totalCount - item.comic.unreadCount) / item.comic.totalCount
                  : null,
              cover: ComicCover(
                sourceId: item.comic.sourceId,
                url: item.comic.cover,
                nsfw: item.comic.isNsfw,
                placeholderTitle: item.comic.title,
                targetWidth: 180,
              ),
              onTap: () => onResume(item.comic),
            ),
          ),
      for (final row in watch.take(6))
        if (row['time'] case final int time)
          (
            time: DateTime.fromMillisecondsSinceEpoch(time),
            card: _ContinueCard(
              kind: MediaKind.anime,
              title: row['title'],
              detail: row['progress'] == null ? '还没开始看' : '看到第 ${row['progress']} 集',
              cover: BangumiCover(id: row['id'], title: row['title'], targetWidth: 180),
              onTap: () => openAnime(context, row['id'], row['title']),
            ),
          ),
      for (final novel in novels.take(6))
        (
          time: novel.time,
          card: _ContinueCard(
            kind: MediaKind.novel,
            title: novel.entry.name,
            detail: '读到第 ${novel.chapter} 章',
            extra: novel.total == null ? null : '共 ${novel.total} 章',
            progress: novel.total == null || novel.total == 0 ? null : novel.chapter / novel.total!,
            cover: TitleCover(title: novel.entry.name),
            onTap: () => openNovel(context, novel.entry),
          ),
        ),
    ]..sort((a, b) => b.time.compareTo(a.time));
    if (cards.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SectionHeader(title: '继续'),
        SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: cards.length.clamp(0, 8),
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => cards[i].card,
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({
    required this.kind,
    required this.title,
    required this.detail,
    required this.cover,
    required this.onTap,
    this.extra,
    this.progress,
  });

  final MediaKind kind;
  final String title, detail;

  /// 第二行补充，例如还剩几话、共几章。
  final String? extra;
  final Widget cover;
  final VoidCallback onTap;

  /// 0 到 1；不知道总数时为 null，不画进度条。
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 252,
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: <Widget>[
                SizedBox(width: 60, height: 84, child: cover),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          KindTag(kind),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      for (final line in <String>[detail, ?extra])
                        Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, height: 1.45, color: scheme.onSurfaceVariant),
                        ),
                      const Spacer(),
                      if (progress case final value?)
                        LinearProgressIndicator(
                          value: value.clamp(0, 1),
                          minHeight: 4,
                          borderRadius: BorderRadius.circular(2),
                          color: kind.color,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
