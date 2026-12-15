import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/shared/comic_tile.dart';
import 'package:hako/features/shared/media_kind.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpTile(WidgetTester tester, ComicTileStyle style, {Widget? action}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 140,
              child: ComicTile(
                cover: const TitleCover(title: '占位书名'),
                title: '占位书名',
                style: style,
                trailingAction: action,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('舒适网格：占位封面上写书名，下面再写一遍', (tester) async {
    await pumpTile(tester, ComicTileStyle.comfortable);
    expect(find.text('占位书名'), findsNWidgets(2));
  });

  testWidgets('紧凑网格：书名已经叠在封面底部，占位色块上不再写', (tester) async {
    await pumpTile(tester, ComicTileStyle.compact);
    expect(find.text('占位书名'), findsOneWidget);
  });

  testWidgets('右下角有按钮时，占位封面上的书名挪到按钮上方', (tester) async {
    const button = SizedBox(key: ValueKey<String>('action'), width: 40, height: 40);
    await pumpTile(tester, ComicTileStyle.coverOnly, action: button);
    final title = tester.getRect(find.text('占位书名'));
    final action = tester.getRect(find.byKey(const ValueKey<String>('action')));
    expect(title.bottom, lessThanOrEqualTo(action.top));

    await pumpTile(tester, ComicTileStyle.coverOnly);
    expect(tester.getRect(find.text('占位书名')).bottom, greaterThan(action.top));
  });
}
