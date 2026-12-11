import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/storage/settings.dart';

/// 外观设置：主题模式、动态取色、主题色。
class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('外观')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: <Widget>[
          _SectionHeader('主题模式'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<AppThemeMode>(
              showSelectedIcon: false,
              segments: const <ButtonSegment<AppThemeMode>>[
                ButtonSegment(
                  value: AppThemeMode.system,
                  label: Text('跟随系统'),
                  icon: Icon(Icons.brightness_auto_outlined),
                ),
                ButtonSegment(
                  value: AppThemeMode.light,
                  label: Text('浅色'),
                  icon: Icon(Icons.light_mode_outlined),
                ),
                ButtonSegment(
                  value: AppThemeMode.dark,
                  label: Text('深色'),
                  icon: Icon(Icons.dark_mode_outlined),
                ),
              ],
              selected: <AppThemeMode>{settings.themeMode},
              onSelectionChanged: (selection) => ref
                  .read(settingsProvider.notifier)
                  .update(
                    (current) =>
                        current.copyWith(themeMode: selection.first),
                  ),
            ),
          ),
          SwitchListTile(
            title: const Text('动态取色'),
            subtitle: const Text('跟随系统壁纸配色，仅在支持该特性的系统上生效'),
            value: settings.useDynamicColor,
            onChanged: (value) => ref
                .read(settingsProvider.notifier)
                .update((current) => current.copyWith(useDynamicColor: value)),
          ),
          if (!settings.useDynamicColor) ...<Widget>[
            const _SectionHeader('主题色'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final choice in AppTheme.seedChoices)
                    ChoiceChip(
                      avatar: CircleAvatar(backgroundColor: choice.color),
                      label: Text(choice.name),
                      selected:
                          (settings.seedColorValue ?? AppTheme.defaultSeed.toARGB32()) ==
                          choice.color.toARGB32(),
                      onSelected: (_) => ref
                          .read(settingsProvider.notifier)
                          .update(
                            (current) => current.copyWith(
                              seedColorValue: choice.color.toARGB32(),
                            ),
                          ),
                    ),
                ],
              ),
            ),
          ],
          SwitchListTile(
            title: const Text('显示 NSFW 内容'),
            subtitle: const Text('关闭后，内容源不会返回成人向的条目'),
            value: settings.showNsfw,
            onChanged: (value) => ref
                .read(settingsProvider.notifier)
                .update((current) => current.copyWith(showNsfw: value)),
          ),
          SwitchListTile(
            title: const Text('模糊 NSFW 封面'),
            value: settings.blurNsfwCovers,
            onChanged: (value) => ref
                .read(settingsProvider.notifier)
                .update(
                  (current) => current.copyWith(blurNsfwCovers: value),
                ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}
