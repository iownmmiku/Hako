import 'dart:async';

/// 简单的匀速限速器：保证相邻两次放行之间至少间隔 `1 / requestsPerSecond`。
///
/// 没有突发放行，所以像 MangaDex 的“每秒 5 次”这类限制不会因为瞬间并发被打破。
class RateLimiter {
  RateLimiter({required double requestsPerSecond, DateTime Function()? now})
    : assert(requestsPerSecond > 0),
      _interval = Duration(microseconds: (1000000 / requestsPerSecond).round()),
      _now = now ?? DateTime.now,
      _nextFreeAt = (now ?? DateTime.now)();

  final Duration _interval;
  final DateTime Function() _now;
  DateTime _nextFreeAt;

  /// 排队等待一个名额。多个调用方按到达顺序依次放行。
  Future<void> acquire() {
    final now = _now();
    final start = now.isAfter(_nextFreeAt) ? now : _nextFreeAt;
    _nextFreeAt = start.add(_interval);
    final wait = start.difference(now);
    if (wait <= Duration.zero) return Future<void>.value();
    return Future<void>.delayed(wait);
  }

  /// 限速执行 [action]。
  Future<T> run<T>(Future<T> Function() action) async {
    await acquire();
    return action();
  }
}

/// 按源登记限速器。同一个源 id 始终拿到同一个实例，所以不同页面发起的请求共用一个额度。
class RateLimiterRegistry {
  RateLimiterRegistry({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Map<String, RateLimiter> _limiters = <String, RateLimiter>{};

  /// 返回 [sourceId] 的限速器；[requestsPerSecond] 不大于 0 表示不限速，
  /// 这时会给出一个间隔极短的限速器，避免瞬间打出成百上千个请求。
  /// 同一个源第一次调用时的限速值会一直沿用。
  RateLimiter forSource(String sourceId, {double? requestsPerSecond}) {
    final rps = (requestsPerSecond == null || requestsPerSecond <= 0)
        ? 50.0
        : requestsPerSecond;
    return _limiters.putIfAbsent(
      sourceId,
      () => RateLimiter(requestsPerSecond: rps, now: _now),
    );
  }

  void remove(String sourceId) => _limiters.remove(sourceId);

  void clear() => _limiters.clear();
}

/// 并发上限：同时最多 [limit] 个任务在跑，其余的按到达顺序排队。
class ConcurrencyLimiter {
  ConcurrencyLimiter(this.limit) : assert(limit > 0);

  final int limit;
  int _running = 0;
  final List<Completer<void>> _waiting = <Completer<void>>[];

  /// 正在跑的任务数。
  int get running => _running;

  /// 排队等待一个名额，用完必须调用 [release]。
  Future<void> acquire() {
    if (_running < limit) {
      _running++;
      return Future<void>.value();
    }
    final waiter = Completer<void>();
    _waiting.add(waiter);
    return waiter.future;
  }

  /// 交还名额：有人排队就直接交给队首，否则空出一个。
  void release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
    } else if (_running > 0) {
      _running--;
    }
  }

  /// 占一个名额执行 [action]，结束后（包括出错）自动交还。
  Future<T> run<T>(Future<T> Function() action) async {
    await acquire();
    try {
      return await action();
    } finally {
      release();
    }
  }
}
