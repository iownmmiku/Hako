import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../source/api/models.dart';
import '../../source/providers.dart';
import '../shared/error_view.dart';
import '../shared/paged_comic_grid.dart';
import 'media_data.dart';
import '../search/title_index.dart';
import 'hub.dart';
import 'text_reader.dart';

class MediaDiscovery extends ConsumerStatefulWidget {
  const MediaDiscovery({super.key, required this.anime});
  final bool anime;
  @override
  ConsumerState<MediaDiscovery> createState() => _DiscoveryState();
}

class _DiscoveryState extends ConsumerState<MediaDiscovery> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  Timer? _debounce;
  int _tab = 0;
  String _query = '';
  BookFeed _feed = BookFeed.sf;
  String? _platform;
  final _input = TextEditingController();
  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _open(SourceComic item) => context.push(AppRoutes.comic('bangumi', item.id), extra: item);
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final anime = widget.anime;
    // 自己的追番和小说放在书架里，这里只管发现新作品。
    final tabs = anime ? ['番剧库', '高分动画', '新番', '每日放送', '季度新番'] : ['轻小说', '网文', '小说评分'];
    final online = anime ? (_tab == 1 || _tab == 2) : _tab == 2;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: TextField(
            controller: _input,
            onChanged: (v) {
              _debounce?.cancel();
              if (online && v.trim().isNotEmpty) return;
              if (anime && !online && v.trim().isNotEmpty) {
                _debounce = Timer(const Duration(milliseconds: 140), () => setState(() => _query = _input.text.trim()));
              } else {
                setState(() => _query = v.trim());
              }
            },
            onSubmitted: (v) => setState(() => _query = v.trim()),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: scheme.brightness == Brightness.dark
                  ? scheme.surfaceContainerHigh
                  : scheme.surfaceContainerLowest,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(32),
                borderSide: BorderSide(color: scheme.outlineVariant),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(32), borderSide: BorderSide.none),
              hintText: online
                  ? '输入作品名，按搜索键查找 Bangumi'
                  : anime
                  ? '搜索中文名、原名或英文名'
                  : '筛选当前书目，或点右侧跨站搜索',
              prefixIcon: IconButton(
                onPressed: () => setState(() => _query = _input.text.trim()),
                icon: const Icon(Icons.search),
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_query.isNotEmpty)
                    IconButton(
                      tooltip: '清除',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _input.clear();
                        setState(() => _query = '');
                      },
                    ),
                  IconButton(
                    tooltip: '平台搜索',
                    icon: const Icon(Icons.travel_explore),
                    onPressed: () => showSites(context, ref, _input.text.trim(), anime: anime),
                  ),
                ],
              ),
            ),
          ),
        ),
        _chips([
          for (final (i, text) in tabs.indexed)
            ChoiceChip(
              label: Text(text),
              selected: _tab == i,
              onSelected: (_) => setState(() {
                _debounce?.cancel();
                _tab = i;
                _query = _input.text.trim();
                if (!anime && i < 2) _feed = i == 0 ? BookFeed.sf : BookFeed.qidian;
              }),
            ),
        ]),
        Expanded(
          child: anime && _tab >= 3
              ? CalendarPanel(query: _query, daily: _tab == 3)
              : online
              ? _online()
              : anime
              ? _anime()
              : _books(),
        ),
      ],
    );
  }

  Widget _chips(List<Widget> children) => SizedBox(
    height: 48,
    child: ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      scrollDirection: Axis.horizontal,
      itemCount: children.length,
      itemBuilder: (_, i) => children[i],
      separatorBuilder: (_, _) => const SizedBox(width: 8),
    ),
  );

  Widget _online() {
    final query = _query;
    final anime = widget.anime;
    final sort = _tab == 1 || !anime ? 'rank' : 'date';
    return PagedComicGrid(
      key: ValueKey((_tab, query)),
      sourceId: 'bangumi',
      nsfw: false,
      emptyMessage: '没有匹配的作品',
      onTap: _open,
      load: (page) async {
        final source = await ref.read(mangaSourceProvider('bangumi').future);
        if (query.isNotEmpty) return source.search(query, ['match', anime ? 'anime' : 'light'], page);
        return ComicListPage.fromJson(await source.call('community.browse', [anime ? 'anime' : 'novel', sort, page]));
      },
    );
  }

  Widget _anime() => ref
      .watch(animeIndexProvider)
      .when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(animeIndexProvider)),
        data: (index) {
          final q = foldedTitle(_query);
          final items = index.values
              .where(
                (e) =>
                    (_platform == null || e.sites.containsKey(_platform)) && (q.isEmpty || e.searchIndex.rank(q) < 99),
              )
              .toList();
          if (q.isNotEmpty) {
            items.sort((a, b) {
              final byRank = a.searchIndex.rank(q).compareTo(b.searchIndex.rank(q));
              return byRank != 0 ? byRank : b.date.compareTo(a.date);
            });
          }
          return Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 16),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _platform ?? '',
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem(value: '', child: Text('全部平台')),
                          for (final name in ref.watch(platformNamesProvider))
                            DropdownMenuItem(value: name, child: Text(name)),
                        ],
                        onChanged: (name) => setState(() => _platform = name == '' ? null : name),
                      ),
                    ),
                  ),
                  Text('${items.length} 部'),
                  IconButton(
                    tooltip: '视频播放器',
                    onPressed: () => showPlayer(context, ref),
                    icon: const Icon(Icons.video_library_outlined),
                  ),
                  IconButton(
                    tooltip: '数据来源',
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('番剧库'),
                        content: const Text(
                          '改编自 Botao 和社区贡献的 bangumi-data 0.3.240 离线快照，每日放送的播出时刻也来自这里，联网后会更新。已合并条目并筛选播放平台，链接可能随版权变动。实时信息见 Bangumi。',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => openSite(ctx, ref, 'https://github.com/bangumi-data/bangumi-data'),
                            child: const Text('数据项目'),
                          ),
                          TextButton(
                            onPressed: () => openSite(ctx, ref, 'https://creativecommons.org/licenses/by/4.0/'),
                            child: const Text('CC BY 4.0'),
                          ),
                        ],
                      ),
                    ),
                    icon: const Icon(Icons.info_outline),
                  ),
                ],
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('无匹配番剧，可切换平台或搜索 Bangumi'))
                    : ListView.builder(
                        key: ValueKey((_query, _platform)),
                        itemCount: items.length,
                        itemBuilder: (ctx, i) {
                          final item = items[i];
                          final title = item.names.first;
                          return ListTile(
                            contentPadding: const EdgeInsets.only(left: 16, right: 4),
                            leading: SizedBox(
                              width: 40,
                              height: 54,
                              child: BangumiCover(id: item.id, title: title, borderRadius: 6, targetWidth: 120),
                            ),
                            title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              [
                                if (item.date.length >= 7) item.date.substring(0, 7),
                                item.format.toUpperCase(),
                                ...item.sites.keys.take(3),
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: IconButton(
                              tooltip: '选择播放平台',
                              icon: Icon(item.sites.isEmpty ? Icons.travel_explore : Icons.play_circle_outline),
                              onPressed: () =>
                                  showSites(context, ref, title, anime: true, subjectId: item.id, direct: item.sites),
                            ),
                            onTap: () =>
                                _open(SourceComic(id: item.id, title: title, extra: const {'medium': 'anime'})),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      );

  Widget _books() {
    final feed = _feed;
    final books = ref.watch(bookFeedProvider(feed));
    final saved = ref.watch(savedBooksProvider).value;
    return Column(
      children: [
        _chips([
          for (final f in BookFeed.values.where((e) => e.lightNovel == (_tab == 0)))
            ChoiceChip(label: Text(f.label), selected: feed == f, onSelected: (_) => setState(() => _feed = f)),
        ]),
        Row(
          children: [
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                supportedBooks.containsKey(feed) ? '点击书名在应用内阅读，付费章节转到原站' : '点击书名打开原站网页',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            TextButton(
              onPressed: () => openSite(context, ref, feed.url, mode: "book"),
              child: const Text('官网'),
            ),
            IconButton(
              tooltip: '刷新书目',
              onPressed: () => ref.invalidate(bookFeedProvider(feed)),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        Expanded(
          child: books.when(
            loading: () => const LoadingView(),
            error: (_, _) => Center(
              child: TextButton.icon(
                onPressed: () => openSite(context, ref, feed.url, mode: "book"),
                icon: const Icon(Icons.open_in_new),
                label: Text('书目暂不可用，前往${feed.label}'),
              ),
            ),
            data: (rows) {
              final list = rows.where((r) => r.name.toLowerCase().contains(_query.toLowerCase())).toList();
              return list.isEmpty
                  ? Center(
                      child: TextButton(onPressed: () => showSites(context, ref, _query), child: const Text('在其他平台搜索')),
                    )
                  : ListView.builder(
                      key: ValueKey((feed, _query)),
                      itemCount: list.length,
                      itemBuilder: (ctx, i) {
                        final book = list[i];
                        return ListTile(
                          leading: Text(
                            '${i + 1}'.padLeft(2, '0'),
                            style: Theme.of(
                              ctx,
                            ).textTheme.titleMedium?.copyWith(color: Theme.of(ctx).colorScheme.primary),
                          ),
                          title: Text(book.name),
                          onTap: () => readOnline(ctx, ref, book),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: '收藏到我的小说',
                                onPressed: () => toggleBook(ref, book),
                                icon: Icon(
                                  saved?.containsKey(book.url) == true ? Icons.bookmark : Icons.bookmark_outline,
                                ),
                              ),
                              IconButton(
                                tooltip: '查找评分与短评',
                                icon: const Icon(Icons.reviews_outlined),
                                onPressed: () => ctx.push(AppRoutes.search(sourceId: 'bangumi', query: book.name)),
                              ),
                            ],
                          ),
                        );
                      },
                    );
            },
          ),
        ),
      ],
    );
  }
}
