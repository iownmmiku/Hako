import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/features/updates/app_updates.dart';
import 'package:hako/source/loader/manifest.dart';
import 'package:hako/source/loader/source_repository.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

String _index(Uint8List zip) => jsonEncode(<String, Object?>{
  'name': '测试仓库',
  'sources': <Object?>[
    <String, Object?>{'id': 'dm5', 'name': '动漫屋', 'version': '0.1.2', 'url': 'dm5-0.1.2.zip', 'sha256': sha256.convert(zip).toString()},
  ],
});

InstalledSource _row(String id, String version) => InstalledSource(
  id: id,
  name: id,
  version: version,
  enabled: true,
  isBuiltin: true,
  sortOrder: 0,
  entryPath: '',
  manifest: jsonEncode(<String, Object?>{'id': id, 'name': id, 'version': version}),
  installedAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

RepoEntry _entry(String id, String version, {String? minApp}) =>
    RepoEntry(id: id, name: id, version: version, url: Uri.parse('https://example.com/$id.zip'), minAppVersion: minApp);

void main() {
  group('官方源仓库的镜像', () {
    final zip = _bytes('zip');

    test('第一个镜像连不上或返回错误页时换下一个，下次先试成功的那个', () async {
      final calls = <String>[];
      final repo = SourceRepository((url) async {
        calls.add(url.host);
        return switch (url.host) {
          'gcore.jsdelivr.net' => throw const SocketExceptionLike('reset'),
          'testingcf.jsdelivr.net' => _bytes('<html>blocked</html>'),
          _ => _bytes(_index(zip)),
        };
      });

      final entries = await repo.fetchIndex(officialRepoUrls.first);
      expect(calls, <String>['gcore.jsdelivr.net', 'testingcf.jsdelivr.net', 'cdn.jsdelivr.net']);
      final entry = entries.single;
      expect(entry.url.toString(), 'https://cdn.jsdelivr.net/gh/iownmmiku/Hako@main/repo/dm5-0.1.2.zip');
      // 其余镜像上的同一个包按顺序作为备用地址。
      expect(entry.mirrors.map((u) => u.host), <String>[
        'fastly.jsdelivr.net',
        'raw.githubusercontent.com',
        'gcore.jsdelivr.net',
        'testingcf.jsdelivr.net',
      ]);
      expect(entry.mirrors[1].toString(), 'https://raw.githubusercontent.com/iownmmiku/Hako/main/repo/dm5-0.1.2.zip');

      calls.clear();
      await repo.fetchIndex(officialRepoUrls.first);
      expect(calls, <String>['cdn.jsdelivr.net']);
    });

    test('官方仓库的摘要缺失时换镜像', () async {
      final repo = SourceRepository(
        (url) async => url.host == 'gcore.jsdelivr.net'
            ? _bytes('[{"id":"demo","version":"0.2.0","url":"demo.zip"}]')
            : _bytes(_index(zip)),
      );
      expect((await repo.fetchIndex(officialRepoUrls.first)).single.url.host, 'testingcf.jsdelivr.net');
    });

    test('镜像一直没有响应时，等到超时就换下一个', () async {
      final repo = SourceRepository(
        (url) => url.host == 'gcore.jsdelivr.net' ? Completer<Uint8List>().future : Future<Uint8List>.value(_bytes(_index(zip))),
        mirrorTimeout: const Duration(milliseconds: 50),
      );
      final entries = await repo.fetchIndex(officialRepoUrls.first);
      expect(entries.single.url.host, 'testingcf.jsdelivr.net');
    });

    test('全部镜像都失败时报第一个错误；自填的仓库只试一个地址', () async {
      final calls = <Uri>[];
      final repo = SourceRepository((url) async {
        calls.add(url);
        throw SocketExceptionLike(url.host);
      });
      await expectLater(
        repo.fetchIndex(officialRepoUrls.first),
        throwsA(isA<SocketExceptionLike>().having((e) => e.message, 'message', 'gcore.jsdelivr.net')),
      );
      expect(calls, hasLength(officialRepoUrls.length));

      calls.clear();
      await expectLater(repo.fetchIndex('https://example.com/index.json'), throwsA(isA<SocketExceptionLike>()));
      expect(calls, hasLength(1));
      expect(isOfficialRepo('https://example.com/index.json'), isFalse);
    });

    test('自填仓库的源包没有备用地址；绝对地址的源包也没有', () {
      final entries = SourceRepository.parseIndex(
        '{"sources":[{"id":"a","version":"1.0.0","url":"a.zip"},{"id":"b","version":"1.0.0","url":"https://other.example/b.zip"}]}',
        Uri.parse('https://example.com/repo/index.json'),
        mirrors: <Uri>[Uri.parse('https://mirror.example/repo/index.json')],
      );
      expect(entries[0].mirrors.single.toString(), 'https://mirror.example/repo/a.zip');
      expect(entries[1].mirrors, isEmpty);
    });

    test('下载源包：主地址的内容对不上 sha256 时换镜像', () async {
      final entry = RepoEntry(
        id: 'dm5',
        name: '动漫屋',
        version: '0.1.2',
        url: Uri.parse('https://gcore.jsdelivr.net/a.zip'),
        mirrors: <Uri>[Uri.parse('https://cdn.jsdelivr.net/a.zip')],
        sha256: sha256.convert(zip).toString(),
      );
      final ok = SourceRepository((url) async => url.host == 'gcore.jsdelivr.net' ? _bytes('broken') : zip);
      expect(await ok.download(entry), zip);

      final bad = SourceRepository((url) async => _bytes('broken'));
      await expectLater(bad.download(entry), throwsA(isA<ManifestException>()));
    });
  });

  group('次元匣新版本', () {
    test('解析 GitHub 的最新发布；草稿、预发布和不认识的标签不算', () {
      final release = parseGithubRelease(
        jsonEncode(<String, Object?>{
          'tag_name': 'v0.1.3',
          'html_url': 'https://github.com/iownmmiku/Hako/releases/tag/v0.1.3',
          'body': '  修复若干问题  ',
          'published_at': '2026-12-20T08:00:00Z',
        }),
      )!;
      expect(release.version, '0.1.3');
      expect(release.page.toString(), 'https://github.com/iownmmiku/Hako/releases/tag/v0.1.3');
      expect(release.notes, '修复若干问题');
      expect(release.publishedAt, DateTime.utc(2026, 12, 20, 8));

      expect(parseGithubRelease('{"tag_name":"v0.2.0","prerelease":true}'), isNull);
      expect(parseGithubRelease('{"tag_name":"v0.2.0","draft":true}'), isNull);
      expect(parseGithubRelease('{"tag_name":"nightly"}'), isNull);
      expect(parseGithubRelease('<html>'), isNull);
      // 没有下载页地址时按标签拼一个，说明为空时不显示。
      final bare = parseGithubRelease('{"tag_name":"0.1.4","body":" "}')!;
      expect(bare.page.toString(), 'https://github.com/iownmmiku/Hako/releases/tag/v0.1.4');
      expect(bare.notes, isNull);
    });

    test('jsDelivr 的版本列表取最高的正式版，不看顺序', () {
      final release = parseJsdelivrVersions(
        '{"versions":[{"version":"0.1.2"},{"version":"0.2.0-beta.1"},{"version":"0.1.10"},{"version":"v0.1.9"},{"version":"x"}]}',
      )!;
      expect(release.version, '0.1.10');
      expect(release.notes, isNull);
      expect(parseJsdelivrVersions('{"versions":[]}'), isNull);
      expect(parseJsdelivrVersions('oops'), isNull);
    });

    test('GitHub 连不上时用 jsDelivr；都不行时报 GitHub 的错误', () async {
      final release = await fetchLatestRelease((url) async {
        if (url.host == 'api.github.com') throw const SocketExceptionLike('github');
        return _bytes('{"versions":[{"version":"0.1.3"}]}');
      });
      expect(release.version, '0.1.3');
      expect(release.page.toString(), 'https://github.com/iownmmiku/Hako/releases/tag/v0.1.3');

      await expectLater(
        fetchLatestRelease((url) async => throw SocketExceptionLike(url.host)),
        throwsA(isA<SocketExceptionLike>().having((e) => e.message, 'message', 'api.github.com')),
      );
      // GitHub 返回的东西读不出版本号时，同样去问 jsDelivr。
      final fallback = await fetchLatestRelease(
        (url) async => url.host == 'api.github.com' ? _bytes('{"message":"rate limited"}') : _bytes('{"versions":[{"version":"0.1.5"}]}'),
      );
      expect(fallback.version, '0.1.5');
    });

    test('只有更高的版本才算新版本', () {
      AppRelease release(String version) => AppRelease(version: version, page: releasePage(version));
      expect(release('0.1.3').isNewerThan('0.1.2'), isTrue);
      expect(release('0.1.10').isNewerThan('0.1.9'), isTrue);
      expect(release('0.1.2').isNewerThan('0.1.2'), isFalse);
      expect(release('0.1.1').isNewerThan('0.1.2'), isFalse);
      expect(release('oops').isNewerThan('0.1.2'), isFalse);
    });
  });

  test('源更新：只算已经装了、版本更高、当前应用能用的', () {
    final pending = pendingSourceUpdates(
      <RepoEntry>[
        _entry('dm5', '0.1.2'),
        _entry('kkk', '0.1.1'),
        _entry('mangadex', '0.1.1'),
        _entry('flamecomics', '0.2.0', minApp: '9.0.0'),
        _entry('notinstalled', '1.0.0'),
      ],
      <InstalledSource>[
        _row('dm5', '0.1.1'),
        _row('kkk', '0.1.1'),
        _row('mangadex', '0.1.2'),
        _row('flamecomics', '0.1.0'),
      ],
      '0.1.2',
    );
    expect(pending.map((e) => e.id), <String>['dm5']);
  });
}

/// 模拟连接被重置之类的网络错误。
class SocketExceptionLike implements Exception {
  const SocketExceptionLike(this.message);

  final String message;

  @override
  String toString() => 'SocketExceptionLike: $message';
}
