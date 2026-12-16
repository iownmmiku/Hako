import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/core/database/daos/activity_dao.dart';
import 'package:hako/features/library/library_providers.dart';
import 'package:hako/features/media/media_data.dart';
import 'package:hako/features/media/text_reader.dart';
import 'package:hako/features/search/search_page.dart';
import 'package:hako/features/shared/paged_comic_grid.dart';
import 'package:hako/source/api/models.dart';
import 'package:hako/source/api/source_spec.dart';
import 'package:hako/source/engine/source_runtime.dart';
import 'package:hako/source/loader/manifest.dart';
import 'package:hako/source/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_source.dart';

class _History extends Fake implements ActivityDao {
  @override
  Future<void> addSearch(String query, {DateTime? now}) async {}
}

class _PagedSource extends FakeSource {
  _PagedSource(this.respond, {super.id, super.name});

  final FutureOr<ComicListPage> Function(String query, int page) respond;

  @override
  Future<ComicListPage> search(String keyword, List<String> options, int page) async {
    calls.add('search:$keyword:$page');
    return respond(keyword, page);
  }
}

class _WaitingSource extends FakeSource {
  final ready = Completer<void>();

  @override
  Future<SourceSpec> spec() async {
    calls.add('spec');
    await ready.future;
    return super.spec();
  }
}

ComicListPage _page(int? maxPage, List<String> titles) => ComicListPage(
  maxPage: maxPage,
  comics: <SourceComic>[for (final title in titles) SourceComic(id: title, title: title)],
);

Widget _app(List<FakeSource> sources, {List<BookFeed>? feeds}) {
  return ProviderScope(
    overrides: <Override>[
      activityDaoProvider.overrideWithValue(_History()),
      enabledSourcesProvider.overrideWithValue(
        AsyncData<List<SourceManifest>>(<SourceManifest>[for (final source in sources) source.manifest]),
      ),
      mangaSourceProvider.overrideWith((ref, id) async => sources.singleWhere((source) => source.id == id)),
      favoriteKeysProvider.overrideWithValue(const <String>{}),
      animeIndexProvider.overrideWith((ref) async => <String, Anime>{}),
      textShelfProvider.overrideWith((ref) async => <String, String>{}),
      savedBooksProvider.overrideWith((ref) async => <String, String>{}),
      bookFeedProvider.overrideWith((ref, feed) async {
        feeds?.add(feed);
        return <WebBook>[(name: '星河小说', url: feed.url)];
      }),
    ],
    child: const MaterialApp(home: SearchPage(initialQuery: '星河')),
  );
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, List<FakeSource> sources, {bool merged = true, List<BookFeed>? feeds}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(800, 1000);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(_app(sources, feeds: feeds));
  await tester.pumpAndSettle();
  if (merged) await _tap(tester, '同名合并');
}

void main() {
  testWidgets('同名合并追加第二页，按源和漫画 ID 去重并更新已有标题组', (tester) async {
    final a = _PagedSource(
      (_, page) => page == 1
          ? _page(2, <String>['星河'])
          : const ComicListPage(
              maxPage: 2,
              comics: <SourceComic>[
                SourceComic(id: '星河', title: '旧作改名'),
                SourceComic(id: '2', title: '星河续篇'),
                SourceComic(id: '2', title: '星河续篇'),
              ],
            ),
      id: 'a',
      name: '甲源',
    );
    final b = _PagedSource(
      (_, page) => _page(2, <String>[if (page == 2) '星河']),
      id: 'b',
      name: '乙源',
    );
    await _open(tester, <FakeSource>[a, b]);
    expect(find.text('星河续篇'), findsNothing);
    await _tap(tester, '加载更多结果');
    expect(find.text('星河续篇'), findsOneWidget);
    expect(find.text('旧作改名'), findsNothing);
    expect(find.text('已合并为 2 个标题'), findsOneWidget);
    expect(find.text('漫画 · 甲源 · 漫画 · 乙源'), findsOneWidget);
    expect(find.byType(ExpansionTile), findsOneWidget);
    expect(a.calls, <String>['search:星河:1', 'search:星河:2']);
    expect(b.calls, a.calls);
  });

  testWidgets('一个源超时不丢失旧结果，另一个源到头后只重试失败页', (tester) async {
    var fail = true;
    final slow = _PagedSource((_, page) {
      if (page == 2 && fail) {
        fail = false;
        throw const SourceException('脚本执行超时', kind: 'timeout');
      }
      return _page(2, <String>['慢源第$page页']);
    }, id: 'slow', name: '慢源');
    final fast = _PagedSource((_, page) => _page(2, <String>['快源第$page页']), id: 'fast', name: '快源');
    await _open(tester, <FakeSource>[slow, fast]);
    await _tap(tester, '加载更多结果');
    expect(find.text('暂不可用 · 慢源'), findsOneWidget);
    expect(find.text('慢源第1页'), findsOneWidget);
    expect(find.text('快源第2页'), findsOneWidget);
    await _tap(tester, '加载更多结果');
    expect(find.textContaining('暂不可用'), findsNothing);
    expect(find.text('慢源第2页'), findsOneWidget);
    expect(find.text('已显示全部结果'), findsOneWidget);
    expect(slow.calls, <String>['search:星河:1', 'search:星河:2', 'search:星河:2']);
    expect(fast.calls, <String>['search:星河:1', 'search:星河:2']);
  });

  testWidgets('旧组顺序不变，同轮新组跨源按完全匹配和键长排序', (tester) async {
    final latePage = Completer<ComicListPage>();
    final a = _PagedSource(
      (_, page) => page == 1 ? _page(2, <String>['星河往事', '星河记']) : _page(2, <String>['星河往事续篇', '星']),
    );
    final b = _PagedSource((_, page) {
      if (page == 1) return _page(2, <String>[]);
      return latePage.future;
    }, id: 'b', name: '乙源');
    await _open(tester, <FakeSource>[a, b]);
    double top(String title) {
      final label = find.descendant(of: find.byType(ListTile), matching: find.text(title));
      return tester.getTopLeft(label).dy;
    }

    expect(top('星河记'), lessThan(top('星河往事')));
    await tester.tap(find.text('加载更多结果'));
    await tester.pump();
    await tester.pump();
    expect(top('星河记'), lessThan(top('星河往事')));
    expect(top('星河往事'), lessThan(top('星')));
    expect(top('星'), lessThan(top('星河往事续篇')));
    latePage.complete(_page(2, <String>['星河']));
    await tester.pumpAndSettle();
    expect(top('星河记'), lessThan(top('星河往事')));
    expect(top('星河往事'), lessThan(top('星河')));
    expect(top('星河'), lessThan(top('星')));
    expect(top('星'), lessThan(top('星河往事续篇')));
  });

  testWidgets('第五页仍有后续时显示上限，切换聚合视图不会再请求第六页', (tester) async {
    final source = _PagedSource((_, page) => _page(8, <String>['第$page页']));
    await _open(tester, <FakeSource>[source]);
    for (var i = 2; i <= 5; i++) {
      await _tap(tester, '加载更多结果');
    }
    expect(find.text('已达加载上限'), findsOneWidget);
    expect(find.text('加载更多结果'), findsNothing);
    await _tap(tester, '全部源');
    expect(find.text('第5页'), findsOneWidget);
    expect(find.text('下一页'), findsNothing);
    expect(source.calls, <String>[for (var i = 1; i <= 5; i++) 'search:星河:$i']);
  });

  testWidgets('没有总页数时重复页仍能翻页，遇到空页停止', (tester) async {
    final source = _PagedSource((_, page) => _page(null, <String>[if (page < 3) '星河']));
    await _open(tester, <FakeSource>[source]);
    await _tap(tester, '加载更多结果');
    expect(find.byType(ExpansionTile), findsNothing);
    await _tap(tester, '加载更多结果');
    expect(find.text('已显示全部结果'), findsOneWidget);
    expect(find.text('加载更多结果'), findsNothing);
    expect(source.calls, <String>['search:星河:1', 'search:星河:2', 'search:星河:3']);
  });

  testWidgets('全部源只追加所点的行，行尾失败可重试，更多仍进入单源网格', (tester) async {
    var fail = true;
    final a = _PagedSource((_, page) {
      if (page == 2 && fail) {
        fail = false;
        throw StateError('暂时断网');
      }
      return _page(2, <String>['甲首篇', if (page == 2) '甲续篇']);
    });
    final b = _PagedSource((_, page) => _page(2, <String>['乙第$page页']), id: 'b', name: '乙源');
    await _open(tester, <FakeSource>[a, b], merged: false);
    expect(find.text('下一页'), findsNWidgets(2));
    await tester.tap(find.text('下一页').first);
    await tester.pumpAndSettle();
    expect(find.text('甲首篇'), findsOneWidget);
    expect(find.text('甲续篇'), findsNothing);
    await _tap(tester, '重试');
    expect(find.text('甲首篇'), findsOneWidget);
    expect(find.text('甲续篇'), findsOneWidget);
    expect(find.text('下一页'), findsOneWidget);
    expect(a.calls, <String>['search:星河:1', 'search:星河:2', 'search:星河:2']);
    expect(b.calls, <String>['search:星河:1']);
    await tester.tap(find.text('更多').first);
    await tester.pumpAndSettle();
    expect(find.byType(PagedComicGrid), findsOneWidget);
  });

  testWidgets('全部源恰好第五页自然结束，合并视图显示全部结果', (tester) async {
    final source = _PagedSource((_, page) => _page(5, <String>['第$page页']));
    await _open(tester, <FakeSource>[source], merged: false);
    for (var i = 2; i <= 5; i++) {
      await _tap(tester, '下一页');
    }
    expect(find.text('第5页'), findsOneWidget);
    expect(find.text('下一页'), findsNothing);
    await _tap(tester, '同名合并');
    expect(find.text('已显示全部结果'), findsOneWidget);
    expect(source.calls, <String>[for (var i = 1; i <= 5; i++) 'search:星河:$i']);
  });

  testWidgets('换词清空进度与去重记录，旧关键词迟到的响应不会混入新结果', (tester) async {
    final pending = Completer<ComicListPage>();
    final source = _PagedSource((query, page) {
      if (query == '星河' && page == 3) return pending.future;
      return ComicListPage(
        maxPage: query == '星河' ? 3 : 2,
        comics: <SourceComic>[SourceComic(id: '$page', title: '$query第$page页')],
      );
    });
    await _open(tester, <FakeSource>[source]);
    await _tap(tester, '加载更多结果');
    expect(find.text('星河第2页'), findsOneWidget);
    await tester.tap(find.text('加载更多结果'));
    await tester.pump();
    await _submit(tester, '山海');
    pending.complete(_page(3, <String>['旧词迟到结果']));
    await tester.pumpAndSettle();
    expect(find.text('旧词迟到结果'), findsNothing);
    expect(find.text('星河第2页'), findsNothing);
    expect(find.text('山海第1页'), findsOneWidget);
    await _tap(tester, '加载更多结果');
    expect(find.text('山海第2页'), findsOneWidget);
    expect(source.calls, <String>['search:星河:1', 'search:星河:2', 'search:星河:3', 'search:山海:1', 'search:山海:2']);
  });

  testWidgets('切回旧词时重查第一页，再翻页复用尚未结束的同页请求', (tester) async {
    final pending = Completer<ComicListPage>();
    final source = _PagedSource((query, page) {
      if (page == 1) return _page(2, <String>['$query首篇']);
      return pending.future;
    });
    await _open(tester, <FakeSource>[source]);
    await tester.tap(find.text('加载更多结果'));
    await tester.pump();
    await _submit(tester, '山海');
    expect(find.text('山海首篇'), findsOneWidget);
    await _submit(tester, '星河');
    expect(find.text('星河首篇'), findsOneWidget);
    await tester.tap(find.text('加载更多结果'));
    await tester.pump();
    pending.complete(_page(2, <String>['星河续篇']));
    await tester.pumpAndSettle();
    expect(find.text('星河续篇'), findsOneWidget);
    expect(source.calls, <String>['search:星河:1', 'search:星河:2', 'search:山海:1', 'search:星河:1']);
  });

  testWidgets('请求中连续点击和切换视图只发一次，销毁后完成不会刷新页面', (tester) async {
    final pending = Completer<ComicListPage>();
    final source = _PagedSource((_, page) {
      if (page == 1) return _page(2, <String>['第一部']);
      return pending.future;
    });
    await _open(tester, <FakeSource>[source]);
    await tester.tap(find.text('加载更多结果'));
    await tester.tap(find.text('加载更多结果'));
    await tester.pump();
    await tester.tap(find.text('全部源'));
    await tester.pump();
    expect(find.text('第一部'), findsOneWidget);
    expect(source.calls, <String>['search:星河:1', 'search:星河:2']);
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(_page(2, <String>['第二部']));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('同时最多向 $searchConcurrency 个源发请求，前面的结束后再发后面的', (tester) async {
    final pending = <String, Completer<ComicListPage>>{};
    final sources = <FakeSource>[
      for (var i = 0; i < 6; i++)
        _PagedSource((_, page) => (pending['s$i'] = Completer<ComicListPage>()).future, id: 's$i', name: '源$i'),
    ];
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
    }

    await tester.pumpWidget(_app(sources));
    await settle();
    await tester.tap(find.text('同名合并'));
    await settle();
    expect(pending, hasLength(searchConcurrency));

    pending.values.first.complete(_page(1, <String>['星河甲']));
    await settle();
    expect(pending, hasLength(searchConcurrency + 1));

    for (var round = 0; round < 3; round++) {
      for (final request in pending.values) {
        if (!request.isCompleted) request.complete(_page(1, const <String>[]));
      }
      await settle();
    }
    expect(pending.keys, unorderedEquals(<String>[for (var i = 0; i < 6; i++) 's$i']));
    expect(find.text('星河甲'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('等待源声明期间销毁页面，不再发起搜索', (tester) async {
    final source = _WaitingSource();
    await tester.pumpWidget(_app(<FakeSource>[source]));
    await tester.pump();
    expect(source.calls, <String>['spec']);
    await tester.pumpWidget(const SizedBox.shrink());
    source.ready.complete();
    await tester.pump();
    expect(source.calls, <String>['spec']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('合并翻页不重复请求各小说站的单页书目', (tester) async {
    final feeds = <BookFeed>[];
    final source = _PagedSource((_, page) => _page(2, <String>['漫画第$page页']));
    await _open(tester, <FakeSource>[source], feeds: feeds);
    // 书旗拒绝自动请求，不参与检索。
    expect(searchableFeeds, isNot(contains(BookFeed.shuqi)));
    await _tap(tester, '同时检索 ${searchableFeeds.length} 个小说站的公开书目');
    expect(find.text('星河小说'), findsOneWidget);
    await _tap(tester, '加载更多结果');
    expect(find.text('星河小说'), findsOneWidget);
    expect(feeds, unorderedEquals(searchableFeeds));
  });
}
