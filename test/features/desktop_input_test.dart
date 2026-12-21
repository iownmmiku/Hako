import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/core/platform/system_bridge.dart';
import 'package:hako/features/shared/comic_tile.dart';
import 'package:hako/features/shared/desktop_input.dart';
import 'package:material_ui/material_ui.dart';

/// 记下全屏请求，并假装原生那边总能做到。
class _Bridge extends SystemBridge {
  final List<bool> fullScreenCalls = <bool>[];

  @override
  Future<bool> setFullScreen(bool on) async {
    fullScreenCalls.add(on);
    return on;
  }
}

final TargetPlatformVariant _windows = TargetPlatformVariant.only(TargetPlatform.windows);

/// 首页上再打开一页「详情」，返回导航器。
Future<GlobalKey<NavigatorState>> _pumpApp(WidgetTester tester, _Bridge bridge) async {
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [systemBridgeProvider.overrideWithValue(bridge)],
      child: MaterialApp(
        navigatorKey: navigator,
        builder: (context, child) => DesktopShortcuts(onBack: () => navigator.currentState!.maybePop(), child: child!),
        home: const Scaffold(body: Text('首页')),
      ),
    ),
  );
  navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('详情'))));
  await tester.pumpAndSettle();
  return navigator;
}

void main() {
  testWidgets('电脑上 Esc 返回上一页，已在首页时不再处理', (tester) async {
    await _pumpApp(tester, _Bridge());

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('详情'), findsNothing);
    expect(find.text('首页'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
  }, variant: _windows);

  testWidgets('电脑上鼠标侧键返回上一页', (tester) async {
    await _pumpApp(tester, _Bridge());

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse, buttons: kBackMouseButton);
    await gesture.down(tester.getCenter(find.text('详情')));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('详情'), findsNothing);
    expect(find.text('首页'), findsOneWidget);
  }, variant: _windows);

  testWidgets('F11 切换全屏；全屏时 Esc 先退出全屏，再按才返回', (tester) async {
    final bridge = _Bridge();
    await _pumpApp(tester, bridge);

    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pumpAndSettle();
    expect(bridge.fullScreenCalls, <bool>[true]);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(bridge.fullScreenCalls, <bool>[true, false]);
    expect(find.text('详情'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
    expect(bridge.fullScreenCalls, <bool>[true, false]);
  }, variant: _windows);

  testWidgets('对话框开着时 Esc 只关对话框', (tester) async {
    final navigator = await _pumpApp(tester, _Bridge());
    showDialog<void>(context: navigator.currentContext!, builder: (_) => const AlertDialog(content: Text('对话框')));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('对话框'), findsNothing);
    expect(find.text('详情'), findsOneWidget);
  }, variant: _windows);

  testWidgets('输入框有焦点时第一下 Esc 只让它失去焦点，第二下才返回', (tester) async {
    final navigator = await _pumpApp(tester, _Bridge());
    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold(body: TextField(autofocus: true))),
    );
    await tester.pumpAndSettle();
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.focusNode.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(field.focusNode.hasFocus, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('详情'), findsOneWidget);
  }, variant: _windows);

  testWidgets('手机上不接管 Esc 和 F11', (tester) async {
    final bridge = _Bridge();
    await _pumpApp(tester, bridge);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pumpAndSettle();
    expect(find.text('详情'), findsOneWidget);
    expect(bridge.fullScreenCalls, isEmpty);
  });

  testWidgets('漫画格子上点右键等同长按', (tester) async {
    var longPresses = 0;
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 160,
              child: ComicTile(
                cover: const ColoredBox(color: Colors.grey),
                title: '标题',
                onTap: () => taps++,
                onLongPress: () => longPresses++,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(ComicTile), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(longPresses, 1);
    expect(taps, 0);
  });
}
