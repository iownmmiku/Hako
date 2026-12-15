import 'package:material_ui/material_ui.dart';

/// 设置页、详情页里的小节标题。
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Text(
      title,
      style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: trailing == null ? text : Row(children: <Widget>[Expanded(child: text), trailing!]),
    );
  }
}
