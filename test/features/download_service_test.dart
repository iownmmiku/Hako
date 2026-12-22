import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/platform/system_bridge.dart';
import 'package:hako/features/downloads/download_service.dart';
import 'package:hako/source/api/models.dart';

import '../support/fake_source.dart';
import '../support/harness.dart';

/// 图片地址指向本地测试服务器的假源。
class _ServerSource extends FakeSource {
  _ServerSource(this.base) : super(details: <String, SourceComicDetails>{'c1': sampleDetails('c1', chapters: 2)});

  final String base;

  /// 每话有几页。
  int pages = 3;

  /// 给了就等它完成才返回页列表。
  Completer<void>? pagesGate;

  @override
  Future<List<SourcePage>> loadPages(String comicId, String chapterId) async {
    await super.loadPages(comicId, chapterId);
    await pagesGate?.future;
    return <SourcePage>[
      for (var i = 0; i < pages; i++) SourcePage(index: i, url: '$base/$chapterId/$i.png'),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late Harness h;
  late HttpServer server;
  late _ServerSource source;
  late DownloadService service;
  final requests = <String>[];
  Completer<void>? gate;

  /// 给了就由它决定某个请求等多久、返回什么状态码。
  Future<int> Function(String path)? respond;
  var inFlight = 0;
  var peak = 0;

  setUp(() async {
    h = await Harness.create();
    requests.clear();
    gate = null;
    respond = null;
    inFlight = peak = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    unawaited(
      server.forEach((request) async {
        requests.add(request.uri.path);
        if (++inFlight > peak) peak = inFlight;
        await gate?.future;
        request.response.statusCode = await respond?.call(request.uri.path) ?? 200;
        inFlight--;
        request.response.headers.contentType = ContentType('image', 'png');
        request.response.add(List<int>.filled(100, 7));
        await request.response.close();
      }),
    );
    source = _ServerSource('http://127.0.0.1:${server.port}');
    service = DownloadService(
      db: h.db,
      library: h.library,
      paths: h.paths,
      http: h.http,
      settings: h.settings,
      bridge: const SystemBridge(),
      log: h.log,
      openSource: (_) async => source,
    );
    await h.library.saveDetails('fake', source.details['c1']!, favorite: true);
  });

  tearDown(() async {
    service.dispose();
    await server.close(force: true);
    await h.dispose();
  });

  Future<(LibraryComic, List<Chapter>)> comic() async {
    final dao = h.library;
    return ((await dao.comic('fake/c1'))!, await dao.chapters('fake/c1'));
  }

  Future<bool> queueEmpty() async => (await service.watchQueue().first).isEmpty;

  test('下载整话：图片按页序存成文件，写 meta，章节标记为已下载', () async {
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters);
    await waitFor(queueEmpty);

    final (after, updated) = await comic();
    expect(updated.map((c) => c.downloadState), everyElement('downloaded'));
    expect(after.downloadedCount, 2);
    final files = await service.localPages('fake', 'c1', 'c1');
    expect(files!.map((f) => f.uri.pathSegments.last), <String>['0001.png', '0002.png', '0003.png']);
    expect(await files.first.length(), 100);

    // 已下载的不会重复排队。
    await service.enqueue(after, updated);
    expect(await queueEmpty(), isTrue);

    final stored = await service.downloadedComics();
    expect(stored.single.chapters, 2);
    expect(stored.single.title, '测试漫画');
    expect(stored.single.bytes, greaterThanOrEqualTo(600));

    await service.deleteComic(stored.single);
    expect((await comic()).$2.map((c) => c.downloadState), everyElement('none'));
    expect(await service.localPages('fake', 'c1', 'c1'), isNull);
  });

  test('几页同时下，每话最多 3 页，后面的页先下完也按页序保存', () async {
    source.pages = 9;
    // 每批里靠前的页反而最慢。图片限速每秒 12 张，延迟要明显长过这个间隔才会叠在一起。
    respond = (path) async {
      final page = int.parse(path.split('/').last.split('.').first);
      await Future<void>.delayed(Duration(milliseconds: 400 - page % 3 * 110));
      return 200;
    };
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters.take(1).toList());
    await waitFor(queueEmpty);
    expect(peak, 3);
    final files = await service.localPages('fake', 'c1', 'c1');
    expect(files!.map((f) => f.uri.pathSegments.last), <String>[for (var i = 1; i <= 9; i++) '000$i.png']);
  });

  test('同一个源的几话一起下时，加起来最多同时下 6 页', () async {
    source.details['c1'] = sampleDetails('c1', chapters: 5);
    await h.library.saveDetails('fake', source.details['c1']!);
    await h.settings.update((s) => s.copyWith(downloadConcurrency: 5));
    respond = (_) async {
      await Future<void>.delayed(const Duration(milliseconds: 900));
      return 200;
    };
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters);
    await waitFor(queueEmpty);
    expect(requests, hasLength(15));
    expect(peak, 6);
  });

  test('有一页失败：进行中的几页照常存下，重试时只补没下到的', () async {
    source.pages = 8;
    respond = (path) async {
      if (path.endsWith('/1.png')) return 404;
      await Future<void>.delayed(const Duration(milliseconds: 80));
      return 200;
    };
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters.take(1).toList());
    await waitFor(() async => (await service.watchQueue().first).single.state == DownloadState.error);
    expect(inFlight, 0);
    final saved = requests.where((path) => !path.endsWith('/1.png')).toList();
    expect(saved.length, lessThan(7));
    final failed = (await service.watchQueue().first).single;
    expect(failed.downloadedPages, saved.length);
    expect(failed.downloadedBytes, saved.length * 100);

    respond = null;
    requests.clear();
    await service.resume(failed.id);
    await waitFor(queueEmpty);
    expect(requests, hasLength(8 - saved.length));
    expect(requests.toSet().intersection(saved.toSet()), isEmpty);
    final files = await service.localPages('fake', 'c1', 'c1');
    expect(files, hasLength(8));
    // 续传时已有的页也要算进字节数。
    final meta = jsonDecode(await File('${files!.first.parent.path}/${DownloadService.metaFile}').readAsString()) as Map;
    expect(meta['bytes'], 800);
  });

  test('下到一半取消：几页同时在下也不留文件', () async {
    source.pages = 12;
    respond = (_) async {
      await Future<void>.delayed(const Duration(milliseconds: 15));
      return 200;
    };
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters.take(1).toList());
    await waitFor(() => requests.length >= 5);
    await service.cancel('fake/c1/c1');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(await queueEmpty(), isTrue);
    expect(await h.paths.chapterDir(sourceId: 'fake', comicId: 'c1', chapterId: 'c1').exists(), isFalse);
    expect((await h.library.chapter('fake/c1/c1'))!.downloadState, 'none');
  });

  test('还在取页列表时取消：之后建出来的目录也会删掉', () async {
    source.pagesGate = Completer<void>();
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters.take(1).toList());
    await waitFor(() => source.calls.any((call) => call.startsWith('loadPages')));
    await service.cancel('fake/c1/c1');
    source.pagesGate!.complete();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(requests, isEmpty);
    expect(await h.paths.chapterDir(sourceId: 'fake', comicId: 'c1', chapterId: 'c1').exists(), isFalse);
  });

  test('只能在官网看的章节不进下载队列', () async {
    await (h.db.update(h.db.chapters)..where((tbl) => tbl.chapterId.equals('c2'))).write(
      const ChaptersCompanion(externalUrl: Value('https://example.com/c2')),
    );
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters);
    await waitFor(queueEmpty);
    final states = <String, String>{for (final c in (await comic()).$2) c.chapterId: c.downloadState};
    expect(states, <String, String>{'c1': 'downloaded', 'c2': 'none'});
  });

  test('失败的记下原因，重试后接着下完', () async {
    source.failingChapters.add('c2');
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters);
    await waitFor(() async {
      final tasks = await service.watchQueue().first;
      return tasks.length == 1 && tasks.single.state == DownloadState.error;
    });
    final failed = (await service.watchQueue().first).single;
    expect(failed.error, contains('图片服务器挂了'));
    expect(failed.attempts, 1);
    expect((await h.library.chapter('fake/c1/c2'))!.downloadState, DownloadState.error);

    source.failingChapters.clear();
    await service.resume(failed.id);
    await waitFor(queueEmpty);
    expect((await h.library.chapter('fake/c1/c2'))!.downloadState, 'downloaded');
  });

  test('全部暂停后任务回到排队，全部继续时接着下', () async {
    await h.settings.update((s) => s.copyWith(downloadConcurrency: 1));
    gate = Completer<void>();
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters);
    await waitFor(() => requests.isNotEmpty);

    service.pauseAll();
    expect(service.isPaused, isTrue);
    await waitFor(() async {
      final tasks = await service.watchQueue().first;
      return tasks.length == 2 && tasks.every((t) => t.state == DownloadState.queued);
    });
    gate!.complete();

    service.resumeAll();
    await waitFor(queueEmpty);
    expect((await comic()).$2.map((c) => c.downloadState), everyElement('downloaded'));
  });

  test('单个暂停停在“已暂停”，取消会删掉任务和已下的文件', () async {
    await h.settings.update((s) => s.copyWith(downloadConcurrency: 1));
    gate = Completer<void>();
    final (row, chapters) = await comic();
    await service.enqueue(row, chapters);
    await waitFor(() => requests.isNotEmpty);

    await service.pause('fake/c1/c1');
    await waitFor(() async {
      final tasks = await service.watchQueue().first;
      return tasks.firstWhere((t) => t.id == 'fake/c1/c1').state == DownloadState.paused;
    });
    await service.cancel('fake/c1/c2');
    final remaining = await service.watchQueue().first;
    expect(remaining.map((t) => t.id), <String>['fake/c1/c1']);
    expect((await h.library.chapter('fake/c1/c2'))!.downloadState, 'none');

    gate!.complete();
    await service.resume('fake/c1/c1');
    await waitFor(queueEmpty);
    expect((await h.library.chapter('fake/c1/c1'))!.downloadState, 'downloaded');
  });

  test('重启后把中断的任务重新排队', () async {
    final (row, chapters) = await comic();
    await h.db.into(h.db.downloadTasks).insert(
      DownloadTasksCompanion.insert(
        id: chapters.first.id,
        sourceId: 'fake',
        comicId: 'c1',
        sequence: 1,
        chapterId: chapters.first.chapterId,
        chapterName: chapters.first.name,
        comicTitle: row.title,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        state: const Value(DownloadState.downloading),
      ),
    );
    await service.resumeOnLaunch();
    await waitFor(queueEmpty);
    expect((await h.library.chapter(chapters.first.id))!.downloadState, 'downloaded');
  });
}
