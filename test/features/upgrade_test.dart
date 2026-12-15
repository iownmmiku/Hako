import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/media/bangumi_cache.dart';
import 'package:hako/features/media/text_reader.dart';
import 'package:hako/features/media/media_data.dart';
import 'package:hako/features/media/hub.dart';
import 'package:hako/features/search/search_page.dart';
import 'package:hako/features/settings/backup_service.dart';
import '../support/harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('原先发生碰撞的条目和短评可分别读取', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    final cache = BangumiCache(h.paths.cache);
    for (final key in ['subject:455345', 'comments:455345:1']) {
      await cache.fetch(key, () async => {'key': key});
    }
    expect((await cache.peek('subject:455345'))?['key'], 'subject:455345');
    expect((await cache.peek('comments:455345:1'))?['key'], 'comments:455345:1');
    expect(await cache.peek('comments:455345:2'), isNull);
    for (final file in Directory('${h.paths.cache.path}/bangumi').listSync().whereType<File>()) {
      await file.setLastModified(DateTime.now().subtract(const Duration(days: 15)));
    }
    await cache.prune();
    expect(await cache.peek('subject:455345'), isNull);
  });
  test('自动备份当日复用，拒绝损坏的待恢复数据库，当前数据库保留', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    final service = BackupService(db: h.db, settings: h.settings, paths: h.paths, appVersion: '0.1.0', log: h.log);
    await service.daily();
    final first = (await service.automaticBackups()).single;
    await service.daily();
    expect((await service.automaticBackups()).single.createdAt, first.createdAt);
    await service.restore(await first.file.readAsBytes());
    await h.paths.database.writeAsString('原始文件');
    await File('${h.paths.support.path}/${BackupService.pendingName}').writeAsString('坏文件');
    await expectLater(BackupService.applyPendingRestore(h.paths), throwsA(isA<BackupException>()));
    expect(await h.paths.database.readAsString(), '原始文件');
  });
  test('多种 TXT 编码', () async {
    final table = await rootBundle.load('assets/media/gbk.bin');
    for (final bytes in [
      [0xd6, 0xd0, 0xce, 0xc4],
      [0xff, 0xfe, 0x2d, 0x4e, 0x87, 0x65],
      [0xfe, 0xff, 0x4e, 0x2d, 0x65, 0x87],
      utf8.encode('中文'),
    ]) {
      expect(decodeNovel(Uint8List.fromList(bytes), table), '中文');
    }
  });
  test('网页里的 GB18030 四字节字只记一个替换符，坏字节不拖累后文', () async {
    final table = await rootBundle.load('assets/media/gbk.bin');
    // 中 + 四字节字（81 30 81 30）+ 文：不能多出「0」。
    final fourByte = [0xd6, 0xd0, 0x81, 0x30, 0x81, 0x30, 0xce, 0xc4];
    expect(decodeNovel(Uint8List.fromList(fourByte), table, lenient: true), '中�文');
    expect(() => decodeNovel(Uint8List.fromList(fourByte), table), throwsFormatException);
    // 首字节后面跟着 ASCII：只跳首字节，'<p>' 照常读出来。
    expect(decodeNovel(Uint8List.fromList([0xd6, 0xd0, 0xb0, 0x3c, 0x70, 0x3e]), table, lenient: true), '中�<p>');
    // 页面在半个字处截断。
    expect(decodeNovel(Uint8List.fromList([0xd6, 0xd0, 0xce]), table, lenient: true), '中�');
  });
  test('书源取文要等 GBK 码表载入完，第一次取也带着码表', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final pages = await container.read(bookPageTextProvider.future);
    expect(pages.gbk.lengthInBytes, 48132);
  });
  test('EPUB 按 spine 顺序载入章节，忽略非正文项', () {
    final archive = Archive();
    for (final e in {
      'META-INF/container.xml': '<container><rootfile full-path="OEBPS/book.opf"/></container>',
      'OEBPS/book.opf':
          '<package><manifest><item id="b" href="b.xhtml"/><item id="a" href="a.xhtml"/></manifest><spine><itemref idref="a"/><itemref idref="b"/></spine></package>',
      'OEBPS/b.xhtml': '<h1>第二章</h1><p>乙</p>',
      'OEBPS/a.xhtml': '<h1>第一章</h1><p>甲</p>',
    }.entries) {
      final body = utf8.encode(e.value);
      archive.addFile(ArchiveFile(e.key, body.length, body));
    }
    final rows = readEpub(Uint8List.fromList(ZipEncoder().encode(archive)!));
    expect(rows.map((e) => e.title), ['第一章', '第二章']);
    expect(rows.first.body, contains('甲'));
  });
  test('小说目录仅保留同站同书，正文限定阅读区域', () {
    const url = 'https://book.sfacg.com/Novel/42/';
    final rows = chapterLinks((url, '<a href="/Novel/42/2/3/">甲</a><a href="/Novel/43/4/5/">乙</a>'));
    expect(rows.single.name, '甲');
    expect(publicText((url, '<p>略</p><div id="ChapterBody"><p>内容</p></div>')), '内容');
    expect(() => publicText((url, '<p>请先登录</p>')), throwsFormatException);
  });
  test('合并同名、季度和播放列表校验', () {
    expect(mergedTitle('《Hello 世界》'), mergedTitle('hello世界'));
    expect(quarter('2026-12-12'), '2026 年 10 月');
    expect(validVideoUrl('https://example.org/a.mp4\nhttps://example.org/b.m3u8'), isTrue);
    expect(validVideoUrl('https://example.org/a.mp4\nfile:///a'), isFalse);
  });
}
