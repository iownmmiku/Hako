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
