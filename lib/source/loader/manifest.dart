import 'dart:convert';

/// 源包里的 manifest.json 不合规。
class ManifestException implements Exception {
  const ManifestException(this.message);

  final String message;

  @override
  String toString() => 'ManifestException: $message';
}

/// 内容源的清单。
class SourceManifest {
  const SourceManifest({
    required this.id,
    required this.name,
    required this.version,
    this.minAppVersion,
    this.author,
    this.lang,
    this.description,
    this.website,
    this.nsfw = false,
    this.enabledByDefault = true,
    this.capabilities = const <String>[],
    this.rateLimit,
    this.userAgent,
    this.raw = const <String, Object?>{},
  });

  /// id 只允许小写字母、数字、点、下划线和短横线，因为它会出现在目录名和数据库键里。
  static final RegExp idPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$');

  factory SourceManifest.parse(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      throw ManifestException('manifest.json 不是合法的 JSON：${error.message}');
    }
    if (decoded is! Map) {
      throw const ManifestException('manifest.json 的顶层应该是对象');
    }
    return SourceManifest.fromJson(decoded.cast<String, Object?>());
  }

  factory SourceManifest.fromJson(Map<String, Object?> json) {
    String required(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw ManifestException('manifest.json 缺少字段 $key');
      }
      return value.trim();
    }

    String? optional(String key) {
      final value = json[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    final id = required('id');
    if (!idPattern.hasMatch(id)) {
      throw ManifestException('源 id “$id” 只能由小写字母、数字、点、下划线和短横线组成');
    }
    final version = required('version');
    if (Version.tryParse(version) == null) {
      throw ManifestException('版本号 “$version” 格式不对，应该形如 1.2.0');
    }
    final minAppVersion = optional('minAppVersion');
    if (minAppVersion != null && Version.tryParse(minAppVersion) == null) {
      throw ManifestException('minAppVersion “$minAppVersion” 格式不对');
    }
    final rateLimit = json['rateLimit'];
    return SourceManifest(
      id: id,
      name: required('name'),
      version: version,
      minAppVersion: minAppVersion,
      author: optional('author'),
      lang: optional('lang'),
      description: optional('description'),
      website: optional('website'),
      nsfw: json['nsfw'] == true,
      enabledByDefault: json['enabledByDefault'] != false,
      capabilities: <String>[
        if (json['capabilities'] case final List<Object?> list)
          for (final item in list)
            if (item is String) item,
      ],
      rateLimit: rateLimit is num && rateLimit > 0 ? rateLimit.toDouble() : null,
      userAgent: optional('userAgent'),
      raw: json,
    );
  }

  final String id;
  final String name;
  final String version;
  final String? minAppVersion;
  final String? author;

  /// 内容语言，例如 zh、ja、multi。
  final String? lang;
  final String? description;
  final String? website;
  final bool nsfw;

  /// 首次安装时是否启用。要先填服务器地址才能用的源（如 Komga）设成 false，免得空着占探索页。
  /// 成人内容源不论这里怎么写都默认停用。
  final bool enabledByDefault;

  /// explore / search / category / read / tracking / login。
  final List<String> capabilities;

  /// 每秒最多请求数；不填表示不限。
  final double? rateLimit;

  /// 这个源要求的 User-Agent；不填用应用默认的浏览器 UA。
  final String? userAgent;
  final Map<String, Object?> raw;

  bool get canRead => capabilities.contains('read');
  bool get canTrack => capabilities.contains('tracking');

  /// 这个源能否在版本为 [appVersion] 的应用里运行。
  bool supportsApp(String appVersion) {
    final min = minAppVersion;
    if (min == null) return true;
    return Version.parse(appVersion) >= Version.parse(min);
  }

  String encode() => jsonEncode(raw);
}

/// 只比较数字部分的语义化版本号：1.2.10 > 1.2.9，1.2 == 1.2.0。
/// 预发布后缀（-beta.1）排在同号正式版之前。
class Version implements Comparable<Version> {
  const Version(this.parts, [this.preRelease]);

  static Version? tryParse(String text) {
    final match = RegExp(r'^v?(\d+(?:\.\d+){0,3})(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$')
        .firstMatch(text.trim());
    if (match == null) return null;
    return Version(
      match.group(1)!.split('.').map(int.parse).toList(growable: false),
      match.group(2),
    );
  }

  static Version parse(String text) {
    final version = tryParse(text);
    if (version == null) throw FormatException('版本号格式不对', text);
    return version;
  }

  final List<int> parts;
  final String? preRelease;

  @override
  int compareTo(Version other) {
    final length = parts.length > other.parts.length ? parts.length : other.parts.length;
    for (var i = 0; i < length; i++) {
      final a = i < parts.length ? parts[i] : 0;
      final b = i < other.parts.length ? other.parts[i] : 0;
      if (a != b) return a.compareTo(b);
    }
    if (preRelease == other.preRelease) return 0;
    if (preRelease == null) return 1;
    if (other.preRelease == null) return -1;
    return preRelease!.compareTo(other.preRelease!);
  }

  bool operator >(Version other) => compareTo(other) > 0;
  bool operator >=(Version other) => compareTo(other) >= 0;
  bool operator <(Version other) => compareTo(other) < 0;

  @override
  bool operator ==(Object other) => other is Version && compareTo(other) == 0;

  @override
  int get hashCode {
    // 1.2 与 1.2.0 相等，所以哈希时去掉末尾的 0。
    var end = parts.length;
    while (end > 0 && parts[end - 1] == 0) {
      end--;
    }
    return Object.hash(Object.hashAll(parts.take(end)), preRelease);
  }

  @override
  String toString() => preRelease == null ? parts.join('.') : '${parts.join('.')}-$preRelease';
}
