import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../updates/app_updates.dart';
import '../updates/update_service.dart';

/// 四个主页签共用的外壳：上面是当前页签的页面，下面是导航栏。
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
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: _onDestinationSelected,
          destinations: <NavigationDestination>[
            const NavigationDestination(
              icon: Icon(Icons.auto_stories_outlined),
              selectedIcon: Icon(Icons.auto_stories),
              label: '书架',
            ),
            const NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore),
              label: '发现',
            ),
            NavigationDestination(
              icon: activityIcon(Icons.notifications_none),
              selectedIcon: activityIcon(Icons.notifications),
              label: '动态',
            ),
            NavigationDestination(icon: meIcon(Icons.person_outline), selectedIcon: meIcon(Icons.person), label: '我的'),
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
