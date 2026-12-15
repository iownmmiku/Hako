import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/activity/activity_page.dart';
import 'package:hako/features/downloads/download_service.dart';
import 'package:hako/features/downloads/downloads_page.dart';
import 'package:hako/features/shared/paged_comic_grid.dart';
import 'package:hako/source/api/models.dart';
import 'package:hako/source/loader/manifest.dart';
import 'package:hako/source/loader/source_repository.dart';

SourceComic comic(String id) => SourceComic(id: id, title: '漫画 $id');

void main() {
  group('分页列表', () {
    test('按页追加、去重，到 maxPage 停', () async {
      final requested = <int>[];
      final pager = PagedComics((page) async {
        requested.add(page);
        return ComicListPage(
          comics: page == 1 ? <SourceComic>[comic('1'), comic('2')] : <SourceComic>[comic('2'), comic('3')],
          maxPage: 2,
        );
      });
      expect(await pager.loadMore(), isTrue);
      expect(await pager.loadMore(), isTrue);
      expect(await pager.loadMore(), isFalse);
      expect(requested, <int>[1, 2]);
      expect(pager.items.map((c) => c.id), <String>['1', '2', '3']);
      expect(pager.hasMore, isFalse);
    });

    test('没有 maxPage 时，一页没有新内容就算到底；出错可以重试', () async {
      var fail = true;
      final pager = PagedComics((page) async {
        if (fail) throw StateError('网络断了');
        return ComicListPage(comics: page == 1 ? <SourceComic>[comic('1')] : const <SourceComic>[]);
      });
      await pager.loadMore();
      expect(pager.error, isA<StateError>());
      expect(pager.hasMore, isTrue);
      fail = false;
      await pager.loadMore();
      expect(pager.error, isNull);
      expect(pager.items, hasLength(1));
      await pager.loadMore();
      expect(pager.hasMore, isFalse);
      pager.reset();
      expect(pager.items, isEmpty);
      expect(pager.hasMore, isTrue);
    });
  });

  group('源仓库', () {
    final base = Uri.parse('https://repo.test/hako/index.json');

    test('解析索引：相对地址、跳过不合法的条目', () {
      final entries = SourceRepository.parseIndex(
        jsonEncode(<String, Object?>{
          'name': '测试仓库',
          'sources': <Object?>[
            <String, Object?>{'id': 'good', 'name': '好源', 'version': '1.2.0', 'url': 'good.zip', 'sha256': 'ABC', 'nsfw': true},
            <String, Object?>{'id': 'abs', 'version': '0.1.0', 'url': 'https://cdn.test/abs.zip', 'minAppVersion': '9.0.0'},
            <String, Object?>{'id': 'Bad Id', 'version': '1.0.0', 'url': 'x.zip'},
            <String, Object?>{'id': 'nover', 'url': 'x.zip'},
            <String, Object?>{'id': 'badver', 'version': 'abc', 'url': 'x.zip'},
            <String, Object?>{'id': 'ftp', 'version': '1.0.0', 'url': 'ftp://x/y.zip'},
            'not a map',
          ],
        }),
        base,
      );
      expect(entries.map((e) => e.id), <String>['good', 'abs']);
      expect(entries[0].url.toString(), 'https://repo.test/hako/good.zip');
      expect(entries[0].sha256, 'abc');
      expect(entries[0].nsfw, isTrue);
      expect(entries[1].name, 'abs');
      expect(entries[1].supportsApp('0.1.0'), isFalse);
      expect(entries[0].supportsApp('0.1.0'), isTrue);
    });

    test('也接受直接是数组；不是 JSON 或没有列表时报错', () {
      expect(
        SourceRepository.parseIndex('[{"id":"a","version":"1.0.0","url":"a.zip"}]', base).single.id,
        'a',
      );
      expect(() => SourceRepository.parseIndex('<html>', base), throwsA(isA<ManifestException>()));
      expect(() => SourceRepository.parseIndex('{"x":1}', base), throwsA(isA<ManifestException>()));
    });

    test('下载后核对 sha256', () async {
      final bytes = Uint8List.fromList(utf8.encode('zip bytes'));
      final digest = sha256.convert(bytes).toString();
      final repo = SourceRepository((url) async => bytes);
      final entry = RepoEntry(id: 'a', name: 'a', version: '1.0.0', url: Uri.parse('https://x/a.zip'), sha256: digest);
      expect(await repo.download(entry), bytes);
      final wrong = RepoEntry(id: 'a', name: 'a', version: '1.0.0', url: Uri.parse('https://x/a.zip'), sha256: '00');
      await expectLater(repo.download(wrong), throwsA(isA<ManifestException>()));
      await expectLater(repo.fetchIndex('file:///etc/passwd'), throwsA(isA<ManifestException>()));
    });
  });

  test('图片扩展名：先看 Content-Type，再看地址', () {
    expect(imageExtension('image/png', 'https://x/a'), 'png');
    expect(imageExtension('image/webp; charset=binary', 'https://x/a.jpg'), 'webp');
    expect(imageExtension(null, 'https://x/a.JPEG?token=1'), 'jpg');
    expect(imageExtension('application/octet-stream', 'https://x/a.gif'), 'gif');
    expect(imageExtension(null, 'https://x/a'), 'jpg');
  });

  test('动态页的日期分组和 id 拆分', () {
    final now = DateTime(2026, 12, 12, 10);
    expect(dayLabel(DateTime(2026, 12, 12, 1), now: now), '今天');
    expect(dayLabel(DateTime(2026, 12, 11, 23), now: now), '昨天');
    expect(dayLabel(DateTime(2026, 12, 9), now: now), '3 天前');
    expect(dayLabel(DateTime(2026, 11, 1), now: now), '2026-11-01');
    final ids = splitComicKey('mangadex/abc/def');
    expect(ids.sourceId, 'mangadex');
    expect(ids.comicId, 'abc/def');
    expect(chapterIdOf('mangadex/abc', 'mangadex/abc/ch-1'), 'ch-1');
  });

  test('文件大小的显示', () {
    expect(humanBytes(512), '512 B');
    expect(humanBytes(1536), '1.5 KB');
    expect(humanBytes(5 * 1024 * 1024), '5.0 MB');
    expect(humanBytes(3 * 1024 * 1024 * 1024), '3.00 GB');
  });
}
