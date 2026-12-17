import 'package:material_ui/material_ui.dart';

/// 应用主题。默认是次元匣自己的纸色配色，也可以换成种子色或系统动态取色。
abstract final class AppTheme {
  AppTheme._();

  /// 品牌主色：朱红。
  static const Color brand = Color(0xFFC8371D);

  /// 没有动态取色、用户也没选过种子色时使用的默认配色。
  static const Color defaultSeed = brand;

  /// 可供用户挑选的种子色。选「朱红」时用手调的纸色配色，其余按种子色生成。
  static const List<({String name, Color color})> seedChoices = <({String name, Color color})>[
    (name: '朱红', color: brand),
    (name: '雾蓝', color: Color(0xFF45697C)),
    (name: '豆沙', color: Color(0xFFA25469)),
    (name: '苔绿', color: Color(0xFF637245)),
    (name: '靛蓝', color: Color(0xFF4F6BED)),
    (name: '青碧', color: Color(0xFF00897B)),
    (name: '珊瑚', color: Color(0xFFE8607A)),
    (name: '琥珀', color: Color(0xFFD98200)),
    (name: '松绿', color: Color(0xFF2E7D5B)),
    (name: '黛紫', color: Color(0xFF7B4FBF)),
  ];

  /// 生成配色方案：优先用系统动态取色的结果，其次种子色，默认是品牌配色。
  static ColorScheme scheme({required Brightness brightness, Color? seed, ColorScheme? dynamicScheme}) {
    if (dynamicScheme != null) return dynamicScheme;
    if (seed == null || seed.toARGB32() == brand.toARGB32()) {
      return brightness == Brightness.dark ? _brandDark : _brandLight;
    }
    return ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  }

  /// 暖纸色底、墨色字、朱红主色。白色卡片浮在纸上。
  static final ColorScheme _brandLight = ColorScheme.fromSeed(seedColor: brand).copyWith(
    primary: brand,
    onPrimary: const Color(0xFFFFFFFF),
    primaryContainer: const Color(0xFFF3D9D2),
    onPrimaryContainer: const Color(0xFF5A1407),
    secondary: const Color(0xFF4A4A52),
    onSecondary: const Color(0xFFFFFFFF),
    secondaryContainer: const Color(0xFFECEAE4),
    onSecondaryContainer: const Color(0xFF17171C),
    tertiary: const Color(0xFF2F5BD3),
    onTertiary: const Color(0xFFFFFFFF),
    tertiaryContainer: const Color(0xFFDCE4FA),
    onTertiaryContainer: const Color(0xFF0D2463),
    surface: const Color(0xFFF6F5F1),
    onSurface: const Color(0xFF17171C),
    onSurfaceVariant: const Color(0xFF5E5E66),
    surfaceDim: const Color(0xFFE4E2DC),
    surfaceBright: const Color(0xFFFFFFFF),
    surfaceContainerLowest: const Color(0xFFFFFFFF),
    surfaceContainerLow: const Color(0xFFFFFFFF),
    surfaceContainer: const Color(0xFFFBFAF7),
    surfaceContainerHigh: const Color(0xFFF1EFEA),
    surfaceContainerHighest: const Color(0xFFECEAE4),
    outline: const Color(0xFF8C8B93),
    outlineVariant: const Color(0xFFE4E2DC),
    inverseSurface: const Color(0xFF2B2B31),
    onInverseSurface: const Color(0xFFF3F1EC),
    inversePrimary: const Color(0xFFFF9E87),
    surfaceTint: Colors.transparent,
  );

  static final ColorScheme _brandDark = ColorScheme.fromSeed(seedColor: brand, brightness: Brightness.dark).copyWith(
    primary: const Color(0xFFFF8A6F),
    onPrimary: const Color(0xFF4A0F04),
    primaryContainer: const Color(0xFF5C1A0D),
    onPrimaryContainer: const Color(0xFFFFDAD2),
    secondary: const Color(0xFFC9C7C0),
    onSecondary: const Color(0xFF26262B),
    secondaryContainer: const Color(0xFF2A2A2F),
    onSecondaryContainer: const Color(0xFFECEAE4),
    tertiary: const Color(0xFF9DB5FF),
    onTertiary: const Color(0xFF0D2463),
    tertiaryContainer: const Color(0xFF22345F),
    onTertiaryContainer: const Color(0xFFDCE4FA),
    surface: const Color(0xFF141416),
    onSurface: const Color(0xFFECEAE4),
    onSurfaceVariant: const Color(0xFFA9A8B0),
    surfaceDim: const Color(0xFF101012),
    surfaceBright: const Color(0xFF34343A),
    surfaceContainerLowest: const Color(0xFF0F0F11),
    surfaceContainerLow: const Color(0xFF1C1C20),
    surfaceContainer: const Color(0xFF1F1F23),
    surfaceContainerHigh: const Color(0xFF26262B),
    surfaceContainerHighest: const Color(0xFF2E2E34),
    outline: const Color(0xFF8C8B93),
    outlineVariant: const Color(0xFF34343A),
    inverseSurface: const Color(0xFFECEAE4),
    onInverseSurface: const Color(0xFF1C1C20),
    inversePrimary: brand,
    surfaceTint: Colors.transparent,
  );

  /// 四个主页签顶部的大标题。
  static TextStyle pageTitle(BuildContext context) => Theme.of(context).textTheme.headlineSmall!.copyWith(
    fontSize: 26,
    fontWeight: FontWeight.w700,
    letterSpacing: 1,
    color: Theme.of(context).colorScheme.onSurface,
  );

  static ThemeData build(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    final radius16 = BorderRadius.circular(16);
    final barColor = isDark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest;
    // 自定义的字号都从默认字体主题派生，保证字体族一致。
    final text = ThemeData(useMaterial3: true, colorScheme: scheme).textTheme;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: text.titleLarge!.copyWith(fontSize: 20, fontWeight: FontWeight.w700, color: scheme.onSurface),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: barColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: scheme.primaryContainer,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelMedium!.copyWith(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
            color: states.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: radius16),
      ),
      // 选中的筛选标签是墨色实心胶囊，未选中是白底细边框。
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        showCheckmark: false,
        color: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? scheme.onSurface : barColor,
        ),
        // Chip 只按状态解析标签颜色，字号字体取这里的固定值。
        labelStyle: text.labelLarge!.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected) ? scheme.surface : scheme.onSurface,
          ),
        ),
        iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 18),
        side: WidgetStateBorderSide.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? BorderSide.none : BorderSide(color: scheme.outlineVariant),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.onSurface,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: text.titleSmall!.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        unselectedLabelStyle: text.titleSmall!.copyWith(fontSize: 15, fontWeight: FontWeight.w400),
        indicatorColor: scheme.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: scheme.outlineVariant,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          textStyle: text.labelLarge!.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
      bottomSheetTheme: BottomSheetThemeData(
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      listTileTheme: listTileTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        },
      ),
      splashFactory: InkSparkle.splashFactory,
      extensions: <ThemeExtension<dynamic>>[
        AppColors(
          coverPlaceholder: isDark ? const Color(0xFF2A2A31) : const Color(0xFFE9E6DF),
          shimmerBase: isDark ? const Color(0xFF26262B) : const Color(0xFFECEAE4),
          shimmerHighlight: isDark ? const Color(0xFF34343A) : const Color(0xFFF8F7F3),
          unreadBadge: scheme.primary,
          readerBackgroundDark: const Color(0xFF0E0E10),
          readerBackgroundLight: const Color(0xFFF7F7F9),
        ),
      ],
    );
  }

  static const ListTileThemeData listTileTheme = ListTileThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
  );
}

/// 不属于 Material 配色体系、但全应用共用的几种颜色。
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.coverPlaceholder,
    required this.shimmerBase,
    required this.shimmerHighlight,
    required this.unreadBadge,
    required this.readerBackgroundDark,
    required this.readerBackgroundLight,
  });

  /// 封面还没加载出来时的底色。
  final Color coverPlaceholder;
  final Color shimmerBase;
  final Color shimmerHighlight;

  /// 封面角标（未读章节数）的底色。
  final Color unreadBadge;
  final Color readerBackgroundDark;
  final Color readerBackgroundLight;

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ??
      const AppColors(
        coverPlaceholder: Color(0xFFE9E6DF),
        shimmerBase: Color(0xFFECEAE4),
        shimmerHighlight: Color(0xFFF8F7F3),
        unreadBadge: AppTheme.brand,
        readerBackgroundDark: Color(0xFF0E0E10),
        readerBackgroundLight: Color(0xFFF7F7F9),
      );

  @override
  AppColors copyWith({
    Color? coverPlaceholder,
    Color? shimmerBase,
    Color? shimmerHighlight,
    Color? unreadBadge,
    Color? readerBackgroundDark,
    Color? readerBackgroundLight,
  }) {
    return AppColors(
      coverPlaceholder: coverPlaceholder ?? this.coverPlaceholder,
      shimmerBase: shimmerBase ?? this.shimmerBase,
      shimmerHighlight: shimmerHighlight ?? this.shimmerHighlight,
      unreadBadge: unreadBadge ?? this.unreadBadge,
      readerBackgroundDark: readerBackgroundDark ?? this.readerBackgroundDark,
      readerBackgroundLight: readerBackgroundLight ?? this.readerBackgroundLight,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      coverPlaceholder: Color.lerp(coverPlaceholder, other.coverPlaceholder, t)!,
      shimmerBase: Color.lerp(shimmerBase, other.shimmerBase, t)!,
      shimmerHighlight: Color.lerp(shimmerHighlight, other.shimmerHighlight, t)!,
      unreadBadge: Color.lerp(unreadBadge, other.unreadBadge, t)!,
      readerBackgroundDark: Color.lerp(readerBackgroundDark, other.readerBackgroundDark, t)!,
      readerBackgroundLight: Color.lerp(readerBackgroundLight, other.readerBackgroundLight, t)!,
    );
  }
}
