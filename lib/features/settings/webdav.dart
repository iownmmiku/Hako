import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import '../../core/database/app_db.dart';
import '../../core/database/daos/library_dao.dart';
import '../../source/api/models.dart';
import '../media/media_data.dart';

typedef _Row = Map<String, dynamic>;
const _limit = 8 * 1024 * 1024;

bool _publicUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      (!uri.hasQuery ||
          (uri.host.endsWith('.jjwxc.net') &&
              uri.query.split('&').every((p) => RegExp(r'^(novelid|chapterid)=\d+$').hasMatch(p)))) &&
      !uri.hasFragment &&
      feedFor(value) != null;
}

String _clean(String key, String value) {
  if (value.length > 16384) throw const FormatException();
  final type = key.split(':').first, id = key.substring(type.length + 1);
  if (type == 'watch') {
    final m = jsonDecode(value) as _Row;
    if (!RegExp(r'^\d+$').hasMatch(id)) throw const FormatException();
    return jsonEncode({
      'title': m['title'] as String,
      'time': m['time'] as int,
      'progress': ?m['progress'] as int?,
      'follow': ?m['follow'] as bool?,
    });
  }
  if (type == 'site' && _publicUrl(id)) return value;
  if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(id)) throw const FormatException();
  if (type == 'recent') return DateTime.parse(value).toIso8601String();
  if (type == 'web') {
    final pair = jsonDecode(value) as List;
    if (!_publicUrl(pair.last) || sha256.convert(utf8.encode(pair.last)).toString() != id) {
      throw const FormatException();
    }
    return jsonEncode([pair.first as String, pair.last]);
  }
  if (type == 'position') {
    final m = jsonDecode(value) as _Row;
    return jsonEncode({
      'chapter': m['chapter'] as int,
      'fraction': (m['fraction'] as num).clamp(0, 1),
      if (m['url'] is String && _publicUrl(m['url'])) 'url': m['url'],
    });
  }
  throw const FormatException();
}

Future<Map<String, _Row>> _snapshot(AppDb db) async {
  final data = <String, _Row>{};
  final comics = await (db.select(
    db.libraryComics,
  )..where((c) => c.favorite.equals(true) | c.lastReadAt.isNotNull())).get();
  for (final c in comics) {
    if (c.comicId.contains('?') || c.lastReadChapterId?.contains('?') == true) continue;
    data['comic:${c.id}'] = {
      'source': c.sourceId,
      'id': c.comicId,
      'title': c.title,
      'nsfw': c.isNsfw,
      'favorite': c.favorite,
      'time': c.lastReadAt?.millisecondsSinceEpoch ?? 0,
      'chapter': c.lastReadChapterId,
      'name': c.lastReadChapterName,
      'page': c.lastReadPage,
    };
  }
  final list =
      await (db.select(db.sourceKv)..where(
            (t) =>
                (t.sourceId.equals('_media') & t.key.like('watch:%')) |
                (t.sourceId.equals('_novels') &
                    (t.key.like('position:%') | t.key.like('web:%') | t.key.like('site:%') | t.key.like('recent:%'))),
          ))
          .get();
  for (final r in list) {
    try {
      data[r.key] = {'time': r.updatedAt.millisecondsSinceEpoch, 'value': _clean(r.key, r.value)};
    } catch (_) {
      continue;
    }
  }
  return data;
}

_Row _validate(String key, _Row r) {
  final time = r['time'] as int;
  if (time < 0 || time > DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch || key.length > 4096) {
    throw const FormatException();
  }
  if (!key.startsWith('comic:')) return {'time': time, 'value': _clean(key, r['value'] as String)};
  final source = r['source'] as String, id = r['id'] as String;
  final chapter = r['chapter'] as String?;
  if (!RegExp(r'^[\w.-]+$').hasMatch(source) ||
      key != 'comic:$source/$id' ||
      id.isEmpty ||
      id.contains('?') ||
      (time > 0 && (chapter == null || !chapter.startsWith('$source/$id/') || chapter.contains('?')))) {
    throw const FormatException();
  }
  return {
    'time': time,
    'source': source,
    'id': id,
    'title': r['title'] as String,
    'favorite': r['favorite'] as bool,
    'nsfw': r['nsfw'] as bool,
    'chapter': chapter,
    'name': r['name'] as String?,
    'page': r['page'] as int?,
  };
}

Future<void> _apply(AppDb db, Map<String, _Row> merged) async {
  final dao = LibraryDao(db);
  final local = await _snapshot(db);
  for (final entry in merged.entries) {
    final key = entry.key, r = entry.value, old = local[key];
    final time = DateTime.fromMillisecondsSinceEpoch(r['time']);
    final newer = old == null || r['time'] > old['time'];
    if (key.startsWith('comic:')) {
      final id = key.substring(6);
      final c = await dao.comic(id);
      if (c == null) {
        await dao.saveDetails(
          r['source'],
          SourceComicDetails(id: r['id'], title: r['title']),
          favorite: r['favorite'],
          nsfw: r['nsfw'],
        );
      } else if (!c.favorite && r['favorite'] == true) {
        await dao.setFavorite(id, true);
      }
      if (newer && r['time'] > 0) {
        await dao.saveProgress(
          comicKey: id,
          chapterId: r['chapter'],
          chapterName: r['name'] ?? '',
          page: r['page'] ?? 0,
          now: time,
        );
      }
    } else if (newer) {
      final scope = key.startsWith('watch:') ? '_media' : '_novels';
      String value = r['value'];
      if (key.startsWith('position:') || key.startsWith('watch:')) {
        final prior = jsonDecode(await db.sourceKvDao.read(scope, key) ?? '{}') as _Row;
        if (key.startsWith('position:')) prior.remove('url');
        value = jsonEncode({...prior, ...jsonDecode(value) as _Row});
      }
      await db
          .into(db.sourceKv)
          .insertOnConflictUpdate(
            SourceKvCompanion(sourceId: Value(scope), key: Value(key), value: Value(value), updatedAt: Value(time)),
          );
    }
  }
}

Future<int> syncDav(AppDb db, Uri url, String user, String password) async {
  if ((url.scheme != 'https' && !(url.scheme == 'http' && url.host == '127.0.0.1')) ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty ||
      url.hasQuery ||
      url.hasFragment ||
      !url.path.endsWith('.json')) {
    throw const FormatException('请填写 HTTPS 的 JSON 文件地址');
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  Future<HttpClientRequest> open(String method) async {
    final req = await client.openUrl(method, url);
    req.followRedirects = false;
    req.headers.set('Authorization', 'Basic ${base64Encode(utf8.encode("$user:$password"))}');
    return req;
  }

  Future<Map<String, _Row>> sync() async {
    final res = await (await open('GET')).close();
    final tag = res.headers.value('etag');
    final merged = <String, _Row>{};
    if (res.statusCode == 200) {
      if (tag == null || !tag.startsWith('"') || !tag.endsWith('"')) throw const FormatException('服务器未返回强 ETag，已停止写入');
      final bytes = <int>[];
      await for (final chunk in res) {
        if (bytes.length + chunk.length > _limit) throw const FormatException();
        bytes.addAll(chunk);
      }
      final doc = jsonDecode(utf8.decode(bytes)) as _Row;
      if (doc['hako'] != 1) throw const FormatException();
      for (final e in (doc['records'] as _Row).entries) {
        merged[e.key] = _validate(e.key, e.value as _Row);
      }
    } else if (res.statusCode == 404) {
      await res.drain<void>();
    } else {
      throw HttpException('读取失败 HTTP ${res.statusCode}');
    }
    final local = await _snapshot(db);
    for (final e in local.entries) {
      final r = _validate(e.key, e.value), other = merged[e.key];
      final winner = other == null || r['time'] > other['time'] ? r : other;
      if (e.key.startsWith('comic:')) winner['favorite'] = r['favorite'] == true || other?['favorite'] == true;
      merged[e.key] = winner;
    }
    final body = utf8.encode(jsonEncode({'hako': 1, 'records': merged}));
    if (body.length > _limit) throw const FormatException('同步文件超过 8 MB');
    final put = await open('PUT');
    if (res.statusCode == 404) {
      put.headers.set('If-None-Match', '*');
    } else {
      put.headers.set('If-Match', tag!);
    }
    put.headers.contentType = ContentType.json;
    put.contentLength = body.length;
    put.add(body);
    final response = await put.close();
    if (![200, 201, 204].contains(response.statusCode)) {
      throw HttpException(response.statusCode == 412 ? '云端文件已变化，请重新同步' : '写入失败 HTTP ${response.statusCode}');
    }
    return merged;
  }

  // Finish all network work before applying any remote data locally.
  late final Map<String, _Row> result;

  try {
    result = await sync().timeout(const Duration(seconds: 45));
  } finally {
    client.close(force: true);
  }
  await db.transaction(() => _apply(db, result));
  return result.length;
}
