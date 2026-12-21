import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/log/logger.dart';
import '../../source/loader/manifest.dart';
import '../../source/providers.dart';

// 番剧的播出时刻。Bangumi 只有星期几，几点播出取自 bangumi-data（CC BY 4.0）。
// 应用自带一份当季数据，联网后按需更新，所以连不上 Bangumi 时放送表也能用。

/// 一种播出规律：从 [first] 开始每隔 [period] 播一次；[period] 为零表示只播一次。
class AirSlot {
  const AirSlot(this.first, this.period);

  final DateTime first;
  final Duration period;

  /// 晚于 [time] 的第一次播出；只播一次而且已经播过时返回 null。
  DateTime? after(DateTime time) {
    if (first.isAfter(time)) return first;
    if (period == Duration.zero) return null;
    return first.add(period * (time.difference(first).inMicroseconds ~/ period.inMicroseconds + 1));
  }

  /// 到 [time] 为止播过几次。
  int countAt(DateTime time) {
    if (first.isAfter(time)) return 0;
    if (period == Duration.zero) return 1;
    return time.difference(first).inMicroseconds ~/ period.inMicroseconds + 1;
  }

  /// 解析 begin 和 broadcast（ISO 8601 重复区间，如 `R/2026-10-07T15:00:00.000Z/P7D`）。
  /// 只认按天和按周的周期，其他写法当作只播一次。
  static AirSlot? parse(Object? begin, Object? broadcast) {
    final parts = broadcast is String ? broadcast.split('/') : const <String>[];
    if (parts.length == 3 && parts.first == 'R') {
      final first = DateTime.tryParse(parts[1]);
      final match = RegExp(r'^P(\d{1,3})([DW])$').firstMatch(parts[2]);
      if (first != null && match != null) {
        final days = int.parse(match[1]!) * (match[2] == 'W' ? 7 : 1);
        return AirSlot(first.toUtc(), Duration(days: days));
      }
    }
    final first = begin is String ? DateTime.tryParse(begin) : null;
    return first == null ? null : AirSlot(first.toUtc(), Duration.zero);
  }
}

/// 一部番的播出信息。
class AirInfo {
  const AirInfo({required this.id, required this.title, required this.tv, this.until, this.platform, this.online});

  /// Bangumi 条目编号。
  final String id;
  final String title;

  /// 首播。日本动画是电视台，国产动画是国内平台。
  final AirSlot tv;

  /// 过了这个时间就不再推算。
  final DateTime? until;

  /// 有上线时刻的中文平台。
  final String? platform;
  final AirSlot? online;

  /// 提醒用的时间：大陆平台有准点上线时按平台算，其他按首播算。
  AirSlot get release => _mainland.containsValue(platform) ? online! : tv;

  DateTime? nextAfter(DateTime time, [AirSlot? slot]) {
    final next = (slot ?? tv).after(time);
    return next == null || (until != null && next.isAfter(until!)) ? null : next;
  }

  /// [start] 到 [end]（不含）之间的一次播出。
  DateTime? between(DateTime start, DateTime end, [AirSlot? slot]) {
    final next = nextAfter(start.subtract(const Duration(microseconds: 1)), slot);
    return next != null && next.isBefore(end) ? next : null;
  }

  /// [time] 之后到 [now] 为止有没有播出过新的一集。
  bool airedSince(DateTime time, DateTime now) {
    final next = nextAfter(time, release);
    return next != null && !next.isAfter(now);
  }

  /// 按播出次数推算 [time] 这次是第几集。首播连播、停播都会让结果有出入，
  /// 长篇差得更多，超过 26 集就不给了。
  int? episodeAt(DateTime time, [AirSlot? slot]) {
    final count = (slot ?? tv).countAt(time);
    return count < 1 || count > 26 || (slot ?? tv).period == Duration.zero ? null : count;
  }
}

const _mainland = <String, String>{
  'bilibili': '哔哩哔哩',
  'qq': '腾讯视频',
  'iqiyi': '爱奇艺',
  'youku': '优酷',
  'mgtv': '芒果 TV',
  'acfun': 'AcFun',
};
const _platforms = <String, String>{
  ..._mainland,
  'gamer': '动画疯',
  'ani_one': 'Ani-One',
  'muse_tw': '木棉花',
  'muse_hk': '木棉花',
  'viu': 'Viu',
};

/// 一份放送数据。[asOf] 是最近一次确认数据有效的时间。
class AirTable {
  AirTable({required this.version, required this.asOf, required this.items});

  static final AirTable empty = AirTable(
    version: '0.0.0',
    asOf: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    items: const <String, AirInfo>{},
  );

  final String version;
  final DateTime asOf;
  final Map<String, AirInfo> items;

  /// 没写完结日期的番，最多推算到数据确认之后这么久，免得一直显示早就播完的番。
  static const Duration horizon = Duration(days: 100);

  /// 读 [trimBangumiData] 整理过的数据。
  factory AirTable.fromJson(Map<String, dynamic> json) {
    final asOf = DateTime.tryParse('${json['asOf']}')?.toUtc() ?? empty.asOf;
    final limit = asOf.add(horizon);
    final items = <String, AirInfo>{};
    for (final row in json['items'] is List ? json['items'] as List : const <Object?>[]) {
      if (row is! Map) continue;
      final sites = <String, Map<Object?, Object?>>{
        for (final site in row['sites'] is List ? row['sites'] as List : const <Object?>[])
          if (site is Map) '${site['site']}': site,
      };
      final id = '${sites['bangumi']?['id']}';
      final tv = AirSlot.parse(row['begin'], row['broadcast']);
      if (int.tryParse(id) == null || tv == null) continue;
      final end = DateTime.tryParse('${row['end']}')?.toUtc().add(const Duration(days: 1));
      String? platform;
      AirSlot? online;
      for (final entry in _platforms.entries) {
        final site = sites[entry.key];
        online = site == null ? null : AirSlot.parse(site['begin'], site['broadcast']);
        if (online != null) {
          platform = entry.value;
          break;
        }
      }
      final names = row['titleTranslate'] is Map ? (row['titleTranslate'] as Map)['zh-Hans'] : null;
      items[id] = AirInfo(
        id: id,
        title: names is List && names.isNotEmpty ? '${names.first}' : '${row['title']}',
        tv: tv,
        until: end != null && end.isBefore(limit) ? end : limit,
        platform: platform,
        online: online,
      );
    }
    return AirTable(version: '${json['version']}', asOf: asOf, items: items);
  }
}

/// 从完整的 bangumi-data（约 8 MB）里挑出还在播和刚播完的番，只留用得到的字段。
Map<String, dynamic> trimBangumiData(Map<String, dynamic> data, String version, DateTime now) {
  bool live(Map<Object?, Object?> item) {
    final slot = AirSlot.parse(item['begin'], item['broadcast']);
    if (slot == null) return false;
    final end = DateTime.tryParse('${item['end']}');
    if (end != null) return end.isAfter(now.subtract(const Duration(days: 30)));
    return slot.period > Duration.zero || slot.first.isAfter(now.subtract(const Duration(days: 30)));
  }

  return <String, dynamic>{
    'version': version,
    'asOf': now.toUtc().toIso8601String(),
    'items': <Map<String, dynamic>>[
      for (final item in data['items'] as List)
        if (item is Map && live(item))
          <String, dynamic>{
            for (final key in const <String>['title', 'begin', 'broadcast', 'end']) key: item[key],
            'titleTranslate': <String, dynamic>{'zh-Hans': (item['titleTranslate'] as Map?)?['zh-Hans']},
            'sites': <Object?>[
              for (final site in item['sites'] as List? ?? const <Object?>[])
                if (site is Map && (site['site'] == 'bangumi' || _platforms.containsKey(site['site'])))
                  <String, dynamic>{
                    for (final key in const <String>['site', 'id', 'begin', 'broadcast']) key: ?site[key],
                  },
            ],
          },
    ],
  };
}

/// 放在顶层，免得闭包把网络客户端一起带进 isolate。
Future<Map<String, dynamic>> _parseInIsolate(
  Uint8List bytes, {
  required bool packed,
  required String version,
  required DateTime now,
}) => Isolate.run(() {
  var json = bytes;
  if (packed) {
    final files = TarDecoder().decodeBytes(GZipDecoder().decodeBytes(bytes));
    json = files.firstWhere((file) => file.name.endsWith('dist/data.json')).content as Uint8List;
  }
  final trimmed = trimBangumiData(jsonDecode(utf8.decode(json)) as Map<String, dynamic>, version, now);
  if ((trimmed['items'] as List).isEmpty) throw const FormatException('放送数据是空的');
  return trimmed;
});

typedef FetchBytes = Future<Uint8List> Function(Uri url);

/// 查 bangumi-data 的最新版本，比 [have] 新时下载并整理；没有更新时返回 null。
/// 版本和数据各有两个地址，国内都能直连，前一个失败时用后一个。
Future<Map<String, dynamic>?> fetchAirData(FetchBytes fetch, {required String have, required DateTime now}) async {
  Future<T> either<T>(List<(String, Future<T> Function(Uint8List))> attempts) async {
    Object? firstError;
    StackTrace? firstStack;
    for (final (url, read) in attempts) {
      try {
        return await read(await fetch(Uri.parse(url)).timeout(const Duration(seconds: 60)));
      } catch (error, stack) {
        firstError ??= error;
        firstStack ??= stack;
      }
    }
    Error.throwWithStackTrace(firstError!, firstStack!);
  }

  Future<String> version(Uint8List bytes) async {
    final value = (jsonDecode(utf8.decode(bytes)) as Map)['version'];
    if (value is! String || !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(value)) throw const FormatException('没有读到版本号');
    return value;
  }

  final latest = await either(<(String, Future<String> Function(Uint8List))>[
    ('https://registry.npmmirror.com/bangumi-data/latest', version),
    ('https://data.jsdelivr.com/v1/packages/npm/bangumi-data/resolved', version),
  ]);
  final current = Version.tryParse(have);
  if (current != null && !(Version.parse(latest) > current)) return null;

  Future<Map<String, dynamic>> parse(Uint8List bytes, {required bool packed}) =>
      _parseInIsolate(bytes, packed: packed, version: latest, now: now);
  return either(<(String, Future<Map<String, dynamic>> Function(Uint8List))>[
    ('https://cdn.jsdelivr.net/npm/bangumi-data@$latest/dist/data.json', (bytes) => parse(bytes, packed: false)),
    ('https://registry.npmmirror.com/bangumi-data/-/bangumi-data-$latest.tgz', (bytes) => parse(bytes, packed: true)),
  ]);
}

/// 当前的放送数据：自带的和下载过的取新的那份。
class AirtimeNotifier extends AsyncNotifier<AirTable> {
  static const Duration refreshEvery = Duration(days: 3);

  File get _file => File('${ref.read(appPathsProvider).support.path}/airtime.json');
  Map<String, dynamic>? _raw;
  Future<void>? _running;

  @override
  Future<AirTable> build() async {
    final log = ref.watch(loggerProvider);
    final bundled = await _read(log, '自带的放送数据', () async {
      final data = await rootBundle.load('assets/media/anime_air.json.gz');
      return utf8.decode(gzip.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)));
    });
    final file = _file;
    final saved = await file.exists() ? await _read(log, '下载的放送数据', file.readAsString) : null;
    final newer = saved != null && (bundled == null || !saved.$2.asOf.isBefore(bundled.$2.asOf)) ? saved : bundled;
    _raw = newer?.$1;
    return newer?.$2 ?? AirTable.empty;
  }

  static Future<(Map<String, dynamic>, AirTable)?> _read(
    Logger log,
    String name,
    Future<String> Function() load,
  ) async {
    try {
      final json = jsonDecode(await load()) as Map<String, dynamic>;
      return (json, AirTable.fromJson(json));
    } catch (error) {
      log.w('media', '$name读取失败', error);
      return null;
    }
  }

  /// 数据放了三天以上才联网；[force] 时马上查。失败只记日志，继续用手上的数据。
  Future<void> refresh({bool force = false}) => _running ??= _refresh(force).whenComplete(() => _running = null);

  Future<void> _refresh(bool force) async {
    final log = ref.read(loggerProvider);
    final fetch = ref.read(downloadBytesProvider);
    final table = await future;
    final now = DateTime.now();
    if (!force && now.difference(table.asOf).abs() < refreshEvery) return;
    try {
      final fresh = await fetchAirData(fetch, have: table.version, now: now);
      final old = _raw;
      if (!ref.mounted || (fresh == null && old == null)) return;
      // 已经是最新版时只更新确认时间。
      final raw = fresh ?? <String, dynamic>{...old!, 'asOf': now.toUtc().toIso8601String()};
      final next = AirTable.fromJson(raw);
      final file = _file;
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(raw), flush: true);
      await temp.rename(file.path);
      if (!ref.mounted) return;
      _raw = raw;
      state = AsyncData<AirTable>(next);
    } catch (error) {
      log.w('media', '更新放送数据失败', error);
    }
  }
}

final AsyncNotifierProvider<AirtimeNotifier, AirTable> airtimeProvider =
    AsyncNotifierProvider<AirtimeNotifier, AirTable>(AirtimeNotifier.new);

String weekdayLabel(DateTime local) => '周${'一二三四五六日'[local.weekday - 1]}';

String clockLabel(DateTime local) =>
    '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

/// 例如「每周日 23:00」「每天 18:30」「12 月 20 日 23:00」，[next] 是接下来的一次播出。
String airRule(AirSlot slot, DateTime next) {
  final local = next.toLocal();
  return switch (slot.period.inDays) {
    1 => '每天 ${clockLabel(local)}',
    7 => '每${weekdayLabel(local)} ${clockLabel(local)}',
    _ => '${local.month} 月 ${local.day} 日 ${clockLabel(local)}',
  };
}

/// [day]（本地零点）这一天播出的番，按时间排好。
List<(AirInfo, DateTime)> airingsOn(AirTable table, DateTime day) {
  final end = DateTime(day.year, day.month, day.day + 1);
  return <(AirInfo, DateTime)>[
    for (final info in table.items.values)
      if (info.between(day, end) case final at?) (info, at),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
}

/// 放送表里的一行说明，例如「23:00 首播 · 动画疯 23:30 · 已播出」。
String airingLabel(AirInfo info, DateTime at, DateTime now) {
  final online = info.online;
  // 平台通常晚几个小时，也可能晚几天，只在一天之内时写出来。
  final release = online == null
      ? null
      : info.between(at.subtract(const Duration(hours: 1)), at.add(const Duration(days: 1)), online);
  return <String>[
    '${clockLabel(at.toLocal())} 首播',
    if (release != null) '${info.platform} ${clockLabel(release.toLocal())}',
    if (!at.isAfter(now)) '已播出',
  ].join(' · ');
}

/// 书架上追着的番的副标题：看到哪、下一集什么时候出。封面下面只放得下十来个字，
/// 所以还在更新的写成「第3集·周日 23:00」。
String followNote(AirInfo? info, Object? progress, DateTime now) {
  final next = info?.nextAfter(now, info.release)?.toLocal();
  if (next == null) return progress == null ? '还没开始看' : '看到第 $progress 集';
  // 一周以外的写日期，免得看成这周的。
  final near = next.difference(now) <= const Duration(days: 7);
  return '${progress == null ? '未看' : '第$progress集'}·'
      '${near ? '${weekdayLabel(next)} ${clockLabel(next)}' : '${next.month}月${next.day}日'}';
}

/// 上次看过（或开始追）之后有没有播出新的一集。[time] 是观看记录里的毫秒时间。
bool hasNewEpisode(AirInfo? info, Object? time, DateTime now) =>
    info != null && time is int && info.airedSince(DateTime.fromMillisecondsSinceEpoch(time), now);

/// 一条要在系统里定时的提醒。
typedef AirReminder = ({String id, String name, String title, String text, DateTime at});

/// 给追着的番排出接下来两个月的提醒。到点由系统弹出，不需要联网；
/// 每次打开应用、改动追番或更新放送数据后重排。
List<AirReminder> planReminders(List<Map<String, dynamic>> watch, AirTable table, DateTime now) {
  final limit = now.add(const Duration(days: 60));
  final result = <AirReminder>[];
  for (final row in watch) {
    final info = row['follow'] == true ? table.items[row['id']] : null;
    if (info == null) continue;
    final slot = info.release;
    var at = info.nextAfter(now, slot);
    for (var i = 0; i < 10 && at != null && at.isBefore(limit); i++) {
      final episode = info.episodeAt(at, slot);
      result.add((
        id: info.id,
        name: '${row['title']}',
        title: '《${row['title']}》播出新一集',
        text: <String>[
          if (episode != null) '预计第 $episode 集',
          if (identical(slot, info.online)) '${info.platform} ${clockLabel(at.toLocal())} 上线' else '${clockLabel(at.toLocal())} 首播',
        ].join(' · '),
        at: at,
      ));
      at = info.nextAfter(at, slot);
    }
  }
  return result..sort((a, b) => a.at.compareTo(b.at));
}
