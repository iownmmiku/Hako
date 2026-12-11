import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../app/app.dart';
import '../shared/empty_state.dart';

/// 书架：收藏的漫画。
class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('书架')),
      body: EmptyState(
        icon: Icons.auto_stories_outlined,
        title: '书架还是空的',
        message: '在探索页找到喜欢的漫画后，点“收藏”就会出现在这里。',
        action: FilledButton.tonal(
          onPressed: () => context.go(AppRoutes.explore),
          child: const Text('去探索'),
        ),
      ),
    );
  }
}
