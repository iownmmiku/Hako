import 'package:material_ui/material_ui.dart';

import '../shared/empty_state.dart';

/// 探索：各内容源的首页、分类和排行。
class ExplorePage extends StatelessWidget {
  const ExplorePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('探索')),
      body: const EmptyState(
        icon: Icons.explore_outlined,
        title: '内容源正在接入',
        message: 'MangaDex 和 Bangumi 两个内容源会在下一步接入，届时这里可以浏览、搜索和分类查找漫画。',
      ),
    );
  }
}
