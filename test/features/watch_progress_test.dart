import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/features/media/hub.dart';
import 'package:hako/features/media/media_data.dart';
import 'package:hako/features/tracking/tracking_service.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_source.dart';
import '../support/harness.dart';

const _channel = MethodChannel('hako/system');

List<Override> _overrides(Harness h, FakeSource tracker, {bool failSync = false}) => <Override>[
  appDbProvider.overrideWithValue(h.db),
  settingsStoreProvider.overrideWithValue(h.settings),
  loggerProvider.overrideWithValue(h.log),
  trackingServiceProvider.overrideWithValue(
    TrackingService(
      tracks: h.tracks,
      library: h.library,
      settings: h.settings,
      log: h.log,
      openSource: (_) async => failSync ? throw StateError('网络不可用') : tracker,
    ),
  ),
];

FakeSource _tracker() => FakeSource(id: 'bangumi', capabilities: const <String>['tracking']);

Future<Map<String, dynamic>?> _watch(Harness h, String id) async {
  final value = await h.db.sourceKvDao.read('_media', 'watch:$id');
  return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
}

/// 数据库读写需要真实的异步，交替推进真实时间和界面，直到 [finder] 出现。
Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

/// 让排队中的数据库操作跑完，界面不再变化。
Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(Harness, FakeSource, WidgetRef)> host(WidgetTester tester, {bool failSync = false}) async {
    final h = (await tester.runAsync(Harness.create))!;
    final tracker = _tracker();
    late WidgetRef captured;
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(h, tracker, failSync: failSync),
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              captured = ref;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    return (h, tracker, captured);
  }

  Future<void> close(WidgetTester tester, Harness h) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(h.dispose);
  }

  group('recordEpisode', () {
    testWidgets('自动记录只增不减并设为追番，满足条件时推送到 Bangumi', (tester) async {
      final (h, tracker, ref) = await host(tester);
      await tester.runAsync(() async {
        await h.tracks.bind(comicKey: 'bangumi/42', trackerId: 'bangumi', remoteId: '42', remoteTitle: '测试番', progress: 2);
        final first = await recordEpisode(ref, '42', '测试番', 5, time: 1000);
        expect(first, (progress: 5, syncFailed: false));
        final saved = await _watch(h, '42');
        expect(saved?['progress'], 5);
        expect(saved?['follow'], isTrue);
        expect(saved?['title'], '测试番');
        expect(saved?['time'], 1000);
        // 原来是「未收藏」，首次推送时改为「在看」。
        expect(tracker.calls, <String>['trackPush:42:3:5:0']);

        final older = await recordEpisode(ref, '42', '测试番', 3);
        expect(older, (progress: 5, syncFailed: false));
        expect((await _watch(h, '42'))?['progress'], 5);
        expect(tracker.calls, hasLength(1));
      });
      await close(tester, h);
    });

    testWidgets('手动标记可以把进度设小，且不会往回推送', (tester) async {
      final (h, tracker, ref) = await host(tester);
      await tester.runAsync(() async {
        await h.tracks.bind(comicKey: 'bangumi/42', trackerId: 'bangumi', remoteId: '42', remoteTitle: '测试番', progress: 6, status: 3);
        await recordEpisode(ref, '42', '测试番', 8);
        expect(tracker.calls, <String>['trackPush:42:3:8:0']);
        final manual = await recordEpisode(ref, '42', '测试番', 2, manual: true);
        expect(manual, (progress: 2, syncFailed: false));
        expect((await _watch(h, '42'))?['progress'], 2);
        expect(tracker.calls, hasLength(1));
      });
      await close(tester, h);
    });

    testWidgets('全局开关、条目开关关闭或没有绑定时只保存本地', (tester) async {
      final (h, tracker, ref) = await host(tester);
      await tester.runAsync(() async {
        await recordEpisode(ref, '7', '没绑定', 1);
        expect((await _watch(h, '7'))?['progress'], 1);

        final track = await h.tracks.bind(
          comicKey: 'bangumi/42',
          trackerId: 'bangumi',
          remoteId: '42',
          remoteTitle: '测试番',
          progress: 1,
        );
        await h.settings.update((s) => s.copyWith(autoSyncTracking: false));
        await recordEpisode(ref, '42', '测试番', 3);
        await h.settings.update((s) => s.copyWith(autoSyncTracking: true));
        await h.tracks.updateState(track.id, autoSync: false);
        await recordEpisode(ref, '42', '测试番', 4);
        expect((await _watch(h, '42'))?['progress'], 4);
        expect(tracker.calls, isEmpty);
      });
      await close(tester, h);
    });

    testWidgets('同步失败时本地已保存，并返回失败', (tester) async {
      final (h, _, ref) = await host(tester, failSync: true);
      await tester.runAsync(() async {
        await h.tracks.bind(comicKey: 'bangumi/42', trackerId: 'bangumi', remoteId: '42', remoteTitle: '测试番');
        final result = await recordEpisode(ref, '42', '测试番', 1);
        expect(result, (progress: 1, syncFailed: true));
        expect((await _watch(h, '42'))?['progress'], 1);
      });
      await close(tester, h);
    });
  });

  testWidgets('本地写入失败不确认事件，重试落库后才确认同一集和时间', (tester) async {
    final (h, _, ref) = await host(tester);
    final acknowledgements = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      if (call.method == 'ackWatchEvent') {
        acknowledgements.add(call.arguments);
        return null;
      }
      expect(call.method, 'pendingWatchEvents');
      return [
        {'subjectId': '42', 'title': '测试番', 'episode': 7, 'time': 1000},
      ];
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));
    await tester.runAsync(() async {
      await h.db.sourceKvDao.write('_media', 'watch:42', 'bad data');
      await expectLater(consumeWatchEvents(ref), throwsFormatException);
      expect(acknowledgements, isEmpty);
      await h.db.sourceKvDao.remove('_media', 'watch:42');
      await consumeWatchEvents(ref);
      expect((await _watch(h, '42'))?['progress'], 7);
      expect(acknowledgements, [
        {'subjectId': '42', 'episode': 7, 'time': 1000},
      ]);
    });
    await close(tester, h);
  });

  group('播放器分集记录', () {
    Future<Harness> listen(
      WidgetTester tester,
      List<List<Map<String, Object>>> batches, {
      bool failSync = false,
      Future<void> Function(Harness h)? seed,
    }) async {
      final h = (await tester.runAsync(Harness.create))!;
      if (seed != null) await tester.runAsync(() => seed(h));
      var call = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (message) async {
        if (message.method == 'ackWatchEvent') {
          final args = message.arguments as Map;
          expect(await _watch(h, args['subjectId'] as String), isNotNull);
          return null;
        }
        if (const <String>['takeOpenSubject', 'setReminders'].contains(message.method)) return null;
        expect(message.method, 'pendingWatchEvents');
        return call < batches.length ? batches[call++] : const <Object>[];
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(h, _tracker(), failSync: failSync),
          child: MaterialApp(
            builder: (context, child) => WatchEventsListener(child: child!),
            home: const Scaffold(body: Text('首页')),
          ),
        ),
      );
      return h;
    }

    Map<String, Object> event(String id, String title, int episode, int time) =>
        <String, Object>{'subjectId': id, 'title': title, 'episode': episode, 'time': time};

    testWidgets('启动时取走记录，同一部番合成一条提示', (tester) async {
      final h = await listen(tester, <List<Map<String, Object>>>[
        <Map<String, Object>>[event('42', '测试番', 3, 1), event('42', '测试番', 4, 2)],
      ]);
      await _pumpUntil(tester, find.text('已记录 测试番 看到第 4 集'));
      expect((await tester.runAsync(() => _watch(h, '42')))?['progress'], 4);
      await close(tester, h);
    });

    testWidgets('回到前台时再取一次，多部番剧合成一条提示', (tester) async {
      final h = await listen(tester, <List<Map<String, Object>>>[
        const <Map<String, Object>>[],
        <Map<String, Object>>[event('42', '测试番', 2, 1), event('9', '另一部', 7, 2)],
      ]);
      await _drain(tester);
      expect(find.byType(SnackBar), findsNothing);

      for (final state in <AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await _pumpUntil(tester, find.text('已记录 2 部番剧的观看进度'));
      expect((await tester.runAsync(() => _watch(h, '9')))?['progress'], 7);
      expect((await tester.runAsync(() => _watch(h, '42')))?['follow'], isTrue);
      await close(tester, h);
    });

    testWidgets('同步失败时提示里附上失败说明', (tester) async {
      final h = await listen(
        tester,
        <List<Map<String, Object>>>[
          <Map<String, Object>>[event('42', '测试番', 5, 1)],
        ],
        failSync: true,
        seed: (h) => h.tracks.bind(comicKey: 'bangumi/42', trackerId: 'bangumi', remoteId: '42', remoteTitle: '测试番'),
      );
      await _pumpUntil(tester, find.text('已记录 测试番 看到第 5 集\n本地已保存，Bangumi 同步失败'));
      await close(tester, h);
    });

    testWidgets('原生侧没有这个方法时静默跳过', (tester) async {
      final h = (await tester.runAsync(Harness.create))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(h, _tracker()),
          child: MaterialApp(
            builder: (context, child) => WatchEventsListener(child: child!),
            home: const Scaffold(body: Text('首页')),
          ),
        ),
      );
      await _drain(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('首页'), findsOneWidget);
      await close(tester, h);
    });
  });

  group('番剧条目的本地播放入口', () {
    Future<(Harness, List<MethodCall>)> open(WidgetTester tester, Future<void> Function(Harness h) seed) async {
      final h = (await tester.runAsync(Harness.create))!;
      await tester.runAsync(() => seed(h));
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(h, _tracker()),
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => showSites(context, ref, '测试番', anime: true, subjectId: '42'),
                  child: const Text('选择播放平台'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('选择播放平台'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('本地视频或直链播放'));
      await _pumpUntil(tester, find.text('从第几集开始'));
      await tester.pumpAndSettle();
      return (h, calls);
    }

    testWidgets('默认从本地进度的下一集开始，直链播放带上条目信息', (tester) async {
      final (h, calls) = await open(
        tester,
        (h) => h.db.sourceKvDao.write('_media', 'watch:42', jsonEncode(<String, Object>{'title': '测试番', 'progress': 4})),
      );
      expect(find.text('播放历史'), findsNothing);
      expect(find.widgetWithText(TextFormField, '5'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'https://example.org/ep5.mp4');
      await tester.pump();
      await tester.tap(find.text('播放'));
      await tester.pumpAndSettle();
      expect(calls.single.method, 'openMedia');
      expect(calls.single.arguments, <String, Object>{
        'url': 'https://example.org/ep5.mp4',
        'mode': 'video',
        'subjectId': '42',
        'subjectTitle': '测试番',
        'firstEpisode': 5,
      });
      await close(tester, h);
    });

    testWidgets('没有本地记录时取追踪进度，集数无效时不能播放', (tester) async {
      final (h, calls) = await open(
        tester,
        (h) => h.tracks.bind(comicKey: 'bangumi/42', trackerId: 'bangumi', remoteId: '42', remoteTitle: '测试番', progress: 7),
      );
      expect(find.widgetWithText(TextFormField, '8'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '0');
      await tester.pump();
      expect(find.text('请输入有效的正整数集数'), findsOneWidget);
      await tester.tap(find.text('本地视频'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);

      await tester.enterText(find.byType(TextField).first, '3');
      await tester.pump();
      await tester.tap(find.text('本地视频'));
      await tester.pumpAndSettle();
      expect(calls.single.arguments, <String, Object>{
        'url': '',
        'mode': 'video',
        'subjectId': '42',
        'subjectTitle': '测试番',
        'firstEpisode': 3,
      });
      await close(tester, h);
    });
  });
}
