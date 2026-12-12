import 'package:mangaflow/source/api/manga_source.dart';
import 'package:mangaflow/source/api/models.dart';
import 'package:mangaflow/source/api/source_spec.dart';
import 'package:mangaflow/source/engine/source_runtime.dart';
import 'package:mangaflow/source/loader/manifest.dart';

/// 纯 Dart 的假内容源：数据都在内存里，调用会被记下来，方便断言。
class FakeSource implements MangaSource {
  FakeSource({
    String id = 'fake',
    String name = '测试源',
    List<String> capabilities = const <String>['explore', 'search', 'read'],
    this.fixedSpec,
    this.comics = const <SourceComic>[],
    Map<String, SourceComicDetails>? details,
    this.pageCount = 5,
    this.trackStatuses,
  }) : manifest = SourceManifest(
         id: id,
         name: name,
         version: '1.0.0',
         capabilities: capabilities,
       ),
       details = details ?? <String, SourceComicDetails>{};

  @override
  final SourceManifest manifest;

  final List<SourceComic> comics;
  final Map<String, SourceComicDetails> details;
  final int pageCount;
  final List<TrackStatusSpec>? trackStatuses;
  /// 给了就用它，否则按能力拼一个默认的。
  final SourceSpec? fixedSpec;

  final List<String> calls = <String>[];
  final Map<String, Object?> savedSettings = <String, Object?>{};
  final Map<String, RemoteTrackState> remoteTracks = <String, RemoteTrackState>{};
  Map<String, Object?>? loggedIn;

  /// 设置后，loadPages 对这些章节抛错（模拟下载失败）。
  final Set<String> failingChapters = <String>{};

  @override
  String get id => manifest.id;

  @override
  String get name => manifest.name;

  @override
  Future<SourceSpec> spec() async =>
      fixedSpec ??
      SourceSpec(
        explore: const <SourceExplorePart>[SourceExplorePart(index: 0, title: '最近更新')],
        searchOptions: const <SourceOption>[],
        canLoadInfo: true,
        canLoadPages: manifest.canRead,
        trackStatuses: trackStatuses,
        cookieLoginFields: manifest.capabilities.contains('login') ? const <String>['token'] : null,
      );

  @override
  Future<Map<String, Object?>> config() async => Map<String, Object?>.of(savedSettings);

  @override
  Future<void> saveSetting(String key, Object? value) async => savedSettings[key] = value;

  @override
  Future<Object?> call(String path, List<Object?> args, {Duration? timeout}) async {
    calls.add('call:$path');
    return <String, Object?>{'path': path, 'args': args};
  }

  @override
  Future<ComicListPage> explore(int index, int page) async {
    calls.add('explore:$index:$page');
    return ComicListPage(comics: page == 1 ? comics : const <SourceComic>[], maxPage: 1);
  }

  @override
  Future<ComicListPage> search(String keyword, List<String> options, int page) async {
    calls.add('search:$keyword:$page');
    final hits = comics.where((comic) => comic.title.contains(keyword)).toList();
    return ComicListPage(comics: page == 1 ? hits : const <SourceComic>[], maxPage: 1);
  }

  @override
  Future<ComicListPage> categoryComics(String category, String? param, List<String> options, int page) async {
    return ComicListPage(comics: comics, maxPage: 1);
  }

  @override
  Future<ComicListPage> ranking(String option, int page) async => ComicListPage(comics: comics, maxPage: 1);

  @override
  Future<SourceComicDetails> loadInfo(String comicId) async {
    calls.add('loadInfo:$comicId');
    final found = details[comicId];
    if (found == null) throw const SourceException('找不到', kind: 'parse');
    return found;
  }

  @override
  Future<List<SourcePage>> loadPages(String comicId, String chapterId) async {
    calls.add('loadPages:$comicId:$chapterId');
    if (failingChapters.contains(chapterId)) {
      throw const SourceException('图片服务器挂了', kind: 'network');
    }
    return <SourcePage>[
      for (var i = 0; i < pageCount; i++)
        SourcePage(index: i, url: 'https://img.test/$comicId/$chapterId/$i.jpg'),
    ];
  }

  @override
  Future<SourcePage> resolvePage(String comicId, String chapterId, SourcePage page) async => page;

  @override
  Future<Map<String, Object?>?> account() async => loggedIn;

  @override
  Future<void> loginWithCookies(Map<String, String> fields) async {
    if ((fields['token'] ?? '').isEmpty) {
      throw const SourceException('登录信息无效', kind: 'loginRequired');
    }
    loggedIn = <String, Object?>{'token': fields['token'], 'nickname': '测试用户'};
  }

  @override
  Future<void> logout() async => loggedIn = null;

  @override
  Future<List<TrackCandidate>> trackSearch(String keyword) async {
    calls.add('trackSearch:$keyword');
    return <TrackCandidate>[
      for (final comic in comics)
        if (comic.title.contains(keyword)) TrackCandidate(id: comic.id, title: comic.title, cover: comic.cover),
    ];
  }

  @override
  Future<RemoteTrackState?> trackPull(String remoteId) async {
    calls.add('trackPull:$remoteId');
    return remoteTracks[remoteId];
  }

  @override
  Future<void> trackPush(String remoteId, RemoteTrackState state) async {
    calls.add('trackPush:$remoteId:${state.status}:${state.progress}:${state.score}');
    remoteTracks[remoteId] = state;
  }

  bool disposed = false;

  @override
  void dispose() => disposed = true;
}

/// 造一份章节齐全的详情。
SourceComicDetails sampleDetails(String id, {int chapters = 3, String title = '测试漫画', bool readable = true}) {
  return SourceComicDetails(
    id: id,
    title: title,
    cover: 'https://img.test/$id/cover.jpg',
    authors: const <String>['作者甲'],
    description: '一段简介',
    tags: const <String, List<String>>{'类型': <String>['冒险', '奇幻']},
    status: 'ongoing',
    readable: readable,
    chapters: <SourceChapter>[
      for (var i = 1; i <= chapters; i++)
        SourceChapter(
          id: 'c$i',
          title: '第 $i 话',
          number: i.toDouble(),
          language: 'zh',
          publishedAt: DateTime.utc(2026, 1, i),
        ),
    ],
  );
}
