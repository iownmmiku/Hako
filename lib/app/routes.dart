/// 路由路径集中在这里，避免散落在各处的字符串拼错。
///
/// 漫画、章节的 id 来自内容源，可能带任意字符，所以都放在查询参数里传。
abstract final class AppRoutes {
  AppRoutes._();

  static const String library = '/library';
  static const String explore = '/explore';
  static const String activity = '/activity';
  static const String me = '/me';

  static const String appearance = '/settings/appearance';
  static const String readerSettings = '/settings/reader';
  static const String librarySettings = '/settings/library';
  static const String networkSettings = '/settings/network';
  static const String trackingSettings = '/settings/tracking';
  static const String dataSettings = '/settings/data';
  static const String diagnostics = '/settings/diagnostics';
  static const String about = '/settings/about';

  static const String sources = '/sources';
  static const String sourceDetailPath = '/sources/detail';
  static const String sourceRepo = '/sources/repo';
  static const String debuggerPath = '/sources/debug';

  static const String searchPath = '/search';
  static const String comicPath = '/comic';
  static const String readerPath = '/reader';
  static const String categoryPath = '/browse/category';
  static const String categoryComicsPath = '/browse/category/comics';
  static const String rankingPath = '/browse/ranking';
  static const String downloads = '/downloads';
  static const String animeSources = '/settings/anime-sources';
  static const String animePlayPath = '/anime/play';

  static String _with(String path, Map<String, String?> query) {
    final params = <String, String>{
      for (final entry in query.entries)
        if (entry.value != null && entry.value!.isNotEmpty) entry.key: entry.value!,
    };
    return Uri(path: path, queryParameters: params.isEmpty ? null : params).toString();
  }

  static String sourceDetail(String sourceId) => _with(sourceDetailPath, <String, String?>{'id': sourceId});

  static String debugger({String? sourceId}) => _with(debuggerPath, <String, String?>{'source': sourceId});

  /// [readableOnly] 只在能阅读的源里搜（跨源找同名作品时用）。
  static String search({String? sourceId, String? query, bool readableOnly = false}) => _with(
    searchPath,
    <String, String?>{'source': sourceId, 'q': query, 'readable': readableOnly ? '1' : null},
  );

  static String comic(String sourceId, String comicId) =>
      _with(comicPath, <String, String?>{'source': sourceId, 'id': comicId});

  static String reader(String sourceId, String comicId, String chapterId, {int? page}) => _with(
    readerPath,
    <String, String?>{'source': sourceId, 'comic': comicId, 'chapter': chapterId, 'page': page?.toString()},
  );

  static String category(String sourceId) => _with(categoryPath, <String, String?>{'source': sourceId});

  static String categoryComics(String sourceId, String category, String? param) => _with(
    categoryComicsPath,
    <String, String?>{'source': sourceId, 'category': category, 'param': param},
  );

  static String ranking(String sourceId) => _with(rankingPath, <String, String?>{'source': sourceId});

  /// 为 Bangumi 条目找播放源。[names] 是搜索时可选的其他名字（原名等），按行分隔。
  static String animePlay(String subjectId, String title, {List<String> names = const <String>[]}) => _with(
    animePlayPath,
    <String, String?>{'subject': subjectId, 'title': title, 'names': names.where((n) => n != title).join('\n')},
  );
}
