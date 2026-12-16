import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/network/rate_limiter.dart';

void main() {
  group('RateLimiter', () {
    test('按固定间隔依次放行', () {
      fakeAsync((async) {
        final clock = async.getClock(DateTime(2026));
        final limiter = RateLimiter(requestsPerSecond: 10, now: clock.now);
        final released = <DateTime>[];

        for (var index = 0; index < 4; index++) {
          limiter.acquire().then((_) => released.add(clock.now()));
        }
        async.flushMicrotasks();

        // 第一个立即放行，其余要等。
        expect(released, hasLength(1));
        async.elapse(const Duration(milliseconds: 100));
        async.flushMicrotasks();
        expect(released, hasLength(2));
        async.elapse(const Duration(milliseconds: 100));
        async.flushMicrotasks();
        expect(released, hasLength(3));
        async.elapse(const Duration(milliseconds: 100));
        async.flushMicrotasks();
        expect(released, hasLength(4));

        for (var index = 1; index < released.length; index++) {
          expect(
            released[index].difference(released[index - 1]),
            const Duration(milliseconds: 100),
          );
        }
      });
    });

    test('空闲一段时间后第一个请求不需要等待', () {
      fakeAsync((async) {
        final clock = async.getClock(DateTime(2026));
        final limiter = RateLimiter(requestsPerSecond: 1, now: clock.now);

        limiter.acquire();
        async.elapse(const Duration(seconds: 5));

        var done = false;
        limiter.acquire().then((_) => done = true);
        async.flushMicrotasks();
        expect(done, isTrue);
      });
    });

    test('run 在拿到名额后才执行', () {
      fakeAsync((async) {
        final clock = async.getClock(DateTime(2026));
        final limiter = RateLimiter(requestsPerSecond: 2, now: clock.now);
        final startedAt = <DateTime>[];

        limiter.run(() async => startedAt.add(clock.now()));
        limiter.run(() async => startedAt.add(clock.now()));
        async.flushMicrotasks();
        expect(startedAt, hasLength(1));
        async.elapse(const Duration(milliseconds: 500));
        async.flushMicrotasks();
        expect(startedAt, hasLength(2));
      });
    });
  });

  group('RateLimiterRegistry', () {
    test('同一个源拿到同一个实例', () {
      final registry = RateLimiterRegistry();
      expect(
        registry.forSource('a', requestsPerSecond: 1),
        same(registry.forSource('a', requestsPerSecond: 99)),
      );
      expect(
        registry.forSource('a'),
        isNot(same(registry.forSource('b'))),
      );
    });

    test('限速值不合法时回退到不限速', () async {
      final registry = RateLimiterRegistry();
      // 不应该因为 0 或负数而抛出断言。
      await registry.forSource('x', requestsPerSecond: 0).acquire();
      await registry.forSource('y', requestsPerSecond: -3).acquire();
    });
  });

  group('ConcurrencyLimiter', () {
    test('同时最多跑 limit 个，按到达顺序放行，出错也交还名额', () async {
      final limiter = ConcurrencyLimiter(2);
      final gates = <Completer<void>>[for (var i = 0; i < 4; i++) Completer<void>()];
      final started = <int>[];
      final runs = <Future<void>>[
        for (var i = 0; i < 4; i++)
          limiter.run(() async {
            started.add(i);
            await gates[i].future;
            if (i == 0) throw StateError('失败');
          }).catchError((Object _) {}),
      ];
      await Future<void>.delayed(Duration.zero);
      expect(started, <int>[0, 1]);
      expect(limiter.running, 2);

      gates[0].complete();
      await Future<void>.delayed(Duration.zero);
      expect(started, <int>[0, 1, 2]);

      gates[2].complete();
      await Future<void>.delayed(Duration.zero);
      expect(started, <int>[0, 1, 2, 3]);

      gates[1].complete();
      gates[3].complete();
      await Future.wait(runs);
      expect(limiter.running, 0);
    });
  });
}
