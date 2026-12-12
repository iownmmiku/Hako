import 'dart:io';

import 'api/manga_source.dart';
import 'api/models.dart';
import 'api/source_spec.dart';
import 'engine/source_runtime.dart';
import 'host/source_host.dart';
import 'loader/manifest.dart';

/// 跑 JS 脚本的内容源：调用都带上当前的设置值和账号，返回值经过宽容解析变成 Dart 模型。
class JsSource implements MangaSource {
  JsSource({
    required this.manifest,
    required this.runtime,
    required this.host,
    required this.appVersion,
  });

  @override
  final SourceManifest manifest;
  final SourceRuntime runtime;
  final SourceHost host;
  final String appVersion;

  @override
  String get id => manifest.id;
  @override
  String get name => manifest.name;

  SourceSpec? _spec;

  /// 源声明的各个区块。第一次取时会加载脚本。
  @override
  Future<SourceSpec> spec() async {
    return _spec ??= SourceSpec.fromJson((await runtime.describe()).cast<String, Object?>());
  }

  /// 当前生效的设置值：用户保存过的值盖在默认值之上。
  @override
  Future<Map<String, Object?>> config() async {
    final spec = await this.spec();
    return <String, Object?>{...spec.defaultConfig, ...await host.loadConfig()};
  }

  Future<SourceCallContext> _context() async => SourceCallContext(
    config: (await config()).cast<String, dynamic>(),
    account: (await host.loadAccount())?.cast<String, dynamic>(),
    app: <String, dynamic>{
      'version': appVersion,
      'platform': Platform.operatingSystem,
      'locale': 'zh-CN',
    },
  );

  /// 直接调用源里的某个方法，调试台用。[path] 形如 `comic.loadInfo`。
  @override
  Future<Object?> call(String path, List<Object?> args, {Duration? timeout}) async {
    return runtime.invoke(path, args, context: await _context(), timeout: timeout);
  }

  @override
  Future<ComicListPage> explore(int index, int page) async {
    return ComicListPage.fromJson(await call('explore.$index.load', <Object?>[page]));
  }

  /// [options] 按 searchOptions 的顺序给出每一项选中的值。
  @override
  Future<ComicListPage> search(String keyword, List<String> options, int page) async {
    return ComicListPage.fromJson(await call('search.load', <Object?>[keyword, options, page]));
  }

  @override
  Future<ComicListPage> categoryComics(
    String category,
    String? param,
    List<String> options,
    int page,
  ) async {
    return ComicListPage.fromJson(
      await call('categoryComics.load', <Object?>[category, param, options, page]),
    );
  }

  @override
  Future<ComicListPage> ranking(String option, int page) async {
    return ComicListPage.fromJson(await call('categoryComics.ranking.load', <Object?>[option, page]));
  }

  @override
  Future<SourceComicDetails> loadInfo(String comicId) async {
    return SourceComicDetails.fromJson(
      await call('comic.loadInfo', <Object?>[comicId]),
      id: comicId,
    );
  }

  @override
  Future<List<SourcePage>> loadPages(String comicId, String chapterId) async {
    return SourcePage.listFromJson(await call('comic.loadPages', <Object?>[comicId, chapterId]));
  }

  /// 有些源的图片地址要在真正加载前再解析一次（地址会过期，或者要额外请求）。
  @override
  Future<SourcePage> resolvePage(String comicId, String chapterId, SourcePage page) async {
    if (!(await spec()).hasResolvePage) return page;
    final resolved = await call('comic.resolvePage', <Object?>[comicId, chapterId, page.toJson()]);
    return resolved == null ? page : SourcePage.fromJson(resolved, fallbackIndex: page.index);
  }

  @override
  Future<void> saveSetting(String key, Object? value) => host.saveSetting(key, value);

  @override
  Future<Map<String, Object?>?> account() => host.loadAccount();

  /// 用用户填写的字段登录。源的 validate 返回账号数据（对象）表示成功，返回假值表示失败。
  @override
  Future<void> loginWithCookies(Map<String, String> fields) async {
    final result = await call('login.loginWithCookies.validate', <Object?>[fields]);
    if (result == null || result == false) {
      throw const SourceException('登录信息无效', kind: 'loginRequired');
    }
    await host.saveAccount(result is Map ? result : fields);
  }

  @override
  Future<void> logout() async {
    await host.saveAccount(null);
    await host.http.clearCookies(id);
  }

  // ─────────────── 追踪 ───────────────

  @override
  Future<List<TrackCandidate>> trackSearch(String keyword) async {
    final raw = await call('tracking.search', <Object?>[keyword]);
    if (raw is! List) return const <TrackCandidate>[];
    final out = <TrackCandidate>[];
    for (final item in raw) {
      try {
        out.add(TrackCandidate.fromJson(item));
      } on SourceDataException {
        // 跳过坏掉的条目。
      }
    }
    return out;
  }

  @override
  Future<RemoteTrackState?> trackPull(String remoteId) async {
    final raw = await call('tracking.pull', <Object?>[remoteId]);
    return raw == null ? null : RemoteTrackState.fromJson(raw);
  }

  @override
  Future<void> trackPush(String remoteId, RemoteTrackState state) async {
    await call('tracking.push', <Object?>[remoteId, state.toJson()]);
  }

  @override
  void dispose() => runtime.dispose();
}
