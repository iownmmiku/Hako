import 'dart:async';
import 'title_index.dart';
import '../sources/source_health.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/database/daos/library_dao.dart';
import '../../core/network/rate_limiter.dart';
import '../../source/api/models.dart';
import '../../source/api/source_spec.dart';
import '../../source/loader/manifest.dart';
import '../../source/providers.dart';
import '../explore/explore_page.dart';
import '../library/library_providers.dart';
import '../media/hub.dart';
import '../media/media_data.dart';
import '../media/text_reader.dart';
import '../shared/comic_cover.dart';
import '../shared/comic_tile.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../shared/option_bar.dart';
import '../shared/paged_comic_grid.dart';
import '../shared/section_header.dart';

final StreamProvider<List<String>> searchHistoryProvider = StreamProvider<List<String>>(
  (ref) => ref.watch(activityDaoProvider).watchSearchHistory(),
);

/// 两个聚合视图共用的单源进度。只有成功返回的页才推进页码。
class _SourcePages {
  _SourcePages(this.id);

  static const int limit = 5;
  final String id;
  final List<SourceComic> comics = <SourceComic>[];
  final Set<String> _ids = <String>{};
  int page = 0;
  bool hasNext = true;
  bool loading = false;
  Object? error;

  bool get canLoad => hasNext && page < limit;
  bool get capped => hasNext && page == limit;

  void append(ComicListPage result) {
    page++;
    hasNext = result.hasNextAfter(page);
    error = null;
    for (final comic in result.comics) {
      if (_ids.add(comic.id)) comics.add(comic);
    }
  }
}

/// 搜索：关键词历史、在哪些源里搜、源的筛选项；选“全部”时每个源列一行结果。
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key, this.initialSourceId, this.initialQuery, this.readableOnly = false});

  final String? initialSourceId;
  final String? initialQuery;

  /// 只在能阅读的源里搜（从目录型源的条目跨源查找时）。
  final bool readableOnly;

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

/// 聚合搜索同时最多向几个源发请求。源多时一下子全发出去，用流量时很慢，也容易被站点限流。
const int searchConcurrency = 4;

class _SearchPageState extends ConsumerState<SearchPage> {
  late final TextEditingController _input = TextEditingController(text: widget.initialQuery ?? '');
  bool _merge = false;
  late String? _scope = widget.initialSourceId;
  late String _query = widget.initialQuery?.trim() ?? '';
  final Map<String, List<String>> _options = <String, List<String>>{};
  final _pages = <String, _SourcePages>{};
  final _pending = <(String, String, int), Future<ComicListPage?>>{};
  final _groupOrder = <String>{};
  final ConcurrencyLimiter _slots = ConcurrencyLimiter(searchConcurrency);

  @override
  void initState() {
    super.initState();
    if (_query.isNotEmpty) ref.read(activityDaoProvider).addSearch(_query);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    _input.text = query;
    ref.read(activityDaoProvider).addSearch(query);
    setState(() => _changeQuery(query));
  }

  void _changeQuery(String query) {
    if (_query == query) return;
    _query = query;
    _pages.clear();
    _groupOrder.clear();
  }

  // 全部源按需启动可见行，切换到同名合并时再补齐其余源。
  _SourcePages _pagesFor(String id) {
    final pages = _pages.putIfAbsent(id, () => _SourcePages(id));
    if (pages.page == 0 && pages.error == null && !pages.loading) unawaited(_load(pages));
    return pages;
  }

  Future<ComicListPage?> _request((String, String, int) key) async {
    final (id, query, page) = key;
    bool active() => mounted && _query == query && _pages[id]?.page == page - 1;

    // 排队期间关键词可能已经换了，轮到时先确认还要不要发。
    return _slots.run(() async {
      if (!active()) return null;
      final source = await ref.read(mangaSourceProvider(id).future);
      if (!active()) return null;
      final spec = await source.spec();
      if (!active()) return null;
      final options = defaultOptionValues(spec.searchOptions ?? const <SourceOption>[]);
      return measureSource(() => ref.read(sourceKvDaoProvider), id, () => source.search(query, options, page));
    });
  }

  Future<void> _load(_SourcePages pages) async {
    bool current() => mounted && _pages[pages.id] == pages;
    if (!current() || pages.loading || !pages.canLoad) return;
    pages.loading = true;
    final key = (pages.id, _query, pages.page + 1);
    try {
      // 快速切回旧关键词时也只等待同一个请求。过期的进度对象不会写回界面。
      final result = await _pending.putIfAbsent(key, () => _request(key));
      if (current() && result != null) pages.append(result);
    } catch (error) {
      if (current()) pages.error = error;
    } finally {
      _pending.remove(key);
      pages.loading = false;
      if (current()) setState(() {});
    }
  }

  void _loadMore(Iterable<_SourcePages> sources) {
    if (!mounted) return;
    setState(() {
      for (final pages in sources) {
        unawaited(_load(pages));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(enabledSourcesProvider).value ?? const <SourceManifest>[];
    final searchable = <SourceManifest>[
      for (final manifest in sources)
        if (!widget.readableOnly || manifest.canRead) manifest,
    ];
    final scope = searchable.any((m) => m.id == _scope) ? _scope : null;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _input,
          autofocus: _query.isEmpty,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: '搜索漫画、动画或小说', border: InputBorder.none),
          onSubmitted: _submit,
        ),
        actions: <Widget>[
          if (_input.text.isNotEmpty || _query.isNotEmpty)
            IconButton(
              tooltip: '清空',
              onPressed: () => setState(() {
                _input.clear();
                _changeQuery('');
              }),
              icon: const Icon(Icons.close),
            ),
          IconButton(tooltip: '搜索', onPressed: () => _submit(_input.text), icon: const Icon(Icons.search)),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: 52,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              scrollDirection: Axis.horizontal,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('全部源'),
                    selected: scope == null && !_merge,
                    onSelected: (_) => setState(() {
                      _scope = null;
                      _merge = false;
                    }),
                  ),
                ),
                if (!widget.readableOnly)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('同名合并'),
                      selected: _merge,
                      onSelected: (_) => setState(() {
                        _scope = null;
                        _merge = true;
                      }),
                    ),
                  ),
                for (final manifest in searchable)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(manifest.name),
                      selected: scope == manifest.id,
                      onSelected: (_) => setState(() {
                        _scope = manifest.id;
                        _merge = false;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _query.isEmpty
                ? const _SearchHistory()
                : _merge
                ? _MergedResults(
                    query: _query,
                    sources: <SourceManifest, _SourcePages>{
                      for (final source in searchable) source: _pagesFor(source.id),
                    },
                    order: _groupOrder,
                    onLoadMore: _loadMore,
                  )
                : scope == null
                ? _GlobalResults(
                    key: ValueKey<String>(_query),
                    sources: searchable,
                    pagesFor: _pagesFor,
                    onLoadMore: _loadMore,
                    onMore: (id) => setState(() => _scope = id),
                  )
                : _SingleSourceResults(
                    key: ValueKey<String>(scope),
                    manifest: searchable.firstWhere((m) => m.id == scope),
                    query: _query,
                    values: _options[scope],
                    onValues: (values) => setState(() => _options[scope] = values),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SearchHistory extends ConsumerWidget {
  const _SearchHistory();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(searchHistoryProvider).value ?? const <String>[];
    if (history.isEmpty) {
      return const EmptyState(icon: Icons.manage_search, title: '输入关键词开始搜索');
    }
    final state = context.findAncestorStateOfType<_SearchPageState>()!;
    return ListView(
      children: <Widget>[
        SectionHeader(
          '搜索历史',
          trailing: TextButton(
            onPressed: () => ref.read(activityDaoProvider).clearSearchHistory(),
            child: const Text('清空'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              for (final query in history)
                InputChip(
                  label: Text(query),
                  onPressed: () => state._submit(query),
                  onDeleted: () => ref.read(activityDaoProvider).removeSearch(query),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SingleSourceResults extends ConsumerWidget {
  const _SingleSourceResults({
    super.key,
    required this.manifest,
    required this.query,
    required this.values,
    required this.onValues,
  });

  final SourceManifest manifest;
  final String query;
  final List<String>? values;
  final ValueChanged<List<String>> onValues;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spec = ref.watch(sourceSpecProvider(manifest.id));
    final favorites = ref.watch(favoriteKeysProvider);
    return spec.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(error: error, sourceId: manifest.id),
      data: (spec) {
        if (!spec.canSearch) {
          return const EmptyState(icon: Icons.search_off, title: '这个源不支持搜索');
        }
        final options = spec.searchOptions!;
        final current = values ?? defaultOptionValues(options);
        return Column(
          children: <Widget>[
            OptionBar(options: options, values: current, onChanged: onValues),
            Expanded(
              child: PagedComicGrid(
                key: ValueKey<String>('$query|${current.join('|')}'),
                sourceId: manifest.id,
                nsfw: manifest.nsfw,
                load: (page) async =>
                    (await ref.read(mangaSourceProvider(manifest.id).future)).search(query, current, page),
                onTap: (comic) => openComic(context, manifest.id, comic),
                isInLibrary: (comic) => favorites.contains(comicKey(manifest.id, comic.id)),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GlobalResults extends StatelessWidget {
  const _GlobalResults({
    super.key,
    required this.sources,
    required this.pagesFor,
    required this.onLoadMore,
    required this.onMore,
  });

  final List<SourceManifest> sources;
  final _SourcePages Function(String id) pagesFor;
  final ValueChanged<Iterable<_SourcePages>> onLoadMore;
  final ValueChanged<String> onMore;

  @override
  Widget build(BuildContext context) {
    if (sources.isEmpty) {
      return const EmptyState(icon: Icons.extension_off_outlined, title: '没有可以搜索的内容源');
    }
    return ListView.builder(
      itemCount: sources.length,
      itemBuilder: (context, index) {
        final manifest = sources[index];
        final pages = pagesFor(manifest.id);
        return Column(
          key: ValueKey<String>(manifest.id),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SectionHeader(
              manifest.name,
              trailing: TextButton(onPressed: () => onMore(manifest.id), child: const Text('更多')),
            ),
            SizedBox(height: 210, child: _row(manifest, pages)),
          ],
        );
      },
    );
  }

  Widget _row(SourceManifest manifest, _SourcePages pages) {
    void load() => onLoadMore(<_SourcePages>[pages]);

    if (pages.page == 0) {
      if (pages.loading) return const LoadingView();
      return ErrorView(error: pages.error!, compact: true, sourceId: manifest.id, onRetry: load);
    }
    if (pages.comics.isEmpty && !pages.canLoad) return const Center(child: Text('没有结果'));
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      scrollDirection: Axis.horizontal,
      itemCount: pages.comics.length + (pages.canLoad ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == pages.comics.length) {
          final retry = pages.error != null;
          return SizedBox(
            width: 110,
            child: Card(
              child: InkWell(
                onTap: pages.loading ? null : load,
                child: pages.loading
                    ? const LoadingView()
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(retry ? Icons.refresh : Icons.arrow_forward),
                          const SizedBox(height: 8),
                          Text(retry ? '重试' : '下一页'),
                        ],
                      ),
              ),
            ),
          );
        }
        final comic = pages.comics[i];
        return SizedBox(
          width: 110,
          child: ComicTile(
            cover: ComicCover(sourceId: manifest.id, url: comic.cover, nsfw: manifest.nsfw),
            title: comic.title,
            onTap: () => openComic(context, manifest.id, comic),
          ),
        );
      },
    );
  }
}

String mergedTitle(String text) => foldedTitle(text);
String mergedKey(String medium, String title) => '$medium:${mergedTitle(title)}';

typedef Hit = ({String title, String platform, VoidCallback go});

class _MergedResults extends ConsumerStatefulWidget {
  const _MergedResults({required this.query, required this.sources, required this.order, required this.onLoadMore});

  final String query;
  final Map<SourceManifest, _SourcePages> sources;
  final Set<String> order;
  final ValueChanged<Iterable<_SourcePages>> onLoadMore;

  @override
  ConsumerState<_MergedResults> createState() => _MergedState();
}

class _MergedState extends ConsumerState<_MergedResults> {
  bool online = false;

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<Hit>>{};
    final query = widget.query;
    final q = mergedTitle(query);
    final ranks = <String, int>{};
    final pages = widget.sources.values;
    final loadingPages = pages.any((p) => p.loading);
    final canLoad = pages.any((p) => p.canLoad);
    final capped = pages.any((p) => p.capped);
    var loading = loadingPages;
    final failed = <String>[];
    void add(String medium, String title, String name, VoidCallback go) {
      groups.putIfAbsent(mergedKey(medium, title), () => <Hit>[]).add((title: title, platform: name, go: go));
    }

    for (final entry in widget.sources.entries) {
      final source = entry.key;
      if (entry.value.error != null) failed.add(source.name);
      for (final c in entry.value.comics) {
        final kind = switch (c.extra['medium']) {
          'anime' => '动画',
          'novel' => '小说',
          _ => '漫画',
        };
        add(kind, c.title, '$kind · ${source.name}', () => openComic(context, source.id, c));
      }
    }
    final anime = ref.watch(animeIndexProvider);
    loading |= anime.isLoading;
    for (final a in anime.value?.values ?? const <Anime>[]) {
      final rank = a.searchIndex.rank(q);
      if (rank < 99) {
        ranks[mergedKey('动画', a.names.first)] = rank;
        add('动画', a.names.first, '动画', () => openAnime(context, a.id, a.names.first));
      }
    }
    for (final e in ref.watch(textShelfProvider).value?.entries ?? const <MapEntry<String, String>>[]) {
      if (matchesTitle(e.value, q)) {
        add('小说', e.value, '本地小说', () => openNovel(context, (name: e.value, id: e.key, url: null)));
      }
    }
    for (final e in ref.watch(savedBooksProvider).value?.entries ?? const <MapEntry<String, String>>[]) {
      if (matchesTitle(e.value, q)) {
        add('小说', e.value, '收藏小说', () => readOnline(context, ref, (name: e.value, url: e.key)));
      }
    }
    if (online) {
      for (final feed in searchableFeeds) {
        final result = ref.watch(bookFeedProvider(feed));
        loading |= result.isLoading;
        if (result.hasError) failed.add(feed.label);
        for (final b in result.value ?? const <WebBook>[]) {
          if (matchesTitle(b.name, q)) add("小说", b.name, feed.label, () => readOnline(context, ref, b));
        }
      }
    }
    // 旧组位置固定，快源的新组先显示。同一轮的结果只在末尾排序，全部返回后固定这一轮。
    final order = widget.order;
    final added = groups.keys.where((key) => !order.contains(key)).toList()
      ..sort((a, b) {
        int score(String key) => ranks.putIfAbsent(key, () {
          final name = foldedTitle(groups[key]!.first.title);
          // Remote sources can return a shorter title for a longer search term.
          if (name.isNotEmpty && q.startsWith(name) && q != name) return 1;
          return TitleIndex([name]).rank(q);
        });
        if (score(a) != score(b)) return score(a).compareTo(score(b));
        final exactA = a.endsWith(':$q');
        final exactB = b.endsWith(':$q');
        if (exactA != exactB) return exactA ? -1 : 1;
        if (a.length != b.length) return a.length.compareTo(b.length);
        return a.compareTo(b);
      });
    final results = <String>[...order.where(groups.containsKey), ...added];
    if (!loadingPages) {
      order
        ..removeWhere((key) => !groups.containsKey(key))
        ..addAll(added);
    }
    return Column(
      children: <Widget>[
        SwitchListTile(
          dense: true,
          title: Text('同时检索 ${searchableFeeds.length} 个小说站的公开书目'),
          subtitle: Text('已合并为 ${results.length} 个标题'),
          value: online,
          onChanged: (v) => setState(() => online = v),
        ),
        if (loading) const LinearProgressIndicator(),
        if (failed.isNotEmpty) Text('暂不可用 · ${failed.join("、")}', maxLines: 2, overflow: TextOverflow.ellipsis),
        Expanded(
          child: ListView.builder(
            key: ValueKey<String>(query),
            itemCount: results.length + 1,
            itemBuilder: (_, i) {
              if (i == results.length) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: canLoad
                        ? FilledButton.tonal(
                            onPressed: loadingPages ? null : () => widget.onLoadMore(pages),
                            child: const Text('加载更多结果'),
                          )
                        : Text(capped ? '已达加载上限' : '已显示全部结果'),
                  ),
                );
              }
              final key = results[i];
              final hits = groups[key]!;
              if (hits.length == 1) {
                return ListTile(
                  key: ValueKey<String>(key),
                  title: Text(hits.first.title),
                  subtitle: Text(hits.first.platform),
                  onTap: hits.first.go,
                );
              }
              return ExpansionTile(
                key: ValueKey<String>(key),
                title: Text(hits.first.title),
                subtitle: Text(hits.map((e) => e.platform).toSet().join(' · ')),
                children: <Widget>[
                  for (final h in hits) ListTile(title: Text(h.title), subtitle: Text(h.platform), onTap: h.go),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
