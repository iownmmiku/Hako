import '../../core/database/app_db.dart';

/// 只能在官网看的章节（付费、提前看、官方连载外链）的网址，能在应用里看的返回 null。
/// 地址来自内容源，只认 http 和 https；已经下载好的照常在应用里看。
String? officialChapterUrl(Chapter chapter) {
  final url = chapter.externalUrl;
  if (url == null || chapter.downloadState == 'downloaded') return null;
  final uri = Uri.tryParse(url);
  return uri != null && (uri.isScheme('https') || uri.isScheme('http')) && uri.host.isNotEmpty ? url : null;
}

/// 章节列表的显示方式：排序和筛选。只影响显示，阅读顺序始终是源给出的顺序。
class ChapterFilter {
  const ChapterFilter({
    this.descending = true,
    this.unreadOnly = false,
    this.downloadedOnly = false,
    this.bookmarkedOnly = false,
    this.language,
    this.scanlator,
  });

  /// 最新的在上面（源给出的顺序反过来）。
  final bool descending;
  final bool unreadOnly;
  final bool downloadedOnly;
  final bool bookmarkedOnly;

  /// 只看某种语言 / 某个汉化组；null 表示不限。
  final String? language;
  final String? scanlator;

  bool get isFiltering => unreadOnly || downloadedOnly || bookmarkedOnly || language != null || scanlator != null;

  ChapterFilter copyWith({
    bool? descending,
    bool? unreadOnly,
    bool? downloadedOnly,
    bool? bookmarkedOnly,
    String? Function()? language,
    String? Function()? scanlator,
  }) {
    return ChapterFilter(
      descending: descending ?? this.descending,
      unreadOnly: unreadOnly ?? this.unreadOnly,
      downloadedOnly: downloadedOnly ?? this.downloadedOnly,
      bookmarkedOnly: bookmarkedOnly ?? this.bookmarkedOnly,
      language: language == null ? this.language : language(),
      scanlator: scanlator == null ? this.scanlator : scanlator(),
    );
  }

  /// [chapters] 是按阅读顺序（position 升序）排好的。
  List<Chapter> apply(List<Chapter> chapters) {
    final out = <Chapter>[
      for (final chapter in chapters)
        if ((!unreadOnly || chapter.readAt == null) &&
            (!downloadedOnly || chapter.downloadState == 'downloaded') &&
            (!bookmarkedOnly || chapter.bookmarked) &&
            (language == null || chapter.language == language) &&
            (scanlator == null || chapter.scanlator == scanlator))
          chapter,
    ];
    return descending ? out.reversed.toList() : out;
  }
}

/// 章节里出现过的语言 / 汉化组（不止一种时才值得给筛选）。
Set<String> languagesOf(List<Chapter> chapters) => <String>{
  for (final chapter in chapters) ?chapter.language,
};

Set<String> scanlatorsOf(List<Chapter> chapters) => <String>{
  for (final chapter in chapters) ?chapter.scanlator,
};

/// “继续阅读”该打开哪一话、第几页。
///
/// 上次读的那一话还没读完就接着读；读完了就找它后面第一话未读的；
/// 从没读过就从第一话未读的开始；全读完了回到第一话。
({Chapter chapter, int page})? continueTarget(LibraryComic? comic, List<Chapter> chapters) {
  if (chapters.isEmpty) return null;
  final lastId = comic?.lastReadChapterId;
  final lastIndex = lastId == null ? -1 : chapters.indexWhere((c) => c.id == lastId);
  if (lastIndex >= 0) {
    final last = chapters[lastIndex];
    if (last.readAt == null) return (chapter: last, page: last.lastPageRead);
    for (final chapter in chapters.skip(lastIndex + 1)) {
      if (chapter.readAt == null) return (chapter: chapter, page: chapter.lastPageRead);
    }
  }
  for (final chapter in chapters) {
    if (chapter.readAt == null) return (chapter: chapter, page: chapter.lastPageRead);
  }
  return (chapter: chapters.first, page: 0);
}

/// 有没有读过任何一话（决定按钮写“继续阅读”还是“开始阅读”）。
bool hasStarted(LibraryComic? comic, List<Chapter> chapters) =>
    comic?.lastReadChapterId != null || chapters.any((c) => c.readAt != null || c.lastPageRead > 0);
