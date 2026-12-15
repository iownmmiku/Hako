import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../source/api/manga_source.dart';
import '../../source/api/models.dart';
import '../../source/engine/source_runtime.dart';

final bangumiCacheProvider = Provider((ref) => BangumiCache(ref.watch(appPathsProvider).cache));

final cachedDetailsProvider = FutureProvider.autoDispose.family<SourceComicDetails?, String>((ref, id) async {
  final raw = await ref.watch(bangumiCacheProvider).peek('subject:$id');
  if (raw == null) return null;
  raw['extra'] = {...?raw['extra'] as Map?, 'cachedAt': raw['cachedAt']};
  return SourceComicDetails.fromJson(raw, id: id);
});

class BangumiCache {
  BangumiCache(this.root);
  final Directory root;

  Future<Map<String, dynamic>?> peek(String key) async {
    final slot = sha256.convert(utf8.encode(key)).toString();
    try {
      final saved = jsonDecode(await File(p.join(root.path, 'bangumi', '$slot.json')).readAsString()) as Map;
      if (saved['key'] == key && DateTime.now().difference(DateTime.parse(saved['date'])).inDays < 14) {
        return {...saved['data'] as Map<String, dynamic>, 'cachedAt': saved['date']};
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> fetch(String key, Future<Map<String, dynamic>> Function() load) async {
    final slot = sha256.convert(utf8.encode(key)).toString();
    final file = File(p.join(root.path, 'bangumi', '$slot.json'));
    late final Map<String, dynamic> data;
    try {
      data = await load();
    } catch (e) {
      final transient =
          e is SocketException ||
          e is TimeoutException ||
          (e is SourceException && const {'timeout', 'network', 'host'}.contains(e.kind));
      if (!transient) rethrow;
      final cached = await peek(key);
      if (cached == null) rethrow;
      return cached;
    }
    try {
      final bytes = utf8.encode(jsonEncode({'key': key, 'date': DateTime.now().toIso8601String(), 'data': data}));
      if (bytes.length <= 128 * 1024) {
        await file.parent.create(recursive: true);
        final temp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
        await temp.writeAsBytes(bytes);
        await temp.rename(file.path);
        await prune();
      }
    } on FileSystemException {
      // 缓存失败不影响在线结果。
    }
    return data;
  }

  Future<void> prune() async {
    final dir = Directory(p.join(root.path, 'bangumi'));
    if (!await dir.exists()) return;
    final dates = <File, DateTime>{};
    await for (final file in dir.list()) {
      if (file is! File) continue;
      final time = await file.lastModified();
      if (DateTime.now().difference(time).inDays >= 14) {
        await file.delete();
      } else if (file.path.endsWith('.json')) {
        dates[file] = time;
      }
    }
    if (dates.length > 256) {
      final sorted = dates.keys.toList()..sort((a, b) => dates[a]!.compareTo(dates[b]!));
      for (final f in sorted.take(sorted.length - 256)) {
        await f.delete();
      }
    }
  }

  Future<SourceComicDetails> details(MangaSource source, String id) async {
    final data = await fetch('subject:$id', () async => (await source.loadInfo(id)).toJson());
    if (data['cachedAt'] != null) {
      data['extra'] = {...?data['extra'] as Map?, 'cachedAt': data['cachedAt']};
    }
    return SourceComicDetails.fromJson(data, id: id);
  }
}
