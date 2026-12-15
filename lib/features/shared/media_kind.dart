import 'package:material_ui/material_ui.dart';

/// 书架、发现、动态共用的三类内容。颜色只用来区分，旁边总配文字。
enum MediaKind {
  comic('漫画', Color(0xFFC8371D)),
  anime('番剧', Color(0xFF2F5BD3)),
  novel('小说', Color(0xFF1E7A5A));

  const MediaKind(this.label, this.color);

  final String label;

  /// 角标底色。三种颜色和白字的对比度都在 4.5:1 以上。
  final Color color;

  /// Bangumi 条目的 medium 字段（anime / novel / book）对应的类型。
  static MediaKind ofMedium(Object? medium) => switch (medium) {
    'anime' => anime,
    'novel' => novel,
    _ => comic,
  };
}

/// 类型角标：色底白字。[outlined] 用在封面上，加一圈浅色描边和图片分开。
class KindTag extends StatelessWidget {
  const KindTag(this.kind, {super.key, this.outlined = false, this.fontSize = 10});

  final MediaKind kind;
  final bool outlined;
  final double fontSize;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: kind.color,
      borderRadius: BorderRadius.circular(4),
      border: outlined ? Border.all(color: Colors.white.withValues(alpha: 0.6)) : null,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: Text(
        kind.label,
        style: TextStyle(fontSize: fontSize, height: 1.3, fontWeight: FontWeight.w700, color: Colors.white),
      ),
    ),
  );
}

/// 没有封面图时的占位：按标题挑一个沉稳的底色，左下角写书名。
class TitleCover extends StatelessWidget {
  const TitleCover({super.key, required this.title, this.borderRadius = 8});

  final String title;
  final double borderRadius;

  static const List<Color> _palette = <Color>[
    Color(0xFF3A3F58),
    Color(0xFF7A4B3A),
    Color(0xFF4E6B5C),
    Color(0xFF5B4F7A),
    Color(0xFF3E6E8E),
    Color(0xFF8A5A2B),
    Color(0xFF2E7D6B),
    Color(0xFF4A4A5E),
  ];

  /// 同一个标题每次都是同一种颜色。
  static Color colorOf(String title) =>
      _palette[title.codeUnits.fold<int>(7, (hash, unit) => (hash * 31 + unit) & 0x7fffffff) % _palette.length];

  @override
  Widget build(BuildContext context) {
    final scope = TitleCoverScope.maybeOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: ColoredBox(
        color: colorOf(title),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 列表和卡片里的小缩略图只留色块，旁边已经写了书名，字太小反而难看。
            if (constraints.maxWidth < 72 || (scope?.hideTitle ?? false)) return const SizedBox.expand();
            final size = (constraints.maxWidth / 6).clamp(12.0, 18.0);
            final gap = size * 0.6;
            // 书名在封面下方或旁边另有一份，读屏时不重复念。
            return ExcludeSemantics(
              child: Padding(
                padding: EdgeInsets.fromLTRB(gap, gap, gap, gap + (scope?.bottomGap ?? 0)),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 封面上另有东西压在书名的位置时，由外层告诉 [TitleCover]：
/// 书名已经叠在封面上（紧凑网格）就不再画一遍；右下角有按钮就把书名往上挪开。
class TitleCoverScope extends InheritedWidget {
  const TitleCoverScope({super.key, this.hideTitle = false, this.bottomGap = 0, required super.child});

  final bool hideTitle;
  final double bottomGap;

  static TitleCoverScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TitleCoverScope>();

  @override
  bool updateShouldNotify(TitleCoverScope oldWidget) =>
      oldWidget.hideTitle != hideTitle || oldWidget.bottomGap != bottomGap;
}

/// 分段切换：浅灰底槽里一个白色滑块，发现页顶部切换内容类型用。
class KindSwitch extends StatelessWidget {
  const KindSwitch({super.key, required this.labels, required this.selected, required this.onChanged});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          for (final (i, label) in labels.indexed)
            Expanded(
              child: Semantics(
                selected: i == selected,
                button: true,
                child: Material(
                  color: i == selected ? (dark ? scheme.surfaceBright : scheme.surfaceContainerLowest) : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onChanged(i),
                    child: SizedBox(
                      height: 38,
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: i == selected ? FontWeight.w700 : FontWeight.w400,
                            color: i == selected ? scheme.onSurface : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 页面里的小节标题，右侧可放一个文字按钮。
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.note, this.trailing});

  final String title;

  /// 标题后面的灰色补充，例如「· 23 部」。
  final String? note;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
      child: Row(
        children: <Widget>[
          Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: scheme.onSurface)),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(note!, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
            ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}
