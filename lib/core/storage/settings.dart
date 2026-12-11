import 'dart:convert';

enum AppThemeMode { system, light, dark }

/// 书架的显示方式，对应 Mihon 的四种模式。
enum LibraryDisplayMode { compactGrid, comfortableGrid, coverOnlyGrid, list }

/// 书架排序方式。
enum LibrarySort {
  title,
  totalCount,
  lastRead,
  lastUpdated,
  unreadCount,
  latestChapter,
  fetchDate,
  dateAdded,
  trackerScore,
  random,
}

/// 阅读模式。前三种是翻页，后三种是连续滚动。
enum ReadingMode {
  /// 从左到右翻页（美漫、国漫常见）。
  leftToRight,

  /// 从右到左翻页（日漫传统）。
  rightToLeft,

  /// 上下翻页。
  vertical,

  /// 连续竖向滚动（条漫）。
  webtoon,

  /// 连续横向滚动，从左到右。
  continuousLeftToRight,

  /// 连续横向滚动，从右到左。
  continuousRightToLeft;

  bool get isContinuous => switch (this) {
    ReadingMode.webtoon ||
    ReadingMode.continuousLeftToRight ||
    ReadingMode.continuousRightToLeft => true,
    _ => false,
  };

  bool get isPaged => !isContinuous;
}

/// 翻页模式下图片的缩放方式。
enum ReaderScaleType { fitWidth, fitScreen, original }

/// 点击屏幕翻页的区域布局。
enum TapZoneLayout {
  /// 左右两大块 + 中间一小块：左=上一页，右=下一页，中间=菜单。
  lShape,

  /// 只有屏幕左右边缘可翻页，其余区域都是菜单。
  edge,

  /// 左半屏=上一页，右半屏=下一页。
  leftRight,
}

/// 翻页模式下的页面过渡动画。
enum PageTransition { none, fade, slide }

/// 全局设置。纯 Dart 对象，整体存成一个 JSON 字符串。
class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.useDynamicColor = true,
    this.seedColorValue,
    this.showNsfw = false,
    this.blurNsfwCovers = true,
    this.libraryDisplayMode = LibraryDisplayMode.comfortableGrid,
    this.portraitColumns = 0,
    this.landscapeColumns = 0,
    this.downloadBadge = true,
    this.unreadBadge = true,
    this.languageBadge = false,
    this.showContinueReadingButton = true,
    this.showCategoryTabs = true,
    this.showCategoryItemCount = false,
    this.readingMode = ReadingMode.webtoon,
    this.readerScaleType = ReaderScaleType.fitWidth,
    this.cropBordersPaged = true,
    this.cropBordersWebtoon = false,
    this.tapZoneLayout = TapZoneLayout.lShape,
    this.invertTapping = false,
    this.pageTransition = PageTransition.fade,
    this.readerBrightness = 1.0,
    this.readerContrast = 1.0,
    this.readerSaturation = 1.0,
    this.readerGrayscale = false,
    this.readerInvertColors = false,
    this.showPageNumber = true,
    this.keepScreenOn = true,
    this.volumeKeyPaging = true,
    this.preloadPages = 4,
    this.skipReadChapters = false,
    this.webtoonSidePadding = 0,
    this.confirmAtChapterEnd = true,
    this.proxyMode = ProxyModeSetting.direct,
    this.proxyHost = '',
    this.proxyPort = 0,
    this.requestTimeoutSeconds = 30,
    this.developerMode = false,
    this.updateIntervalHours = 6,
    this.updateOnLaunch = true,
    this.downloadConcurrency = 3,
    this.downloadWifiOnly = true,
    this.imageCacheLimitMB = 2048,
    this.autoSyncTracking = true,
  });

  static const AppSettings defaults = AppSettings();

  // —— 外观 ——
  final AppThemeMode themeMode;
  final bool useDynamicColor;

  /// 主题种子色的 ARGB 整数；为 null 表示用默认配色。
  final int? seedColorValue;
  final bool showNsfw;
  final bool blurNsfwCovers;

  // —— 书架 ——
  final LibraryDisplayMode libraryDisplayMode;

  /// 网格列数，0 表示自动。
  final int portraitColumns;
  final int landscapeColumns;
  final bool downloadBadge;
  final bool unreadBadge;
  final bool languageBadge;
  final bool showContinueReadingButton;
  final bool showCategoryTabs;
  final bool showCategoryItemCount;

  // —— 阅读器 ——
  final ReadingMode readingMode;
  final ReaderScaleType readerScaleType;
  final bool cropBordersPaged;
  final bool cropBordersWebtoon;
  final TapZoneLayout tapZoneLayout;
  final bool invertTapping;
  final PageTransition pageTransition;
  final double readerBrightness;
  final double readerContrast;
  final double readerSaturation;
  final bool readerGrayscale;
  final bool readerInvertColors;
  final bool showPageNumber;
  final bool keepScreenOn;
  final bool volumeKeyPaging;
  final int preloadPages;
  final bool skipReadChapters;
  final int webtoonSidePadding;
  final bool confirmAtChapterEnd;

  // —— 网络 ——
  final ProxyModeSetting proxyMode;
  final String proxyHost;
  final int proxyPort;
  final int requestTimeoutSeconds;

  // —— 内容源 ——
  final bool developerMode;

  // —— 追更 ——
  final int updateIntervalHours;
  final bool updateOnLaunch;

  // —— 下载 ——
  final int downloadConcurrency;
  final bool downloadWifiOnly;

  // —— 数据 ——
  final int imageCacheLimitMB;

  // —— 追踪 ——
  final bool autoSyncTracking;

  factory AppSettings.fromJson(Map<String, Object?> json) {
    const d = defaults;
    return AppSettings(
      themeMode: _enumValue(
        json['themeMode'],
        AppThemeMode.values,
        d.themeMode,
      ),
      useDynamicColor: _bool(json['useDynamicColor'], d.useDynamicColor),
      seedColorValue: _intOrNull(json['seedColorValue']),
      showNsfw: _bool(json['showNsfw'], d.showNsfw),
      blurNsfwCovers: _bool(json['blurNsfwCovers'], d.blurNsfwCovers),
      libraryDisplayMode: _enumValue(
        json['libraryDisplayMode'],
        LibraryDisplayMode.values,
        d.libraryDisplayMode,
      ),
      portraitColumns: _int(json['portraitColumns'], d.portraitColumns),
      landscapeColumns: _int(json['landscapeColumns'], d.landscapeColumns),
      downloadBadge: _bool(json['downloadBadge'], d.downloadBadge),
      unreadBadge: _bool(json['unreadBadge'], d.unreadBadge),
      languageBadge: _bool(json['languageBadge'], d.languageBadge),
      showContinueReadingButton: _bool(
        json['showContinueReadingButton'],
        d.showContinueReadingButton,
      ),
      showCategoryTabs: _bool(json['showCategoryTabs'], d.showCategoryTabs),
      showCategoryItemCount: _bool(
        json['showCategoryItemCount'],
        d.showCategoryItemCount,
      ),
      readingMode: _enumValue(
        json['readingMode'],
        ReadingMode.values,
        d.readingMode,
      ),
      readerScaleType: _enumValue(
        json['readerScaleType'],
        ReaderScaleType.values,
        d.readerScaleType,
      ),
      cropBordersPaged: _bool(json['cropBordersPaged'], d.cropBordersPaged),
      cropBordersWebtoon: _bool(
        json['cropBordersWebtoon'],
        d.cropBordersWebtoon,
      ),
      tapZoneLayout: _enumValue(
        json['tapZoneLayout'],
        TapZoneLayout.values,
        d.tapZoneLayout,
      ),
      invertTapping: _bool(json['invertTapping'], d.invertTapping),
      pageTransition: _enumValue(
        json['pageTransition'],
        PageTransition.values,
        d.pageTransition,
      ),
      readerBrightness: _double(json['readerBrightness'], d.readerBrightness),
      readerContrast: _double(json['readerContrast'], d.readerContrast),
      readerSaturation: _double(
        json['readerSaturation'],
        d.readerSaturation,
      ),
      readerGrayscale: _bool(json['readerGrayscale'], d.readerGrayscale),
      readerInvertColors: _bool(
        json['readerInvertColors'],
        d.readerInvertColors,
      ),
      showPageNumber: _bool(json['showPageNumber'], d.showPageNumber),
      keepScreenOn: _bool(json['keepScreenOn'], d.keepScreenOn),
      volumeKeyPaging: _bool(json['volumeKeyPaging'], d.volumeKeyPaging),
      preloadPages: _int(json['preloadPages'], d.preloadPages),
      skipReadChapters: _bool(json['skipReadChapters'], d.skipReadChapters),
      webtoonSidePadding: _int(
        json['webtoonSidePadding'],
        d.webtoonSidePadding,
      ),
      confirmAtChapterEnd: _bool(
        json['confirmAtChapterEnd'],
        d.confirmAtChapterEnd,
      ),
      proxyMode: _enumValue(
        json['proxyMode'],
        ProxyModeSetting.values,
        d.proxyMode,
      ),
      proxyHost: _string(json['proxyHost'], d.proxyHost),
      proxyPort: _int(json['proxyPort'], d.proxyPort),
      requestTimeoutSeconds: _int(
        json['requestTimeoutSeconds'],
        d.requestTimeoutSeconds,
      ),
      developerMode: _bool(json['developerMode'], d.developerMode),
      updateIntervalHours: _int(
        json['updateIntervalHours'],
        d.updateIntervalHours,
      ),
      updateOnLaunch: _bool(json['updateOnLaunch'], d.updateOnLaunch),
      downloadConcurrency: _int(
        json['downloadConcurrency'],
        d.downloadConcurrency,
      ),
      downloadWifiOnly: _bool(json['downloadWifiOnly'], d.downloadWifiOnly),
      imageCacheLimitMB: _int(json['imageCacheLimitMB'], d.imageCacheLimitMB),
      autoSyncTracking: _bool(json['autoSyncTracking'], d.autoSyncTracking),
    );
  }

  // 下面几个取值函数都对类型做宽容处理：字段类型在版本间变化、或数据被手改坏时，
  // 退回默认值，而不是让应用在启动时崩溃。

  static bool _bool(Object? raw, bool fallback) => raw is bool ? raw : fallback;

  static int _int(Object? raw, int fallback) =>
      raw is num ? raw.toInt() : fallback;

  static int? _intOrNull(Object? raw) => raw is num ? raw.toInt() : null;

  static double _double(Object? raw, double fallback) =>
      raw is num ? raw.toDouble() : fallback;

  static String _string(Object? raw, String fallback) =>
      raw is String ? raw : fallback;
  /// 按名字解析枚举；遇到旧版本或损坏的数据时退回默认值。
  static T _enumValue<T extends Enum>(Object? raw, List<T> values, T fallback) {
    if (raw is String) {
      for (final value in values) {
        if (value.name == raw) return value;
      }
    }
    return fallback;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'themeMode': themeMode.name,
    'useDynamicColor': useDynamicColor,
    'seedColorValue': seedColorValue,
    'showNsfw': showNsfw,
    'blurNsfwCovers': blurNsfwCovers,
    'libraryDisplayMode': libraryDisplayMode.name,
    'portraitColumns': portraitColumns,
    'landscapeColumns': landscapeColumns,
    'downloadBadge': downloadBadge,
    'unreadBadge': unreadBadge,
    'languageBadge': languageBadge,
    'showContinueReadingButton': showContinueReadingButton,
    'showCategoryTabs': showCategoryTabs,
    'showCategoryItemCount': showCategoryItemCount,
    'readingMode': readingMode.name,
    'readerScaleType': readerScaleType.name,
    'cropBordersPaged': cropBordersPaged,
    'cropBordersWebtoon': cropBordersWebtoon,
    'tapZoneLayout': tapZoneLayout.name,
    'invertTapping': invertTapping,
    'pageTransition': pageTransition.name,
    'readerBrightness': readerBrightness,
    'readerContrast': readerContrast,
    'readerSaturation': readerSaturation,
    'readerGrayscale': readerGrayscale,
    'readerInvertColors': readerInvertColors,
    'showPageNumber': showPageNumber,
    'keepScreenOn': keepScreenOn,
    'volumeKeyPaging': volumeKeyPaging,
    'preloadPages': preloadPages,
    'skipReadChapters': skipReadChapters,
    'webtoonSidePadding': webtoonSidePadding,
    'confirmAtChapterEnd': confirmAtChapterEnd,
    'proxyMode': proxyMode.name,
    'proxyHost': proxyHost,
    'proxyPort': proxyPort,
    'requestTimeoutSeconds': requestTimeoutSeconds,
    'developerMode': developerMode,
    'updateIntervalHours': updateIntervalHours,
    'updateOnLaunch': updateOnLaunch,
    'downloadConcurrency': downloadConcurrency,
    'downloadWifiOnly': downloadWifiOnly,
    'imageCacheLimitMB': imageCacheLimitMB,
    'autoSyncTracking': autoSyncTracking,
  };

  static String encode(AppSettings settings) =>
      jsonEncode(settings.toJson());

  static AppSettings decode(String raw) {
    try {
      final json = jsonDecode(raw);
      if (json is Map<String, Object?>) return AppSettings.fromJson(json);
    } on FormatException {
      // 设置文件损坏时退回默认值。
    }
    return defaults;
  }

  AppSettings copyWith({
    AppThemeMode? themeMode,
    bool? useDynamicColor,
    Object? seedColorValue = _unset,
    bool? showNsfw,
    bool? blurNsfwCovers,
    LibraryDisplayMode? libraryDisplayMode,
    int? portraitColumns,
    int? landscapeColumns,
    bool? downloadBadge,
    bool? unreadBadge,
    bool? languageBadge,
    bool? showContinueReadingButton,
    bool? showCategoryTabs,
    bool? showCategoryItemCount,
    ReadingMode? readingMode,
    ReaderScaleType? readerScaleType,
    bool? cropBordersPaged,
    bool? cropBordersWebtoon,
    TapZoneLayout? tapZoneLayout,
    bool? invertTapping,
    PageTransition? pageTransition,
    double? readerBrightness,
    double? readerContrast,
    double? readerSaturation,
    bool? readerGrayscale,
    bool? readerInvertColors,
    bool? showPageNumber,
    bool? keepScreenOn,
    bool? volumeKeyPaging,
    int? preloadPages,
    bool? skipReadChapters,
    int? webtoonSidePadding,
    bool? confirmAtChapterEnd,
    ProxyModeSetting? proxyMode,
    String? proxyHost,
    int? proxyPort,
    int? requestTimeoutSeconds,
    bool? developerMode,
    int? updateIntervalHours,
    bool? updateOnLaunch,
    int? downloadConcurrency,
    bool? downloadWifiOnly,
    int? imageCacheLimitMB,
    bool? autoSyncTracking,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
      seedColorValue: identical(seedColorValue, _unset)
          ? this.seedColorValue
          : seedColorValue as int?,
      showNsfw: showNsfw ?? this.showNsfw,
      blurNsfwCovers: blurNsfwCovers ?? this.blurNsfwCovers,
      libraryDisplayMode: libraryDisplayMode ?? this.libraryDisplayMode,
      portraitColumns: portraitColumns ?? this.portraitColumns,
      landscapeColumns: landscapeColumns ?? this.landscapeColumns,
      downloadBadge: downloadBadge ?? this.downloadBadge,
      unreadBadge: unreadBadge ?? this.unreadBadge,
      languageBadge: languageBadge ?? this.languageBadge,
      showContinueReadingButton:
          showContinueReadingButton ?? this.showContinueReadingButton,
      showCategoryTabs: showCategoryTabs ?? this.showCategoryTabs,
      showCategoryItemCount:
          showCategoryItemCount ?? this.showCategoryItemCount,
      readingMode: readingMode ?? this.readingMode,
      readerScaleType: readerScaleType ?? this.readerScaleType,
      cropBordersPaged: cropBordersPaged ?? this.cropBordersPaged,
      cropBordersWebtoon: cropBordersWebtoon ?? this.cropBordersWebtoon,
      tapZoneLayout: tapZoneLayout ?? this.tapZoneLayout,
      invertTapping: invertTapping ?? this.invertTapping,
      pageTransition: pageTransition ?? this.pageTransition,
      readerBrightness: readerBrightness ?? this.readerBrightness,
      readerContrast: readerContrast ?? this.readerContrast,
      readerSaturation: readerSaturation ?? this.readerSaturation,
      readerGrayscale: readerGrayscale ?? this.readerGrayscale,
      readerInvertColors: readerInvertColors ?? this.readerInvertColors,
      showPageNumber: showPageNumber ?? this.showPageNumber,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      volumeKeyPaging: volumeKeyPaging ?? this.volumeKeyPaging,
      preloadPages: preloadPages ?? this.preloadPages,
      skipReadChapters: skipReadChapters ?? this.skipReadChapters,
      webtoonSidePadding: webtoonSidePadding ?? this.webtoonSidePadding,
      confirmAtChapterEnd: confirmAtChapterEnd ?? this.confirmAtChapterEnd,
      proxyMode: proxyMode ?? this.proxyMode,
      proxyHost: proxyHost ?? this.proxyHost,
      proxyPort: proxyPort ?? this.proxyPort,
      requestTimeoutSeconds:
          requestTimeoutSeconds ?? this.requestTimeoutSeconds,
      developerMode: developerMode ?? this.developerMode,
      updateIntervalHours: updateIntervalHours ?? this.updateIntervalHours,
      updateOnLaunch: updateOnLaunch ?? this.updateOnLaunch,
      downloadConcurrency: downloadConcurrency ?? this.downloadConcurrency,
      downloadWifiOnly: downloadWifiOnly ?? this.downloadWifiOnly,
      imageCacheLimitMB: imageCacheLimitMB ?? this.imageCacheLimitMB,
      autoSyncTracking: autoSyncTracking ?? this.autoSyncTracking,
    );
  }
}

const Object _unset = Object();

/// 设置里的代理模式。和 core/network 里的 ProxyMode 分开定义，
/// 避免设置模型依赖 Flutter 的方法通道。
enum ProxyModeSetting { direct, system, manual }
