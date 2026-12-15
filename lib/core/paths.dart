import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 应用用到的目录约定，集中在这里，别处不要自己拼路径。
class AppPaths {
  AppPaths({
    required this.support,
    required this.cache,
    required this.documents,
  });

  /// 应用数据：数据库、日志、内容源。
  final Directory support;

  /// 可以随时清空的缓存：图片、临时解压目录。
  final Directory cache;

  /// 用户数据：下载的章节。
  final Directory documents;

  static Future<AppPaths> resolve() async => AppPaths(
    support: await getApplicationSupportDirectory(),
    cache: await getTemporaryDirectory(),
    documents: await getApplicationDocumentsDirectory(),
  );

  /// 测试或诊断时用到一个全新的临时目录树。
  static Future<AppPaths> temporary() async {
    final root = await Directory.systemTemp.createTemp('hako_test_');
    return AppPaths(
      support: Directory(p.join(root.path, 'support')),
      cache: Directory(p.join(root.path, 'cache')),
      documents: Directory(p.join(root.path, 'documents')),
    );
  }

  File get database => File(p.join(support.path, 'hako.db'));

  Directory get autoBackups => _sub(support, 'auto-backups');

  File get dailyOff => File(p.join(support.path, 'daily.off'));

  File get legacySnapshot => File(p.join(support.path, 'daily.db'));

  Directory get logs => _sub(support, 'logs');

  /// 已安装内容源的主目录。
  Directory get sources => _sub(support, 'sources');

  /// 图片磁盘缓存。
  Directory get images => _sub(cache, 'images');

  /// 导入源、恢复备份时的临时解压目录。
  Directory get temp => _sub(cache, 'tmp');

  Directory get downloads => _sub(documents, 'downloads');

  /// 下载的某一章所在目录。
  Directory chapterDir({
    required String sourceId,
    required String comicId,
    required String chapterId,
  }) {
    return _sub(
      downloads,
      p.join(_safe(sourceId), _safe(comicId), _safe(chapterId)),
    );
  }

  static Directory _sub(Directory base, String relative) =>
      Directory(p.join(base.path, relative));

  /// 路径段里只保留安全的字符，避免漫画 id 里出现非法字符或路径穿越。
  static String _safe(String segment) {
    final cleaned = segment.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return cleaned.isEmpty ? '_' : cleaned;
  }
}
