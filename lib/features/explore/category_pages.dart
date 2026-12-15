import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/database/daos/library_dao.dart';
import '../../source/providers.dart';
import '../library/library_providers.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../shared/option_bar.dart';
import '../shared/paged_comic_grid.dart';
import '../shared/section_header.dart';
import 'explore_page.dart';

/// 分类总览：源声明的各组分类。
class CategoryPage extends ConsumerWidget {
  const CategoryPage({super.key, required this.sourceId});

  final String sourceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spec = ref.watch(sourceSpecProvider(sourceId));
    return Scaffold(
      appBar: AppBar(title: const Text('分类')),
      body: spec.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(error: error, sourceId: sourceId),
        data: (spec) => spec.categoryParts.isEmpty
            ? const EmptyState(icon: Icons.category_outlined, title: '这个源没有分类')
            : ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: <Widget>[
                  for (final part in spec.categoryParts) ...<Widget>[
                    if (part.name.isNotEmpty) SectionHeader(part.name),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: <Widget>[
                          for (final item in part.items)
                            ActionChip(
                              label: Text(item.label),
                              onPressed: () => context.push(AppRoutes.categoryComics(sourceId, item.label, item.param)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// 某个分类下的漫画，带源声明的筛选项。
class CategoryComicsPage extends ConsumerStatefulWidget {
  const CategoryComicsPage({super.key, required this.sourceId, required this.category, this.param});

  final String sourceId;
  final String category;
  final String? param;

  @override
  ConsumerState<CategoryComicsPage> createState() => _CategoryComicsPageState();
}

class _CategoryComicsPageState extends ConsumerState<CategoryComicsPage> {
  List<String>? _values;

  @override
  Widget build(BuildContext context) {
    final spec = ref.watch(sourceSpecProvider(widget.sourceId));
    final favorites = ref.watch(favoriteKeysProvider);
    return Scaffold(
      appBar: AppBar(title: Text(widget.category)),
      body: spec.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(error: error, sourceId: widget.sourceId),
        data: (spec) {
          final options = spec.categoryOptions ?? const [];
          final values = _values ??= defaultOptionValues(options);
          return Column(
            children: <Widget>[
              OptionBar(options: options, values: values, onChanged: (next) => setState(() => _values = next)),
              Expanded(
                child: PagedComicGrid(
                  key: ValueKey<String>(values.join('|')),
                  sourceId: widget.sourceId,
                  load: (page) async => (await ref.read(mangaSourceProvider(widget.sourceId).future))
                      .categoryComics(widget.category, widget.param, values, page),
                  onTap: (comic) => openComic(context, widget.sourceId, comic),
                  isInLibrary: (comic) => favorites.contains(comicKey(widget.sourceId, comic.id)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 排行榜。
class RankingPage extends ConsumerStatefulWidget {
  const RankingPage({super.key, required this.sourceId});

  final String sourceId;

  @override
  ConsumerState<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends ConsumerState<RankingPage> {
  String? _option;

  @override
  Widget build(BuildContext context) {
    final spec = ref.watch(sourceSpecProvider(widget.sourceId));
    final favorites = ref.watch(favoriteKeysProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('排行')),
      body: spec.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(error: error, sourceId: widget.sourceId),
        data: (spec) {
          final choices = spec.rankingOptions;
          final option = _option ?? (choices.isEmpty ? '' : choices.first.value);
          return Column(
            children: <Widget>[
              if (choices.length > 1)
                SizedBox(
                  height: 52,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    scrollDirection: Axis.horizontal,
                    children: <Widget>[
                      for (final choice in choices)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(choice.text),
                            selected: choice.value == option,
                            onSelected: (_) => setState(() => _option = choice.value),
                          ),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: PagedComicGrid(
                  key: ValueKey<String>(option),
                  sourceId: widget.sourceId,
                  load: (page) async => (await ref.read(mangaSourceProvider(widget.sourceId).future)).ranking(option, page),
                  onTap: (comic) => openComic(context, widget.sourceId, comic),
                  isInLibrary: (comic) => favorites.contains(comicKey(widget.sourceId, comic.id)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
