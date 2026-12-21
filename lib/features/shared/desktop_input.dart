import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';

/// 当前是不是电脑（Windows、macOS、Linux）。按 [defaultTargetPlatform] 判断，测试里默认是安卓。
bool get isDesktop => switch (defaultTargetPlatform) {
  TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
  _ => false,
};

/// 把鼠标滚轮换成翻页：[onPage] 收到 1 表示下一页，-1 表示上一页。
///
/// 按住 Ctrl 时不翻页，留给缩放。和外层的滚动列表抢同一个滚轮事件时，离指针近的一方先登记先得。
/// 连续滚动时 150 毫秒内只翻一页，免得一下滚过好几页。
class WheelPager {
  WheelPager(this.onPage);

  final void Function(int direction) onPage;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  void handle(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || HardwareKeyboard.instance.isControlPressed) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final now = DateTime.now();
      if (now.difference(_last) < const Duration(milliseconds: 150)) return;
      _last = now;
      onPage(dy > 0 ? 1 : -1);
    });
  }
}

/// 电脑上只在按住 Ctrl 时让滚轮缩放图片，不按时滚轮用来翻页和滚动；手机上不受影响。
///
/// [builder] 收到的 `scaleEnabled` 直接交给 [InteractiveViewer.scaleEnabled]。
class DesktopZoomGate extends StatefulWidget {
  const DesktopZoomGate({super.key, required this.builder});

  final Widget Function(BuildContext context, bool scaleEnabled) builder;

  @override
  State<DesktopZoomGate> createState() => _DesktopZoomGateState();
}

class _DesktopZoomGateState extends State<DesktopZoomGate> {
  final bool _desktop = isDesktop;
  bool _ctrl = HardwareKeyboard.instance.isControlPressed;

  @override
  void initState() {
    super.initState();
    if (_desktop) HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    if (_desktop) HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (ctrl != _ctrl && mounted) setState(() => _ctrl = ctrl);
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, !_desktop || _ctrl);
}

/// 电脑版窗口是不是全屏。只由应用自己切换（F11、阅读器的全屏按钮），所以记在这里就够了。
final NotifierProvider<FullScreenController, bool> fullScreenProvider =
    NotifierProvider<FullScreenController, bool>(FullScreenController.new);

class FullScreenController extends Notifier<bool> {
  @override
  bool build() => false;

  /// 进入或退出全屏。原生那边做不到时保持非全屏。
  Future<void> set(bool on) async {
    if (on == state) return;
    state = await ref.read(systemBridgeProvider).setFullScreen(on);
  }

  Future<void> toggle() => set(!state);
}

/// 切换全屏的快捷键意图，[DesktopShortcuts] 把 F11 映射到它。
class ToggleFullScreenIntent extends Intent {
  const ToggleFullScreenIntent();
}

/// 电脑版的全局按键和鼠标：Esc 和鼠标侧键返回上一页，F11 切换全屏，全屏时 Esc 先退出全屏。
///
/// 放在 MaterialApp 的 builder 里，包住整个导航。对话框、菜单等能处理 Flutter 默认的
/// [DismissIntent] 时 Esc 先交给它们；输入框有焦点时 Esc 先让它失去焦点；
/// 阅读器菜单开着时 Esc 先关菜单（阅读器自己处理）。
/// 手机上直接返回 [child]。
class DesktopShortcuts extends ConsumerWidget {
  const DesktopShortcuts({super.key, required this.onBack, required this.child});

  /// 返回上一页，和安卓的返回键走同一条路；已经在首页时什么也不做。
  final Future<bool> Function() onBack;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isDesktop) return child;
    final fullScreen = ref.read(fullScreenProvider.notifier);
    return Listener(
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse && event.buttons & kBackMouseButton != 0) unawaited(onBack());
      },
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.f11): ToggleFullScreenIntent(),
          SingleActivator(LogicalKeyboardKey.escape): _EscapeIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            ToggleFullScreenIntent: CallbackAction<ToggleFullScreenIntent>(onInvoke: (_) => fullScreen.toggle()),
            _EscapeIntent: CallbackAction<_EscapeIntent>(
              onInvoke: (_) {
                if (_dismissFocused() case (true, final result)) {
                  // 输入框接下了 Esc（只是关掉了它的菜单或什么也没做）：让它失去焦点，再按一次才返回。
                  final focus = FocusManager.instance.primaryFocus;
                  if (focus?.context?.findAncestorStateOfType<EditableTextState>() != null) focus!.unfocus();
                  return result;
                }
                return ref.read(fullScreenProvider) ? fullScreen.set(false) : onBack();
              },
            ),
          },
          child: child,
        ),
      ),
    );
  }

  /// 把 Esc 当作 [DismissIntent] 交给焦点所在处最近的处理者（对话框、菜单、输入框）。
  ///
  /// Flutter 默认只找最近的一个：普通页面上那个是路由自己的、处于停用状态，找到就停了，
  /// 所以这里先问它，停用时再由调用方返回上一页。
  static (bool, Object?) _dismissFocused() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return (false, null);
    final action = Actions.maybeFind<DismissIntent>(context);
    if (action == null) return (false, null);
    return Actions.of(context).invokeActionIfEnabled(action, const DismissIntent(), context);
  }
}

class _EscapeIntent extends Intent {
  const _EscapeIntent();
}
