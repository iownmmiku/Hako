import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../core/storage/settings.dart';
import '../reader/reader_settings_sheet.dart' show ChoiceRow;
import 'library_logic.dart';
import 'library_providers.dart';

/// 书架的“筛选 / 排序 / 显示”面板。[collection] 是当前页签（排序按收藏夹记忆）。
Future<void> showLibrarySettings(BuildContext context, {Collection? collection}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.65,
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: <Widget>[
            const TabBar(
              tabs: <Widget>[
                Tab(text: '筛选'),
                Tab(text: '排序'),
                Tab(text: '显示'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: <Widget>[
                  const _FilterTab(),
                  _SortTab(collectionId: collection?.id),
                  const LibraryDisplaySettings(),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _FilterTab extends ConsumerWidget {
  const _FilterTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final update = ref.read(settingsProvider.notifier).update;
    Widget tri(String title, TriState value, AppSettings Function(AppSettings s, TriState v) apply) {
      return CheckboxListTile(
        title: Text(title),
        tristate: true,
        // 三态复选框：勾=只看，横杠（null）=排除，空=不管。
        value: switch (value) {
          TriState.ignore => false,
          TriState.include => true,
          TriState.exclude => null,
        },
        subtitle: value == TriState.exclude ? const Text('排除') : null,
        onChanged: (_) => update((s) => apply(s, value.next)),
      );
    }

    return ListView(
      children: <Widget>[
        tri('已下载', settings.filterDownloaded, (s, v) => s.copyWith(filterDownloaded: v)),
        tri('未读', settings.filterUnread, (s, v) => s.copyWith(filterUnread: v)),
        tri('已开始', settings.filterStarted, (s, v) => s.copyWith(filterStarted: v)),
        tri('已完结', settings.filterCompleted, (s, v) => s.copyWith(filterCompleted: v)),
        tri('已追踪', settings.filterTracked, (s, v) => s.copyWith(filterTracked: v)),
      ],
    );
  }
}

class _SortTab extends ConsumerWidget {
  const _SortTab({this.collectionId});

  final int? collectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final collection = collectionId == null
        ? null
        : (ref.watch(collectionsProvider).value ?? const <Collection>[]).where((c) => c.id == collectionId).firstOrNull;
    final sort = collection == null
        ? settings.defaultLibrarySort
        : LibrarySort.values.asNameMap()[collection.sortType] ?? settings.defaultLibrarySort;
    final ascending = collection == null ? settings.defaultLibrarySortAscending : collection.sortAscending;

    Future<void> select(LibrarySort value) async {
      final nextAscending = value == sort ? !ascending : (value == LibrarySort.title);
      if (collection == null) {
        await ref
            .read(settingsProvider.notifier)
            .update((s) => s.copyWith(defaultLibrarySort: value, defaultLibrarySortAscending: nextAscending));
      } else {
        await ref.read(libraryDaoProvider).setCollectionSort(collection.id, value.name, nextAscending);
      }
    }

    return ListView(
      children: <Widget>[
        if (collection != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('“${collection.name}”单独记住排序方式', style: Theme.of(context).textTheme.bodySmall),
          ),
        for (final value in LibrarySort.values)
          ListTile(
            leading: value == sort
                ? Icon(
                    value == LibrarySort.random
                        ? Icons.shuffle
                        : (ascending ? Icons.arrow_upward : Icons.arrow_downward),
                  )
                : const SizedBox(width: 24),
            title: Text(librarySortLabel(value)),
            selected: value == sort,
            onTap: () => select(value),
          ),
      ],
    );
  }
}

/// 书架显示设置（面板和“设置 → 书架”共用）。
class LibraryDisplaySettings extends ConsumerWidget {
  const LibraryDisplaySettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final update = ref.read(settingsProvider.notifier).update;
    String columns(int value) => value == 0 ? '自动' : '$value 列';
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Wrap(
          spacing: 8,
          children: [
            for (final (name, mode, n) in [
              ('大封面', LibraryDisplayMode.coverOnlyGrid, 2),
              ('均衡', LibraryDisplayMode.comfortableGrid, 3),
              ('紧凑排列', LibraryDisplayMode.compactGrid, 5),
              ('清单', LibraryDisplayMode.list, 0),
            ])
              ActionChip(
                label: Text(name),
                onPressed: () => update(
                  (s) => s.copyWith(libraryDisplayMode: mode, portraitColumns: n, landscapeColumns: n == 0 ? 0 : n + 2),
                ),
              ),
          ],
        ),
        ChoiceRow<LibraryDisplayMode>(
          title: '显示方式',
          values: LibraryDisplayMode.values,
          selected: settings.libraryDisplayMode,
          label: displayModeLabel,
          onSelected: (value) => update((s) => s.copyWith(libraryDisplayMode: value)),
        ),
        ListTile(
          title: Text('竖屏每行：${columns(settings.portraitColumns)}'),
          subtitle: Slider(
            value: settings.portraitColumns.toDouble().clamp(0, 8),
            max: 8,
            divisions: 8,
            label: columns(settings.portraitColumns),
            onChanged: (value) => update((s) => s.copyWith(portraitColumns: value.round())),
          ),
        ),
        ListTile(
          title: Text('横屏每行：${columns(settings.landscapeColumns)}'),
          subtitle: Slider(
            value: settings.landscapeColumns.toDouble().clamp(0, 12),
            max: 12,
            divisions: 12,
            label: columns(settings.landscapeColumns),
            onChanged: (value) => update((s) => s.copyWith(landscapeColumns: value.round())),
          ),
        ),
        SwitchListTile(
          title: const Text('已下载徽标'),
          value: settings.downloadBadge,
          onChanged: (value) => update((s) => s.copyWith(downloadBadge: value)),
        ),
        SwitchListTile(
          title: const Text('未读徽标'),
          value: settings.unreadBadge,
          onChanged: (value) => update((s) => s.copyWith(unreadBadge: value)),
        ),
        SwitchListTile(
          title: const Text('语言徽标'),
          value: settings.languageBadge,
          onChanged: (value) => update((s) => s.copyWith(languageBadge: value)),
        ),
        SwitchListTile(
          title: const Text('“继续阅读”按钮'),
          value: settings.showContinueReadingButton,
          onChanged: (value) => update((s) => s.copyWith(showContinueReadingButton: value)),
        ),
        SwitchListTile(
          title: const Text('显示收藏夹页签'),
          value: settings.showCategoryTabs,
          onChanged: (value) => update((s) => s.copyWith(showCategoryTabs: value)),
        ),
        SwitchListTile(
          title: const Text('页签上显示数量'),
          value: settings.showCategoryItemCount,
          onChanged: (value) => update((s) => s.copyWith(showCategoryItemCount: value)),
        ),
      ],
    );
  }
}
