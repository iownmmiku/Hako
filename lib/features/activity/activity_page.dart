import 'package:material_ui/material_ui.dart';

import '../shared/empty_state.dart';

/// 动态：“更新”是书架里漫画的新章节，“历史”是读过的记录。
class ActivityPage extends StatelessWidget {
  const ActivityPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('动态'),
          bottom: const TabBar(
            tabs: <Widget>[
              Tab(text: '更新'),
              Tab(text: '历史'),
            ],
          ),
        ),
        body: const TabBarView(
          children: <Widget>[
            EmptyState(
              icon: Icons.new_releases_outlined,
              title: '还没有新章节',
              message: '书架里有漫画之后，这里会显示它们更新的章节。',
            ),
            EmptyState(
              icon: Icons.history,
              title: '还没有阅读记录',
              message: '读过的漫画会记录在这里，方便接着上次继续。',
            ),
          ],
        ),
      ),
    );
  }
}
