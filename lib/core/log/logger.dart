import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

String redactLog(String text) => text
    .replaceAll(RegExp(r'''(?:https?|wss?|file|content)://[^\s"'<>]+''', caseSensitive: false), '[链接]')
    .replaceAll(
      RegExp(r'''(?:[a-z]:[\\/]|/(?:data|storage|sdcard|home|users|private|tmp)/)[^\r\n"']+''', caseSensitive: false),
      '[路径]',
    )
    .replaceAll(
      RegExp(
        r'''(?:set-cookie|cookie|authorization|bearer|token|pass(?:word|wd)?|secret|api[-_]?key|session(?:id)?|username|account|密码|账号)["']?\s*[:=\s]\s*[^\r\n]*''',
        caseSensitive: false,
      ),
      '[凭据]',
    )
    .replaceAll(RegExp(r'[\w.+-]+@[\w.-]+\.\w+'), '[邮箱]');

enum LogLevel { debug, info, warning, error }

class LogEntry {
  const LogEntry({
    required this.time,
    required this.level,
    required this.tag,
    required this.message,
    this.error,
    this.stackTrace,
  });

  final DateTime time;
  final LogLevel level;
  final String tag;
  final String message;
  final Object? error;
  final StackTrace? stackTrace;

  String format() {
    final buffer = StringBuffer()
      ..write(_twoDigits(time.hour))
      ..write(':')
      ..write(_twoDigits(time.minute))
      ..write(':')
      ..write(_twoDigits(time.second))
      ..write('.')
      ..write(time.millisecond.toString().padLeft(3, '0'))
      ..write(' [${level.name.toUpperCase()}] ')
      ..write(tag)
      ..write(' | ')
      ..write(message);
    if (error != null) buffer.write('\n  error: $error');
    if (stackTrace != null) buffer.write('\n$stackTrace');
    return redactLog(buffer.toString());
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}

/// 应用内统一的日志出口。
///
/// 内存里保留最近一段日志供诊断页查看，另外可以挂一个滚动文件做持久化。
/// 源插件里的 console 输出也会走这里，所以调试台能和请求记录一起看。
class Logger {
  Logger({this.maxEntries = 3000, this.minLevel = LogLevel.debug, bool? echo}) : echoToConsole = echo ?? kDebugMode;

  final int maxEntries;
  LogLevel minLevel;

  /// 是否同时输出到控制台。调试包打开，正式包关闭。
  final bool echoToConsole;

  final List<LogEntry> _entries = <LogEntry>[];
  final StreamController<LogEntry> _controller = StreamController<LogEntry>.broadcast();
  final List<FileSink> _fileSinks = <FileSink>[];

  List<LogEntry> get entries => List.unmodifiable(_entries);

  /// 监听新日志（诊断页、源调试台使用）。
  Stream<LogEntry> get onLog => _controller.stream;

  void d(String tag, String message) => log(LogLevel.debug, tag, message);

  void i(String tag, String message) => log(LogLevel.info, tag, message);

  void w(String tag, String message, [Object? error]) => log(LogLevel.warning, tag, message, error: error);

  void e(String tag, String message, [Object? error, StackTrace? stackTrace]) =>
      log(LogLevel.error, tag, message, error: error, stackTrace: stackTrace);

  void log(LogLevel level, String tag, String message, {Object? error, StackTrace? stackTrace}) {
    if (level.index < minLevel.index) return;
    final entry = LogEntry(
      time: DateTime.now(),
      level: level,
      tag: tag,
      message: message,
      error: error,
      stackTrace: stackTrace,
    );
    _entries.add(entry);
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    if (!_controller.isClosed) _controller.add(entry);
    final line = entry.format();
    for (final sink in _fileSinks) {
      sink.write(line);
      if (tag == 'uncaught' || tag == 'flutter') {
        sink.crash('${entry.time.toIso8601String()}\n$line');
      }
    }
    if (echoToConsole) {
      // ignore: avoid_print
      print(line);
    }
  }

  /// 把日志同时写进 [directory] 下的滚动文件。
  void attachFileSink(
    Directory directory, {
    String baseName = 'app',
    int maxFileBytes = 2 * 1024 * 1024,
    int maxFiles = 5,
  }) {
    _fileSinks.add(FileSink(directory, baseName: baseName, maxFileBytes: maxFileBytes, maxFiles: maxFiles));
  }

  /// 导出为文本，供诊断页分享。[limit] 限定最多导出最近多少条。
  String exportText({int? limit}) {
    final start = limit == null ? 0 : (_entries.length - limit).clamp(0, _entries.length);
    return _entries.skip(start).map((entry) => entry.format()).join('\n');
  }

  void clear() => _entries.clear();

  Future<void> close() async {
    for (final sink in _fileSinks) {
      await sink.close();
    }
    _fileSinks.clear();
    await _controller.close();
  }
}

/// 单文件的日志写入器，写满后轮转：app.log → app.log.1 → … → app.log.N。
class FileSink {
  FileSink(Directory directory, {required this.baseName, required this.maxFileBytes, required this.maxFiles})
    : _directory = directory;

  final String baseName;
  final int maxFileBytes;
  final int maxFiles;
  final Directory _directory;
  IOSink? _sink;
  int _written = 0;
  Future<void> _pending = Future<void>.value();

  String _path([String? suffix]) => '${_directory.path}${Platform.pathSeparator}$baseName.log${suffix ?? ''}';

  void crash(String text) {
    _pending = _pending
        .then((_) async {
          await _directory.create(recursive: true);
          await File(
            '${_directory.path}${Platform.pathSeparator}last-crash.txt',
          ).writeAsString(text.length > 32768 ? text.substring(0, 32768) : text, flush: true);
        })
        .catchError((Object _) {});
  }

  Future<void> write(String line) {
    final payload = utf8.encode('$line\n');
    _pending = _pending
        .then((_) async {
          final sink = await _open();
          sink.add(payload);
          _written += payload.length;
          if (_written >= maxFileBytes) await _rotate();
        })
        .catchError((Object error) {
          // 日志写失败不能影响业务，静默忽略。
        });
    return _pending;
  }

  Future<IOSink> _open() async {
    final sink = _sink;
    if (sink != null) return sink;
    await _directory.create(recursive: true);
    final file = File(_path());
    _written = await file.exists() ? await file.length() : 0;
    return _sink = file.openWrite(mode: FileMode.append);
  }

  Future<void> _rotate() async {
    await _sink?.flush();
    await _sink?.close();
    _sink = null;
    _written = 0;
    for (var index = maxFiles - 1; index >= 1; index--) {
      final from = File(index == 1 ? _path() : _path('.$index'));
      final to = File(_path('.$index'));
      if (await from.exists()) {
        if (await to.exists()) await to.delete();
        await from.rename(to.path);
      }
    }
  }

  Future<void> close() async {
    await _pending;
    await _sink?.flush();
    await _sink?.close();
    _sink = null;
  }
}
