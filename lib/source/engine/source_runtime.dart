import 'dart:convert';

import 'js_engine.dart';

/// 调用源方法时带给脚本的上下文。
class SourceCallContext {
  const SourceCallContext({
    this.config = const {},
    this.account,
    this.app = const {},
  });

  /// 用户在源设置页填写的值，对应源里 `this.config`。
  final Map<String, dynamic> config;

  /// 当前登录的数据，对应源里 `this.account`；未登录为 null。
  final Map<String, dynamic>? account;

  /// 宿主信息（版本、平台、语言），对应源里 `this.app`。
  final Map<String, dynamic> app;

  Map<String, dynamic> toJson() => {'config': config, 'account': account, 'app': app};
}

/// 源脚本报出来的错，或宿主在替源办事时出的错。
///
/// [kind] 的取值：`loginRequired`（需要登录或登录已过期）、`network`（网络层失败）、
/// `parse`（站点结构变了）、`notImplemented`（源没有这个方法）、`host`（宿主处理桥请求
/// 时抛了异常）、`engine`（脚本语法错误、未捕获异常、加载失败）、`timeout`。
class SourceException implements Exception {
  const SourceException(this.message, {this.kind = 'generic', this.stack});

  final String message;
  final String kind;
  final String? stack;

  bool get isLoginRequired => kind == 'loginRequired';

  @override
  String toString() => 'SourceException($kind): $message';
}

/// 一个内容源的运行环境：预置脚本 + 源脚本，独占一个引擎。
///
/// 源里的 `this.config` / `this.account` 是上下文里的可变状态，所以同一个源的调用在这里
/// 排队串行执行。引擎出错或超时后就直接丢弃，下次调用时重新加载——不信任跑坏的状态。
class SourceRuntime {
  SourceRuntime({
    required this.prelude,
    required this.sourceCode,
    required this.createEngine,
    required this.bridge,
    this.onWarning,
    this.defaultTimeout = const Duration(seconds: 30),
  });

  /// 预置脚本（Source SDK）。
  final String prelude;

  /// 这个源自己的脚本。
  final String sourceCode;

  final JsEngineFactory createEngine;
  final JsBridgeHandler bridge;

  /// 接收脚本里未处理的 Promise 拒绝这类不算错误的问题。
  final void Function(String message)? onWarning;

  /// 单次调用等待脚本的上限。
  final Duration defaultTimeout;

  JsEngine? _engine;
  Future<JsEngine>? _loading;
  bool _disposed = false;
  Future<void> _tail = Future.value();

  /// 预置脚本和源脚本都已加载。加载是惰性的，第一次调用时才会发生。
  bool get isLoaded => _engine != null;

  /// 加载脚本；已经加载过则什么也不做。
  Future<void> load() => _run(() async {
    await _ensureEngine();
  });

  /// 取出源声明的各个区块（见预置脚本的 `describe`），宿主据此生成界面。
  Future<Map<String, dynamic>> describe() => _run(() async {
    final engine = await _ensureEngine();
    return (await _call(engine, 'describe', const [], timeout: defaultTimeout))
        as Map<String, dynamic>;
  });

  /// 调用源的方法。[path] 形如 `comic.loadInfo` 或 `explore.0.load`。
  Future<Object?> invoke(
    String path,
    List<Object?> args, {
    SourceCallContext context = const SourceCallContext(),
    Duration? timeout,
  }) => _run(() async {
    final engine = await _ensureEngine();
    return _call(
      engine,
      'invoke',
      [path, jsonEncode(args), jsonEncode(context.toJson())],
      timeout: timeout ?? defaultTimeout,
    );
  });

  void dispose() {
    _disposed = true;
    _disposeEngine();
  }

  // ─────────────── 内部实现 ───────────────

  /// 把调用排到队尾。前一个调用无论成功还是失败都不会卡住后面的。
  Future<T> _run<T>(Future<T> Function() action) {
    final task = _tail.then((_) => action());
    _tail = task.then<void>((_) {}, onError: (Object error, StackTrace stack) {});
    return task;
  }

  Future<JsEngine> _ensureEngine() {
    if (_disposed) {
      throw StateError('这个源运行环境已经释放了');
    }
    if (_engine != null) return Future.value(_engine);
    // 多个调用同时到来时共用同一次加载。
    return _loading ??= _load().whenComplete(() {
      // 用块体写法：直接返回 remove 的结果会让这个 Future 等自己。
      _loading = null;
    });
  }

  Future<JsEngine> _load() async {
    final engine = createEngine(bridge, onWarning);
    try {
      engine.eval(prelude);
      engine.eval(sourceCode);
    } on JsEngineException catch (error) {
      engine.dispose();
      throw SourceException(
        '源脚本加载失败：${error.message}',
        kind: 'engine',
        stack: error.stack,
      );
    } catch (_) {
      engine.dispose();
      rethrow;
    }
    _engine = engine;
    return engine;
  }

  void _disposeEngine() {
    _loading = null;
    _engine?.dispose();
    _engine = null;
  }

  /// 丢掉一次调用用过的那个引擎。只在这一步出错或超时时发生：不信任跑坏的状态。
  void _discard(JsEngine engine) {
    // 期间可能已经被别人换成了新的，那就只丢手里这个。
    if (identical(_engine, engine)) {
      _loading = null;
      _engine = null;
    }
    engine.dispose();
  }

  Future<Object?> _call(
    JsEngine engine,
    String method,
    List<Object?> args, {
    required Duration timeout,
  }) async {
    try {
      final raw = await engine.evalJson(_expression(method, args), timeout: timeout);
      final envelope = raw as Map;
      if (envelope['ok'] == true) return envelope['value'];
      final error = (envelope['error'] as Map).cast<String, dynamic>();
      throw SourceException(
        '${error['message']}',
        kind: (error['kind'] as String?) ?? 'generic',
        stack: error['stack'] as String?,
      );
    } on JsEngineTimeout {
      _discard(engine);
      throw const SourceException('脚本执行超时', kind: 'timeout');
    } on JsEngineException catch (error) {
      _discard(engine);
      throw SourceException(
        error.message,
        kind: 'engine',
        stack: error.stack,
      );
    }
  }

  /// 把“调用源方法并把结果或错误包成 JSON”写成一段表达式。
  static String _expression(String method, List<Object?> args) {
    return '''
(async function () {
  try {
    var value = await globalThis.__hako.$method(...${jsonEncode(args)});
    return JSON.stringify({ ok: true, value: value === undefined ? null : value });
  } catch (error) {
    var info = error && typeof error === 'object' ? error : { message: String(error) };
    return JSON.stringify({
      ok: false,
      error: {
        message: String(info.message === undefined ? error : info.message),
        kind: info.kind === undefined ? null : info.kind,
        stack: info.stack === undefined ? null : String(info.stack),
      },
    });
  }
})()
''';
  }
}
