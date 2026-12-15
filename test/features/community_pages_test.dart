import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/media/bangumi_cache.dart';
import 'package:hako/features/media/community_pages.dart';
import 'package:hako/source/engine/source_runtime.dart';
import 'package:hako/source/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_source.dart';

typedef _Data = Map<String, dynamic>;

class _Source extends FakeSource {
  final responses = <String, _Data>{};

  @override
  Future<Object?> call(String path, List<Object?> args, {Duration? timeout}) async {
    final request = '$path:${args.join(":")}';
    calls.add(request);
    return responses[request] ?? (throw const SourceException('暂时断网', kind: 'network'));
  }
}

class _Cache extends BangumiCache {
  _Cache() : super(Directory.systemTemp);

  final saved = <String, _Data>{};
  final keys = <String>[];

  @override
  Future<_Data?> peek(String key) async {
    final data = saved[key];
    if (data == null) return null;
    return <String, dynamic>{...data, 'cachedAt': '2026-10-01T09:30:00'};
  }

  @override
  Future<_Data> fetch(String key, Future<_Data> Function() load) async {
    keys.add(key);
    try {
      final result = await load();
      saved[key] = result;
      return result;
    } on SourceException catch (error) {
      // 让实际缓存判断是否可以离线回退，读写数据仍留在内存。
      return super.fetch(key, () async => throw error);
    }
  }
}

Future<List<MethodCall>> _open(WidgetTester tester, Widget home, _Source source, _Cache cache) async {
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
      overrides: <Override>[
        bangumiCacheProvider.overrideWithValue(cache),
        mangaSourceProvider.overrideWith((ref, id) async => source),
      ],
      child: MaterialApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> _refresh(WidgetTester tester) async {
  await tester.drag(find.byType(ListView), const Offset(0, 360));
  await tester.pumpAndSettle();
}

void _expectWeb(MethodCall call, String url) {
  expect(call.method, 'openMedia');
  expect(call.arguments, <String, String>{'url': url, 'mode': 'community'});
}

_Data _list(String title, {String id = '81'}) => <String, dynamic>{
  'total': 21,
  'data': <_Data>[
    <String, dynamic>{'id': id, 'title': title, 'user': '作者', 'updatedAt': 1700000000, 'replyCount': 2},
  ],
};

_Data _detail(String content, {List<_Data> replies = const <_Data>[]}) => <String, dynamic>{
  'id': '81',
  'title': '详情标题',
  'user': '作者',
  'createdAt': 1700000000,
  'content': content,
  'replies': replies,
};

void main() {
  for (final review in <bool>[true, false]) {
    final list = review ? 'reviews' : 'topics';
    final detail = review ? 'review' : 'topic';
    final label = review ? '长评' : '讨论';
    final webList = review ? 'subject/42/reviews' : 'subject/42/board';
    final webDetail = review ? 'blog/81' : 'subject/topic/81';

    testWidgets('$label列表离线显示日期，翻页失败可看网页或重试，刷新替换旧页', (tester) async {
      final source = _Source();
      final cache = _Cache();
      cache.saved['$list:42:1'] = _list('缓存标题');
      final calls = await _open(
        tester,
        review ? const ReviewListPage(id: '42', title: '作品') : const TopicListPage(id: '42', title: '作品'),
        source,
        cache,
      );
      expect(find.text('缓存标题'), findsOneWidget);
      expect(find.textContaining('缓存于 2026-10-01 09:30'), findsOneWidget);
      await _tap(tester, '加载更多$label');
      expect(find.text('缓存标题'), findsOneWidget);
      await _tap(tester, '在应用内查看网页');
      _expectWeb(calls.single, 'https://bgm.tv/$webList');

      final next = _list('新一页', id: '82');
      (next['data'] as List).insert(0, <String, dynamic>{'id': '81', 'title': '重叠记录'});
      source.responses['community.$list:42:2'] = next;
      await _tap(tester, '重试');
      expect(cache.keys, <String>['$list:42:1', '$list:42:2', '$list:42:2']);
      expect(find.text('重叠记录'), findsNothing);
      expect(find.text('缓存标题'), findsOneWidget);
      expect(find.text('新一页'), findsOneWidget);
      expect(find.text('已显示全部$label'), findsOneWidget);
      source.responses['community.$list:42:1'] = _list('最新标题');
      await _refresh(tester);
      expect(source.calls.last, 'community.$list:42:1');
      expect(find.text('最新标题'), findsOneWidget);
      expect(find.text('新一页'), findsNothing);
      expect(find.textContaining('缓存于'), findsNothing);
    });

    testWidgets('$label详情支持网页回退、离线回复、链接、下拉刷新和本地分页', (tester) async {
      final source = _Source();
      final cache = _Cache();
      final calls = await _open(
        tester,
        review ? const ReviewPage(id: '81') : const TopicPage(id: '81'),
        source,
        cache,
      );
      await _tap(tester, '在应用内查看网页');
      _expectWeb(calls.single, 'https://bgm.tv/$webDetail');

      cache.saved['$detail:81'] = _detail(
        '[url=www.example.com/a]原文[/url]',
        replies: <_Data>[
          <String, dynamic>{'id': '1', 'user': '甲', 'content': '[img]img.example.com/b[/img]', 'state': 0},
          <String, dynamic>{'id': '2', 'user': '乙', 'content': '撤回前', 'state': 2, 'nested': true},
        ],
      );
      await _tap(tester, '重试');
      expect(cache.keys, <String>['$detail:81', '$detail:81']);
      expect(find.textContaining('缓存于 2026-10-01 09:30'), findsOneWidget);
      expect(find.text('该回复已删除'), findsOneWidget);
      expect(find.text('撤回前'), findsNothing);
      final parent = tester.getTopLeft(find.text('甲'));
      final child = tester.getTopLeft(find.text('乙'));
      expect(child.dx - parent.dx, 24);
      await _tap(tester, '原文');
      _expectWeb(calls.last, 'https://www.example.com/a');
      await _tap(tester, '[图片]');
      _expectWeb(calls.last, 'https://img.example.com/b');

      source.responses['community.$detail:81'] = _detail(
        '[quote]更新的正文[/quote][url=http://example.com]不可点击[/url]',
        replies: <_Data>[
          for (var i = 1; i <= 21; i++)
            <String, dynamic>{'id': '$i', 'user': '读者', 'content': '回复$i', 'state': 0},
        ],
      );
      await _refresh(tester);
      expect(find.text('更新的正文'), findsOneWidget);
      expect(find.textContaining('缓存于'), findsNothing);
      await _tap(tester, '不可点击');
      expect(calls, hasLength(3));
      await tester.scrollUntilVisible(find.text('加载更多回复'), 300);
      await tester.pumpAndSettle();
      await _tap(tester, '加载更多回复');
      await tester.scrollUntilVisible(find.text('回复21'), 200);
      await tester.pumpAndSettle();
      expect(find.text('回复21'), findsOneWidget);
      expect(cache.keys, List<String>.filled(3, '$detail:81'));
    });

    testWidgets('详情页的$label预览进入原生列表，再进入详情，全程不打开网页', (tester) async {
      final source = _Source();
      source.responses['community.$list:42:1'] = _list('第一篇');
      source.responses['community.$detail:81'] = _detail('[b]主楼[/b]');
      final calls = await _open(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: CommunityPreview(id: '42', title: '作品', reviews: review),
          ),
        ),
        source,
        _Cache(),
      );
      expect(find.text('第一篇'), findsOneWidget);
      await _tap(tester, '查看全部 21 条$label');
      expect(find.byType(review ? ReviewListPage : TopicListPage), findsOneWidget);
      await _tap(tester, '第一篇');
      expect(find.byType(review ? ReviewPage : TopicPage), findsOneWidget);
      expect(find.text('主楼'), findsOneWidget);
      expect(find.text('暂无回复'), findsOneWidget);
      expect(source.calls, <String>['community.$list:42:1', 'community.$list:42:1', 'community.$detail:81']);
      expect(calls, isEmpty);
    });

    testWidgets('详情页的$label预览直接点开一篇', (tester) async {
      final source = _Source();
      source.responses['community.$list:42:1'] = _list('第一篇');
      source.responses['community.$detail:81'] = _detail('[b]主楼[/b]');
      await _open(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: CommunityPreview(id: '42', title: '作品', reviews: review),
          ),
        ),
        source,
        _Cache(),
      );
      await _tap(tester, '第一篇');
      expect(find.byType(review ? ReviewPage : TopicPage), findsOneWidget);
      expect(source.calls, <String>['community.$list:42:1', 'community.$detail:81']);
    });
  }
}
