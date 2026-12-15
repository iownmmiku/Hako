import 'dart:async';
import 'dart:convert';

import 'package:flutter_js/js_eval_result.dart';
import 'package:flutter_js/quickjs/quickjs_runtime2.dart';

import 'js_engine.dart';

/// 装在预置脚本之前的适配代码。预置脚本只认一个全局函数
/// `__hako_bridge(payloadJson) -> Promise<string>`，这里把它接到 flutter_js 上：
/// 请求同步交给 Dart（`__hako_host_send`），结果稍后由 Dart 推回去（`__hako_host_settle`）。
const String _bridgeShim = r'''
(function (global) {
  'use strict';
  var seq = 0;
  var pending = new Map();
  global.__hako_bridge = function (payloadJson) {
    return new Promise(function (resolve, reject) {
      var id = String(++seq);
      pending.set(id, { resolve: resolve, reject: reject });
      __hako_host_send(id, payloadJson);
    });
  };
  global.__hako_host_settle = function (id, envelopeJson) {
    var entry = pending.get(id);
    if (!entry) return;
    pending.delete(id);
    var envelope = JSON.parse(envelopeJson);
    if (envelope.ok) {
      entry.resolve(JSON.parse(envelope.result));
    } else {
      entry.reject(new SourceError(envelope.message, 'host'));
    }
  };
  // SDK v1 的旧入口共用同一组请求编号和回调。
  global.__mf_host_send = global.__hako_host_send;
  global.__mf_host_settle = global.__hako_host_settle;
  global.__mf_bridge = global.__hako_bridge;
})(globalThis);
''';

/// 基于 flutter_js 的 QuickJS 引擎。
///
/// flutter_js 里从 JS 调 Dart 只有同步回调一种方式，不能在里面等异步操作，所以桥拆成两步：
/// 脚本发来请求后立刻返回（它的 Promise 先挂起），Dart 做完事再把结果推回去，并紧接着把
/// 事件循环跑一轮，让 `await` 后面的代码继续执行。
///
/// 这个引擎有两处实测得到的限制（Android 和 Windows 的原生库都一样）：
/// - 没有 `jsSetMemoryLimit`，不能设内存上限；
/// - 栈保护只在 JS 栈小于线程原生栈时才起作用。默认的 1MB 正好等于原生栈，递归深一点
///   进程就会直接崩溃，所以这里固定用 256KB，让栈溢出变成脚本可捕获的异常。
///
/// 不要在桥的回调里同步调用 [dispose]：那时 JS 还在执行中，释放引擎会崩溃。
class FlutterJsEngine implements JsEngine {
  FlutterJsEngine({
    required JsBridgeHandler bridge,
    int stackSize = 256 * 1024,
    void Function(String message)? onWarning,
  }) : _rt = QuickJsRuntime2(
         stackSize: stackSize,
         hostPromiseRejectionHandler: onWarning == null
             ? null
             : (reason) => onWarning('脚本里有未处理的 Promise 拒绝：$reason'),
       ) {
    _onWarning = onWarning;
    final setGlobal = _rt.localContext['setToGlobalObject'] as JSInvokable;
    setGlobal.invoke([
      '__hako_host_send',
      (String id, String payloadJson) {
        _onSend(bridge, id, payloadJson);
        return null;
      },
    ]);
    eval(_bridgeShim);
  }

  final QuickJsRuntime2 _rt;
  late final void Function(String message)? _onWarning;
  bool _disposed = false;

  /// 正在等脚本结果的调用。引擎释放时把它们全部结束掉，免得永远挂着。
  final Set<Completer<Object?>> _waiters = {};

  /// 有调用在等待时才开着的事件循环泵，每 50ms 推一轮。
  Timer? _pump;

  @override
  void eval(String code) {
    _check(_rt.evaluate(code, name: '<source>'));
  }

  @override
  Future<Object?> evalJson(String expression, {Duration? timeout}) {
    final result = _rt.evaluate(expression);
    _check(result);
    // 不经过桥的 await（已经落定的 Promise）也要有人推进事件循环才会继续。
    _rt.executePendingJob();
    final raw = result.rawResult;
    if (raw is! Future) return Future.value(_decode(raw));
    return _finish(_wait(raw), timeout ?? const Duration(seconds: 30));
  }

  /// 脚本抛了异常时转成 [JsEngineException] 抛出，否则什么都不做。
  void _check(JsEvalResult result) {
    if (!result.isError) return;
    final error = result.rawResult;
    throw JsEngineException(
      error is JSError ? error.message : result.stringResult,
      stack: error is JSError ? error.stack : null,
    );
  }

  /// 登记一个等待者，把脚本 Promise 的落定转交给它。
  Completer<Object?> _wait(Future<Object?> promise) {
    final waiter = Completer<Object?>();
    _waiters.add(waiter);
    unawaited(
      promise.then<void>((value) {
        if (!waiter.isCompleted) waiter.complete(value);
      }, onError: (Object error, StackTrace stack) {
        // 超时后已经被放弃的等待者不再有人接结果，这时报错会变成没人处理的异常。
        if (!waiter.isCompleted && _waiters.contains(waiter)) {
          waiter.completeError(error, stack);
        }
      }).whenComplete(() {
        _abandon(waiter);
      }),
    );
    _pump ??= Timer.periodic(const Duration(milliseconds: 50), (_) {
      // 源脚本如果用了 setTimeout，它的回调由 flutter_js 的定时器触发，之后同样需要有人推进事件循环。
      if (!_disposed) _rt.executePendingJob();
    });
    return waiter;
  }

  void _abandon(Completer<Object?> waiter) {
    _waiters.remove(waiter);
    if (_waiters.isEmpty) {
      _pump?.cancel();
      _pump = null;
    }
  }

  Future<Object?> _finish(Completer<Object?> waiter, Duration timeout) async {
    try {
      return _decode(await waiter.future.timeout(timeout));
    } on TimeoutException {
      // 脚本还没跑完，这个引擎的状态已经不可信，调用方应当丢弃它。
      _abandon(waiter);
      throw const JsEngineTimeout();
    } on JSError catch (error) {
      throw JsEngineException(error.message, stack: error.stack);
    } on JsEngineException {
      rethrow;
    } catch (error) {
      throw JsEngineException('$error');
    }
  }

  Object? _decode(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) {
      throw JsEngineException('表达式没有返回 JSON 文本，而是：$raw');
    }
    return jsonDecode(raw);
  }

  void _onSend(JsBridgeHandler bridge, String id, String payloadJson) {
    unawaited(() async {
      final envelope = <String, Object?>{'ok': true};
      try {
        final message = (jsonDecode(payloadJson) as Map).cast<String, dynamic>();
        envelope['result'] = jsonEncode(await bridge(message));
      } catch (error, stack) {
        envelope
          ..['ok'] = false
          ..['message'] = '$error'
          ..['stack'] = '$stack';
      }
      _settle(id, jsonEncode(envelope));
    }());
  }

  void _settle(String id, String envelopeJson) {
    if (_disposed) return;
    final result = _rt.evaluate(
      'globalThis.__hako_host_settle(${jsonEncode(id)}, ${jsonEncode(envelopeJson)})',
    );
    // 结果推回去之后立刻把事件循环跑完，脚本里 await 后面的代码才会继续。
    _rt.executePendingJob();
    if (result.isError) {
      _onWarning?.call('回传桥结果时脚本报错：${result.stringResult}');
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pump?.cancel();
    final abandoned = _waiters.toList();
    for (final waiter in abandoned) {
      // 经过 _abandon 一起停掉泵，并让迟到的结果被忽略。
      _abandon(waiter);
      if (!waiter.isCompleted) {
        waiter.completeError(const JsEngineException('引擎已释放'));
      }
    }
    _rt.dispose();
  }
}
