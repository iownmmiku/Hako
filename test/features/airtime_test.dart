import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/core/platform/system_bridge.dart';
import 'package:hako/features/media/airtime.dart';
import 'package:hako/features/media/hub.dart';
import 'package:hako/features/media/media_data.dart';
import 'package:hako/source/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/harness.dart';

// 界面按手机时区显示，测试用本地时间构造数据，在任何时区都能跑。
String _iso(DateTime local) => local.toUtc().toIso8601String();

Map<String, dynamic> _item(
  String id,
  DateTime begin, {
  String title = 'ほしの旅',
  String? zh = '星之旅',
  String period = 'P7D',
  String end = '',
  Map<String, DateTime> sites = const <String, DateTime>{},
}) => <String, dynamic>{
  'title': title,
  'titleTranslate': <String, dynamic>{
    if (zh != null) 'zh-Hans': <String>[zh],
  },
  'officialSite': 'https://example.com/',
  'begin': _iso(begin),
  'broadcast': 'R/${_iso(begin)}/$period',
  'end': end,
  'sites': <Object>[
    <String, String>{'site': 'bangumi', 'id': id},
    <String, String>{'site': 'tmdb', 'id': 'tv/1'},
    for (final entry in sites.entries)
      <String, String>{
        'site': entry.key,
        'id': '9',
        'begin': _iso(entry.value),
        'broadcast': 'R/${_iso(entry.value)}/P7D',
      },
  ],
};

AirTable _table(List<Map<String, dynamic>> items, DateTime now) =>
    AirTable.fromJson(trimBangumiData(<String, dynamic>{'items': items}, '0.3.1', now));

/// 数据库读写需要真实的异步，交替推进真实时间和界面，直到 [finder] 出现。
Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-12-06 是周日。
  final first = DateTime(2026, 12, 6, 23);
  final now = DateTime(2026, 12, 19, 12);

  group('播出规律', () {
    test('推算下一次和播过几次', () {
      final slot = AirSlot(first, const Duration(days: 7));
      expect(slot.after(DateTime(2026, 12)), first);
      expect(slot.after(first), DateTime(2026, 12, 13, 23));
      expect(slot.after(now), DateTime(2026, 12, 20, 23));
      expect(slot.countAt(DateTime(2026, 12)), 0);
      expect(slot.countAt(first), 1);
      expect(slot.countAt(now), 2);
      final once = AirSlot(first, Duration.zero);
      expect(once.after(now), isNull);
      expect(once.countAt(now), 1);
    });

    test('只认按天和按周的周期，写坏的数据不会报错', () {
      const begin = '2026-12-06T15:00:00.000Z';
      expect(AirSlot.parse(begin, 'R/$begin/P7D')!.period, const Duration(days: 7));
      expect(AirSlot.parse(begin, 'R/$begin/P1W')!.period, const Duration(days: 7));
      for (final broadcast in <Object?>['R/$begin/P0D', 'R/$begin/P1M', 'R/坏的/P7D', '', null, 3]) {
        expect(AirSlot.parse(begin, broadcast)!.period, Duration.zero, reason: '$broadcast');
      }
      expect(AirSlot.parse('', ''), isNull);
      expect(AirSlot.parse(null, null), isNull);
    });
  });

  group('放送数据', () {
    test('整理时只留在播和刚播完的，去掉用不到的字段', () {
      final trimmed = trimBangumiData(<String, dynamic>{
        'items': <Object>[
          _item('1', first, sites: <String, DateTime>{'gamer': first}),
          _item('2', DateTime(2026, 7, 5), end: _iso(DateTime(2026, 9, 20))),
          _item('3', DateTime(2026, 10, 5), end: _iso(DateTime(2026, 12, 10))),
          _item('4', DateTime(2020), period: 'P0D'),
        ],
      }, '0.3.1', now);
      final items = (trimmed['items'] as List).cast<Map<String, dynamic>>();
      expect(items.map((i) => ((i['sites'] as List).first as Map)['id']), <String>['1', '3']);
      expect(items.first.containsKey('officialSite'), isFalse);
      expect((items.first['sites'] as List).map((s) => (s as Map)['site']), <String>['bangumi', 'gamer']);
      // 整理结果要能原样存成 JSON 再读回来。
      final table = AirTable.fromJson(jsonDecode(jsonEncode(trimmed)) as Map<String, dynamic>);
      expect(table.items.keys, <String>['1', '3']);
      expect(table.items['1']!.title, '星之旅');
      expect(table.items['1']!.platform, '动画疯');
    });

    test('完结后不再推算；没写完结日期的最多推算一百天', () {
      final table = _table(<Map<String, dynamic>>[
        _item('1', first, end: _iso(DateTime(2026, 12, 20, 23))),
        _item('2', first),
      ], now);
      expect(table.items['1']!.nextAfter(now), DateTime(2026, 12, 20, 23).toUtc());
      expect(table.items['1']!.nextAfter(DateTime(2026, 12, 21)), isNull);
      expect(table.items['2']!.nextAfter(now.add(const Duration(days: 90))), isNotNull);
      expect(table.items['2']!.nextAfter(now.add(const Duration(days: 100))), isNull);
    });

    test('集数按次数推算，长篇不给', () {
      final table = _table(<Map<String, dynamic>>[_item('1', first), _item('2', DateTime(1999, 10, 20))], now);
      expect(table.items['1']!.episodeAt(DateTime(2026, 12, 20, 23)), 3);
      expect(table.items['2']!.episodeAt(now), isNull);
    });

    test('自带的数据能读，而且有在播的番', () async {
      final raw = gzip.decode(await File('assets/media/anime_air.json.gz').readAsBytes());
      final table = AirTable.fromJson(jsonDecode(utf8.decode(raw)) as Map<String, dynamic>);
      expect(table.items.length, greaterThan(50));
      expect(table.items.values.where((i) => i.nextAfter(table.asOf) != null).length, greaterThan(50));
      expect(table.items.values.where((i) => i.online != null), isNotEmpty);
    });
  });

  group('联网更新', () {
    final data = utf8.encode(jsonEncode(<String, Object>{
      'items': <Object>[_item('1', first)],
    }));
    Uint8List version(String value) => utf8.encode('{"version":"$value"}');

    test('没有新版本时不下载数据', () async {
      final urls = <String>[];
      final fresh = await fetchAirData((url) async {
        urls.add(url.host);
        return version('0.3.1');
      }, have: '0.3.1', now: now);
      expect(fresh, isNull);
      expect(urls, <String>['registry.npmmirror.com']);
    });

    test('有新版本时下载；第一个地址失败就换下一个，压缩包也能读', () async {
      final tar = Archive()..addFile(ArchiveFile('package/dist/data.json', data.length, data));
      final packed = Uint8List.fromList(GZipEncoder().encode(TarEncoder().encode(tar))!);
      final urls = <String>[];
      final fresh = await fetchAirData((url) async {
        urls.add(url.toString());
        if (url.path.endsWith('/latest') || url.host == 'cdn.jsdelivr.net') throw const SocketException('连不上');
        return url.path.endsWith('.tgz') ? packed : version('0.3.2');
      }, have: '0.3.1', now: now);
      expect(AirTable.fromJson(fresh!).items.keys, <String>['1']);
      expect(fresh['version'], '0.3.2');
      expect(urls, hasLength(4));
    });

    test('两个地址都不行就报第一个错误；版本号不对的不拿去拼网址', () async {
      await expectLater(
        fetchAirData((url) async => throw SocketException(url.host), have: '0.3.1', now: now),
        throwsA(isA<SocketException>().having((e) => e.message, 'message', 'registry.npmmirror.com')),
      );
      await expectLater(
        fetchAirData((url) async => version('../../evil'), have: '0.3.1', now: now),
        throwsFormatException,
      );
    });

    test('更新后存盘，下次启动直接用；三天内不重复联网', () async {
      final h = await Harness.create();
      addTearDown(h.dispose);
      var requests = 0;
      ProviderContainer open() {
        final c = ProviderContainer(
          overrides: [
            appPathsProvider.overrideWithValue(h.paths),
            loggerProvider.overrideWithValue(h.log),
            downloadBytesProvider.overrideWithValue((url) async {
              requests++;
              return url.path.endsWith('data.json') ? data : version('99.0.0');
            }),
          ],
        );
        addTearDown(c.dispose);
        return c;
      }

      final a = open();
      await a.read(airtimeProvider.notifier).refresh(force: true);
      expect((await a.read(airtimeProvider.future)).version, '99.0.0');
      expect(requests, 2);

      final b = open();
      expect((await b.read(airtimeProvider.future)).items.keys, <String>['1']);
      await b.read(airtimeProvider.notifier).refresh();
      expect(requests, 2);

      // 存的文件坏了就退回自带的那份。
      await File('${h.paths.support.path}/airtime.json').writeAsString('{坏的');
      expect((await open().read(airtimeProvider.future)).items.length, greaterThan(50));
    });
  });

  group('显示', () {
    final table = _table(<Map<String, dynamic>>[
      _item('1', first, sites: <String, DateTime>{'gamer': first.add(const Duration(minutes: 30))}),
      _item('2', first.subtract(const Duration(hours: 2)), zh: null),
      _item('3', first, sites: <String, DateTime>{'bilibili': first.add(const Duration(days: 2))}),
    ], now);

    test('当天的番按时间排，写明首播、平台和是否播过', () {
      final sunday = airingsOn(table, DateTime(2026, 12, 13));
      expect(sunday.map((row) => row.$1.id), <String>['2', '1', '3']);
      expect(airingLabel(sunday[0].$1, sunday[0].$2, now), '21:00 首播 · 已播出');
      expect(airingLabel(sunday[1].$1, sunday[1].$2, DateTime(2026, 12, 13)), '23:00 首播 · 动画疯 23:30');
      expect(airingLabel(sunday[2].$1, sunday[2].$2, DateTime(2026, 12, 13)), '23:00 首播');
      expect(airingsOn(table, DateTime(2026, 12, 14)), isEmpty);
      expect(table.items['2']!.title, 'ほしの旅');
    });

    test('书架副标题和“新”标记', () {
      expect(followNote(table.items['1'], 2, now), '第2集·周日 23:00');
      expect(followNote(table.items['1'], null, now), '未看·周日 23:00');
      // 大陆平台有准点上线时按平台算。
      expect(followNote(table.items['3'], 2, now), '第2集·周二 23:00');
      expect(followNote(table.items['1'], 2, DateTime(2026, 11)), '第2集·12月6日');
      expect(followNote(null, 2, now), '看到第 2 集');
      expect(followNote(null, null, now), '还没开始看');

      int at(DateTime time) => time.millisecondsSinceEpoch;
      expect(hasNewEpisode(table.items['1'], at(DateTime(2026, 12, 13, 12)), now), isTrue);
      expect(hasNewEpisode(table.items['1'], at(DateTime(2026, 12, 14)), now), isFalse);
      expect(hasNewEpisode(table.items['1'], null, now), isFalse);
      expect(hasNewEpisode(null, at(now), now), isFalse);
    });

    test('播出规律的写法', () {
      expect(airRule(AirSlot(first, const Duration(days: 7)), first), '每周日 23:00');
      expect(airRule(AirSlot(first, const Duration(days: 1)), first), '每天 23:00');
      expect(airRule(AirSlot(first, Duration.zero), first), '12 月 6 日 23:00');
    });
  });

  group('提醒', () {
    final table = _table(<Map<String, dynamic>>[
      _item('1', first),
      _item('2', first),
      _item('3', first, sites: <String, DateTime>{'bilibili': first.add(const Duration(days: 2))}),
    ], now);
    final watch = <Map<String, dynamic>>[
      <String, dynamic>{'id': '1', 'title': '星之旅', 'follow': true, 'time': 1},
      <String, dynamic>{'id': '2', 'title': '没在追', 'follow': false, 'time': 1},
      <String, dynamic>{'id': '3', 'title': '晚两天', 'follow': true, 'time': 1},
      <String, dynamic>{'id': '4', 'title': '没有时刻', 'follow': true, 'time': 1},
    ];

    test('只排追着的番，从下一集开始，按时间排好', () {
      final plan = planReminders(watch, table, now);
      expect(plan.map((r) => r.id).toSet(), <String>{'1', '3'});
      expect(plan.first.title, '《星之旅》播出新一集');
      expect(plan.first.text, '预计第 3 集 · 23:00 首播');
      expect(plan.first.at, DateTime(2026, 12, 20, 23).toUtc());
      expect(plan[1].text, '预计第 3 集 · 哔哩哔哩 23:00 上线');
      expect(plan.length, 18, reason: '两部番，两个月内每周一集');
      expect(plan.every((r) => r.at.isAfter(now)), isTrue);
    });

    test('开关打开时交给系统定时，关掉时全部取消', () async {
      final h = await Harness.create();
      addTearDown(h.dispose);
      const channel = MethodChannel('hako/system');
      final sent = <List<Object?>>[];
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'setReminders') sent.add((call.arguments as Map)['items'] as List<Object?>);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final live = _table(<Map<String, dynamic>>[
        _item('1', DateTime.now().subtract(const Duration(days: 3))),
      ], DateTime.now());
      final c = ProviderContainer(
        overrides: [
          settingsStoreProvider.overrideWithValue(h.settings),
          airtimeProvider.overrideWith(() => _FixedAirtimes(live)),
          watchListProvider.overrideWith((ref) async => watch),
        ],
      );
      addTearDown(c.dispose);
      c.listen(reminderSyncProvider, (_, _) {});
      await c.read(reminderSyncProvider.future);
      expect(sent.single, isEmpty);

      await c.read(settingsProvider.notifier).update((s) => s.copyWith(animeReminder: true));
      await waitFor(() => sent.length > 1);
      final item = sent.last.first! as Map;
      expect(item['id'], '1');
      expect(item['name'], '星之旅');
      expect(item['at'], greaterThan(DateTime.now().millisecondsSinceEpoch));

      await c.read(settingsProvider.notifier).update((s) => s.copyWith(animeReminder: false));
      await waitFor(() => sent.length > 2);
      expect(sent.last, isEmpty);
    });

    testWidgets('从提醒点进来时打开对应的番剧', (tester) async {
      final h = (await tester.runAsync(Harness.create))!;
      addTearDown(() => tester.runAsync(h.dispose));
      const channel = MethodChannel('hako/system');
      var pending = <String, String>{'id': '42', 'title': '星之旅'};
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'takeOpenSubject' || pending.isEmpty) return null;
        final value = pending;
        pending = <String, String>{};
        return value;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      final opened = <(String, String)>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsStoreProvider.overrideWithValue(h.settings),
            loggerProvider.overrideWithValue(h.log),
            appDbProvider.overrideWithValue(h.db),
          ],
          child: MaterialApp(
            home: WatchEventsListener(
              onOpenSubject: (id, title) => opened.add((id, title)),
              child: const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(opened, <(String, String)>[('42', '星之旅')]);
    });
  });

  testWidgets('连不上 Bangumi 时，每日放送仍按播出时刻列出番剧', (tester) async {
    final h = (await tester.runAsync(Harness.create))!;
    addTearDown(() => tester.runAsync(h.dispose));
    final today = DateTime.now();
    final live = _table(<Map<String, dynamic>>[
      _item('999001', DateTime(today.year, today.month, today.day, 0, 1), zh: '零点动画'),
      _item('999002', DateTime(today.year, today.month, today.day, 23, 59), zh: '深夜动画'),
    ], today);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDbProvider.overrideWithValue(h.db),
          settingsStoreProvider.overrideWithValue(h.settings),
          loggerProvider.overrideWithValue(h.log),
          appPathsProvider.overrideWithValue(h.paths),
          airtimeProvider.overrideWith(() => _FixedAirtimes(live)),
          animeIndexProvider.overrideWith((ref) async => const <String, Anime>{}),
          scheduleProvider.overrideWith((ref) async => throw const SocketException('连不上')),
        ],
        child: const MaterialApp(
          home: Scaffold(body: CalendarPanel(query: '', daily: true)),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('深夜动画'));
    await _pumpUntil(tester, find.text('连不上 Bangumi，只列出有播出时刻的番剧'));
    expect(find.text('零点动画'), findsOneWidget);
    expect(find.textContaining('00:01 首播'), findsOneWidget);
    expect(find.text('23:59 首播'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('零点动画')).dy,
      lessThan(tester.getTopLeft(find.text('深夜动画')).dy),
    );
    await tester.pumpWidget(const SizedBox());
  });

  test('旧版原生通道没有提醒相关的方法时不报错', () async {
    const bridge = SystemBridge();
    await bridge.setReminders(const <AirReminder>[]);
    expect(await bridge.takeOpenSubject(), isNull);
    expect(await bridge.notificationsAllowed(), isFalse);
    expect(await bridge.requestNotifications(), isFalse);
  });
}

class _FixedAirtimes extends AirtimeNotifier {
  _FixedAirtimes(this.table);

  final AirTable table;

  @override
  Future<AirTable> build() async => table;

  @override
  Future<void> refresh({bool force = false}) async {}
}
