import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/database/daos/library_dao.dart';
import '../../source/api/models.dart';
import '../../source/loader/manifest.dart';
import '../../source/providers.dart';
import '../library/library_providers.dart';
import '../media/media_discovery.dart';
import '../shared/error_view.dart';
import '../shared/empty_state.dart';
import '../shared/media_kind.dart';
import '../shared/paged_comic_grid.dart';

/// 打开一部漫画的详情。[comic] 用来在详情加载完之前先显示封面和标题。
void openComic(BuildContext context, String sourceId, SourceComic comic) {
  context.push(AppRoutes.comic(sourceId, comic.id), extra: comic);
}

/// 发现：先选漫画、番剧、小说，漫画下再选内容源。没点开过的分区不加载。
class ExplorePage extends ConsumerStatefulWidget {
  const ExplorePage({super.key});

  @override
  ConsumerState<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends ConsumerState<ExplorePage> {
  static const _kinds = <MediaKind>[MediaKind.comic, MediaKind.anime, MediaKind.novel];
  int _kind = 0;
  final Set<int> _visited = <int>{0};
  String? _sourceId;

  Widget _comics() {
    final sources = ref.watch(enabledSourcesProvider);
    return sources.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(error: error, onRetry: () => ref.invalidate(installedSourcesProvider)),
      data: (list) {
        if (list.isEmpty) {
          return EmptyState(
            icon: Icons.extension_outlined,
            title: '还没有启用的漫画源',
            message: '添加或启用内容源后，就能在这里浏览漫画。',
            action: FilledButton(onPressed: () => context.push(AppRoutes.sources), child: const Text('管理内容源')),
          );
        }
        final manifest = list.where((m) => m.id == _sourceId).firstOrNull ?? list.first;
        return SourceHomeView(
          key: ValueKey<String>(manifest.id),
          manifest: manifest,
          leading: PopupMenuButton<String>(
            tooltip: '切换内容源',
            onSelected: (id) => id == '' ? context.push(AppRoutes.sources) : setState(() => _sourceId = id),
            itemBuilder: (context) => <PopupMenuEntry<String>>[
              for (final m in list) CheckedPopupMenuItem(value: m.id, checked: m.id == manifest.id, child: Text(m.name)),
              const PopupMenuDivider(),
              const PopupMenuItem(value: '', child: Text('管理内容源')),
            ],
            child: IgnorePointer(
              child: Chip(
                avatar: const Icon(Icons.extension_outlined),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[Text(manifest.name), const Icon(Icons.arrow_drop_down, size: 20)],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Text('发现', style: AppTheme.pageTitle(context)),
        actions: <Widget>[
          IconButton(tooltip: '搜索', onPressed: () => context.push(AppRoutes.search()), icon: const Icon(Icons.search)),
          IconButton(
            tooltip: '内容源',
            onPressed: () => context.push(AppRoutes.sources),
            icon: const Icon(Icons.extension_outlined),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: KindSwitch(
              labels: <String>[for (final kind in _kinds) kind.label],
              selected: _kind,
              onChanged: (i) => setState(() {
                _kind = i;
                _visited.add(i);
              }),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _kind,
              children: <Widget>[
                _visited.contains(0) ? _comics() : const SizedBox.shrink(),
                _visited.contains(1) ? const MediaDiscovery(anime: true) : const SizedBox.shrink(),
                _visited.contains(2) ? const MediaDiscovery(anime: false) : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
/// 一个源的首页：探索页切换 + 分类、排行、搜索入口 + 封面网格。
class SourceHomeView extends ConsumerStatefulWidget {
  const SourceHomeView({super.key, required this.manifest, this.leading});

  final SourceManifest manifest;

  /// 放在探索页标签前面的控件，发现页用它切换内容源。
  final Widget? leading;

  @override
  ConsumerState<SourceHomeView> createState() => _SourceHomeViewState();
}

class _SourceHomeViewState extends ConsumerState<SourceHomeView> with AutomaticKeepAliveClientMixin {
  int _part = 0;

  @override
  bool get wantKeepAlive => true;

  String get _id => widget.manifest.id;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final spec = ref.watch(sourceSpecProvider(_id));
    return spec.when(
      loading: () => const LoadingView(),
      error: (error, _) =>
          ErrorView(error: error, sourceId: _id, onRetry: () => ref.invalidate(mangaSourceProvider(_id))),
      data: (spec) {
        final parts = spec.explore;
        final index = _part.clamp(0, parts.isEmpty ? 0 : parts.length - 1);
        final chips = <Widget>[
          ?widget.leading,
          for (final (i, part) in parts.indexed)
            ChoiceChip(label: Text(part.title), selected: i == index, onSelected: (_) => setState(() => _part = i)),
          if (spec.hasCategories)
            ActionChip(
              avatar: const Icon(Icons.category_outlined, size: 18),
              label: const Text('分类'),
              onPressed: () => context.push(AppRoutes.category(_id)),
            ),
          if (spec.hasCategoryRanking)
            ActionChip(
              avatar: const Icon(Icons.leaderboard_outlined, size: 18),
              label: const Text('排行'),
              onPressed: () => context.push(AppRoutes.ranking(_id)),
            ),
          if (spec.canSearch)
            ActionChip(
              avatar: const Icon(Icons.search, size: 18),
              label: const Text('搜索'),
              onPressed: () => context.push(AppRoutes.search(sourceId: _id)),
            ),
        ];
        final favorites = ref.watch(favoriteKeysProvider);
        return Column(
          children: <Widget>[
            SizedBox(
              height: 52,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                scrollDirection: Axis.horizontal,
                itemCount: chips.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, index) => chips[index],
              ),
            ),
            Expanded(
              child: parts.isEmpty
                  ? const EmptyState(icon: Icons.explore_off_outlined, title: '这个源没有探索页', message: '可以试试搜索。')
                  : PagedComicGrid(
                      key: ValueKey<String>('$_id#${parts[index].index}'),
                      sourceId: _id,
                      nsfw: widget.manifest.nsfw,
                      load: (page) async =>
                          (await ref.read(mangaSourceProvider(_id).future)).explore(parts[index].index, page),
                      onTap: (comic) => openComic(context, _id, comic),
                      isInLibrary: (comic) => favorites.contains(comicKey(_id, comic.id)),
                    ),
            ),
          ],
        );
      },
    );
  }
}
