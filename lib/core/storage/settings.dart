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

/// 点击屏幕翻页的区域布局（把屏幕分成 3×3 九宫格来描述）。
enum TapZoneLayout {
  /// L 形：上面一行和左中格是上一页，右中格和下面一行是下一页，正中是菜单。
  lShape,

  /// 只有左右两条窄边能翻页（左=上一页，右=下一页），其余区域都是菜单。
  edge,

  /// 左三分之一=上一页，右三分之一=下一页，中间一列=菜单。
  leftRight,
}

/// 翻页模式下的页面过渡动画。
enum PageTransition { none, fade, slide }

/// 阅读时的屏幕方向。
enum ReaderOrientation { free, portrait, landscape }

/// 书架筛选的三态：不管 / 只看 / 排除。
enum TriState {
  ignore,
  include,
  exclude;

  TriState get next => TriState.values[(index + 1) % TriState.values.length];
}

/// 全局设置。纯 Dart 对象，整体存成一个 JSON 字符串。
class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.useDynamicColor = false,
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
    this.defaultLibrarySort = LibrarySort.dateAdded,
    this.defaultLibrarySortAscending = false,
    this.filterDownloaded = TriState.ignore,
    this.filterUnread = TriState.ignore,
    this.filterStarted = TriState.ignore,
    this.filterCompleted = TriState.ignore,
    this.filterTracked = TriState.ignore,
    this.readingMode = ReadingMode.webtoon,
    this.readerOrientation = ReaderOrientation.free,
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
    this.webtoonMaxWidth = 900,
    this.confirmAtChapterEnd = true,
    this.proxyMode = ProxyModeSetting.system,
    this.proxyHost = '',
    this.proxyPort = 0,
    this.requestTimeoutSeconds = 30,
    this.developerMode = false,
    this.autoCheckUpdates = true,
    this.updateIntervalHours = 6,
    this.updateOnLaunch = true,
    this.downloadConcurrency = 3,
    this.downloadWifiOnly = true,
    this.imageCacheLimitMB = 2048,
    this.autoSyncTracking = true,
    this.animeReminder = false,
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

  /// “默认”收藏夹（没放进任何收藏夹的漫画）的排序。其他收藏夹的排序存在收藏夹表里。
  final LibrarySort defaultLibrarySort;
  final bool defaultLibrarySortAscending;
  final TriState filterDownloaded;
  final TriState filterUnread;
  final TriState filterStarted;
  final TriState filterCompleted;
  final TriState filterTracked;

  // —— 阅读器 ——
  final ReadingMode readingMode;
  final ReaderOrientation readerOrientation;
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

  /// 电脑版条漫的最大宽度（逻辑像素），0 表示不限。手机上不使用。
  final int webtoonMaxWidth;
  final bool confirmAtChapterEnd;

  // —— 网络 ——
  final ProxyModeSetting proxyMode;
  final String proxyHost;
  final int proxyPort;
  final int requestTimeoutSeconds;

  // —— 内容源 ——
  final bool developerMode;

  /// 启动时检查次元匣新版本和内容源更新。
  final bool autoCheckUpdates;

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

  /// 追着的番到播出时间时弹系统通知。
  final bool animeReminder;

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
      defaultLibrarySort: _enumValue(
        json['defaultLibrarySort'],
        LibrarySort.values,
        d.defaultLibrarySort,
      ),
      defaultLibrarySortAscending: _bool(
        json['defaultLibrarySortAscending'],
        d.defaultLibrarySortAscending,
      ),
      filterDownloaded: _enumValue(json['filterDownloaded'], TriState.values, d.filterDownloaded),
      filterUnread: _enumValue(json['filterUnread'], TriState.values, d.filterUnread),
      filterStarted: _enumValue(json['filterStarted'], TriState.values, d.filterStarted),
      filterCompleted: _enumValue(json['filterCompleted'], TriState.values, d.filterCompleted),
      filterTracked: _enumValue(json['filterTracked'], TriState.values, d.filterTracked),
      readingMode: _enumValue(
        json['readingMode'],
        ReadingMode.values,
        d.readingMode,
      ),
      readerOrientation: _enumValue(
        json['readerOrientation'],
        ReaderOrientation.values,
        d.readerOrientation,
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
      webtoonMaxWidth: _int(json['webtoonMaxWidth'], d.webtoonMaxWidth),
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
      autoCheckUpdates: _bool(json['autoCheckUpdates'], d.autoCheckUpdates),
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
      animeReminder: _bool(json['animeReminder'], d.animeReminder),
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
    'defaultLibrarySort': defaultLibrarySort.name,
    'defaultLibrarySortAscending': defaultLibrarySortAscending,
    'filterDownloaded': filterDownloaded.name,
    'filterUnread': filterUnread.name,
    'filterStarted': filterStarted.name,
    'filterCompleted': filterCompleted.name,
    'filterTracked': filterTracked.name,
    'readingMode': readingMode.name,
    'readerOrientation': readerOrientation.name,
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
    'webtoonMaxWidth': webtoonMaxWidth,
    'confirmAtChapterEnd': confirmAtChapterEnd,
    'proxyMode': proxyMode.name,
    'proxyHost': proxyHost,
    'proxyPort': proxyPort,
    'requestTimeoutSeconds': requestTimeoutSeconds,
    'developerMode': developerMode,
    'autoCheckUpdates': autoCheckUpdates,
    'updateIntervalHours': updateIntervalHours,
    'updateOnLaunch': updateOnLaunch,
    'downloadConcurrency': downloadConcurrency,
    'downloadWifiOnly': downloadWifiOnly,
    'imageCacheLimitMB': imageCacheLimitMB,
    'autoSyncTracking': autoSyncTracking,
    'animeReminder': animeReminder,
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
    LibrarySort? defaultLibrarySort,
    bool? defaultLibrarySortAscending,
    TriState? filterDownloaded,
    TriState? filterUnread,
    TriState? filterStarted,
    TriState? filterCompleted,
    TriState? filterTracked,
    ReadingMode? readingMode,
    ReaderOrientation? readerOrientation,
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
    int? webtoonMaxWidth,
    bool? confirmAtChapterEnd,
    ProxyModeSetting? proxyMode,
    String? proxyHost,
    int? proxyPort,
    int? requestTimeoutSeconds,
    bool? developerMode,
    bool? autoCheckUpdates,
    int? updateIntervalHours,
    bool? updateOnLaunch,
    int? downloadConcurrency,
    bool? downloadWifiOnly,
    int? imageCacheLimitMB,
    bool? autoSyncTracking,
    bool? animeReminder,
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
      defaultLibrarySort: defaultLibrarySort ?? this.defaultLibrarySort,
      defaultLibrarySortAscending: defaultLibrarySortAscending ?? this.defaultLibrarySortAscending,
      filterDownloaded: filterDownloaded ?? this.filterDownloaded,
      filterUnread: filterUnread ?? this.filterUnread,
      filterStarted: filterStarted ?? this.filterStarted,
      filterCompleted: filterCompleted ?? this.filterCompleted,
      filterTracked: filterTracked ?? this.filterTracked,
      readingMode: readingMode ?? this.readingMode,
      readerOrientation: readerOrientation ?? this.readerOrientation,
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
      webtoonMaxWidth: webtoonMaxWidth ?? this.webtoonMaxWidth,
      confirmAtChapterEnd: confirmAtChapterEnd ?? this.confirmAtChapterEnd,
      proxyMode: proxyMode ?? this.proxyMode,
      proxyHost: proxyHost ?? this.proxyHost,
      proxyPort: proxyPort ?? this.proxyPort,
      requestTimeoutSeconds:
          requestTimeoutSeconds ?? this.requestTimeoutSeconds,
      developerMode: developerMode ?? this.developerMode,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
      updateIntervalHours: updateIntervalHours ?? this.updateIntervalHours,
      updateOnLaunch: updateOnLaunch ?? this.updateOnLaunch,
      downloadConcurrency: downloadConcurrency ?? this.downloadConcurrency,
      downloadWifiOnly: downloadWifiOnly ?? this.downloadWifiOnly,
      imageCacheLimitMB: imageCacheLimitMB ?? this.imageCacheLimitMB,
      autoSyncTracking: autoSyncTracking ?? this.autoSyncTracking,
      animeReminder: animeReminder ?? this.animeReminder,
    );
  }
}

const Object _unset = Object();

/// 设置里的代理模式。和 core/network 里的 ProxyMode 分开定义，
/// 避免设置模型依赖 Flutter 的方法通道。
enum ProxyModeSetting { direct, system, manual }
