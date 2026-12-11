import 'package:material_ui/material_ui.dart';

/// 应用主题。基于 Material 3，配色来自种子色或系统动态取色。
abstract final class AppTheme {
  AppTheme._();

  /// 没有动态取色、用户也没选过种子色时使用的默认配色。
  static const Color defaultSeed = Color(0xFF4F6BED);

  /// 可供用户挑选的种子色。
  static const List<({String name, Color color})> seedChoices =
      <({String name, Color color})>[
        (name: '靛蓝', color: defaultSeed),
        (name: '青碧', color: Color(0xFF00897B)),
        (name: '珊瑚', color: Color(0xFFE8607A)),
        (name: '琥珀', color: Color(0xFFD98200)),
        (name: '松绿', color: Color(0xFF2E7D5B)),
        (name: '黛紫', color: Color(0xFF7B4FBF)),
      ];

  /// 生成配色方案：优先用系统动态取色的结果，其次种子色。
  static ColorScheme scheme({
    required Brightness brightness,
    Color? seed,
    ColorScheme? dynamicScheme,
  }) {
    if (dynamicScheme != null) return dynamicScheme;
    return ColorScheme.fromSeed(
      seedColor: seed ?? defaultSeed,
      brightness: brightness,
    );
  }

  static ThemeData build(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    final radius16 = BorderRadius.circular(16);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        scrolledUnderElevation: 1,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: radius16),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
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
          coverPlaceholder: isDark
              ? const Color(0xFF2A2A33)
              : const Color(0xFFE6E8F0),
          shimmerBase: isDark
              ? const Color(0xFF26262E)
              : const Color(0xFFE9EBF2),
          shimmerHighlight: isDark
              ? const Color(0xFF34343E)
              : const Color(0xFFF6F7FB),
          unreadBadge: scheme.error,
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
        coverPlaceholder: Color(0xFFE6E8F0),
        shimmerBase: Color(0xFFE9EBF2),
        shimmerHighlight: Color(0xFFF6F7FB),
        unreadBadge: Color(0xFFB3261E),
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
      shimmerHighlight: Color.lerp(
        shimmerHighlight,
        other.shimmerHighlight,
        t,
      )!,
      unreadBadge: Color.lerp(unreadBadge, other.unreadBadge, t)!,
      readerBackgroundDark: Color.lerp(
        readerBackgroundDark,
        other.readerBackgroundDark,
        t,
      )!,
      readerBackgroundLight: Color.lerp(
        readerBackgroundLight,
        other.readerBackgroundLight,
        t,
      )!,
    );
  }
}
