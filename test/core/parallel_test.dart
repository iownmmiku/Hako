import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/parallel.dart';

void main() {
  test('forEachParallel：按顺序取，同时处理的不超过上限，全部处理完才返回', () async {
    var running = 0;
    var peak = 0;
    final started = <int>[];
    final finished = <int>[];
    await forEachParallel(List<int>.generate(10, (i) => i), 3, (i) async {
      started.add(i);
      peak = ++running > peak ? running : peak;
      await Future<void>.delayed(Duration(milliseconds: i.isEven ? 6 : 1));
      running--;
      finished.add(i);
    });
    expect(started, List<int>.generate(10, (i) => i));
    expect(finished, unorderedEquals(started));
    expect(peak, 3);
    await forEachParallel(const <int>[], 3, (_) async => fail('空列表不该调用'));
  });

  test('forEachParallel：出错后不再取新的，等进行中的结束再抛出', () async {
    final started = <int>[];
    final gate = Completer<void>();
    var settled = false;
    final all = forEachParallel(List<int>.generate(10, (i) => i), 2, (i) async {
      started.add(i);
      if (i == 1) throw StateError('第 1 个失败');
      await gate.future;
    });
    final checked = expectLater(all, throwsA(isA<StateError>())).whenComplete(() => settled = true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(settled, isFalse);
    gate.complete();
    await checked;
    expect(started, <int>[0, 1]);
  });

  test('Slots：名额用完后排队，先来先得，出错也会让出名额', () async {
    final slots = Slots(1);
    final order = <int>[];
    final gate = Completer<void>();
    final first = slots.run(() async {
      await gate.future;
      order.add(0);
      throw StateError('失败');
    });
    final checked = expectLater(first, throwsStateError);
    final rest = <Future<void>>[for (var i = 1; i <= 3; i++) slots.run(() async => order.add(i))];
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(order, isEmpty);
    gate.complete();
    await checked;
    await Future.wait(rest);
    expect(order, <int>[0, 1, 2, 3]);
    expect(await slots.run(() async => 'ok'), 'ok');
  });
}
