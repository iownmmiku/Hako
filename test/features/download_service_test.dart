import 'dart:async';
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
  _ServerSource(this.base) : super(details: <String, SourceComicDetails>{'c1': sampleDetails('c1', chapters: 2)}, pageCount: 3);

  final String base;

  @override
  Future<List<SourcePage>> loadPages(String comicId, String chapterId) async {
    await super.loadPages(comicId, chapterId);
    return <SourcePage>[
      for (var i = 0; i < pageCount; i++) SourcePage(index: i, url: '$base/$chapterId/$i.png'),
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

  setUp(() async {
    h = await Harness.create();
    requests.clear();
    gate = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    unawaited(
      server.forEach((request) async {
        requests.add(request.uri.path);
        await gate?.future;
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
