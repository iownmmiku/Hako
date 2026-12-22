import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

double _top(WidgetTester tester, String text) => tester.getTopLeft(find.textContaining(text)).dy;

/// 翻页模式当前显示的那一页正文。
String _pageText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byType(PageView), matching: find.byType(Text)))
    .map((text) => text.data!)
    .join('|');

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

  testWidgets('键盘：滚动模式先收起菜单，空格和方向键翻一屏，上下键滚三行', (tester) async {
    final h = await _open(tester);
    expect(find.byTooltip('阅读工具'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.space);
    expect(find.byTooltip('阅读工具'), findsNothing);
    expect(_position(tester).pixels, 0);

    const line = 19 * 1.85;
    final screen = _position(tester).viewportDimension - line * 2;
    await _press(tester, LogicalKeyboardKey.space);
    expect(_position(tester).pixels, moreOrLessEquals(screen, epsilon: 0.5));
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_position(tester).pixels, moreOrLessEquals(screen + line * 3, epsilon: 0.5));
    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_position(tester).pixels, moreOrLessEquals(screen * 2, epsilon: 0.5));
    await _press(tester, LogicalKeyboardKey.pageUp);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await _press(tester, LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(_position(tester).pixels, moreOrLessEquals(0, epsilon: 0.5));

    // 连按两下等于翻两屏，前一下没滚完的部分不丢。
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 60));
    await _press(tester, LogicalKeyboardKey.space);
    expect(_position(tester).pixels, moreOrLessEquals(screen * 2, epsilon: 0.5));
    await _close(tester, h);
  });

  testWidgets('键盘：滚动途中接上下一章，画面不跳也不漏行', (tester) async {
    final h = await _open(tester);
    await _press(tester, LogicalKeyboardKey.space);
    final screen = _position(tester).viewportDimension - 19 * 1.85 * 2;
    var switched = false;
    for (int i = 0; i < 40 && !switched; i++) {
      final before = _top(tester, '第2章正文第1行');
      await _press(tester, LogicalKeyboardKey.space);
      switched = find.textContaining('第1章正文第1行').evaluate().isEmpty;
      expect(before - _top(tester, '第2章正文第1行'), moreOrLessEquals(screen, epsilon: 0.5), reason: '第 $i 次');
    }
    expect(switched, isTrue);
    expect(await _savedChapter(tester, h), 1);
    await _close(tester, h);
  });

  testWidgets('键盘：在章首往前翻回到上一章末尾，按住不放不会连退', (tester) async {
    final h = await _open(tester, chapter: 2);
    await _press(tester, LogicalKeyboardKey.pageUp);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageUp);
    await tester.pumpAndSettle();
    expect(await _savedChapter(tester, h), 1);
    // 第二章的最后一行在屏幕里。
    expect(_position(tester).pixels, greaterThan(0));
    final end = tester.getBottomLeft(find.textContaining('第2章正文第60行')).dy;
    expect(end, inInclusiveRange(300, 600));
    for (int i = 0; i < 60; i++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.pageUp);
      await tester.pumpAndSettle();
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageUp);
    expect(_position(tester).pixels, 0);
    expect(await _savedChapter(tester, h), 1);
    await _close(tester, h);
  });

  testWidgets('键盘：翻页模式前后翻页，跨章时接到相邻的那一页', (tester) async {
    final h = await _open(tester, chapter: 1, mode: 1);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    final first = _pageText(tester);
    expect(first, startsWith('第2章正文第1行'));
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_pageText(tester), isNot(first));
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_pageText(tester), first);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(_pageText(tester), contains('第1章正文第60行'));
    await _press(tester, LogicalKeyboardKey.pageDown);
    expect(_pageText(tester), first);
    await _close(tester, h);
  });

  testWidgets('键盘：点过正文、用过章节滑块、正文失去焦点之后仍然能翻', (tester) async {
    final h = await _open(tester);
    Future<void> expectMoves(String reason) async {
      final before = _position(tester).pixels;
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(_position(tester).pixels, greaterThan(before), reason: reason);
    }

    // 点正文收起菜单，焦点落在可选中的文字上。
    await tester.tapAt(const Offset(400, 300));
    await tester.pumpAndSettle();
    expect(find.byTooltip('阅读工具'), findsNothing);
    await expectMoves('点过正文');
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    await expectMoves('失去焦点');

    // 点正文两侧的空白也能叫出菜单。
    await tester.tapAt(const Offset(8, 300));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(Slider)));
    await tester.pumpAndSettle();
    expect(await _savedChapter(tester, h), 1);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.byType(Slider), findsNothing);
    expect(await _savedChapter(tester, h), 1);
    await expectMoves('用过滑块');
    await _close(tester, h);
  });

  testWidgets(
    '电脑上窗口很宽时正文不超过 40 个字并居中，手机上仍然铺满',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final desktop = debugDefaultTargetPlatformOverride == TargetPlatform.windows;
      for (final mode in <int>[0, 1]) {
        final h = await _open(tester, mode: mode);
        final area = mode == 0
            ? tester.getRect(find.byType(SelectableText).first)
            : tester.getRect(
                find.descendant(of: find.byType(PageView), matching: find.byType(SingleChildScrollView)).first,
              );
        expect(area.width, moreOrLessEquals(desktop ? 19 * 40 : 1920 - 48, epsilon: 1));
        expect(area.center.dx, moreOrLessEquals(960, epsilon: 1));
        await _close(tester, h);
      }
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.windows, TargetPlatform.android}),
  );

  testWidgets('翻页模式：改变窗口大小后停在读到的地方', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = await _open(tester, mode: 1);
    for (int i = 0; i < 3; i++) {
      await _press(tester, LogicalKeyboardKey.arrowRight);
    }
    final first = RegExp(r'第1章正文第\d+行').firstMatch(_pageText(tester))!.group(0)!;
    expect(first, isNot('第1章正文第1行'));
    // 变小、变大、来回变都不离开正在读的那一行。
    for (final size in const <Size>[Size(500, 300), Size(1600, 1000), Size(700, 400), Size(800, 600)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(_pageText(tester), contains(first), reason: '$size');
    }
    await _close(tester, h);
  });
}
