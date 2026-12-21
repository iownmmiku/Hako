import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../updates/app_updates.dart';
import '../updates/update_service.dart';

/// 窗口宽度达到这个值时，主导航从底部移到左侧。
const double wideLayoutWidth = 840;

/// 四个主页签共用的外壳：上面是当前页签的页面，下面（宽窗口时在左侧）是导航栏。
class MainShellPage extends ConsumerWidget {
  const MainShellPage({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(unseenUpdatesProvider).value ?? 0;
    Widget activityIcon(IconData icon) => Badge.count(count: count, isLabelVisible: count > 0, child: Icon(icon));
    // 有新版本或内容源更新时，“我的”上显示一个小圆点。
    final hasUpdates = ref.watch(updateHintsProvider.select((hints) => hints.any));
    Widget meIcon(IconData icon) => Badge(isLabelVisible: hasUpdates, child: Icon(icon));
    final destinations = <({Widget icon, Widget selectedIcon, String label})>[
      (icon: const Icon(Icons.auto_stories_outlined), selectedIcon: const Icon(Icons.auto_stories), label: '书架'),
      (icon: const Icon(Icons.explore_outlined), selectedIcon: const Icon(Icons.explore), label: '发现'),
      (icon: activityIcon(Icons.notifications_none), selectedIcon: activityIcon(Icons.notifications), label: '动态'),
      (icon: meIcon(Icons.person_outline), selectedIcon: meIcon(Icons.person), label: '我的'),
    ];
    final divider = BorderSide(color: Theme.of(context).colorScheme.outlineVariant);
    // 窗口够宽（电脑、平板横屏）时导航放到左侧，内容区留出完整的高度。
    if (MediaQuery.sizeOf(context).width >= wideLayoutWidth) {
      return Scaffold(
        body: Row(
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(border: Border(right: divider)),
              child: NavigationRail(
                selectedIndex: navigationShell.currentIndex,
                onDestinationSelected: _onDestinationSelected,
                labelType: NavigationRailLabelType.all,
                groupAlignment: -0.85,
                destinations: <NavigationRailDestination>[
                  for (final d in destinations)
                    NavigationRailDestination(icon: d.icon, selectedIcon: d.selectedIcon, label: Text(d.label)),
                ],
              ),
            ),
            Expanded(child: navigationShell),
          ],
        ),
      );
    }
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: divider)),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: _onDestinationSelected,
          destinations: <NavigationDestination>[
            for (final d in destinations)
              NavigationDestination(icon: d.icon, selectedIcon: d.selectedIcon, label: d.label),
          ],
        ),
      ),
    );
  }

  void _onDestinationSelected(int index) {
    // 再点一次当前页签就回到该页签的首页。
    navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex);
  }
}
