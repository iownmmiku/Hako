import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_info.dart';
import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../source/loader/manifest.dart';
import '../../source/loader/source_repository.dart';
import '../../source/providers.dart';
import '../shared/error_view.dart';
import '../sources/source_repo_page.dart';

/// 发布次元匣的 GitHub 仓库。
const String releaseRepo = 'iownmmiku/Hako';

/// GitHub 上发布的一个版本。
class AppRelease {
  const AppRelease({required this.version, required this.page, this.notes, this.publishedAt});

  /// 不带 v 前缀，例如 0.1.3。
  final String version;

  /// 下载页。
  final Uri page;

  /// 更新说明。从 jsDelivr 取到的版本没有说明。
  final String? notes;
  final DateTime? publishedAt;

  bool isNewerThan(String current) {
    final latest = Version.tryParse(version);
    final now = Version.tryParse(current);
    return latest != null && now != null && latest > now;
  }
}

Uri releasePage(String version) => Uri.parse('https://github.com/$releaseRepo/releases/tag/v$version');

/// 解析 GitHub API `releases/latest` 的返回。草稿和预发布不算。
AppRelease? parseGithubRelease(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (json is! Map || json['draft'] == true || json['prerelease'] == true) return null;
  final tag = json['tag_name'];
  if (tag is! String) return null;
  final version = tag.startsWith('v') ? tag.substring(1) : tag;
  if (Version.tryParse(version) == null) return null;
  final html = json['html_url'];
  final page = html is String ? Uri.tryParse(html) : null;
  final body = json['body'];
  final published = json['published_at'];
  return AppRelease(
    version: version,
    page: page != null && page.isScheme('https') ? page : releasePage(version),
    notes: body is String && body.trim().isNotEmpty ? body.trim() : null,
    publishedAt: published is String ? DateTime.tryParse(published) : null,
  );
}

/// 解析 jsDelivr 数据接口（`/v1/packages/gh/<仓库>`）列出的标签，取最高的正式版。
AppRelease? parseJsdelivrVersions(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return null;
  }
  final versions = json is Map ? json['versions'] : null;
  if (versions is! List) return null;
  Version? best;
  String? bestText;
  for (final item in versions) {
    final value = item is Map ? item['version'] : null;
    if (value is! String) continue;
    final version = Version.tryParse(value);
    if (version == null || version.preRelease != null) continue;
    if (best == null || version > best) {
      best = version;
      bestText = value.startsWith('v') ? value.substring(1) : value;
    }
  }
  return bestText == null ? null : AppRelease(version: bestText, page: releasePage(bestText));
}

/// 查最新版本：先问 GitHub API，连不上时问 jsDelivr（只有版本号）。
Future<AppRelease> fetchLatestRelease(
  Future<Uint8List> Function(Uri url) fetch, {
  Duration timeout = const Duration(seconds: 12),
}) async {
  Object? firstError;
  StackTrace? firstStack;
  final attempts = <(Uri, AppRelease? Function(String))>[
    (Uri.parse('https://api.github.com/repos/$releaseRepo/releases/latest'), parseGithubRelease),
    (Uri.parse('https://data.jsdelivr.com/v1/packages/gh/$releaseRepo'), parseJsdelivrVersions),
  ];
  for (final (url, parse) in attempts) {
    try {
      final bytes = await fetch(url).timeout(timeout);
      final release = parse(utf8.decode(bytes, allowMalformed: true));
      if (release != null) return release;
      firstError ??= FormatException('没有读到版本信息', url.toString());
    } catch (error, stack) {
      firstError ??= error;
      firstStack ??= stack;
    }
  }
  Error.throwWithStackTrace(firstError!, firstStack ?? StackTrace.current);
}

/// 已装的源里，仓库有更高版本、并且当前应用能用的。
List<RepoEntry> pendingSourceUpdates(List<RepoEntry> entries, List<InstalledSource> installed, String appVersion) {
  final current = <String, String>{for (final row in installed) row.id: row.version};
  return <RepoEntry>[
    for (final entry in entries)
      if (current[entry.id] case final version?)
        if (Version.tryParse(version) case final have? when Version.parse(entry.version) > have && entry.supportsApp(appVersion))
          entry,
  ];
}

/// 用户在源仓库页填的地址；没填过就用官方仓库。
Future<String> currentRepoUrl(Ref ref) async {
  final saved = await ref.read(sourceKvDaoProvider).read(SourceRepoPage.kvOwner, SourceRepoPage.kvKey);
  return saved == null || saved.trim().isEmpty ? officialRepoUrls.first : saved.trim();
}

/// 检查到的更新：次元匣的新版本和可以更新的内容源。
class UpdateHints {
  const UpdateHints({this.release, this.sources = const <RepoEntry>[]});

  /// 比当前版本新的发布；没有新版本时为 null。
  final AppRelease? release;
  final List<RepoEntry> sources;

  bool get any => release != null || sources.isNotEmpty;
}

/// 保存检查结果。只在启动（开了自动检查时）或用户手动检查时联网，页面只读结果。
class UpdateHintsNotifier extends Notifier<UpdateHints> {
  @override
  UpdateHints build() => const UpdateHints();

  /// 查次元匣的最新版本。返回查到的版本，不管是否比当前新。
  Future<AppRelease> checkApp() async {
    final release = await fetchLatestRelease(ref.read(downloadBytesProvider));
    state = UpdateHints(release: release.isNewerThan(appVersion) ? release : null, sources: state.sources);
    return release;
  }

  int _generation = 0;
  String? _repository;
  List<RepoEntry> _index = const [];

  Future<List<RepoEntry>> checkSources() async {
    final generation = ++_generation;
    await ref.read(sourcesReadyProvider.future);
    final url = await currentRepoUrl(ref);
    final entries = await ref.read(sourceRepositoryProvider).fetchIndex(url);
    if (await currentRepoUrl(ref) != url || generation != _generation) return state.sources;
    _repository = url;
    _index = entries;
    return _refresh();
  }

  int _revision = 0;
  Future<List<RepoEntry>> _refresh() async {
    final revision = ++_revision;
    final installed = await ref.read(sourceManagerProvider).all();
    if (revision != _revision) return state.sources;
    final pending = pendingSourceUpdates(_index, installed, appVersion);
    state = UpdateHints(release: state.release, sources: pending);
    return pending;
  }

  Future<void> selectRepository(String url, List<RepoEntry> entries, bool Function() active) async {
    final generation = ++_generation;
    final dao = ref.read(sourceKvDaoProvider);
    await dao.attachedDatabase.transaction(() async {
      await dao.write(SourceRepoPage.kvOwner, SourceRepoPage.kvKey, url);
      if (!active() || generation != _generation) throw const ManifestException('仓库选择已变化');
    });
    if (generation != _generation) return;
    _repository = url;
    _index = entries;
    state = UpdateHints(release: state.release);
    await _refresh();
  }

  Future<void> installedChanged(String id) async {
    ref.invalidate(mangaSourceProvider(id));
    if (_repository != null) await _refresh();
  }

  Future<void> checkAll() async {
    final log = ref.read(loggerProvider);
    Future<void> run(String name, Future<Object?> Function() check) async {
      try {
        await check();
      } catch (error) {
        log.w('update', '检查$name失败', error);
      }
    }

    await Future.wait([run('次元匣新版本', checkApp), run('内容源更新', checkSources)]);
  }

  /// 批量更新只接受仍在当前仓库提示中的项目，下载完成后再次确认。
  Future<List<String>> installSources(List<RepoEntry> entries) async {
    final repo = ref.read(sourceRepositoryProvider);
    final manager = ref.read(sourceManagerProvider);
    final failures = <String>[];
    final url = _repository;
    for (final entry in entries) {
      Future<bool> current() async =>
          url != null && await currentRepoUrl(ref) == url && _repository == url && state.sources.contains(entry);
      try {
        final row = await manager.find(entry.id);
        if (!await current() || row == null || Version.parse(row.version) >= Version.parse(entry.version)) {
          if (url != await currentRepoUrl(ref) && _repository == url) {
            _generation++;
            _index = const [];
            _repository = null;
            state = UpdateHints(release: state.release);
          }
          throw const ManifestException('更新提示已过期，已跳过');
        }
        final bytes = await repo.download(entry);
        await manager.installZip(bytes, expected: entry, updateOnly: true, stillCurrent: current);
        ref.invalidate(mangaSourceProvider(entry.id));
      } on ManifestException catch (error) {
        failures.add('${entry.name}：${error.message}');
      } catch (error) {
        failures.add('${entry.name}：${describeError(error)}');
      }
    }
    await _refresh();
    return failures;
  }
}

final NotifierProvider<UpdateHintsNotifier, UpdateHints> updateHintsProvider =
    NotifierProvider<UpdateHintsNotifier, UpdateHints>(UpdateHintsNotifier.new);
