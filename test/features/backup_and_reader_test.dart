import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/app_info.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/database/daos/library_dao.dart';
import 'package:hako/core/image/image_cache.dart';
import 'package:hako/core/storage/settings.dart';
import 'package:hako/features/reader/reader_session.dart';
import 'package:hako/features/settings/backup_service.dart';
import 'package:hako/source/api/models.dart';
import 'package:path/path.dart' as p;

import '../support/fake_source.dart';
import '../support/harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() async => h.dispose());

  group('备份与恢复', () {
    BackupService backupOf(Harness harness) => BackupService(
      db: harness.db,
      settings: harness.settings,
      paths: harness.paths,
      appVersion: appVersion,
      log: harness.log,
    );

    // 独立构造旧应用的 ZIP，避免新导出逻辑和恢复逻辑一起变动时漏掉兼容性问题。
    const oldApp = 'MangaFlow';
    const oldDatabase = 'mangaflow.db';
    Future<Uint8List> fixture({
      String app = oldApp,
      int? format = 2,
      bool includeBothDatabases = false,
    }) async {
      final snapshot = File(p.join(h.paths.temp.path, 'fixture.db'));
      await snapshot.parent.create(recursive: true);
      await h.db.customStatement('VACUUM INTO ?', <Object?>[snapshot.path]);
      final data = await snapshot.readAsBytes();
      final entries = <String, List<int>>{
        'backup.json': utf8.encode(jsonEncode(<String, Object?>{
          'app': app,
          'appVersion': format == null ? '0.1.0' : '0.1.1',
          'schemaVersion': 2,
          'createdAt': '2026-12-12T09:30:00.000',
          'format': ?format,
        })),
        oldDatabase: data,
        if (includeBothDatabases) 'hako.db': data,
        'settings.json': utf8.encode(jsonEncode(h.settings.value.toJson())),
        'sources/sample/main.js': utf8.encode('// 旧版源脚本'),
      };
      if (format != null) {
        final digests = <String, String>{
          for (final file in entries.entries) file.key: sha256.convert(file.value).toString(),
        };
        entries['checksums.json'] = utf8.encode(jsonEncode(digests));
      }
      final archive = Archive();
      for (final file in entries.entries) {
        archive.addFile(ArchiveFile(file.key, file.value.length, file.value));
      }
      return Uint8List.fromList(ZipEncoder().encode(archive)!);
    }

    for (final format in <int?>[2, null]) {
      test('迁移旧应用备份（${format == null ? "无摘要" : "格式 2"}），重启后从新库读取书架', () async {
        await h.library.saveDetails('fake', sampleDetails('c1'), favorite: true);
        await h.settings.update((s) => s.copyWith(portraitColumns: 4));
        final bytes = await fixture(format: format);
        final other = await Harness.create();
        addTearDown(other.dispose);

        await backupOf(other).restore(bytes);
        expect(other.settings.value.portraitColumns, 4);
        expect(await File(p.join(other.paths.sources.path, 'sample', 'main.js')).readAsString(), '// 旧版源脚本');
        expect(await BackupService.applyPendingRestore(other.paths), isTrue);
        expect(p.basename(other.paths.database.path), 'hako.db');
        expect(await File(p.join(other.paths.support.path, oldDatabase)).exists(), isFalse);
        final restored = AppDb.open(other.paths.database);
        addTearDown(restored.close);
        expect((await LibraryDao(restored).comic('fake/c1'))!.favorite, isTrue);
      });
    }

    test('拒绝其他应用的备份，即使数据库和摘要有效', () async {
      final bytes = await fixture(app: 'OtherApp');
      await expectLater(
        backupOf(h).restore(bytes),
        throwsA(isA<BackupException>().having((e) => e.message, 'message', contains('不是次元匣'))),
      );
      expect(await BackupService.applyPendingRestore(h.paths), isFalse);
    });

    test('旧应用标识不能绕过格式版本检查', () async {
      final bytes = await fixture(format: 3);
      await expectLater(
        backupOf(h).restore(bytes),
        throwsA(isA<BackupException>().having((e) => e.message, 'message', contains('不支持的备份格式'))),
      );
      expect(await BackupService.applyPendingRestore(h.paths), isFalse);
    });

    test('新旧数据库同时出现时拒绝恢复', () async {
      final bytes = await fixture(includeBothDatabases: true);
      await expectLater(
        backupOf(h).restore(bytes),
        throwsA(isA<BackupException>().having((e) => e.message, 'message', contains('多个数据库'))),
      );
      expect(await BackupService.applyPendingRestore(h.paths), isFalse);
    });

    test('Hako 备份往返，设置立即生效，数据库下次启动换上', () async {
      await h.library.saveDetails('fake', sampleDetails('c1'), favorite: true);
      await h.library.markRead(<String>['fake/c1/c1'], true);
      await h.settings.update((s) => s.copyWith(readingMode: ReadingMode.webtoon, portraitColumns: 4));
      final script = File(p.join(h.paths.sources.path, 'mysrc', 'main.js'));
      await script.create(recursive: true);
      await script.writeAsString('// 源脚本');

      final file = await backupOf(h).createBackup(now: DateTime(2026, 12, 12, 9, 30));
      expect(p.basename(file.path), 'Hako-backup-20261212-0930.zip');
      final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
      final marker = archive.files.singleWhere((f) => f.name == 'backup.json');
      final meta = jsonDecode(utf8.decode(marker.content as List<int>)) as Map<String, dynamic>;
      expect(meta['app'], 'Hako');
      expect(meta['appVersion'], appVersion);
      expect(meta['format'], 2);
      expect(archive.files.map((f) => f.name), isNot(contains(oldDatabase)));
      expect(
        archive.files.map((f) => f.name),
        containsAll(<String>[
          BackupService.marker,
          'hako.db',
          'checksums.json',
          BackupService.settingsEntry,
          'sources/mysrc/main.js',
        ]),
      );

      // 换一台“新设备”恢复。
      final other = await Harness.create();
      addTearDown(other.dispose);
      await backupOf(other).restore(await file.readAsBytes());
      expect(other.settings.value.readingMode, ReadingMode.webtoon);
      expect(other.settings.value.portraitColumns, 4);
      expect(await File(p.join(other.paths.sources.path, 'mysrc', 'main.js')).readAsString(), '// 源脚本');

      // 下次启动：打开数据库前换上备份里的。
      await other.paths.database.parent.create(recursive: true);
      await other.paths.database.writeAsString('旧数据库');
      expect(await BackupService.applyPendingRestore(other.paths), isTrue);
      expect(await File('${other.paths.database.path}.bak').readAsString(), '旧数据库');
      expect(await BackupService.applyPendingRestore(other.paths), isFalse);

      final restored = AppDb.open(other.paths.database);
      addTearDown(restored.close);
      final library = LibraryDao(restored);
      expect((await library.comic('fake/c1'))!.title, '测试漫画');
      expect((await library.chapter('fake/c1/c1'))!.readAt, isNotNull);
    });

    test('同一临时档拒绝截断与被改写的备份，随后有效副本还原收藏、进度、设置和源', () async {
      final service = backupOf(h);
      final script = File(p.join(h.paths.sources.path, 'sample', 'main.js'));
      await script.create(recursive: true);
      Future<void> state(bool original) async {
        await h.library.saveDetails('fake', sampleDetails('c1'), favorite: original);
        await h.library.saveProgress(
          comicKey: 'fake/c1',
          chapterId: 'fake/c1/c1',
          chapterName: '第一话',
          page: original ? 5 : 11,
        );
        await h.db.sourceKvDao.write('_novels', 'position:test', original ? 'old' : 'current');
        await h.settings.update((s) => s.copyWith(portraitColumns: original ? 4 : 3));
        await script.writeAsString(original ? 'old' : 'current');
      }

      await state(true);
      final good = await (await service.createBackup()).readAsBytes();
      await state(false);
      Uint8List changed(String name) {
        final bad = Archive();
        for (final f in ZipDecoder().decodeBytes(good).files) {
          final data = List<int>.from(f.content as List<int>);
          if (f.name == name) data[0] ^= 1;
          bad.addFile(ArchiveFile(f.name, data.length, data));
        }
        return Uint8List.fromList(ZipEncoder().encode(bad)!);
      }

      for (final bytes in [
        good.sublist(0, good.length ~/ 2),
        changed(BackupService.dbEntry),
        changed(BackupService.settingsEntry),
        changed('sources/sample/main.js'),
      ]) {
        await expectLater(service.restore(bytes), throwsA(isA<BackupException>()));
        final current = (await h.library.comic('fake/c1'))!;
        expect(current.favorite, isFalse);
        expect(current.lastReadPage, 11);
        expect(await h.db.sourceKvDao.read('_novels', 'position:test'), 'current');
        expect(h.settings.value.portraitColumns, 3);
        expect(await script.readAsString(), 'current');
        expect(await BackupService.applyPendingRestore(h.paths), isFalse);
      }
      await service.restore(good);
      expect(await BackupService.applyPendingRestore(h.paths), isTrue);
      final restored = AppDb.open(h.paths.database);
      addTearDown(restored.close);
      final comic = (await LibraryDao(restored).comic('fake/c1'))!;
      expect(comic.favorite, isTrue);
      expect(comic.lastReadPage, 5);
      expect(await restored.sourceKvDao.read('_novels', 'position:test'), 'old');
      expect(h.settings.value.portraitColumns, 4);
      expect(await script.readAsString(), 'old');
    });

    test('不是备份的文件不碰任何数据', () async {
      final service = backupOf(h);
      await expectLater(service.restore(Uint8List.fromList(utf8.encode('hello'))), throwsA(isA<BackupException>()));
      final noMarker = Archive()..addFile(ArchiveFile('a.txt', 1, <int>[65]));
      await expectLater(
        service.restore(Uint8List.fromList(ZipEncoder().encode(noMarker)!)),
        throwsA(isA<BackupException>().having((e) => e.message, 'message', contains('不是次元匣'))),
      );
      final future = Archive()
        ..addFile(
          ArchiveFile(
            BackupService.marker,
            0,
            utf8.encode(jsonEncode(<String, Object?>{'app': oldApp, 'schemaVersion': 999})),
          ),
        );
      await expectLater(
        service.restore(Uint8List.fromList(ZipEncoder().encode(future)!)),
        throwsA(isA<BackupException>().having((e) => e.message, 'message', contains('升级'))),
      );
      expect(await File(p.join(h.paths.support.path, BackupService.pendingName)).exists(), isFalse);
    });
  });

  group('阅读会话', () {
    late FakeSource source;
    late ReaderSession session;
    final readCalls = <String>[];
    Map<String, List<File>> local = <String, List<File>>{};

    setUp(() async {
      readCalls.clear();
      local = <String, List<File>>{};
      source = FakeSource(details: <String, SourceComicDetails>{'c1': sampleDetails('c1', chapters: 3)}, pageCount: 4);
      session = ReaderSession(
        sourceId: 'fake',
        comicId: 'c1',
        library: h.library,
        activity: h.activity,
        imageCache: ImageCacheService(directory: h.paths.images, http: h.http, log: h.log),
        openSource: () async => source,
        localPages: (sourceId, comicId, chapterId) async => local[chapterId],
        onChapterRead: (key) async => readCalls.add(key),
      );
    });

    test('本地没有记录时先从源拉详情；相邻章节可以跳过已读', () async {
      await session.init();
      expect(source.calls, contains('loadInfo:c1'));
      expect(session.chapters.map((c) => c.chapterId), <String>['c1', 'c2', 'c3']);
      final first = session.byChapterId('c1')!;
      expect(session.neighbour(first, 1)!.chapterId, 'c2');
      expect(session.neighbour(first, -1), isNull);
      await h.library.markRead(<String>['fake/c1/c2'], true);
      await session.refresh();
      expect(session.neighbour(first, 1, skipRead: true)!.chapterId, 'c3');
    });

    test('页列表只取一次；下载好的直接用本地文件', () async {
      await session.init();
      final c1 = session.byChapterId('c1')!;
      final pages = await session.pages(c1);
      await session.pages(c1);
      expect(pages.pages, hasLength(4));
      expect(pages.offline, isFalse);
      expect(source.calls.where((c) => c.startsWith('loadPages')), hasLength(1));

      final file = File(p.join(h.paths.downloads.path, '0001.jpg'));
      await file.create(recursive: true);
      local['c2'] = <File>[file];
      final c2 = session.byChapterId('c2')!;
      final offline = await session.pages(c2);
      expect(offline.offline, isTrue);
      expect(await session.loadImage(c2, offline.pages.single), file);
      expect(session.cacheKeyOf(c1, pages.pages[2]), 'page|fake|c1|c1|2');
    });

    test('记进度写历史；读到倒数第二页标记已读并通知追踪，只通知一次', () async {
      await session.init();
      final c1 = session.byChapterId('c1')!;
      await session.saveProgress(c1, 1, 4);
      final comic = (await h.library.comic('fake/c1'))!;
      expect(comic.lastReadChapterId, 'fake/c1/c1');
      final history = (await h.activity.history('fake/c1'))!;
      expect(history.page, 1);
      expect(history.pageCount, 4);

      expect(await session.markReadIfEnd(c1, 1, 4), isFalse);
      expect(await session.markReadIfEnd(c1, 2, 4), isTrue);
      expect(await session.markReadIfEnd(c1, 3, 4), isFalse);
      expect(readCalls, <String>['fake/c1']);
      expect(session.byChapterId('c1')!.readAt, isNotNull);
    });
  });
}
