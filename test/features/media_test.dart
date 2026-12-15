import 'package:hako/features/search/search_page.dart';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:hako/features/media/bangumi_cache.dart';
import 'package:hako/source/engine/source_runtime.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/media/media_data.dart';
import 'package:hako/features/media/media_discovery.dart';
import 'package:hako/features/media/subject_panel.dart';
import 'package:hako/features/media/text_reader.dart';
import 'package:hako/source/api/models.dart';
import 'package:hako/source/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_source.dart';
import '../support/harness.dart';

class _TestCache extends BangumiCache {
  _TestCache() : super(Directory.systemTemp);
  @override
  Future<Map<String, dynamic>?> peek(String key) async => null;

  @override
  Future<Map<String, dynamic>> fetch(String key, Future<Map<String, dynamic>> Function() load) => load();
}

class _RetrySource extends _Source {
  final pages = <int>[];
  @override
  Future<Object?> call(String path, List<Object?> args, {Duration? timeout}) async {
    pages.add(args.last as int);
    if (pages.length == 2) throw const SourceException('暂时无法读取', kind: 'network');
    return super.call(path, args, timeout: timeout);
  }
}

class _Offline extends FakeSource {
  @override
  Future<SourceComicDetails> loadInfo(String comicId) async => throw const SourceException('断网', kind: 'network');
}

class _Source extends FakeSource {
  @override
  Future<Object?> call(String path, List<Object?> args, {Duration? timeout}) async {
    expect(path, 'community.comments');
    final page = args.last;
    return {
      'total': 21,
      'data': [
        {'id': '$page', 'user': '读者$page', 'rate': 8, 'comment': '短评$page', 'updatedAt': 1700000000},
      ],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('缓存按条目与页码隔离，只在网络异常时使用', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    final cache = BangumiCache(h.paths.cache);
    Future<Map<String, dynamic>> offline() async => throw const SourceException('超时', kind: 'timeout');
    await cache.fetch('comments:42:1', () async => {'total': 5});
    final cached = await cache.fetch('comments:42:1', offline);
    expect(cached['cachedAt'], isNotNull);
    expect(cached['total'], 5);
    await expectLater(cache.fetch('comments:42:2', offline), throwsA(isA<SourceException>()));
    await expectLater(
      cache.fetch('comments:42:1', () async => throw const SourceException('登录', kind: 'loginRequired')),
      throwsA(isA<SourceException>()),
    );
  });
  test('离线条目保留评分和分布，标记缓存日期', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    final cache = BangumiCache(h.paths.cache);
    final source = FakeSource(
      details: const {
        '455345': SourceComicDetails(
          id: '455345',
          title: '怪物转生',
          readable: false,
          score: 8.4,
          extra: {
            'distribution': {'9': 17},
          },
        ),
      },
    );
    await cache.details(source, '455345');
    for (final page in [1, 2]) {
      await cache.fetch('comments:455345:$page', () async => {'text': '短评$page'});
    }
    final reopened = BangumiCache(h.paths.cache);
    final result = await reopened.details(_Offline(), '455345');
    for (final page in [1, 2]) {
      final saved = await reopened.fetch('comments:455345:$page', () async => throw const SocketException('断网'));
      expect(saved['text'], '短评$page');
      expect(saved['cachedAt'], isNotNull);
    }
    expect(await reopened.peek('subject:129524'), isNull);
    expect(result.score, 8.4);
    expect(result.extra['cachedAt'], isNotNull);
    expect(result.extra['distribution'], {'9': 17});
    expect(result.readable, isFalse);
  });

  testWidgets('在线书目打开内置阅读页，旧版通道回退浏览器', (tester) async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('hako/system');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'openUrl';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    // 刺猬猫没有原生阅读，点开后走应用内网页。
    const url = 'https://wap.ciweimao.com/book/42';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookFeedProvider.overrideWith((ref, feed) async => [(name: '测试作品', url: url)]),
          savedBooksProvider.overrideWith((ref) async => {}),
        ],
        child: const MaterialApp(home: Scaffold(body: MediaDiscovery(anime: false))),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试作品'));
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method), ['openMedia', 'openUrl']);
    expect(calls.first.arguments, {'mode': 'book', 'url': url});
    expect(calls.last.arguments, {'url': url});
  });
  testWidgets('播放器校验地址并调用原生通道', (tester) async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('hako/system');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [animeIndexProvider.overrideWith((ref) async => {})],
        child: const MaterialApp(home: Scaffold(body: MediaDiscovery(anime: true))),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('视频播放器'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'file:///foo.mp4');
    await tester.pump();
    expect(find.text('请输入有效的 HTTPS 地址或磁力链接'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'https://example.org/film.mp4');
    await tester.pump();
    await tester.tap(find.text('播放'));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'openMedia');
    expect(calls.single.arguments, {'mode': 'video', 'url': 'https://example.org/film.mp4'});
  });

  testWidgets('播放器里粘贴磁力链接走边下边播，用移动数据时先确认', (tester) async {
    const magnet = 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=test';
    final calls = <MethodCall>[];
    var unmetered = true;
    const channel = MethodChannel('hako/system');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'isUnmetered' ? unmetered : true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [animeIndexProvider.overrideWith((ref) async => {})],
        child: const MaterialApp(home: Scaffold(body: MediaDiscovery(anime: true))),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> play() async {
      await tester.tap(find.byTooltip('视频播放器'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, magnet);
      await tester.pump();
      expect(find.text('请输入有效的 HTTPS 地址或磁力链接'), findsNothing);
      await tester.tap(find.text('播放'));
      await tester.pumpAndSettle();
    }

    // Wi-Fi：直接打开。
    await play();
    expect(calls.map((c) => c.method), <String>['isUnmetered', 'openMedia']);
    expect(calls.last.arguments, {'mode': 'torrent', 'url': magnet});

    // 移动数据：先问，取消就不打开。
    calls.clear();
    unmetered = false;
    await play();
    expect(find.text('正在用移动数据'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), <String>['isUnmetered']);
  });
  test('离线番剧索引包含可按平台打开的 HTTPS 作品链接', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final index = await container.read(animeIndexProvider.future);
    expect(index.length, greaterThan(8000));
    expect(index['326870']!.sites['哔哩哔哩'], contains('/md28235844/'));
    expect(index.values.expand((e) => e.sites.values).every((u) => Uri.parse(u).scheme == 'https'), isTrue);
    expect(videoSites.first.url('A & B'), endsWith('A%20%26%20B'));
  });
  test('书目解析保留作品，跳过章节链接和其他站点', () {
    const data =
        '<a href="/Novel/21/">书名 &amp; 名字</a><a href="/Novel/21/1">章节</a><a href="https://example.org/Novel/55/">其他</a>';
    expect(parseBookFeed(BookFeed.sf, data).single, (name: '书名 & 名字', url: 'https://book.sfacg.com/Novel/21/'));
    expect(parseBookFeed(BookFeed.qidian, '<a href="//m.qidian.com/book/12/"><h2>月票榜作品</h2></a>').single.name, '月票榜作品');
    expect(() => parseBookFeed(BookFeed.qq, '<html></html>'), throwsFormatException);
  });
  test('文本按章节切分，长段落不拆开表情', () {
    final parts = splitNovel('第一章 启程\r\n内容\r\n第二章 远方\n故事');
    expect(parts.map((e) => e.title), ['第一章 启程', '第二章 远方']);
    final long = '${"文" * 7999}🌼尾声';
    expect(splitNovel(long).map((e) => e.body).join(), long);
    expect(() => splitNovel('  '), throwsFormatException);
  });
  test('重复导入同一小说只保留一份，正文和进度仍在', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    final file = await File('${h.paths.cache.path}/旅程.txt').create(recursive: true);
    await file.writeAsString('序章\n第一章 测试');
    final dao = h.db.sourceKvDao;
    final key = await importNovel(dao, file);
    await dao.write('_novels', 'position:$key', '{"chapter":1}');
    expect(await importNovel(dao, file), key);
    expect((await dao.readWithPrefix('_novels', 'name:')).length, 1);
    expect(await dao.read('_novels', 'section:$key:1'), contains('第一章'));
    expect(await dao.read('_novels', 'position:$key'), '{"chapter":1}');
  });
  test('怪物转生动画和漫画不合并', () {
    final groups = {mergedKey('漫画', '怪物转生'): '129524', mergedKey('动画', '怪物转生'): '455345'};
    expect(groups, hasLength(2));
  });
  testWidgets('加载下一页失败重试保留前页', (tester) async {
    final source = _RetrySource();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bangumiCacheProvider.overrideWithValue(_TestCache()),
          mangaSourceProvider.overrideWith((ref, id) async => source),
        ],
        child: const MaterialApp(
          home: CommentPage(id: '455345', title: '怪物转生'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('加载更多短评'));
    await tester.pumpAndSettle();
    expect(find.text('读者1'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(source.pages, [1, 2, 2]);
    expect(find.text('读者1'), findsOneWidget);
    expect(find.text('读者2'), findsOneWidget);
  });
  testWidgets('展开评分分布并查看两页短评', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bangumiCacheProvider.overrideWithValue(_TestCache()),
          mangaSourceProvider.overrideWith((ref, id) async => _Source()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SubjectPanel(
                sourceId: 'bangumi',
                id: '42',
                title: '作品',
                details: SourceComicDetails(
                  id: '42',
                  title: '作品',
                  score: 8.5,
                  rank: 20,
                  extra: {
                    'votes': 56,
                    'distribution': {'10': 22},
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.textContaining('8.5 / 10'));
    await tester.pumpAndSettle();
    expect(find.text('22'), findsOneWidget);
    await tester.tap(find.text('查看短评'));
    await tester.pumpAndSettle();
    expect(find.text('读者1'), findsOneWidget);
    await tester.tap(find.text('加载更多短评'));
    await tester.pumpAndSettle();
    expect(find.text('读者2'), findsOneWidget);
    expect(find.text('已显示全部短评'), findsOneWidget);
  });
  testWidgets('番剧库可按别名搜索，并打开平台选择器', (tester) async {
    final anime = Anime([
      '42',
      ['作品', '别名'],
      '2026-01-01',
      'tv',
      {'哔哩哔哩': 'https://www.bilibili.com/'},
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeIndexProvider.overrideWith((ref) async => {'42': anime}),
        ],
        child: const MaterialApp(home: Scaffold(body: MediaDiscovery(anime: true))),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '别名');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('作品'), findsOneWidget);
    await tester.tap(find.byTooltip('选择播放平台'));
    await tester.pumpAndSettle();
    expect(find.textContaining('地区限制'), findsOneWidget);
  });
}
