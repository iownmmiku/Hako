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
    context.push(AppRoutes.reader(widget.sourceId, widget.comicId, chapter.chapterId, page: page));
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
        if (mounted) showMessage(context, '已加入下载队列');
      case 'delete':
        await ref.read(downloadServiceProvider).deleteChapters(chapters);
      case 'bookmark':
        await dao.setBookmarked(chapters.map((c) => c.id), !chapters.every((c) => c.bookmarked));
    }
    if (mounted) setState(_selected.clear);
  }

  Future<void> _downloadMenu(String action, LibraryComic comic, List<Chapter> chapters) async {
    final service = ref.read(downloadServiceProvider);
    final pending = chapters.where((c) => c.downloadState == 'none' || c.downloadState == 'error');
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
    return ListTile(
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
        _ => null,
      },
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}
