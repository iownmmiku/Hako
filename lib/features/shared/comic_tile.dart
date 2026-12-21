import 'package:material_ui/material_ui.dart';

import 'media_kind.dart';

/// 封面网格的样式（对应书架的几种显示模式，探索和搜索用舒适网格）。
enum ComicTileStyle { compact, comfortable, coverOnly }

/// 封面角上的小徽标。
class TileBadge {
  const TileBadge(this.text, {this.primary = false});

  final String text;

  /// 主色（未读数）还是次要色（已下载、语言）。
  final bool primary;
}

/// 网格里的一部漫画：封面 + 标题，带徽标、选中状态。
class ComicTile extends StatelessWidget {
  const ComicTile({
    super.key,
    required this.cover,
    required this.title,
    this.subtitle,
    this.style = ComicTileStyle.comfortable,
    this.badges = const <TileBadge>[],
    this.selected = false,
    this.dimmed = false,
    this.onTap,
    this.onLongPress,
    this.trailingAction,
    this.kind,
  });

  final Widget cover;
  final String title;
  final String? subtitle;
  final ComicTileStyle style;
  final List<TileBadge> badges;
  final bool selected;

  /// 已在书架里等情况下把封面压暗一点。
  final bool dimmed;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// 封面右下角的按钮（例如“继续阅读”）。
  final Widget? trailingAction;

  /// 书架「全部」里混排时，左上角标出漫画、番剧还是小说。徽标随之挪到右上角。
  final MediaKind? kind;

  /// 封面的宽高比。
  static const double coverAspect = 2 / 3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final coverStack = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Opacity(
          opacity: dimmed ? 0.45 : 1,
          // 没有封面图时，占位色块上的书名不要和下面叠的标题、右下角的按钮撞在一起。
          child: TitleCoverScope(
            hideTitle: style == ComicTileStyle.compact,
            bottomGap: trailingAction == null ? 0 : 44,
            child: cover,
          ),
        ),
        if (style == ComicTileStyle.compact)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[Colors.transparent, Colors.black.withValues(alpha: 0.75)],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
                ),
              ),
            ),
          ),
        if (kind != null) Positioned(left: 5, top: 5, child: KindTag(kind!, outlined: true)),
        if (badges.isNotEmpty)
          Positioned(
            left: kind == null ? 4 : null,
            right: kind == null ? null : 4,
            top: 4,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final badge in badges)
                    ColoredBox(
                      color: badge.primary ? scheme.primary : scheme.tertiary,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        child: Text(
                          badge.text,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: badge.primary ? scheme.onPrimary : scheme.onTertiary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (trailingAction != null) Positioned(right: 4, bottom: style == ComicTileStyle.compact ? 40 : 4, child: trailingAction!),
        if (selected)
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scheme.primary, width: 3),
            ),
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.check_circle, color: scheme.onPrimary),
              ),
            ),
          ),
      ],
    );
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      onLongPress: onLongPress,
      // 电脑上用鼠标右键代替长按。
      onSecondaryTap: onLongPress,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AspectRatio(aspectRatio: coverAspect, child: coverStack),
            if (style == ComicTileStyle.comfortable) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500, color: scheme.onSurface),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// 舒适网格每格的高宽比（封面 + 两行标题 + 一行副标题）。
  static double childAspectRatio(ComicTileStyle style) => switch (style) {
    ComicTileStyle.comfortable => 0.52,
    _ => coverAspect - 0.02,
  };
}
