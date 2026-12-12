import 'dart:async';

/// 源脚本经桥发来的一条消息（`{op, ...}`，已解析）。
/// 返回值会被序列化成 JSON 字符串交回脚本；返回 null 表示没有返回值。
typedef JsBridgeHandler = Future<String?> Function(Map<String, dynamic> message);

/// 脚本自身的问题：语法错误、未捕获的异常等。
class JsEngineException implements Exception {
  const JsEngineException(this.message, {this.stack});

  final String message;

  /// 脚本给出的调用栈，方便在调试台里定位到源文件的行。
  final String? stack;

  @override
  String toString() => 'JsEngineException: $message';
}

/// 等待脚本的时间超过了上限。脚本可能还在跑，这个引擎不能再用了。
class JsEngineTimeout extends JsEngineException {
  const JsEngineTimeout() : super('脚本执行超时');
}

/// 能运行源脚本的 JS 引擎。
///
/// 宿主只依赖这一个抽象：换引擎时只改实现类，测试里也可以换成假的。
abstract class JsEngine {
  /// 同步执行一段脚本（预置脚本、源脚本）。脚本抛错时抛出 [JsEngineException]。
  void eval(String code);

  /// 求值 [expression]，等它返回的 Promise 落定，把落定值当 JSON 文本解析后返回。
  ///
  /// 表达式没有返回 Promise 时，直接按它返回的字符串处理。[timeout] 只约束等待 Promise
  /// 的时间；超时后引擎的状态不可信，调用方应当丢弃这个引擎并换一个新的。
  Future<Object?> evalJson(String expression, {Duration? timeout});

  void dispose();
}

/// 创建引擎的工厂。[bridge] 是脚本回调宿主时走的处理函数；
/// [onWarning] 用来接收脚本里未处理的 Promise 拒绝这类不算错误的问题。
typedef JsEngineFactory =
    JsEngine Function(JsBridgeHandler bridge, void Function(String message)? onWarning);
