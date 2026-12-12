// 内容源返回给宿主的数据模型。
//
// 源脚本交来的都是 JSON，字段可能缺、类型可能不对（写源的人难免手滑），所以这里的
// 解析一律宽容：认不出的字段当作没有，只有缺了就无法继续的字段（例如漫画 id）才报错。

/// 源返回的数据缺了必需字段，或者结构完全不对。
class SourceDataException implements Exception {
  const SourceDataException(this.message);

  final String message;

  @override
  String toString() => 'SourceDataException: $message';
}

/// 列表里的一部漫画（探索、搜索、分类的结果项）。
class SourceComic {
  const SourceComic({
    required this.id,
    required this.title,
    this.subtitle,
    this.cover,
    this.tags = const <String>[],
    this.description,
    this.status,
    this.language,
    this.score,
    this.extra = const <String, Object?>{},
  });

  factory SourceComic.fromJson(Object? json) {
    final map = _map(json, '漫画');
    final id = _string(map['id']);
    if (id == null || id.isEmpty) {
      throw const SourceDataException('漫画缺少 id');
    }
    return SourceComic(
      id: id,
      title: _string(map['title']) ?? id,
      subtitle: _string(map['subtitle'] ?? map['subTitle'] ?? map['author']),
      cover: _string(map['cover']),
      tags: _stringList(map['tags']),
      description: _string(map['description']),
      status: _string(map['status']),
      language: _string(map['language']),
      score: _double(map['score'] ?? map['stars']),
      extra: _extra(map['extra']),
    );
  }

  final String id;
  final String title;

  /// 副标题，通常是作者。
  final String? subtitle;
  final String? cover;
  final List<String> tags;
  final String? description;
  final String? status;
  final String? language;

  /// 评分，0–10。
  final double? score;
  final Map<String, Object?> extra;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'subtitle': ?subtitle,
    'cover': ?cover,
    if (tags.isNotEmpty) 'tags': tags,
    'description': ?description,
    'status': ?status,
    'language': ?language,
    'score': ?score,
    if (extra.isNotEmpty) 'extra': extra,
  };
}

/// 一页漫画列表。
class ComicListPage {
  const ComicListPage({required this.comics, this.maxPage});

  factory ComicListPage.fromJson(Object? json) {
    // 允许源直接返回数组，等价于“只有这一页”。
    if (json is List) {
      return ComicListPage(comics: _comics(json), maxPage: 1);
    }
    final map = _map(json, '漫画列表');
    return ComicListPage(
      comics: _comics(map['comics']),
      maxPage: _int(map['maxPage']),
    );
  }

  final List<SourceComic> comics;

  /// 总页数；源不知道时为 null，界面按“还有下一页，直到拿到空页”处理。
  final int? maxPage;

  bool hasNextAfter(int page) {
    if (maxPage != null) return page < maxPage!;
    return comics.isNotEmpty;
  }

  static List<SourceComic> _comics(Object? raw) {
    if (raw is! List) return const <SourceComic>[];
    final out = <SourceComic>[];
    for (final item in raw) {
      try {
        out.add(SourceComic.fromJson(item));
      } on SourceDataException {
        // 单个条目坏了不影响整页。
      }
    }
    return out;
  }
}

/// 章节。
class SourceChapter {
  const SourceChapter({
    required this.id,
    required this.title,
    this.volume,
    this.number,
    this.scanlator,
    this.language,
    this.publishedAt,
    this.pageCount,
    this.url,
    this.externalUrl,
    this.extra = const <String, Object?>{},
  });

  factory SourceChapter.fromJson(Object? json) {
    final map = _map(json, '章节');
    final id = _string(map['id']);
    if (id == null || id.isEmpty) {
      throw const SourceDataException('章节缺少 id');
    }
    return SourceChapter(
      id: id,
      title: _string(map['title'] ?? map['name']) ?? id,
      volume: _string(map['volume']),
      number: _double(map['number'] ?? map['chapter']),
      scanlator: _string(map['scanlator'] ?? map['group']),
      language: _string(map['language']),
      publishedAt: _date(map['publishedAt'] ?? map['date'] ?? map['uploadTime']),
      pageCount: _int(map['pageCount'] ?? map['pages']),
      url: _string(map['url']),
      externalUrl: _string(map['externalUrl']),
      extra: _extra(map['extra']),
    );
  }

  final String id;
  final String title;

  /// 卷名或卷号，没有分卷时为 null。
  final String? volume;

  /// 话号，可能带小数。
  final double? number;

  /// 汉化组 / 扫图组。
  final String? scanlator;
  final String? language;
  final DateTime? publishedAt;
  final int? pageCount;
  final String? url;

  /// 只能在外部站点阅读时给出的地址（例如 MangaDex 上的官方连载链接）。
  final String? externalUrl;
  final Map<String, Object?> extra;

  bool get readableInApp => externalUrl == null;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'volume': ?volume,
    'number': ?number,
    'scanlator': ?scanlator,
    'language': ?language,
    'publishedAt': ?publishedAt?.toIso8601String(),
    'pageCount': ?pageCount,
    'url': ?url,
    'externalUrl': ?externalUrl,
    if (extra.isNotEmpty) 'extra': extra,
  };
}

/// 漫画详情。
class SourceComicDetails {
  const SourceComicDetails({
    required this.id,
    required this.title,
    this.subtitle,
    this.cover,
    this.description,
    this.authors = const <String>[],
    this.tags = const <String, List<String>>{},
    this.status,
    this.url,
    this.altTitles = const <String>[],
    this.score,
    this.rank,
    this.updatedAt,
    this.chapters = const <SourceChapter>[],
    this.readable = true,
    this.info = const <SourceInfoItem>[],
    this.extra = const <String, Object?>{},
  });

  /// [id] 由宿主传入：源返回的详情里不一定带 id。
  factory SourceComicDetails.fromJson(Object? json, {required String id}) {
    final map = _map(json, '漫画详情');
    final chapters = <SourceChapter>[];
    final rawChapters = map['chapters'];
    if (rawChapters is List) {
      for (final item in rawChapters) {
        try {
          chapters.add(SourceChapter.fromJson(item));
        } on SourceDataException {
          // 跳过坏掉的章节。
        }
      }
    }
    final authors = map['authors'] ?? map['author'];
    return SourceComicDetails(
      id: _string(map['id']) ?? id,
      title: _string(map['title']) ?? id,
      subtitle: _string(map['subtitle'] ?? map['subTitle']),
      cover: _string(map['cover']),
      description: _string(map['description']),
      authors: authors is String ? <String>[authors] : _stringList(authors),
      tags: _tagGroups(map['tags']),
      status: _string(map['status']),
      url: _string(map['url']),
      altTitles: _stringList(map['altTitles']),
      score: _double(map['score'] ?? map['stars']),
      rank: _int(map['rank']),
      updatedAt: _date(map['updatedAt'] ?? map['updateTime']),
      chapters: chapters,
      // 只提供条目目录、没有正文的源（例如 Bangumi）会把 readable 设成 false。
      readable: map['readable'] is bool ? map['readable'] as bool : true,
      info: _infoItems(map['info']),
      extra: _extra(map['extra']),
    );
  }

  final String id;
  final String title;
  final String? subtitle;
  final String? cover;
  final String? description;
  final List<String> authors;

  /// 分组的标签：键是分组名（例如“类型”“题材”），没有分组时键为空字符串。
  final Map<String, List<String>> tags;

  /// ongoing / completed / hiatus / cancelled / unknown。
  final String? status;
  final String? url;
  final List<String> altTitles;
  final double? score;
  final int? rank;
  final DateTime? updatedAt;

  /// 按源给出的顺序，宿主不会自行重排。
  final List<SourceChapter> chapters;

  /// false 表示这个源只有条目信息、不能在应用里阅读。
  final bool readable;

  /// 其他展示用的信息（例如 Bangumi 的 infobox）。
  final List<SourceInfoItem> info;
  final Map<String, Object?> extra;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'subtitle': ?subtitle,
    'cover': ?cover,
    'description': ?description,
    if (authors.isNotEmpty) 'authors': authors,
    if (tags.isNotEmpty) 'tags': tags,
    'status': ?status,
    'url': ?url,
    if (altTitles.isNotEmpty) 'altTitles': altTitles,
    'score': ?score,
    'rank': ?rank,
    'updatedAt': ?updatedAt?.toIso8601String(),
    'chapters': chapters.map((chapter) => chapter.toJson()).toList(),
    'readable': readable,
    if (info.isNotEmpty) 'info': info.map((item) => item.toJson()).toList(),
    if (extra.isNotEmpty) 'extra': extra,
  };
}

/// 详情页里的一条“键：值”信息。
class SourceInfoItem {
  const SourceInfoItem(this.key, this.value);

  final String key;
  final String value;

  Map<String, Object?> toJson() => <String, Object?>{'key': key, 'value': value};
}

/// 章节里的一页图片。
class SourcePage {
  const SourcePage({
    required this.index,
    required this.url,
    this.headers = const <String, String>{},
    this.extra = const <String, Object?>{},
  });

  factory SourcePage.fromJson(Object? json, {required int fallbackIndex}) {
    // 允许源直接返回图片地址字符串。
    if (json is String) {
      return SourcePage(index: fallbackIndex, url: json);
    }
    final map = _map(json, '图片');
    final url = _string(map['url']);
    if (url == null || url.isEmpty) {
      throw const SourceDataException('图片缺少 url');
    }
    final headers = <String, String>{};
    final rawHeaders = map['headers'];
    if (rawHeaders is Map) {
      rawHeaders.forEach((key, value) {
        if (value != null) headers['$key'] = '$value';
      });
    }
    return SourcePage(
      index: _int(map['index']) ?? fallbackIndex,
      url: url,
      headers: headers,
      extra: _extra(map['extra']),
    );
  }

  static List<SourcePage> listFromJson(Object? json) {
    if (json is! List) {
      throw const SourceDataException('图片列表应该是数组');
    }
    return <SourcePage>[
      for (var i = 0; i < json.length; i++) SourcePage.fromJson(json[i], fallbackIndex: i),
    ];
  }

  final int index;
  final String url;
  final Map<String, String> headers;

  /// 源自己需要的附加信息，延迟解析（resolvePage）时会原样传回去。
  final Map<String, Object?> extra;

  Map<String, Object?> toJson() => <String, Object?>{
    'index': index,
    'url': url,
    if (headers.isNotEmpty) 'headers': headers,
    if (extra.isNotEmpty) 'extra': extra,
  };
}

// ─────────────── 宽容解析的小工具 ───────────────

Map<String, Object?> _map(Object? json, String what) {
  if (json is Map) return json.cast<String, Object?>();
  throw SourceDataException('$what的数据应该是对象，实际是 ${json.runtimeType}');
}

String? _string(Object? value) {
  if (value == null) return null;
  if (value is String) return value;
  if (value is num || value is bool) return '$value';
  return null;
}

int? _int(Object? value) {
  if (value is int) return value;
  if (value is double) return value.isFinite ? value.round() : null;
  if (value is String) return int.tryParse(value.trim());
  return null;
}

double? _double(Object? value) {
  if (value is num) return value.isFinite ? value.toDouble() : null;
  if (value is String) return double.tryParse(value.trim());
  return null;
}

/// 日期：ISO 字符串，或者毫秒 / 秒级时间戳。
DateTime? _date(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value.trim());
    if (parsed != null) return parsed;
    final number = int.tryParse(value.trim());
    if (number != null) return _date(number);
    return null;
  }
  if (value is num) {
    final n = value.toInt();
    // 小于 1e11 的按秒算（1e11 秒已经是公元 5000 年之后）。
    return DateTime.fromMillisecondsSinceEpoch(n < 100000000000 ? n * 1000 : n, isUtc: true);
  }
  return null;
}

List<String> _stringList(Object? value) {
  if (value is List) {
    return <String>[
      for (final item in value)
        if (_string(item) case final text? when text.isNotEmpty) text,
    ];
  }
  if (value is String && value.isNotEmpty) return <String>[value];
  return const <String>[];
}

/// 标签可以是字符串数组（不分组），也可以是“分组名 → 字符串数组”的对象。
Map<String, List<String>> _tagGroups(Object? value) {
  if (value is List) {
    final tags = _stringList(value);
    return tags.isEmpty ? const <String, List<String>>{} : <String, List<String>>{'': tags};
  }
  if (value is Map) {
    final out = <String, List<String>>{};
    value.forEach((key, tags) {
      final list = _stringList(tags);
      if (list.isNotEmpty) out['$key'] = list;
    });
    return out;
  }
  return const <String, List<String>>{};
}

List<SourceInfoItem> _infoItems(Object? value) {
  if (value is List) {
    return <SourceInfoItem>[
      for (final item in value)
        if (item is Map && _string(item['key']) != null)
          SourceInfoItem(_string(item['key'])!, _string(item['value']) ?? ''),
    ];
  }
  if (value is Map) {
    return <SourceInfoItem>[
      for (final entry in value.entries)
        if (_string(entry.value) != null) SourceInfoItem('${entry.key}', _string(entry.value)!),
    ];
  }
  return const <SourceInfoItem>[];
}

Map<String, Object?> _extra(Object? value) {
  if (value is Map) return value.cast<String, Object?>();
  return const <String, Object?>{};
}
