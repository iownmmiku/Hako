import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../core/database/app_db.dart';
import '../../core/database/daos/library_dao.dart';
import '../../source/api/models.dart';
import '../../source/providers.dart';
import '../downloads/download_service.dart';
import '../media/bangumi_cache.dart';
import '../media/community_pages.dart';
import '../media/subject_panel.dart';
import '../library/collection_picker.dart';
import '../library/library_providers.dart';
import '../shared/comic_cover.dart';
import '../shared/error_view.dart';
import '../shared/media_kind.dart';
import '../tracking/tracking_service.dart';
import '../tracking/tracking_sheet.dart';
import 'chapter_logic.dart';

part 'comic_header.dart';
part 'comic_chapters.dart';

/// 从源拉取详情并写入本地（章节同步、计数刷新）。下拉刷新就是让它重跑。
final FutureProviderFamily<SourceComicDetails, (String, String)> comicDetailsProvider = FutureProvider.autoDispose
    .family<SourceComicDetails, (String, String)>((ref, key) async {
      final (sourceId, comicId) = key;
      final source = await ref.watch(mangaSourceProvider(sourceId).future);
      final details = sourceId == 'bangumi'
          ? await ref.read(bangumiCacheProvider).details(source, comicId)
          : await source.loadInfo(comicId);
      if (!ref.mounted || details.extra['cachedAt'] != null) return details;
      await ref.read(libraryDaoProvider).saveDetails(sourceId, details, nsfw: source.manifest.nsfw);
      return details;
    });

/// 漫画详情：封面头图、操作、简介、标签、资料、章节列表。
class ComicPage extends ConsumerStatefulWidget {
  const ComicPage({super.key, required this.sourceId, required this.comicId, this.preview});

  final String sourceId;
  final String comicId;

  /// 从列表点进来时已知的封面和标题，详情到达前先显示。
  final SourceComic? preview;

  @override
  ConsumerState<ComicPage> createState() => _ComicPageState();
}

class _ComicPageState extends ConsumerState<ComicPage> {
  ChapterFilter _filter = const ChapterFilter();
  String _section = '章节';
  final Set<String> _selected = <String>{};

  String get _key => comicKey(widget.sourceId, widget.comicId);
  (String, String) get _remoteKey => (widget.sourceId, widget.comicId);

  void _openReader(Chapter chapter, {int? page}) {
    final official = officialChapterUrl(chapter);
    if (official != null) {
      unawaited(_openOfficial(official));
      return;
    }
    context.push(AppRoutes.reader(widget.sourceId, widget.comicId, chapter.chapterId, page: page));
  }

  /// 付费、提前看等只能在官网看的章节，交给浏览器打开。
  Future<void> _openOfficial(String url) async {
    showMessage(context, '这一话要到官网看，正在打开浏览器');
    if (!await ref.read(systemBridgeProvider).openUrl(url) && mounted) showMessage(context, '无法打开浏览器');
  }

  Future<void> _toggleFavorite(LibraryComic local) async {
    final dao = ref.read(libraryDaoProvider);
    if (local.favorite) {
      await dao.setFavorite(_key, false);
      if (mounted) showMessage(context, '已移出书架');
      return;
    }
    await dao.setFavorite(_key, true);
    final collections = await dao.collections();
    if (collections.isNotEmpty && mounted) {
      final picked = await pickCollections(context, collections);
      if (picked != null) await dao.setComicCollections(<String>[_key], picked);
    }
    if (mounted) showMessage(context, '已加入书架');
  }

  Future<void> _selectionAction(String action, List<Chapter> all) async {
    final chapters = all.where((c) => _selected.contains(c.id)).toList();
    final dao = ref.read(libraryDaoProvider);
    switch (action) {
      case 'read':
        await dao.markRead(chapters.map((c) => c.id), true);
      case 'unread':
        await dao.markRead(chapters.map((c) => c.id), false);
      case 'before':
        // 选中的最靠后一话之前（含）全部标记已读。
        final last = chapters.map((c) => c.position).fold<int>(-1, (a, b) => a > b ? a : b);
        await dao.markRead(all.where((c) => c.position <= last).map((c) => c.id), true);
      case 'download':
        final comic = await dao.comic(_key);
        if (comic != null) await ref.read(downloadServiceProvider).enqueue(comic, chapters);
        final skipped = chapters.where((c) => officialChapterUrl(c) != null).length;
        if (mounted) {
          showMessage(context, switch (skipped) {
            0 => '已加入下载队列',
            _ when skipped == chapters.length => '这些章节只能到官网看，不能下载',
            _ => '已加入下载队列，跳过 $skipped 话只能到官网看的章节',
          });
        }
      case 'delete':
        await ref.read(downloadServiceProvider).deleteChapters(chapters);
      case 'bookmark':
        await dao.setBookmarked(chapters.map((c) => c.id), !chapters.every((c) => c.bookmarked));
    }
    if (mounted) setState(_selected.clear);
  }

  Future<void> _downloadMenu(String action, LibraryComic comic, List<Chapter> chapters) async {
    final service = ref.read(downloadServiceProvider);
    final pending = chapters.where(
      (c) => (c.downloadState == 'none' || c.downloadState == 'error') && officialChapterUrl(c) == null,
    );
    final targets = switch (action) {
      'unread' => pending.where((c) => c.readAt == null).toList(),
      'next5' => pending.where((c) => c.readAt == null).take(5).toList(),
      _ => pending.toList(),
    };
    if (targets.isEmpty) {
      showMessage(context, '没有需要下载的章节');
      return;
    }
    await service.enqueue(comic, targets);
    if (mounted) showMessage(context, '已加入 ${targets.length} 话到下载队列');
  }

  /// 深色头图的底色。
  static Color bandColor(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark ? scheme.surfaceContainerHigh : const Color(0xFF2B2D3A);

  @override
  Widget build(BuildContext context) {
    final remote = ref.watch(comicDetailsProvider(_remoteKey));
    final local = ref.watch(libraryComicProvider(_key)).value;
    final chapters = ref.watch(chaptersProvider(_key)).value ?? const <Chapter>[];
    final details =
        remote.value ??
        (widget.sourceId == 'bangumi' && remote.isLoading
            ? ref.watch(cachedDetailsProvider(widget.comicId)).value
            : null);
    final preview = widget.preview;
    final title = details?.title ?? local?.title ?? preview?.title;

    if (title == null) {
      return Scaffold(
        appBar: AppBar(),
        body: remote.hasError
            ? ErrorView(
                error: remote.error!,
                sourceId: widget.sourceId,
                onRetry: () => ref.invalidate(comicDetailsProvider(_remoteKey)),
              )
            : const LoadingView(),
      );
    }

    final manifestNsfw = local?.isNsfw ?? false;
    final readable = details?.readable ?? chapters.isNotEmpty;
    final visible = _filter.apply(chapters);
    final target = continueTarget(local, chapters);
    final selecting = _selected.isNotEmpty;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final band = bandColor(scheme);
    final medium = (details?.extra['medium'] ?? preview?.extra['medium'])?.toString();
    final subjectId = widget.sourceId == 'bangumi'
        ? widget.comicId
        : ref.watch(comicTracksProvider(_key)).value?.where((t) => t.trackerId == 'bangumi').firstOrNull?.remoteId;
    final sections = <String>[if (readable) '章节', if (subjectId != null) ...<String>['长评', '讨论']];
    final section = sections.contains(_section) ? _section : sections.firstOrNull;
    final sourceName =
        ref.watch(enabledSourcesProvider).value?.where((m) => m.id == widget.sourceId).firstOrNull?.name ??
        (widget.sourceId == 'bangumi' ? 'Bangumi' : widget.sourceId);
    final tags = details?.tags ??
        (local == null || local.tags.isEmpty ? const <String, List<String>>{} : <String, List<String>>{'': local.tags});
    final canDownload = local != null && readable && chapters.isNotEmpty;
    final url = details?.url ?? local?.url;

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: selecting
            ? AppBar(
                leading: IconButton(onPressed: () => setState(_selected.clear), icon: const Icon(Icons.close)),
                title: Text('已选 ${_selected.length} 话'),
                actions: <Widget>[
                  IconButton(
                    tooltip: '全选',
                    onPressed: () => setState(() => _selected.addAll(visible.map((c) => c.id))),
                    icon: const Icon(Icons.select_all),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (action) => _selectionAction(action, chapters),
                    itemBuilder: (context) => const <PopupMenuEntry<String>>[
                      PopupMenuItem(value: 'read', child: Text('标记为已读')),
                      PopupMenuItem(value: 'unread', child: Text('标记为未读')),
                      PopupMenuItem(value: 'before', child: Text('此前全部标记已读')),
                      PopupMenuItem(value: 'bookmark', child: Text('书签')),
                      PopupMenuItem(value: 'download', child: Text('下载')),
                      PopupMenuItem(value: 'delete', child: Text('删除下载')),
                    ],
                  ),
                ],
              )
            : AppBar(
                backgroundColor: band,
                foregroundColor: Colors.white,
                systemOverlayStyle: SystemUiOverlayStyle.light,
                actions: <Widget>[
                  if (url != null)
                    IconButton(
                      tooltip: '在浏览器中打开',
                      onPressed: () => ref.read(systemBridgeProvider).openUrl(url),
                      icon: const Icon(Icons.open_in_browser),
                    ),
                ],
              ),
        bottomNavigationBar: readable && target != null && !selecting
            ? _ContinueBar(
                started: hasStarted(local, chapters),
                target: target,
                count: chapters.length,
                onPressed: () => _openReader(target.chapter, page: target.page),
              )
            : null,
        body: RefreshIndicator(
          onRefresh: () => ref.refresh(comicDetailsProvider(_remoteKey).future).then<void>((_) {}, onError: (_) {}),
          child: CustomScrollView(
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: Stack(
                  children: <Widget>[
                    Column(
                      children: <Widget>[
                        ColoredBox(
                          color: band,
                          child: _Header(
                            sourceId: widget.sourceId,
                            sourceName: sourceName,
                            kind: MediaKind.ofMedium(medium),
                            title: title,
                            cover: details?.cover ?? local?.cover ?? preview?.cover,
                            author: details?.authors.join(' / ') ?? local?.author,
                            status: details?.status ?? local?.status,
                            score: details?.score,
                            rank: details?.rank,
                            nsfw: manifestNsfw,
                            tags: <String>[for (final group in tags.values) ...group].take(4).toList(),
                            onTag: (tag) => context.push(AppRoutes.search(sourceId: widget.sourceId, query: tag)),
                          ),
                        ),
                        const SizedBox(height: 44),
                      ],
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 0,
                      child: _ActionCard(
                        favorite: local?.favorite ?? false,
                        onFavorite: local == null ? null : () => _toggleFavorite(local),
                        onTrack: () => showTrackingSheet(
                          context,
                          ref,
                          comicKey: _key,
                          title: title,
                          medium: medium ?? 'book',
                        ),
                        download: canDownload
                            ? PopupMenuButton<String>(
                                tooltip: '下载',
                                onSelected: (action) => _downloadMenu(action, local, chapters),
                                itemBuilder: (context) => const <PopupMenuEntry<String>>[
                                  PopupMenuItem(value: 'next5', child: Text('下载接下来 5 话')),
                                  PopupMenuItem(value: 'unread', child: Text('下载全部未读')),
                                  PopupMenuItem(value: 'all', child: Text('下载全部')),
                                ],
                                child: const _Action(icon: Icons.download_outlined, label: '下载'),
                              )
                            : null,
                        onSwitch: medium == 'anime' || medium == 'novel'
                            ? null
                            : () => context.push(AppRoutes.search(query: title, readableOnly: true)),
                        switchLabel: readable ? '换源' : '找资源',
                      ),
                    ),
                  ],
                ),
              ),
              if (remote.isLoading && details == null) const SliverToBoxAdapter(child: LinearProgressIndicator()),
              if (remote.hasError)
                SliverToBoxAdapter(
                  child: ErrorView(
                    error: remote.error!,
                    compact: true,
                    sourceId: widget.sourceId,
                    onRetry: () => ref.invalidate(comicDetailsProvider(_remoteKey)),
                  ),
                ),
              SliverToBoxAdapter(
                child: _About(
                  description: details?.description ?? local?.description ?? preview?.description,
                  tags: tags,
                  info: details?.info ?? const <SourceInfoItem>[],
                  altTitles: details?.altTitles ?? const <String>[],
                  onTag: (tag) => context.push(AppRoutes.search(sourceId: widget.sourceId, query: tag)),
                ),
              ),
              SliverToBoxAdapter(
                child: SubjectPanel(
                  sourceId: widget.sourceId,
                  id: widget.comicId,
                  title: title,
                  details: details,
                  preview: preview,
                ),
              ),
              if (details != null && !details.readable && medium != 'anime' && medium != 'novel')
                SliverToBoxAdapter(child: _CrossSearchCard(details: details)),
              if (sections.length > 1)
                SliverToBoxAdapter(
                  child: _SectionTabs(
                    sections: sections,
                    selected: section!,
                    onChanged: (value) => setState(() => _section = value),
                  ),
                ),
              if (section == '章节') ...<Widget>[
                SliverToBoxAdapter(
                  child: _ChapterHeader(
                    count: chapters.length,
                    unread: chapters.where((c) => c.readAt == null).length,
                    shown: visible.length,
                    filter: _filter,
                    languages: languagesOf(chapters),
                    scanlators: scanlatorsOf(chapters),
                    onChanged: (filter) => setState(() => _filter = filter),
                  ),
                ),
                SliverList.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final chapter = visible[index];
                    final previous = index == 0 ? null : visible[index - 1];
                    final showVolume = chapter.volume != null && chapter.volume != previous?.volume;
                    final tile = _ChapterTile(
                      chapter: chapter,
                      current: hasStarted(local, chapters) && target?.chapter.id == chapter.id,
                      selected: _selected.contains(chapter.id),
                      onTap: selecting
                          ? () => setState(
                              () => _selected.contains(chapter.id)
                                  ? _selected.remove(chapter.id)
                                  : _selected.add(chapter.id),
                            )
                          : () => _openReader(chapter, page: chapter.readAt == null ? chapter.lastPageRead : 0),
                      onLongPress: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selected.add(chapter.id));
                      },
                    );
                    if (!showVolume) return tile;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 16, 4),
                          child: Text(
                            '第 ${chapter.volume} 卷',
                            style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary),
                          ),
                        ),
                        tile,
                      ],
                    );
                  },
                ),
              ],
              if (section == '长评' || section == '讨论')
                SliverToBoxAdapter(
                  child: CommunityPreview(
                    key: ValueKey<String>('$section:$subjectId'),
                    id: subjectId!,
                    title: details?.title ?? title,
                    reviews: section == '长评',
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 详情页底部：读到哪里，加一个继续阅读的大按钮。
class _ContinueBar extends StatelessWidget {
  const _ContinueBar({required this.started, required this.target, required this.count, required this.onPressed});

  final bool started;
  final ({Chapter chapter, int page}) target;
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.brightness == Brightness.dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      started ? '读到 ${target.chapter.name}' : '还没开始读',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      started
                          ? (target.page > 0 ? '第 ${target.page + 1} 页' : '从这一话开头')
                          : '从 ${target.chapter.name} 开始 · 共 $count 话',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: onPressed,
                icon: const Icon(Icons.play_arrow),
                label: Text(started ? '继续阅读' : '开始阅读'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 章节、长评、讨论三个标签。
class _SectionTabs extends StatelessWidget {
  const _SectionTabs({required this.sections, required this.selected, required this.onChanged});

  final List<String> sections;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: scheme.outlineVariant))),
      child: Row(
        children: <Widget>[
          for (final name in sections)
            Semantics(
              selected: name == selected,
              button: true,
              child: InkWell(
                onTap: () => onChanged(name),
                child: Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: name == selected ? scheme.primary : Colors.transparent, width: 3),
                    ),
                  ),
                  child: Text(
                    name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: name == selected ? FontWeight.w700 : FontWeight.w400,
                      color: name == selected ? scheme.onSurface : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
