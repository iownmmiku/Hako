import '../sources/source_health.dart';
import '../me/reading_report.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show PointerSignalEventListener, ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../core/database/daos/library_dao.dart';
import '../../core/storage/settings.dart';
import '../../source/providers.dart';
import '../downloads/download_service.dart';
import '../library/library_providers.dart';
import '../shared/desktop_input.dart';
import '../shared/error_view.dart';
import '../tracking/tracking_service.dart';
import 'reader_image.dart';
import 'reader_logic.dart';
import 'reader_session.dart';
import 'reader_settings_sheet.dart';

/// 本作专用设置优先，没有时跟随全局。
ReadingMode effectiveMode(LibraryComic? comic, AppSettings settings) =>
    ReadingMode.values.asNameMap()[comic?.readingMode] ?? settings.readingMode;

ReaderOrientation effectiveOrientation(LibraryComic? comic, AppSettings settings) =>
    ReaderOrientation.values.asNameMap()[comic?.orientation] ?? settings.readerOrientation;

/// 阅读器。
class ReaderPage extends ConsumerStatefulWidget {
  const ReaderPage({
    super.key,
    required this.sourceId,
    required this.comicId,
    required this.chapterId,
    this.initialPage,
  });

  final String sourceId;
  final String comicId;
  final String chapterId;
  final int? initialPage;

  @override
  ConsumerState<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends ConsumerState<ReaderPage> with SingleTickerProviderStateMixin {
  // 电脑上翻页模式里用滚轮翻页。
  late final WheelPager _wheel = WheelPager((direction) => direction > 0 ? _next() : _previous());
  late final ReaderSession _session = ReaderSession(
    sourceId: widget.sourceId,
    comicId: widget.comicId,
    library: ref.read(libraryDaoProvider),
    activity: ref.read(activityDaoProvider),
    imageCache: ref.read(imageCacheProvider),
    openSource: () => ref.read(mangaSourceProvider(widget.sourceId).future),
    localPages: ref.read(downloadServiceProvider).localPages,
    onChapterRead: (key) => ref.read(trackingServiceProvider).syncAfterRead(key),
  );

  Chapter? _chapter;
  ChapterPages? _pages;
  Object? _error;
  bool _loading = true;

  /// 当前页；等于页数时表示停在“本话完”上。
  int _page = 0;
  bool _menu = false;
  bool _zoomed = false;

  ReadingMode? _builtMode;
  PageController? _pageController;
  ScrollController? _scroll;
  int _anchor = 0;
  int _generation = 0;
  final Map<int, GlobalKey> _itemKeys = <int, GlobalKey>{};
  final GlobalKey _viewportKey = GlobalKey();

  Timer? _saveTimer;
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    value: 1,
  );
  final FocusNode _focus = FocusNode(debugLabel: 'reader');

  ReaderOrientation? _appliedOrientation;
  bool? _appliedKeepOn;

  String get _key => comicKey(widget.sourceId, widget.comicId);

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _init();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    final chapter = _chapter;
    final pages = _pages;
    if (chapter != null && pages != null && _page < pages.pages.length) {
      // 离开前把最后的位置存下来（防抖定时器可能还没触发）。
      unawaited(_session.saveProgress(chapter, _page, pages.pages.length));
    }
    _pageController?.dispose();
    _scroll?.dispose();
    _fade.dispose();
    _focus.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
    ref.read(systemBridgeProvider).setKeepScreenOn(false);
    super.dispose();
  }

  Future<void> _init() async {
    try {
      await _session.init();
      final chapter = _session.byChapterId(widget.chapterId);
      if (chapter == null) throw StateError('找不到这一话，可能已被源删除');
      await _openChapter(chapter, page: widget.initialPage ?? 0);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _openChapter(Chapter chapter, {int page = 0, bool fromEnd = false}) async {
    _saveTimer?.cancel();
    setState(() {
      _chapter = chapter;
      _loading = true;
      _error = null;
    });
    final ChapterPages pages;
    try {
      pages = await _session.pages(chapter);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
      return;
    }
    if (!mounted) return;
    final count = pages.pages.length;
    final target = count == 0 ? 0 : (fromEnd ? count - 1 : page.clamp(0, count - 1));
    setState(() {
      _pages = pages;
      _loading = false;
      _resetViewer(target);
    });
    _onPageChanged(target, force: true);
  }

  void _resetViewer(int page) {
    final oldPage = _pageController;
    final oldScroll = _scroll;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldPage?.dispose();
      oldScroll?.dispose();
    });
    _page = page;
    _pageController = PageController(initialPage: page);
    _scroll = ScrollController();
    _anchor = page;
    _generation++;
    _itemKeys.clear();
    _zoomed = false;
  }

  AppSettings get _settings => ref.read(settingsProvider);

  ReadingMode get _mode => effectiveMode(_session.comic, _settings);

  // ─────────────── 翻页与进度 ───────────────

  void _onPageChanged(int index, {bool force = false}) {
    final pages = _pages;
    final chapter = _chapter;
    if (pages == null || chapter == null) return;
    if (!force && index == _page) return;
    setState(() {
      _page = index;
      _zoomed = false;
    });
    final count = pages.pages.length;
    if (index >= count) {
      _onChapterEnd();
      return;
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), () async {
      await _session.saveProgress(chapter, index, count);
      if (await _session.markReadIfEnd(chapter, index, count)) _syncChapter();
    });
    _preload(index);
    if (index >= count - 3) _prefetchNext();
  }

  void _syncChapter() {
    final id = _chapter?.id;
    if (id == null || !mounted) return;
    setState(() => _chapter = _session.chapters.where((c) => c.id == id).firstOrNull ?? _chapter);
  }

  void _preload(int index) {
    final pages = _pages;
    final chapter = _chapter;
    if (pages == null || chapter == null) return;
    final until = math.min(pages.pages.length, index + 1 + _settings.preloadPages);
    for (var i = index + 1; i < until; i++) {
      _session.loadImage(chapter, pages.pages[i]).ignore();
    }
  }

  void _prefetchNext() {
    final chapter = _chapter;
    if (chapter == null) return;
    final next = _session.neighbour(chapter, 1, skipRead: _settings.skipReadChapters);
    if (next == null) return;
    _session.pages(next).then((pages) {
      if (pages.pages.isNotEmpty) _session.loadImage(next, pages.pages.first).ignore();
    }).ignore();
  }

  Future<void> _onChapterEnd() async {
    final chapter = _chapter;
    final pages = _pages;
    if (chapter == null || pages == null) return;
    if (pages.pages.isNotEmpty && await _session.markReadIfEnd(chapter, pages.pages.length - 1, pages.pages.length)) {
      _syncChapter();
    }
    if (!_settings.confirmAtChapterEnd && _nextChapter != null) await _goNextChapter();
  }

  Chapter? get _nextChapter {
    final chapter = _chapter;
    return chapter == null ? null : _session.neighbour(chapter, 1, skipRead: _settings.skipReadChapters);
  }

  Chapter? get _previousChapter {
    final chapter = _chapter;
    return chapter == null ? null : _session.neighbour(chapter, -1);
  }

  Future<void> _goNextChapter() async {
    final next = _nextChapter;
    if (next == null) {
      showMessage(context, '已经是最后一话了');
      return;
    }
    await _openChapter(next);
  }

  Future<void> _goPreviousChapter() async {
    final previous = _previousChapter;
    if (previous == null) {
      showMessage(context, '已经是第一话了');
      return;
    }
    await _openChapter(previous, fromEnd: true);
  }

  Future<void> _jumpToPage(int index) async {
    final mode = _mode;
    if (mode.isPaged) {
      final controller = _pageController;
      if (controller == null || !controller.hasClients) return;
      switch (_settings.pageTransition) {
        case PageTransition.slide:
          await controller.animateToPage(index, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        case PageTransition.fade:
          await _fade.reverse();
          controller.jumpToPage(index);
          await _fade.forward();
        case PageTransition.none:
          controller.jumpToPage(index);
      }
    } else {
      setState(() => _resetViewer(index));
      _onPageChanged(index, force: true);
    }
  }

  void _next() {
    final pages = _pages;
    if (pages == null) return;
    if (_mode.isPaged) {
      if (_page >= pages.pages.length) {
        _goNextChapter();
      } else {
        _jumpToPage(_page + 1);
      }
    } else {
      _scrollBy(1);
    }
  }

  void _previous() {
    if (_pages == null) return;
    if (_mode.isPaged) {
      if (_page <= 0) {
        _goPreviousChapter();
      } else {
        _jumpToPage(_page - 1);
      }
    } else {
      _scrollBy(-1);
    }
  }

  void _scrollBy(int direction) {
    final controller = _scroll;
    if (controller == null || !controller.hasClients) return;
    final position = controller.position;
    if (direction > 0 && position.pixels >= position.maxScrollExtent - 1) {
      _goNextChapter();
      return;
    }
    if (direction < 0 && position.pixels <= position.minScrollExtent + 1) {
      _goPreviousChapter();
      return;
    }
    final target = (position.pixels + direction * position.viewportDimension * 0.8).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (_settings.pageTransition == PageTransition.none) {
      controller.jumpTo(target);
    } else {
      controller.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    }
  }

  void _onTap(TapUpDetails details, Size size) {
    if (_menu) {
      _setMenu(false);
      return;
    }
    final settings = _settings;
    final mode = _mode;
    final action = tapActionAt(
      details.localPosition.dx / size.width,
      details.localPosition.dy / size.height,
      layout: settings.tapZoneLayout,
      invert: settings.invertTapping,
      rightToLeft: mode == ReadingMode.rightToLeft || mode == ReadingMode.continuousRightToLeft,
    );
    switch (action) {
      case TapAction.next:
        _next();
      case TapAction.previous:
        _previous();
      case TapAction.menu:
        _setMenu(true);
    }
  }

  void _setMenu(bool visible) {
    setState(() => _menu = visible);
    SystemChrome.setEnabledSystemUIMode(visible ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final volume = _settings.volumeKeyPaging;
    if (volume && key == LogicalKeyboardKey.audioVolumeDown) {
      _next();
      return KeyEventResult.handled;
    }
    if (volume && key == LogicalKeyboardKey.audioVolumeUp) {
      _previous();
      return KeyEventResult.handled;
    }
    final rtl = _mode == ReadingMode.rightToLeft || _mode == ReadingMode.continuousRightToLeft;
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.pageDown || key == LogicalKeyboardKey.space) {
      _next();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.pageUp) {
      _previous();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      rtl ? _previous() : _next();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      rtl ? _next() : _previous();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _menu) {
      _setMenu(false);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ─────────────── 连续模式：根据位置算出当前页 ───────────────

  bool _onScroll(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification || notification is ScrollEndNotification) {
      _updateVisiblePage();
    }
    return false;
  }

  void _updateVisiblePage() {
    final viewport = _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (viewport == null || !viewport.attached) return;
    final vertical = _mode == ReadingMode.webtoon;
    final line = vertical ? viewport.size.height * 0.4 : viewport.size.width * 0.5;
    for (final entry in _itemKeys.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) continue;
      final offset = box.localToGlobal(Offset.zero, ancestor: viewport);
      final start = vertical ? offset.dy : offset.dx;
      final extent = vertical ? box.size.height : box.size.width;
      if (line >= start && line < start + extent) {
        if (entry.key != _page) _onPageChanged(entry.key);
        return;
      }
    }
  }

  // ─────────────── 界面 ───────────────

  void _applyDeviceSettings(AppSettings settings, LibraryComic? comic) {
    final orientation = effectiveOrientation(comic, settings);
    if (orientation != _appliedOrientation) {
      _appliedOrientation = orientation;
      SystemChrome.setPreferredOrientations(switch (orientation) {
        ReaderOrientation.free => const <DeviceOrientation>[],
        ReaderOrientation.portrait => const <DeviceOrientation>[
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ],
        ReaderOrientation.landscape => const <DeviceOrientation>[
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ],
      });
    }
    if (settings.keepScreenOn != _appliedKeepOn) {
      _appliedKeepOn = settings.keepScreenOn;
      ref.read(systemBridgeProvider).setKeepScreenOn(settings.keepScreenOn);
    }
  }

  void _alternatives() =>
      showSources(context, title: _session.comic?.title, exclude: widget.sourceId, chapter: _chapter?.name);
  @override
  Widget build(BuildContext context) => ReadingClock(
    dao: ref.read(sourceKvDaoProvider),
    kind: '漫画',
    active: _pages != null && !_loading && _error == null,
    child: _content(context),
  );
  Widget _content(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final comic = ref.watch(libraryComicProvider(_key)).value ?? _session.comic;
    if (comic != null) _session.comic = comic;
    _applyDeviceSettings(settings, comic);
    final mode = effectiveMode(comic, settings);
    if (_builtMode != null && _builtMode != mode && _pages != null) {
      // 切换了阅读模式：在当前页重建阅读视图。
      final page = math.min(_page, _pages!.pages.length - 1).clamp(0, 1 << 30);
      _resetViewer(page);
    }
    _builtMode = mode;

    final pages = _pages;
    final chapter = _chapter;
    Widget body;
    // 出错时：还没有任何内容可显示，或者要打开的那一话没加载出来。
    if (_error != null && (pages == null || pages.chapter.id != chapter?.id)) {
      body = Column(
        children: [
          Expanded(
            child: ErrorView(
              error: _error!,
              sourceId: widget.sourceId,
              onRetry: chapter == null ? _init : () => _openChapter(chapter),
            ),
          ),
          SafeArea(
            child: TextButton(onPressed: _alternatives, child: const Text('换源')),
          ),
        ],
      );
    } else if (_loading || pages == null || chapter == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (pages.pages.isEmpty) {
      body = const Center(
        child: Text('这一话没有图片', style: TextStyle(color: Colors.white70)),
      );
    } else {
      body = mode.isPaged
          ? _buildPaged(mode, settings, chapter, pages)
          : _buildContinuous(mode, settings, chapter, pages);
      final matrix = readerColorMatrix(
        brightness: settings.readerBrightness,
        contrast: settings.readerContrast,
        saturation: settings.readerSaturation,
        grayscale: settings.readerGrayscale,
        invert: settings.readerInvertColors,
      );
      if (matrix != null) body = ColorFiltered(colorFilter: ColorFilter.matrix(matrix), child: body);
      final content = body;
      body = LayoutBuilder(
        builder: (context, constraints) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => _onTap(details, constraints.biggest),
          child: content,
        ),
      );
    }

    final count = pages?.pages.length ?? 0;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            FadeTransition(opacity: _fade, child: body),
            if (settings.showPageNumber && !_menu && count > 0 && _page < count)
              Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                child: IgnorePointer(
                  child: Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        child: Text('${_page + 1} / $count', style: const TextStyle(color: Colors.white, fontSize: 12)),
                      ),
                    ),
                  ),
                ),
              ),
            if (_menu) ..._buildMenu(context, mode, comic, chapter, count),
          ],
        ),
      ),
    );
  }

  Widget _buildPaged(ReadingMode mode, AppSettings settings, Chapter chapter, ChapterPages pages) {
    final fit = switch (settings.readerScaleType) {
      ReaderScaleType.fitScreen => ReaderImageFit.contain,
      ReaderScaleType.fitWidth => mode == ReadingMode.vertical ? ReaderImageFit.contain : ReaderImageFit.width,
      ReaderScaleType.original => ReaderImageFit.original,
    };
    return PageView.builder(
      key: ValueKey<String>('paged-$_generation-${mode.name}'),
      controller: _pageController,
      reverse: mode == ReadingMode.rightToLeft,
      scrollDirection: mode == ReadingMode.vertical ? Axis.vertical : Axis.horizontal,
      physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
      allowImplicitScrolling: true,
      itemCount: pages.pages.length + 1,
      onPageChanged: _onPageChanged,
      itemBuilder: (context, index) {
        if (index == pages.pages.length) {
          return Listener(onPointerSignal: isDesktop ? _wheel.handle : null, child: _chapterEnd(chapter));
        }
        final ref = pages.pages[index];
        final image = ReaderImage(
          onAlternative: _alternatives,
          identity: _session.cacheKeyOf(chapter, ref),
          load: ({bool forceRefresh = false}) => _session.loadImage(chapter, ref, forceRefresh: forceRefresh),
          fit: fit,
          cropBorders: settings.cropBordersPaged,
          pageNumber: index + 1,
        );
        return _ZoomablePage(
          key: ValueKey<String>('zoom-$_generation-$index'),
          onWheel: isDesktop ? _wheel.handle : null,
          onZoomChanged: (zoomed) {
            if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
          },
          child: fit == ReaderImageFit.contain
              ? image
              : LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight, minWidth: constraints.maxWidth),
                      child: Center(child: image),
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _buildContinuous(ReadingMode mode, AppSettings settings, Chapter chapter, ChapterPages pages) {
    final vertical = mode == ReadingMode.webtoon;
    final size = MediaQuery.sizeOf(context);
    final sidePadding = vertical
        ? webtoonSideInset(size.width, settings.webtoonSidePadding, isDesktop ? settings.webtoonMaxWidth : 0)
        : 0.0;
    final centerKey = ValueKey<String>('center-$_generation');

    Widget item(int index) {
      final key = _itemKeys.putIfAbsent(index, GlobalKey.new);
      if (index == pages.pages.length) {
        return KeyedSubtree(
          key: key,
          child: SizedBox(
            height: vertical ? size.height * 0.6 : null,
            width: vertical ? null : size.width * 0.8,
            child: _chapterEnd(chapter),
          ),
        );
      }
      final ref = pages.pages[index];
      final image = ReaderImage(
        onAlternative: _alternatives,
        identity: _session.cacheKeyOf(chapter, ref),
        load: ({bool forceRefresh = false}) => _session.loadImage(chapter, ref, forceRefresh: forceRefresh),
        fit: vertical ? ReaderImageFit.width : ReaderImageFit.height,
        cropBorders: settings.cropBordersWebtoon,
        pageNumber: index + 1,
      );
      return KeyedSubtree(
        key: key,
        child: vertical
            ? Padding(
                padding: EdgeInsets.symmetric(horizontal: sidePadding),
                child: image,
              )
            : image,
      );
    }

    return DesktopZoomGate(
      builder: (context, scaleEnabled) => InteractiveViewer(
        minScale: 1,
        maxScale: 3,
        scaleEnabled: scaleEnabled,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: SizedBox.expand(
            key: _viewportKey,
            child: CustomScrollView(
              key: ValueKey<String>('continuous-$_generation-${mode.name}'),
              controller: _scroll,
              center: centerKey,
              scrollDirection: vertical ? Axis.vertical : Axis.horizontal,
              reverse: mode == ReadingMode.continuousRightToLeft,
              scrollCacheExtent: const ScrollCacheExtent.viewport(1.5),
              slivers: <Widget>[
                SliverList.builder(itemCount: _anchor, itemBuilder: (context, i) => item(_anchor - 1 - i)),
                SliverList.builder(
                  key: centerKey,
                  itemCount: pages.pages.length + 1 - _anchor,
                  itemBuilder: (context, i) => item(_anchor + i),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chapterEnd(Chapter chapter) {
    final next = _nextChapter;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text('本话完', style: TextStyle(color: Colors.white54)),
            const SizedBox(height: 8),
            Text(
              chapter.name,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 18),
            ),
            const SizedBox(height: 24),
            if (next != null) ...<Widget>[
              const Text('下一话', style: TextStyle(color: Colors.white54)),
              const SizedBox(height: 8),
              Text(
                next.name,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _goNextChapter,
                icon: const Icon(Icons.skip_next),
                label: const Text('继续阅读'),
              ),
            ] else ...<Widget>[
              const Text('已经是最后一话了', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: () => context.pop(), child: const Text('返回详情')),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildMenu(BuildContext context, ReadingMode mode, LibraryComic? comic, Chapter? chapter, int count) {
    final theme = Theme.of(context);
    final background = theme.colorScheme.surfaceContainer.withValues(alpha: 0.95);
    final rtl = mode == ReadingMode.rightToLeft || mode == ReadingMode.continuousRightToLeft;
    final page = _page.clamp(0, math.max(0, count - 1));
    return <Widget>[
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: Material(
          color: background,
          child: SafeArea(
            bottom: false,
            child: ListTile(
              leading: IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back)),
              title: Text(comic?.title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                <String>[chapter?.name ?? '', if (_pages?.offline ?? false) '离线'].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (chapter != null)
                    IconButton(
                      tooltip: '书签',
                      onPressed: () async {
                        await ref.read(libraryDaoProvider).setBookmarked(<String>[chapter.id], !chapter.bookmarked);
                        await _session.refresh();
                        _syncChapter();
                      },
                      icon: Icon(chapter.bookmarked ? Icons.bookmark : Icons.bookmark_border),
                    ),
                  IconButton(
                    tooltip: '阅读设置',
                    onPressed: () => showReaderSettings(context, comicKey: _key),
                    icon: const Icon(Icons.tune),
                  ),
                  // 手机上进阅读器就沉浸显示，电脑上窗口全屏要手动切换。
                  if (isDesktop)
                    IconButton(
                      tooltip: ref.watch(fullScreenProvider) ? '退出全屏（F11）' : '全屏（F11）',
                      onPressed: () => ref.read(fullScreenProvider.notifier).toggle(),
                      icon: Icon(ref.watch(fullScreenProvider) ? Icons.fullscreen_exit : Icons.fullscreen),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Material(
          color: background,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: <Widget>[
                  IconButton(
                    tooltip: rtl ? '下一话' : '上一话',
                    onPressed: rtl
                        ? (_nextChapter == null ? null : _goNextChapter)
                        : (_previousChapter == null ? null : _goPreviousChapter),
                    icon: const Icon(Icons.skip_previous),
                  ),
                  Text('${page + 1}'),
                  Expanded(
                    child: count > 1
                        ? Directionality(
                            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                            child: Slider(
                              value: page.toDouble(),
                              max: (count - 1).toDouble(),
                              divisions: count - 1,
                              label: '${page + 1}',
                              onChanged: (value) => setState(() => _page = value.round()),
                              onChangeEnd: (value) => _jumpToPage(value.round()),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Text('$count'),
                  IconButton(
                    tooltip: rtl ? '上一话' : '下一话',
                    onPressed: rtl
                        ? (_previousChapter == null ? null : _goPreviousChapter)
                        : (_nextChapter == null ? null : _goNextChapter),
                    icon: const Icon(Icons.skip_next),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

/// 翻页模式里可以双指缩放的一页。放大后锁住翻页手势，缩回原样才能滑动翻页。
/// 电脑上滚轮交给 [onWheel] 翻页，按住 Ctrl 滚动才缩放。
class _ZoomablePage extends StatefulWidget {
  const _ZoomablePage({super.key, required this.child, required this.onZoomChanged, this.onWheel});

  final Widget child;
  final ValueChanged<bool> onZoomChanged;
  final PointerSignalEventListener? onWheel;

  @override
  State<_ZoomablePage> createState() => _ZoomablePageState();
}

class _ZoomablePageState extends State<_ZoomablePage> {
  final TransformationController _controller = TransformationController();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final zoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomed) {
        _zoomed = zoomed;
        widget.onZoomChanged(zoomed);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DesktopZoomGate(
      builder: (context, scaleEnabled) => Listener(
        onPointerSignal: widget.onWheel,
        child: InteractiveViewer(
          transformationController: _controller,
          minScale: 1,
          maxScale: 4,
          scaleEnabled: scaleEnabled,
          child: widget.child,
        ),
      ),
    );
  }
}
