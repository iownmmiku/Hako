import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'manifest.dart';

/// 源仓库索引里的一个源包。
class RepoEntry {
  const RepoEntry({
    required this.id,
    required this.name,
    required this.version,
    required this.url,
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
  SourceRepository(this.fetchBytes);

  /// 下载一个地址的全部内容。
  final Future<Uint8List> Function(Uri url) fetchBytes;

  Future<List<RepoEntry>> fetchIndex(String indexUrl) async {
    final uri = Uri.tryParse(indexUrl.trim());
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      throw const ManifestException('仓库地址应该是 http(s) 链接');
    }
    final bytes = await fetchBytes(uri);
    return parseIndex(utf8.decode(bytes, allowMalformed: true), uri);
  }

  static List<RepoEntry> parseIndex(String text, Uri base) {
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
      if (!(resolved.isScheme('http') || resolved.isScheme('https'))) continue;
      out.add(
        RepoEntry(
          id: id,
          name: text('name') ?? id,
          version: version,
          url: resolved,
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

  /// 下载源包并核对 sha256。
  Future<Uint8List> download(RepoEntry entry) async {
    final bytes = await fetchBytes(entry.url);
    verify(bytes, entry.sha256);
    return bytes;
  }

  static void verify(Uint8List bytes, String? expected) {
    if (expected == null) return;
    final actual = sha256.convert(bytes).toString();
    if (actual != expected) {
      throw ManifestException('源包校验失败：sha256 应为 $expected，实际是 $actual');
    }
  }
}
