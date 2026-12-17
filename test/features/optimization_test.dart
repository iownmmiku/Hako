import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/features/media/text_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/database/daos/library_dao.dart';
import 'package:hako/core/log/logger.dart';
import 'package:hako/features/me/reading_report.dart';
import 'package:hako/features/search/title_index.dart';
import 'package:hako/features/settings/backup_service.dart';
import 'package:hako/features/settings/secure_backup.dart';
import 'package:hako/features/settings/webdav.dart';
import 'package:hako/features/sources/source_health.dart';
import 'package:hako/source/api/models.dart';
import '../support/harness.dart';

class _DirectHttp extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('仅凭离线目录和章节缓存重开在线小说，定位并切换简体', (tester) async {
    final h = (await tester.runAsync(Harness.create))!;
    const url = 'https://book.sfacg.com/Novel/21/';
    const chapter = '${url}2';
    String hash(String s) => sha256.convert(utf8.encode(s)).toString();
    final id = hash(url);
    try {
      await tester.runAsync(() async {
        final dir = await Directory('${h.paths.cache.path}/novels').create(recursive: true);
        await File('${dir.path}/${hash("directory:$url")}').writeAsString(
          jsonEncode([
            ['一', '${url}1'],
            ['二', chapter],
          ]),
        );
        await File('${dir.path}/${hash("chapter:$chapter")}').writeAsString('離線閱讀');
        await h.db.sourceKvDao.write(
          '_novels',
          'position:$id',
          jsonEncode({'chapter': 0, 'url': chapter, 'fraction': 0.0}),
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appPathsProvider.overrideWithValue(h.paths), appDbProvider.overrideWithValue(h.db)],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => openNovel(context, (id: id, name: '书名', url: url)),
                  child: const Text('继续'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('继续'));
      await tester.pump();
      for (int i = 0; i < 50 && find.text('離線閱讀').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('離線閱讀'), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('阅读工具'));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.text('简体')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        find.text('离线阅读'),
        findsOneWidget,
        reason: tester.widgetList<SelectableText>(find.byType(SelectableText)).map((w) => w.data).toString(),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    } finally {
      await tester.runAsync(h.dispose);
    }
  });
  test('简繁、别名、拼音、首字母和相关性', () {
    final index = TitleIndex(['怪物轉生', 'Re:Monster']);
    expect(convertScript('离线阅读', traditional: true), '離線閱讀');
    expect(foldedTitle('線上漫畫'), foldedTitle('线上漫画'));
    expect(index.rank('怪物转生'), 0);
    expect(index.rank('remonster'), 0);
    expect(index.rank('guaiwuzhuansheng'), 3);
    expect(index.rank('gwzs'), 3);
    expect(index.rank('怪物'), lessThan(index.rank('转生')));
    expect(index.rank('海贼王'), 99);
  });
  test('脱敏凭据、链接、文件、邮箱', () {
    final line = redactLog(
      'cookie: private\nhttps://private.com/?token=private\nuser@private.com\nC:\\Users\\private\\a\nAuthorization: Bearer private',
    );
    expect(line, isNot(contains('private')));
  });
  test('阅读时间累加，检测失败保留上次成功时间', () async {
    final db = AppDb.inMemory();
    addTearDown(db.close);
    final dao = db.sourceKvDao;
    await Future.wait([for (int i = 0; i < 4; i++) recordDuration(dao, '漫画', 15, DateTime(2026, 12, 15))]);
    expect(await dao.read('_stats', 'day:2026-12-15:漫画'), '60');
    await measureSource(() => dao, 's', () async => 1);
    final stamp = jsonDecode((await dao.read('_health', 'source:s'))!)['ok'];
    expect(stamp, isNotNull);
    await expectLater(measureSource(() => dao, 's', () async => throw const FormatException()), throwsFormatException);
    final r = jsonDecode((await dao.read('_health', 'source:s'))!);
    expect(r['ok'], stamp);
    expect(r['error'], '内容解析失败');
  });
  test('分项恢复不写未选项，空间不足时阻止备份', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    int free = 1 << 30;
    final service = BackupService(
      db: h.db,
      settings: h.settings,
      paths: h.paths,
      appVersion: '1',
      log: h.log,
      freeSpace: () async => free,
    );
    await h.settings.update((s) => s.copyWith(portraitColumns: 4));
    final archive = await service.createBackup();
    await h.settings.update((s) => s.copyWith(portraitColumns: 2));
    await service.restoreFile(archive, parts: {RestorePart.settings});
    expect(h.settings.value.portraitColumns, 4);
    expect(await File('${h.paths.support.path}/${BackupService.pendingName}').exists(), false);
    free = 0;
    await expectLater(service.createBackup(), throwsA(isA<BackupException>()));
  });
  test('加密备份多块往返、错密码、尾部截断', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final src = await File('${dir.path}/src').writeAsBytes(List.generate(300000, (i) => i % 256));
    final enc = File('${dir.path}/enc'), out = File('${dir.path}/out');
    await transformBackup(src, enc, 'test-pass', decrypt: false);
    expect(await encryptedBackup(enc), true);
    await transformBackup(enc, out, 'test-pass', decrypt: true);
    expect(await out.readAsBytes(), await src.readAsBytes());
    await expectLater(transformBackup(enc, out, 'test-fail', decrypt: true), throwsA(isA<BackupException>()));
    final f = await enc.open(mode: FileMode.append);
    await f.truncate(await f.length() - 20);
    await f.close();
    await expectLater(transformBackup(enc, out, 'test-pass', decrypt: true), throwsA(isA<BackupException>()));
  }, timeout: const Timeout(Duration(minutes: 3)));
  test('两台临时设备同步，冲突停止，正文与口令不上传', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    String? data;
    bool conflict = false;
    server.listen((req) async {
      final res = req.response;
      if (req.method == 'GET') {
        if (data == null) {
          res.statusCode = 404;
        } else {
          res.headers.set('etag', '"v1"');
          res.add(utf8.encode(data!));
        }
      } else {
        final body = await utf8.decoder.bind(req).join();
        expect(req.headers.value(data == null ? 'if-none-match' : 'if-match'), data == null ? '*' : '"v1"');
        if (conflict) {
          res.statusCode = 412;
        } else {
          data = body;
          res.statusCode = 201;
        }
      }
      await res.close();
    });
    final a = AppDb.inMemory(), b = AppDb.inMemory();
    addTearDown(a.close);
    addTearDown(b.close);
    final dao = LibraryDao(a);
    await dao.saveDetails('demo', const SourceComicDetails(id: '42', title: '漫画'), favorite: true);
    await dao.saveProgress(comicKey: 'demo/42', chapterId: 'demo/42/1', chapterName: '1', page: 8);
    await a.sourceKvDao.write('_novels', 'section:0:1', 'TOPSECRET');
    await a.sourceKvDao.write(
      '_media',
      'watch:455345',
      jsonEncode({'time': 1, 'title': '怪物转生', 'follow': true, 'progress': 3}),
    );
    final key = 'position:${"a" * 64}';
    await a.sourceKvDao.write('_novels', key, jsonEncode({'chapter': 7, 'fraction': 0.4}));
    Future<int> sync(AppDb db) => HttpOverrides.runWithHttpOverrides(
      () => syncDav(db, Uri.parse('http://127.0.0.1:${server.port}/hako.json'), 'test', 'TOPSECRET'),
      _DirectHttp(),
    );
    expect(await sync(a), 3);
    expect(data, isNot(contains('TOPSECRET')));
    conflict = true;
    await expectLater(sync(b), throwsA(isA<HttpException>()));
    expect(await LibraryDao(b).comic('demo/42'), isNull);
    conflict = false;
    await sync(b);
    final c = await LibraryDao(b).comic('demo/42');
    expect(c?.favorite, true);
    expect(c?.lastReadPage, 8);
    expect(jsonDecode((await b.sourceKvDao.read('_media', 'watch:455345'))!)['progress'], 3);
    expect(jsonDecode((await b.sourceKvDao.read('_novels', key))!)['fraction'], 0.4);
  });
}
