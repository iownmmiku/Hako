import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/features/media/text_reader.dart';
import 'package:material_ui/material_ui.dart';

import '../support/harness.dart';

/// 三章的本地书，每章都比一屏长得多。正文是编的。
List<Section> _book() => <Section>[
  for (final (i, name) in <String>['第一章 出发', '第二章 路上', '第三章 到达'].indexed)
    (title: name, body: <String>[for (int line = 1; line <= 60; line++) '第${i + 1}章正文第$line行，一段示例文字。'].join('\n')),
];

/// 打开阅读器：从第 [chapter] 章开始，[mode] 0 是滚动，1 是翻页。
Future<Harness> _open(WidgetTester tester, {int chapter = 0, int mode = 0}) async {
  final h = (await tester.runAsync(Harness.create))!;
  await tester.runAsync(() async {
    await storeParts(h.db.sourceKvDao, 'book', _book());
    await h.db.sourceKvDao.write('_novels', 'name:book', '示例小说');
    await h.db.sourceKvDao.write(
      '_novels',
      'position:book',
      jsonEncode(<String, Object?>{'chapter': chapter, 'mode': mode}),
    );
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[appDbProvider.overrideWithValue(h.db)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => openNovel(context, (name: '示例小说', id: 'book', url: null)),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开'));
  await tester.pumpAndSettle();
  return h;
}

/// 先卸掉页面（阅读器退出时会保存进度），再关数据库。
Future<void> _close(WidgetTester tester, Harness h) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.runAsync(h.dispose);
}

Future<int> _savedChapter(WidgetTester tester, Harness h) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
  final raw = await tester.runAsync(() => h.db.sourceKvDao.read('_novels', 'position:book'));
  return (jsonDecode(raw!) as Map)['chapter'] as int;
}

ScrollPosition _position(WidgetTester tester) => tester.state<ScrollableState>(find.byType(Scrollable).first).position;

void main() {
  testWidgets('滚动模式：读到章末直接接着读下一章，换章时画面不跳', (tester) async {
    final h = await _open(tester);
    expect(find.textContaining('第1章正文第1行'), findsOneWidget);
    // 下一章已经预取，接在本章后面，带章节标题。
    expect(find.text('第二章 路上'), findsOneWidget);
    expect(find.textContaining('第2章正文第1行'), findsOneWidget);

    // 每次往下滚 80：换章（去掉上面读完的第一章）的那一下，下一章正文在屏幕上也只能移动 80。
    final next = find.textContaining('第2章正文第1行');
    var switched = false;
    for (int i = 0; i < 400 && !switched; i++) {
      final before = tester.getTopLeft(next).dy;
      final position = _position(tester);
      position.jumpTo(position.pixels + 80);
      await tester.pump();
      switched = find.textContaining('第1章正文第1行').evaluate().isEmpty;
      expect(before - tester.getTopLeft(next).dy, moreOrLessEquals(80, epsilon: 0.5), reason: '第 $i 次');
    }
    expect(switched, isTrue);
    // 第一章已经从视图里去掉，当前章变成第二章，后面又接上了第三章。
    expect(find.text('第三章 到达'), findsOneWidget);
    expect(await _savedChapter(tester, h), 1);
    await _close(tester, h);
  });

  testWidgets('滚动模式：用手指一路往上滑也会接着进入下一章', (tester) async {
    final h = await _open(tester);
    for (int i = 0; i < 60 && find.textContaining('第1章正文第1行').evaluate().isNotEmpty; i++) {
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('第1章正文第1行'), findsNothing);
    expect(await _savedChapter(tester, h), 1);
    await _close(tester, h);
  });

  testWidgets('滚动模式：最后一章后面提示全书完', (tester) async {
    final h = await _open(tester, chapter: 2);
    expect(find.text('全书完'), findsOneWidget);
    expect(find.text('正在加载下一章…'), findsNothing);
    await _close(tester, h);
  });

  testWidgets('翻页模式：翻过最后一页直接进入下一章的第一页', (tester) async {
    final h = await _open(tester, mode: 1);
    expect(find.textContaining('第1章正文第1行'), findsOneWidget);
    for (int i = 0; i < 80 && find.textContaining('第2章正文第1行').evaluate().isEmpty; i++) {
      await tester.fling(find.byType(PageView), const Offset(-600, 0), 2000);
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('第2章正文第1行'), findsOneWidget);
    expect(await _savedChapter(tester, h), 1);
    await _close(tester, h);
  });
}
