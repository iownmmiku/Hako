import 'dart:io';

/// 同一应用目录的源切换和备份共用队列，避免数据库快照与脚本跨版本。
class SourceFiles {
  static final Map<String, Future<void>> _queues = {};

  // 备份期间仍可打开源，切换目录时才需要同时等待两类读取结束。
  static Future<T> snapshot<T>(Directory directory, Future<T> Function() action) =>
      _enqueue('backup:${directory.absolute.path}', action);

  static Future<T> read<T>(Directory directory, Future<T> Function() action) =>
      _enqueue('script:${directory.absolute.path}', action);

  static Future<T> write<T>(Directory directory, Future<T> Function() action) =>
      snapshot(directory, () => read(directory, action));

  static Future<T> _enqueue<T>(String key, Future<T> Function() action) {
    final previous = _queues[key] ?? Future<void>.value();
    final next = previous.then((_) => action());
    final tail = next.then<void>((_) {}, onError: (Object _) {});
    _queues[key] = tail;
    tail.whenComplete(() {
      if (identical(_queues[key], tail)) _queues.remove(key);
    });
    return next;
  }
}
