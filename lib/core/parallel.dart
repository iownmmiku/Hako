import 'dart:async';
import 'dart:collection';

/// 按顺序取出 [items] 交给 [body]，最多同时处理 [limit] 个，全部结束后返回。
///
/// 有一个出错后不再取新的，等已经开始的那几个结束，再抛出第一个错误：
/// 返回之后保证没有 [body] 还在跑。
Future<void> forEachParallel<T>(Iterable<T> items, int limit, Future<void> Function(T item) body) async {
  final rest = items.iterator;
  var failed = false;
  Future<void> worker() async {
    while (!failed && rest.moveNext()) {
      try {
        await body(rest.current);
      } catch (_) {
        failed = true;
        rethrow;
      }
    }
  }

  await Future.wait(<Future<void>>[for (var i = 0; i < limit; i++) worker()]);
}

/// 有限个名额，用完后按先后顺序排队。
class Slots {
  Slots(this._free);

  int _free;
  final Queue<Completer<void>> _waiting = Queue<Completer<void>>();

  /// 拿到名额后执行 [body]，结束（或出错）时让出名额。
  Future<T> run<T>(Future<T> Function() body) async {
    if (_free > 0) {
      _free--;
    } else {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    try {
      return await body();
    } finally {
      // 有人在等就直接把名额交过去，不经过 _free，免得被后来的插队。
      _waiting.isEmpty ? _free++ : _waiting.removeFirst().complete();
    }
  }
}
