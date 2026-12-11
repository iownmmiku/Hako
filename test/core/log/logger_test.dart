import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/core/log/logger.dart';

void main() {
  group('Logger', () {
    test('只保留最近 maxEntries 条', () async {
      final logger = Logger(maxEntries: 3, echo: false);
      logger
        ..d('t', '1')
        ..i('t', '2')
        ..w('t', '3')
        ..e('t', '4');
      expect(logger.entries.map((entry) => entry.message), <String>[
        '2',
        '3',
        '4',
      ]);
      await logger.close();
    });

    test('低于最低级别的日志被丢弃', () async {
      final logger = Logger(minLevel: LogLevel.warning, echo: false);
      logger
        ..d('t', 'debug')
        ..i('t', 'info')
        ..w('t', 'warn')
        ..e('t', 'error');
      expect(
        logger.entries.map((entry) => entry.level),
        <LogLevel>[LogLevel.warning, LogLevel.error],
      );
      await logger.close();
    });

    test('新日志会广播给监听者', () async {
      final logger = Logger(echo: false);
      final received = <String>[];
      final subscription = logger.onLog.listen(
        (entry) => received.add(entry.message),
      );
      logger.i('t', 'hello');
      await Future<void>.delayed(Duration.zero);
      expect(received, <String>['hello']);
      await subscription.cancel();
      await logger.close();
    });

    test('exportText 可以只导出最近几条', () async {
      final logger = Logger(echo: false);
      logger
        ..i('t', 'a')
        ..i('t', 'b')
        ..i('t', 'c');
      final text = logger.exportText(limit: 2);
      expect(text, isNot(contains(' | a')));
      expect(text, contains(' | b'));
      expect(text, contains(' | c'));
      await logger.close();
    });

    test('写入滚动文件，写满后轮转', () async {
      final dir = await Directory.systemTemp.createTemp('mf_log_test_');
      addTearDown(() => dir.delete(recursive: true));
      final logger = Logger(echo: false)
        ..attachFileSink(dir, maxFileBytes: 300, maxFiles: 2);
      final line = 'x' * 100;
      for (var index = 0; index < 20; index++) {
        logger.i('t', '$index$line');
      }
      await logger.close();

      final names = dir
          .listSync()
          .map((entity) => entity.uri.pathSegments.last)
          .toSet();
      expect(names, containsAll(<String>['app.log', 'app.log.1']));
      expect(names, isNot(contains('app.log.2')));
      for (final entity in dir.listSync()) {
        expect(await File(entity.path).length(), lessThan(400));
      }
    });
  });
}
