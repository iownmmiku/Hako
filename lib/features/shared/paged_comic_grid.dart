import 'package:material_ui/material_ui.dart';

import '../../source/api/models.dart';
import 'comic_cover.dart';
import 'comic_tile.dart';
import 'empty_state.dart';
import 'error_view.dart';

/// 按页加载的列表：负责翻页、去重、到底判断和出错重试，与界面无关，方便单测。
class PagedComics {
  PagedComics(this.load);

  final Future<ComicListPage> Function(int page) load;

  final List<SourceComic> items = <SourceComic>[];
  final Set<String> _ids = <String>{};
  int _nextPage = 1;
  bool hasMore = true;
  bool loading = false;
  Object? error;

  /// 加载下一页。正在加载或已经到底时什么也不做。返回是否真的发起了加载。
  Future<bool> loadMore() async {
    if (loading || !hasMore) return false;
    loading = true;
    error = null;
    try {
      final page = await load(_nextPage);
      var added = 0;
      for (final comic in page.comics) {
        if (_ids.add(comic.id)) {
          items.add(comic);
          added++;
        }
      }
      final maxPage = page.maxPage;
      hasMore = maxPage != null ? _nextPage < maxPage : added > 0;
      _nextPage++;
    } catch (e) {
      error = e;
    } finally {
      loading = false;
    }
    return true;
  }

  void reset() {
    items.clear();
    _ids.clear();
    _nextPage = 1;
    hasMore = true;
    error = null;
  }
}

/// 无限滚动的封面网格。换数据源时给它换一个 key。
class PagedComicGrid extends StatefulWidget {
  const PagedComicGrid({
    super.key,
    required this.sourceId,
    required this.load,
    required this.onTap,
    this.onLongPress,
    this.nsfw = false,
    this.header,
    this.emptyMessage = '没有找到漫画',
    this.isInLibrary,
  });

  final String sourceId;
  final Future<ComicListPage> Function(int page) load;
  final void Function(SourceComic comic) onTap;
  final void Function(SourceComic comic)? onLongPress;
  final bool nsfw;

  /// 网格上方的内容（筛选条等），跟着一起滚动。
  final Widget? header;
  final String emptyMessage;

  /// 已在书架里的漫画压暗显示。
  final bool Function(SourceComic comic)? isInLibrary;

  @override
  State<PagedComicGrid> createState() => _PagedComicGridState();
}

class _PagedComicGridState extends State<PagedComicGrid> with AutomaticKeepAliveClientMixin {
  late final PagedComics _pages = PagedComics(widget.load);
  final ScrollController _scroll = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadMore();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 600) _loadMore();
  }

  Future<void> _loadMore() async {
    // 正在加载或已经到底时直接返回。否则结果填不满屏幕时，下面的帧回调会每帧重绘。
    if (_pages.loading || !_pages.hasMore) return;
    final started = _pages.loadMore();
    if (mounted) setState(() {});
    await started;
    if (!mounted) return;
    setState(() {});
    // 第一页太短填不满屏幕时，继续往下加载。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _pages.hasMore &&
          _scroll.hasClients &&
          _scroll.position.maxScrollExtent == 0 &&
          _pages.error == null) {
        _loadMore();
      }
    });
  }

  Future<void> _refresh() async {
    _pages.reset();
    setState(() {});
    await _loadMore();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _pages.items;
    if (items.isEmpty) {
      if (_pages.error != null) {
        return ErrorView(error: _pages.error!, onRetry: _loadMore, sourceId: widget.sourceId);
      }
      if (_pages.loading || _pages.hasMore) return const LoadingView();
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          if (widget.header != null) SliverToBoxAdapter(child: widget.header),
          if (items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(icon: Icons.search_off, title: widget.emptyMessage),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(8),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 140,
                  childAspectRatio: ComicTile.childAspectRatio(ComicTileStyle.comfortable),
                ),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final comic = items[index];
                  return ComicTile(
                    cover: ComicCover(sourceId: widget.sourceId, url: comic.cover, nsfw: widget.nsfw),
                    title: comic.title,
                    subtitle: comic.score == null
                        ? comic.subtitle
                        : '★ ${comic.score!.toStringAsFixed(1)}  ${comic.subtitle ?? ''}',
                    dimmed: widget.isInLibrary?.call(comic) ?? false,
                    onTap: () => widget.onTap(comic),
                    onLongPress: widget.onLongPress == null ? null : () => widget.onLongPress!(comic),
                  );
                },
              ),
            ),
          SliverToBoxAdapter(
            child: _pages.error != null
                ? ErrorView(error: _pages.error!, onRetry: _loadMore, sourceId: widget.sourceId, compact: true)
                : _pages.hasMore
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : const SizedBox(height: 24),
          ),
        ],
      ),
    );
  }
}
