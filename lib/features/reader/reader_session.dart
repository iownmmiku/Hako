import 'dart:io';

import '../../core/database/app_db.dart';
import '../../core/database/daos/activity_dao.dart';
import '../../core/database/daos/library_dao.dart';
import '../../core/image/image_cache.dart';
import '../../source/api/manga_source.dart';
import '../../source/api/models.dart';
import 'reader_logic.dart';

/// 阅读器里的一页：要么是已下载的本地文件，要么是源给的图片。
class ReaderPageRef {
  const ReaderPageRef({required this.index, this.page, this.file});

  final int index;
  final SourcePage? page;
  final File? file;
}

/// 一话的全部页。
class ChapterPages {
  const ChapterPages(this.chapter, this.pages, {this.offline = false});

  final Chapter chapter;
  final List<ReaderPageRef> pages;

  /// 读的是下载好的文件。
  final bool offline;
}

/// 读本地下载的文件。测试里可以换成假的。
typedef LocalPagesLoader = Future<List<File>?> Function(String sourceId, String comicId, String chapterId);

/// 阅读器背后不涉及界面的部分：章节顺序、取图、进度记录、读完标记。
class ReaderSession {
  ReaderSession({
    required this.sourceId,
    required this.comicId,
    required this.library,
    required this.activity,
    required this.imageCache,
    required this.openSource,
    required this.localPages,
    this.onChapterRead,
  });

  final String sourceId;
  final String comicId;
  final LibraryDao library;
  final ActivityDao activity;
  final ImageCacheService imageCache;
  final Future<MangaSource> Function() openSource;
  final LocalPagesLoader localPages;

  /// 某一话被标记为已读后调用（追踪自动同步用）。
  final Future<void> Function(String comicKey)? onChapterRead;

  String get key => comicKey(sourceId, comicId);

  LibraryComic? comic;
  List<Chapter> chapters = const <Chapter>[];
  final Map<String, Future<ChapterPages>> _pages = <String, Future<ChapterPages>>{};
  final Set<String> _markedRead = <String>{};

  /// 读出本地记录的漫画和章节；本地还没有时从源拉一次详情。
  Future<void> init() async {
    await refresh();
    if (chapters.isEmpty) {
      final source = await openSource();
      final details = await source.loadInfo(comicId);
      await library.saveDetails(sourceId, details, nsfw: source.manifest.nsfw);
      await refresh();
    }
  }

  Future<void> refresh() async {
    comic = await library.comic(key);
    chapters = await library.chapters(key);
  }

  Chapter? byChapterId(String chapterId) => chapters.where((c) => c.chapterId == chapterId).firstOrNull;

  /// 阅读顺序里相邻的一话。[skipRead] 时跳过已读的。
  Chapter? neighbour(Chapter current, int delta, {bool skipRead = false}) {
    var index = chapters.indexWhere((c) => c.id == current.id);
    if (index < 0) return null;
    while (true) {
      index += delta;
      if (index < 0 || index >= chapters.length) return null;
      final candidate = chapters[index];
      if (!skipRead || candidate.readAt == null) return candidate;
    }
  }

  /// 一话的页列表。同一话只取一次；失败的不缓存。
  Future<ChapterPages> pages(Chapter chapter) {
    final cached = _pages[chapter.id];
    if (cached != null) return cached;
    final loading = _load(chapter);
    _pages[chapter.id] = loading;
    loading.then<void>((_) {}, onError: (Object _) => _pages.remove(chapter.id));
    return loading;
  }

  void forget(Chapter chapter) => _pages.remove(chapter.id);

  Future<ChapterPages> _load(Chapter chapter) async {
    final local = await localPages(sourceId, comicId, chapter.chapterId);
    if (local != null && local.isNotEmpty) {
      return ChapterPages(chapter, <ReaderPageRef>[
        for (final (index, file) in local.indexed) ReaderPageRef(index: index, file: file),
      ], offline: true);
    }
    final source = await openSource();
    final pages = await source.loadPages(comicId, chapter.chapterId);
    return ChapterPages(chapter, <ReaderPageRef>[
      for (final (index, page) in pages.indexed) ReaderPageRef(index: index, page: page),
    ]);
  }

  String cacheKeyOf(Chapter chapter, ReaderPageRef ref) => 'page|$sourceId|$comicId|${chapter.chapterId}|${ref.index}';

  /// 取一页图片的本地文件：下载好的直接用，否则走磁盘缓存，必要时先让源解析真实地址。
  Future<File> loadImage(Chapter chapter, ReaderPageRef ref, {bool forceRefresh = false}) async {
    final file = ref.file;
    if (file != null) return file;
    final cacheKey = cacheKeyOf(chapter, ref);
    if (!forceRefresh) {
      final cached = imageCache.fileFor(cacheKey);
      if (await cached.exists()) return cached;
    }
    final source = await openSource();
    var page = ref.page!;
    if ((await source.spec()).hasResolvePage) {
      page = await source.resolvePage(comicId, chapter.chapterId, page);
    }
    return imageCache.fetch(
      ImageRequest(cacheKey: cacheKey, url: page.url, sourceId: sourceId, headers: page.headers),
      forceRefresh: forceRefresh,
    );
  }

  /// 记下读到哪一页（书架进度 + 历史）。
  Future<void> saveProgress(Chapter chapter, int page, int pageCount) async {
    await library.saveProgress(comicKey: key, chapterId: chapter.id, chapterName: chapter.name, page: page);
    final comic = this.comic;
    await activity.recordHistory(
      comicKey: key,
      sourceId: sourceId,
      title: comic?.title ?? chapter.name,
      cover: comic?.cover,
      author: comic?.author,
      chapterId: chapter.id,
      chapterName: chapter.name,
      page: page,
      pageCount: pageCount,
    );
  }

  /// 读到倒数第二页时把这一话标记为已读。返回这次是否新标记了。
  Future<bool> markReadIfEnd(Chapter chapter, int page, int pageCount) async {
    if (!reachedChapterEnd(page, pageCount)) return false;
    if (chapter.readAt != null || !_markedRead.add(chapter.id)) return false;
    await library.markRead(<String>[chapter.id], true);
    await refresh();
    await onChapterRead?.call(key);
    return true;
  }
}
