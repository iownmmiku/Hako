import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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
