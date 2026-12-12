import '../loader/manifest.dart';
import 'models.dart';
import 'source_spec.dart';

/// 一个可用的内容源。界面和各个服务只依赖这个接口：
/// 真实实现是跑 JS 脚本的 `JsSource`，测试里换成纯 Dart 的假源。
abstract interface class MangaSource {
  SourceManifest get manifest;

  String get id;
  String get name;

  /// 源声明的各个区块。第一次取时会加载脚本。
  Future<SourceSpec> spec();

  /// 当前生效的设置值：用户保存过的值盖在默认值之上。
  Future<Map<String, Object?>> config();

  Future<void> saveSetting(String key, Object? value);

  /// 直接调用源里的某个方法，调试台用。[path] 形如 `comic.loadInfo`。
  Future<Object?> call(String path, List<Object?> args, {Duration? timeout});

  Future<ComicListPage> explore(int index, int page);

  /// [options] 按 searchOptions 的顺序给出每一项选中的值。
  Future<ComicListPage> search(String keyword, List<String> options, int page);

  Future<ComicListPage> categoryComics(String category, String? param, List<String> options, int page);

  Future<ComicListPage> ranking(String option, int page);

  Future<SourceComicDetails> loadInfo(String comicId);

  Future<List<SourcePage>> loadPages(String comicId, String chapterId);

  /// 有些源的图片地址要在真正加载前再解析一次（地址会过期，或者要额外请求）。
  Future<SourcePage> resolvePage(String comicId, String chapterId, SourcePage page);

  /// 当前登录的账号数据；未登录为 null。
  Future<Map<String, Object?>?> account();

  /// 用用户填写的字段登录，失败时抛 `SourceException`。
  Future<void> loginWithCookies(Map<String, String> fields);

  Future<void> logout();

  /// 追踪：按标题在追踪站点上找条目。
  Future<List<TrackCandidate>> trackSearch(String keyword);

  /// 追踪：读取远端的状态；没收藏过返回 null。
  Future<RemoteTrackState?> trackPull(String remoteId);

  /// 追踪：写入远端的状态。
  Future<void> trackPush(String remoteId, RemoteTrackState state);

  void dispose();
}

/// 追踪搜索的一个候选条目。
class TrackCandidate {
  const TrackCandidate({
    required this.id,
    required this.title,
    this.subtitle,
    this.cover,
    this.description,
  });

  factory TrackCandidate.fromJson(Object? json) {
    if (json is! Map) throw const SourceDataException('追踪条目应该是对象');
    final id = json['id'];
    if (id == null || '$id'.isEmpty) throw const SourceDataException('追踪条目缺少 id');
    String? text(Object? value) => value is String && value.isNotEmpty ? value : null;
    return TrackCandidate(
      id: '$id',
      title: text(json['title']) ?? '$id',
      subtitle: text(json['subtitle']),
      cover: text(json['cover']),
      description: text(json['description']),
    );
  }

  final String id;
  final String title;
  final String? subtitle;
  final String? cover;
  final String? description;
}

/// 追踪站点上一个条目的状态。
class RemoteTrackState {
  const RemoteTrackState({
    required this.status,
    this.progress = 0,
    this.score = 0,
    this.volumes = 0,
  });

  factory RemoteTrackState.fromJson(Object? json) {
    if (json is! Map) throw const SourceDataException('追踪状态应该是对象');
    int number(Object? value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;
    return RemoteTrackState(
      status: number(json['status']),
      progress: number(json['progress']),
      score: number(json['score']),
      volumes: number(json['volumes']),
    );
  }

  /// 追踪源自己定义的状态编号（见 `SourceSpec.trackStatuses`）。
  final int status;

  /// 读到的话数。
  final int progress;

  /// 评分，0 表示未评分。
  final int score;
  final int volumes;

  Map<String, Object?> toJson() => <String, Object?>{
    'status': status,
    'progress': progress,
    'score': score,
  };
}
