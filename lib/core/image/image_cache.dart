import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../log/logger.dart';
import '../network/client.dart';

/// 一次图片请求。
///
/// [cacheKey] 是稳定的缓存身份（例如“源/漫画/章节/页号”），而不是 URL 本身——
/// 有些源的图片地址带会过期的签名，用 URL 当键会让缓存永远命不中。
class ImageRequest {
  const ImageRequest({
    required this.cacheKey,
    required this.url,
    required this.sourceId,
    this.headers = const <String, String>{},
  });

  final String cacheKey;
  final String url;
  final String sourceId;
  final Map<String, String> headers;
}

/// 图片的磁盘缓存：未命中时经 [AppHttpClient] 下载，命中时直接返回文件。
///
/// 淘汰策略是按最近访问时间的 LRU，总大小不超过 [maxBytes]。
class ImageCacheService {
  ImageCacheService({
    required this.directory,
    required this.http,
    required this.log,
    this.maxBytes = defaultMaxBytes,
    this.sourceHeaders,
  });

  static const int defaultMaxBytes = 2 * 1024 * 1024 * 1024;

  /// 单张图片的大小上限，防止异常响应把磁盘写满。
  static const int maxImageBytes = 80 * 1024 * 1024;

  /// 每个源下载图片的限速。图片服务器一般比接口宽松，但也不能无限制地并发。
  static const double imageRequestsPerSecond = 12;

  /// 两次清理之间的最小间隔。
  static const Duration _enforceInterval = Duration(minutes: 1);

  final Directory directory;
  final AppHttpClient http;
  final Logger log;
  int maxBytes;

  /// 源为图片登记的请求头（见 SourceHost.setImageHeaders）。请求自带的同名头优先。
  final Future<Map<String, String>> Function(String sourceId, String url)? sourceHeaders;

  final Map<String, Future<File>> _inFlight = <String, Future<File>>{};
  DateTime _lastEnforced = DateTime.fromMillisecondsSinceEpoch(0);
  bool _enforcing = false;

  File fileFor(String cacheKey) {
    final digest = sha1.convert(utf8.encode(cacheKey)).toString();
    return File(p.join(directory.path, digest.substring(0, 2), '$digest.img'));
  }

  /// 取得图片文件，必要时下载。同一 [ImageRequest.cacheKey] 的并发请求只会下载一次。
  Future<File> fetch(ImageRequest request, {bool forceRefresh = false}) {
    if (forceRefresh) {
      return _fetch(request, force: true);
    }
    // 注意：whenComplete 的回调如果返回 Future，外层会等它完成。
    // map.remove 返回的正是这里存进去的 Future 本身，所以必须用块体写法不返回它，
    // 否则这个 Future 会等待自己，永远不完成。
    return _inFlight[request.cacheKey] ??= _fetch(
      request,
      force: false,
    ).whenComplete(() {
      _inFlight.remove(request.cacheKey);
    });
  }

  Future<File> _fetch(ImageRequest request, {required bool force}) async {
    final file = fileFor(request.cacheKey);
    if (!force) {
      if (await file.exists()) {
        await _touch(file);
        return file;
      }
    } else {
      await _deleteQuietly(file);
    }

    final dio = await http.clientFor(
      request.sourceId,
      limiterKey: '${request.sourceId}#images',
      requestsPerSecond: imageRequestsPerSecond,
    );
    final headers = <String, String>{
      if (sourceHeaders != null) ...await _sourceHeaders(request),
      ...request.headers,
    };
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.part');
    final stopwatch = Stopwatch()..start();
    try {
      final response = await dio.get<ResponseBody>(
        request.url,
        options: Options(
          responseType: ResponseType.stream,
          headers: headers,
        ),
      );
      final body = response.data;
      if (body == null) {
        throw NetworkException(
          NetworkErrorKind.http,
          '空的图片响应',
          url: request.url,
        );
      }
      final contentType = (response.headers.value(HttpHeaders.contentTypeHeader) ??
              '')
          .toLowerCase();
      if (contentType.contains('text/html') ||
          contentType.contains('application/json')) {
        throw NetworkException(
          NetworkErrorKind.http,
          '服务器返回的不是图片（$contentType）',
          url: request.url,
        );
      }
      await _writeBounded(body.stream, temp);
      await temp.rename(file.path);
    } catch (error) {
      await _deleteQuietly(temp);
      final mapped = error is NetworkException
          ? error
          : mapDioError(error, url: request.url);
      log.w('image', '下载失败 ${request.url}: $mapped');
      throw mapped;
    }
    log.d(
      'image',
      '已缓存 ${request.cacheKey} '
      '(${_humanBytes(await file.length())}, ${stopwatch.elapsedMilliseconds}ms)',
    );
    _scheduleEnforce();
    return file;
  }

  static Future<void> _writeBounded(
    Stream<List<int>> stream,
    File target,
  ) async {
    final sink = target.openWrite();
    var written = 0;
    try {
      await for (final chunk in stream) {
        written += chunk.length;
        if (written > maxImageBytes) {
          throw const NetworkException(
            NetworkErrorKind.http,
            '图片超过大小上限',
          );
        }
        sink.add(chunk);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  Future<void> remove(String cacheKey) => _deleteQuietly(fileFor(cacheKey));

  /// 当前占用的磁盘字节数。
  Future<int> computeSize() async {
    if (!await directory.exists()) return 0;
    var total = 0;
    await for (final entity in directory.list(recursive: true)) {
      if (entity is File && !entity.path.endsWith('.part')) {
        total += await entity.length();
      }
    }
    return total;
  }

  /// 清空全部图片缓存。
  Future<void> clear() async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
    await directory.create(recursive: true);
    log.i('image', '图片缓存已清空');
  }

  void _scheduleEnforce() {
    final now = DateTime.now();
    if (_enforcing || now.difference(_lastEnforced) < _enforceInterval) return;
    _enforcing = true;
    // 不阻塞下载调用方，清理在后台慢慢做。
    Future<void>(() async {
      try {
        await enforceLimit();
      } catch (error) {
        log.w('image', '清理图片缓存失败', error);
      } finally {
        _enforcing = false;
        _lastEnforced = DateTime.now();
      }
    });
  }

  /// 超出 [maxBytes] 时从最久未访问的文件开始删除，直到降到上限的 90%。
  Future<void> enforceLimit() async {
    if (!await directory.exists()) return;
    final files = <(File, FileStat)>[];
    var total = 0;
    await for (final entity in directory.list(recursive: true)) {
      if (entity is! File || entity.path.endsWith('.part')) continue;
      final stat = await entity.stat();
      if (stat.type != FileSystemEntityType.file) continue;
      files.add((entity, stat));
      total += stat.size;
    }
    if (total <= maxBytes) return;
    final target = (maxBytes * 0.9).round();
    files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    var removed = 0;
    for (final (file, stat) in files) {
      if (total <= target) break;
      await _deleteQuietly(file);
      total -= stat.size;
      removed++;
    }
    log.i(
      'image',
      '图片缓存超限，删除了 $removed 个最久未用的文件，'
      '现在占用 ${_humanBytes(total)}',
    );
  }

  Future<Map<String, String>> _sourceHeaders(ImageRequest request) async {
    try {
      return await sourceHeaders!(request.sourceId, request.url);
    } catch (error) {
      log.w('image', '读取 ${request.sourceId} 的图片请求头失败', error);
      return const <String, String>{};
    }
  }

  static Future<void> _touch(File file) async {
    try {
      await file.setLastModified(DateTime.now());
    } on FileSystemException {
      // 文件可能刚好被淘汰，忽略。
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // 删除失败不影响主流程。
    }
  }

  static String _humanBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }
}
