import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'manifest.dart';

/// 官方源仓库：GitHub 上 iownmmiku/Hako 仓库的 `repo/` 目录（由 `tool/pack_sources.mjs` 生成）。
///
/// 国内直连 GitHub 和 jsDelivr 主域名都不稳定，按顺序试几个 jsDelivr 节点，最后才是
/// raw.githubusercontent.com。几个地址内容相同，源包都有 sha256，从哪个节点下都一样。
const List<String> officialRepoUrls = <String>[
  'https://gcore.jsdelivr.net/gh/iownmmiku/Hako@main/repo/index.json',
  'https://testingcf.jsdelivr.net/gh/iownmmiku/Hako@main/repo/index.json',
  'https://cdn.jsdelivr.net/gh/iownmmiku/Hako@main/repo/index.json',
  'https://fastly.jsdelivr.net/gh/iownmmiku/Hako@main/repo/index.json',
  'https://raw.githubusercontent.com/iownmmiku/Hako/main/repo/index.json',
];

/// 是不是官方源仓库的某个地址。
bool isOfficialRepo(String url) => officialRepoUrls.contains(url.trim());

/// 源仓库索引里的一个源包。
class RepoEntry {
  const RepoEntry({
    required this.id,
    required this.name,
    required this.version,
    required this.url,
    this.mirrors = const <Uri>[],
    this.sha256,
    this.description,
    this.author,
    this.lang,
    this.nsfw = false,
    this.minAppVersion,
  });

  final String id;
  final String name;
  final String version;

  /// 源包 zip 的绝对地址（索引里写相对地址时已按索引地址解析好）。
  final Uri url;

  /// 同一个包在其他镜像上的地址。[url] 下载失败时依次尝试。
  final List<Uri> mirrors;

  /// 小写十六进制。给了就必须对得上。
  final String? sha256;
  final String? description;
  final String? author;
  final String? lang;
  final bool nsfw;
  final String? minAppVersion;

  bool supportsApp(String appVersion) {
    final min = minAppVersion;
    if (min == null) return true;
    final required = Version.tryParse(min);
    return required == null || Version.parse(appVersion) >= required;
  }
}

/// 源仓库：一个 `index.json` 列出若干源包及其 sha256。
///
/// 索引格式：`{"name": "...", "sources": [{id, name, version, url, sha256, ...}]}`，
/// 也接受直接是数组。`url` 可以是相对索引文件的地址。
class SourceRepository {
  SourceRepository(this.fetchBytes, {this.mirrorTimeout = const Duration(seconds: 12)});

  /// 下载一个地址的全部内容。
  final Future<Uint8List> Function(Uri url) fetchBytes;

  /// 有多个镜像时，单个镜像最多等这么久就换下一个。
  final Duration mirrorTimeout;

  /// 官方仓库上次成功的镜像，下次先试它。
  String? _preferredMirror;

  /// 读取仓库索引。官方仓库会按顺序尝试各个镜像。
  Future<List<RepoEntry>> fetchIndex(String indexUrl) {
    final url = indexUrl.trim();
    if (!isOfficialRepo(url)) return fetchIndexFrom(<String>[url]);
    final preferred = _preferredMirror ?? url;
    return fetchIndexFrom(<String>[preferred, for (final mirror in officialRepoUrls) if (mirror != preferred) mirror]);
  }

  /// 依次尝试 [urls]，用第一个能读到的索引。相对地址的源包会同时记下其余镜像上的地址。
  Future<List<RepoEntry>> fetchIndexFrom(List<String> urls) async {
    final bases = <Uri>[];
    for (final url in urls) {
      final uri = Uri.tryParse(url.trim());
      if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
        throw const ManifestException('仓库地址应该是 http(s) 链接');
      }
      bases.add(uri);
    }
    // 某个镜像被拦时可能返回一张 HTML 错误页，所以解析失败也换下一个；全都失败时报第一个错误。
    Object? firstError;
    StackTrace? firstStack;
    for (final (index, base) in bases.indexed) {
      try {
        final request = fetchBytes(base);
        final bytes = bases.length == 1 ? await request : await request.timeout(mirrorTimeout);
        final entries = parseIndex(
          utf8.decode(bytes, allowMalformed: true),
          base,
          mirrors: <Uri>[...bases.skip(index + 1), ...bases.take(index)],
        );
        if (isOfficialRepo(base.toString())) {
          final digest = RegExp(r'^[0-9a-f]{64}$');
          if (entries.isEmpty || entries.any((item) => !digest.hasMatch(item.sha256 ?? ''))) {
            throw const ManifestException('官方源仓库缺少有效的 SHA-256 校验信息');
          }
          _preferredMirror = base.toString();
        }
        return entries;
      } catch (error, stack) {
        firstError ??= error;
        firstStack ??= stack;
      }
    }
    Error.throwWithStackTrace(firstError!, firstStack!);
  }

  /// 解析索引。[mirrors] 是同一个仓库的其他索引地址，用来给相对地址的源包算出备用地址。
  static List<RepoEntry> parseIndex(String text, Uri base, {List<Uri> mirrors = const <Uri>[]}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      throw ManifestException('仓库索引不是合法的 JSON：${error.message}');
    }
    final list = switch (decoded) {
      List<Object?>() => decoded,
      {'sources': final List<Object?> sources} => sources,
      _ => throw const ManifestException('仓库索引里没有 sources 列表'),
    };
    bool web(Uri uri) => uri.isScheme('http') || uri.isScheme('https');
    final out = <RepoEntry>[];
    for (final item in list) {
      if (item is! Map) continue;
      String? text(String key) => item[key] is String && (item[key] as String).isNotEmpty ? item[key] as String : null;
      final id = text('id');
      final version = text('version');
      final url = text('url');
      if (id == null || version == null || url == null) continue;
      if (!SourceManifest.idPattern.hasMatch(id) || Version.tryParse(version) == null) continue;
      final resolved = base.resolve(url);
      if (!web(resolved)) continue;
      final relative = Uri.tryParse(url)?.hasScheme == false;
      out.add(
        RepoEntry(
          id: id,
          name: text('name') ?? id,
          version: version,
          url: resolved,
          mirrors: relative ? <Uri>[for (final mirror in mirrors) mirror.resolve(url)].where(web).toList() : const <Uri>[],
          sha256: text('sha256')?.toLowerCase(),
          description: text('description'),
          author: text('author'),
          lang: text('lang'),
          nsfw: item['nsfw'] == true,
          minAppVersion: text('minAppVersion'),
        ),
      );
    }
    return out;
  }

  /// 下载源包并核对 sha256。主地址失败时依次换镜像。
  Future<Uint8List> download(RepoEntry entry) async {
    final urls = <Uri>[entry.url, ...entry.mirrors];
    Object? firstError;
    StackTrace? firstStack;
    for (final url in urls) {
      try {
        final request = fetchBytes(url);
        final bytes = urls.length == 1 ? await request : await request.timeout(mirrorTimeout);
        verify(bytes, entry.sha256);
        return bytes;
      } catch (error, stack) {
        firstError ??= error;
        firstStack ??= stack;
      }
    }
    Error.throwWithStackTrace(firstError!, firstStack!);
  }

  static void verify(Uint8List bytes, String? expected) {
    if (expected == null) return;
    final actual = sha256.convert(bytes).toString();
    if (actual != expected) {
      throw ManifestException('源包校验失败：sha256 应为 $expected，实际是 $actual');
    }
  }
}
