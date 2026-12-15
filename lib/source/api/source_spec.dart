// 源声明的各个区块（预置脚本 describe() 的结果），宿主据此生成界面：
// 探索页签、搜索筛选器、设置表单、登录方式、追踪状态。

/// 选项里的一个可选值。
class OptionChoice {
  const OptionChoice(this.value, this.text);

  /// 允许三种写法：`'hot-热门'`（值-文字）、`'hot'`（值即文字）、`{value, text}`。
  static OptionChoice? parse(Object? raw) {
    if (raw is String) {
      final dash = raw.indexOf('-');
      if (dash <= 0) return OptionChoice(raw, raw);
      return OptionChoice(raw.substring(0, dash), raw.substring(dash + 1));
    }
    if (raw is Map) {
      final value = raw['value'];
      if (value == null) return null;
      final text = raw['text'] ?? raw['label'] ?? value;
      return OptionChoice('$value', '$text');
    }
    if (raw is num || raw is bool) return OptionChoice('$raw', '$raw');
    return null;
  }

  final String value;
  final String text;
}

/// 搜索、分类页上的一个筛选项。
class SourceOption {
  const SourceOption({
    required this.type,
    required this.label,
    required this.choices,
    this.defaultValue,
  });

  static SourceOption? parse(Object? raw) {
    if (raw is! Map) return null;
    final choices = <OptionChoice>[
      if (raw['options'] case final List<Object?> options)
        for (final option in options)
          ?OptionChoice.parse(option),
    ];
    final type = raw['type'] is String ? raw['type'] as String : 'select';
    final defaultValue = raw['default'];
    return SourceOption(
      type: type,
      label: raw['label'] is String ? raw['label'] as String : '',
      choices: choices,
      defaultValue: switch (defaultValue) {
        null => choices.isEmpty ? null : choices.first.value,
        List<Object?>() => defaultValue.join(','),
        _ => '$defaultValue',
      },
    );
  }

  /// select（单选）/ multi-select（多选，值用逗号连接）。
  final String type;
  final String label;
  final List<OptionChoice> choices;
  final String? defaultValue;

  bool get isMulti => type == 'multi-select';
}

/// 源设置表单里的一项。
class SourceSettingSpec {
  const SourceSettingSpec({
    required this.key,
    required this.title,
    required this.type,
    this.choices = const <OptionChoice>[],
    this.defaultValue,
    this.description,
  });

  static SourceSettingSpec? parse(String key, Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type'] is String ? raw['type'] as String : 'input';
    return SourceSettingSpec(
      key: key,
      title: raw['title'] is String ? raw['title'] as String : key,
      type: type,
      choices: <OptionChoice>[
        if (raw['options'] case final List<Object?> options)
          for (final option in options)
            ?OptionChoice.parse(option),
      ],
      defaultValue: raw['default'],
      description: raw['description'] is String ? raw['description'] as String : null,
    );
  }

  final String key;
  final String title;

  /// select / multi-select / switch / input。
  final String type;
  final List<OptionChoice> choices;

  /// select 是字符串，multi-select 是字符串数组，switch 是布尔，input 是字符串。
  final Object? defaultValue;
  final String? description;
}

class SourceExplorePart {
  const SourceExplorePart({required this.index, required this.title});

  final int index;
  final String title;
}

/// 分类页上的一个分类。
class CategoryItem {
  const CategoryItem(this.label, [this.param]);

  final String label;

  /// 传给 categoryComics.load 的附加参数。
  final String? param;
}

/// 分类页上的一组分类（例如“题材”“地区”）。
class CategoryPart {
  const CategoryPart(this.name, this.items);

  final String name;
  final List<CategoryItem> items;

  static CategoryPart? parse(Object? raw) {
    if (raw is! Map || raw['categories'] is! List) return null;
    final params = raw['categoryParams'] is List ? raw['categoryParams'] as List<Object?> : const <Object?>[];
    final items = <CategoryItem>[];
    for (final (index, item) in (raw['categories'] as List<Object?>).indexed) {
      final param = index < params.length && params[index] != null ? '${params[index]}' : null;
      switch (item) {
        case String():
          items.add(CategoryItem(item, param));
        case Map():
          final label = item['label'] ?? item['text'] ?? item['name'];
          if (label == null) continue;
          final value = item['param'] ?? item['value'];
          items.add(CategoryItem('$label', value == null ? param : '$value'));
      }
    }
    return CategoryPart('${raw['name'] ?? ''}', items);
  }
}

/// 追踪状态，例如 Bangumi 的“想读 / 在读 / 读过 / 搁置 / 抛弃”。
class TrackStatusSpec {
  const TrackStatusSpec(this.value, this.text);

  final int value;
  final String text;
}

/// 源能做什么、长什么样。
class SourceSpec {
  const SourceSpec({
    this.explore = const <SourceExplorePart>[],
    this.searchOptions,
    this.categoryOptions,
    this.categoryParts = const <CategoryPart>[],
    this.hasCategoryRanking = false,
    this.rankingOptions = const <OptionChoice>[],
    this.canLoadInfo = false,
    this.canLoadPages = false,
    this.hasResolvePage = false,
    this.settings = const <SourceSettingSpec>[],
    this.cookieLoginFields,
    this.registerWebsite,
    this.trackStatuses,
    this.raw = const <String, Object?>{},
  });

  factory SourceSpec.fromJson(Map<String, Object?> json) {
    final explore = <SourceExplorePart>[
      if (json['explore'] case final List<Object?> parts)
        for (final part in parts)
          if (part is Map && part['hasLoad'] == true)
            SourceExplorePart(
              index: part['index'] is int ? part['index'] as int : 0,
              title: '${part['title'] ?? '探索'}',
            ),
    ];
    final search = json['search'];
    final categoryComics = json['categoryComics'];
    final comic = json['comic'];
    final settings = json['settings'];
    final login = json['login'];
    final tracking = json['tracking'];
    final ranking = categoryComics is Map ? categoryComics['ranking'] : null;
    final category = json['category'];

    List<SourceOption> options(Object? list) => <SourceOption>[
      if (list case final List<Object?> items)
        for (final item in items)
          ?SourceOption.parse(item),
    ];

    final cookieLogin = login is Map ? login['loginWithCookies'] : null;
    return SourceSpec(
      explore: explore,
      searchOptions: search is Map && search['hasLoad'] == true ? options(search['optionList']) : null,
      categoryOptions: categoryComics is Map && categoryComics['hasLoad'] == true
          ? options(categoryComics['optionList'])
          : null,
      categoryParts: <CategoryPart>[
        if (category is Map && category['parts'] is List)
          for (final part in category['parts'] as List<Object?>)
            ?CategoryPart.parse(part),
      ],
      hasCategoryRanking: ranking is Map,
      rankingOptions: <OptionChoice>[
        if (ranking is Map && ranking['options'] is List)
          for (final option in ranking['options'] as List<Object?>)
            ?OptionChoice.parse(option),
      ],
      canLoadInfo: comic is Map && comic['loadInfo'] == true,
      canLoadPages: comic is Map && comic['loadPages'] == true,
      hasResolvePage: comic is Map && comic['resolvePage'] == true,
      settings: <SourceSettingSpec>[
        if (settings is Map)
          for (final entry in settings.entries)
            ?SourceSettingSpec.parse('${entry.key}', entry.value),
      ],
      cookieLoginFields: cookieLogin is Map && cookieLogin['fields'] is List
          ? <String>[for (final field in cookieLogin['fields'] as List<Object?>) '$field']
          : null,
      registerWebsite: login is Map && login['registerWebsite'] is String
          ? login['registerWebsite'] as String
          : null,
      trackStatuses: tracking is Map
          ? <TrackStatusSpec>[
              if (tracking['statuses'] case final List<Object?> statuses)
                for (final status in statuses)
                  if (status is Map && status['value'] is int)
                    TrackStatusSpec(status['value'] as int, '${status['text'] ?? status['value']}'),
            ]
          : null,
      raw: json,
    );
  }

  final List<SourceExplorePart> explore;

  /// 支持搜索时是筛选项列表（可能为空），不支持搜索时为 null。
  final List<SourceOption>? searchOptions;

  /// 支持分类浏览时是筛选项列表，不支持时为 null。
  final List<SourceOption>? categoryOptions;

  /// 分类页上列出的分类（来自 category.parts）。
  final List<CategoryPart> categoryParts;
  final bool hasCategoryRanking;
  final List<OptionChoice> rankingOptions;
  final bool canLoadInfo;
  final bool canLoadPages;
  final bool hasResolvePage;
  final List<SourceSettingSpec> settings;

  /// 支持“粘贴 Cookie / Token 登录”时需要填写的字段名。
  final List<String>? cookieLoginFields;
  final String? registerWebsite;

  /// 提供追踪能力时是可选状态，否则为 null。
  final List<TrackStatusSpec>? trackStatuses;

  /// describe() 的原始结果，调试台里展示用。
  final Map<String, Object?> raw;

  bool get canSearch => searchOptions != null;
  bool get canTrack => trackStatuses != null;
  bool get canLogin => cookieLoginFields != null;
  bool get hasCategories => categoryOptions != null && categoryParts.isNotEmpty;

  /// 各个设置项的默认值。
  Map<String, Object?> get defaultConfig => <String, Object?>{
    for (final spec in settings)
      spec.key: spec.defaultValue ??
          switch (spec.type) {
            'switch' => false,
            'multi-select' => const <String>[],
            'select' => spec.choices.isEmpty ? null : spec.choices.first.value,
            _ => '',
          },
  };
}
