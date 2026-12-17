import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../app/providers.dart';
import '../../core/database/daos/source_kv_dao.dart';
import '../media/hub.dart';

String dayKey(DateTime day) => day.toIso8601String().substring(0, 10);
Future<void> recordDuration(SourceKvDao dao, String kind, int seconds, DateTime day) async {
  if (seconds <= 0) return;
  final key = 'day:${dayKey(day)}:$kind';
  await dao.attachedDatabase.transaction(() async {
    final old = int.tryParse(await dao.read('_stats', key) ?? '') ?? 0;
    await dao.write('_stats', key, '${old + seconds}');
  });
}

class ReadingClock extends StatefulWidget {
  const ReadingClock({super.key, required this.dao, required this.kind, required this.active, required this.child});
  final SourceKvDao dao;
  final String kind;
  final bool active;
  final Widget child;
  @override
  State<ReadingClock> createState() => _ClockState();
}

class _ClockState extends State<ReadingClock> with WidgetsBindingObserver {
  final sw = Stopwatch();
  late final Timer timer;
  bool current = true;
  bool foreground = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 30), (_) => flush());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    current = ModalRoute.isCurrentOf(context) ?? true;
    update();
  }

  @override
  void didUpdateWidget(ReadingClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    update();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    update();
  }

  void update() {
    if (foreground && widget.active && current) {
      sw.start();
    } else {
      sw.stop();
      flush();
    }
  }

  int saved = 0;
  void flush() {
    final n = sw.elapsed.inSeconds;
    if (n > saved) {
      recordDuration(widget.dao, widget.kind, n - saved, DateTime.now()).catchError((Object _) {});
      saved = n;
    }
  }

  @override
  void dispose() {
    timer.cancel();
    WidgetsBinding.instance.removeObserver(this);
    flush();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

final _report = FutureProvider.autoDispose((ref) => ref.read(sourceKvDaoProvider).readWithPrefix('_stats', 'day:'));
String _duration(int s) => s < 60 ? '$s 秒' : '${s ~/ 60} 分 ${s % 60} 秒';

class ReadingReport extends ConsumerStatefulWidget {
  const ReadingReport({super.key});
  @override
  ConsumerState<ReadingReport> createState() => _ReportState();
}

class _ReportState extends ConsumerState<ReadingReport> {
  bool month = false;
  @override
  Widget build(BuildContext context) {
    final report = ref.watch(_report);
    final rows = report.value ?? {};
    final now = DateTime.now();
    final days = [
      for (int i = 0; i < (month ? now.day : now.weekday); i++) dayKey(DateTime(now.year, now.month, now.day - i)),
    ];
    int total(String day, String kind) => int.tryParse(rows['$day:$kind'] ?? '') ?? 0;
    int sum(String kind) => days.fold(0, (n, d) => n + total(d, kind));
    final comics = sum('漫画'), books = sum('小说');
    final stats = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final b in [false, true])
              ChoiceChip(
                label: Text(b ? '本月月报' : '本周周报'),
                selected: b == month,
                onSelected: (_) => setState(() => month = b),
              ),
          ],
        ),
        ListTile(
          title: Text('前台阅读 ${_duration(comics + books)}'),
          subtitle: Text('漫画 ${_duration(comics)}  ·  小说 ${_duration(books)}'),
        ),
        if (report.hasError) const Text('统计读取失败'),
        for (final d in days)
          ListTile(
            title: Text(d),
            subtitle: LinearProgressIndicator(
              value: (total(d, '漫画') + total(d, '小说')) / (comics + books == 0 ? 1 : comics + books),
            ),
            trailing: Text(_duration(total(d, '漫画') + total(d, '小说'))),
          ),
      ],
    );
    final follows = {
      for (final r in ref.watch(watchListProvider).value ?? <Map<String, dynamic>>[])
        if (r['follow'] == true) r['id'].toString(): r['title'].toString(),
    };
    final schedule = ref.watch(scheduleProvider);
    final calendar = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('追番日历', style: Theme.of(context).textTheme.titleLarge),
        if (schedule.isLoading) const LinearProgressIndicator(),
        if (schedule.hasError)
          TextButton(onPressed: () => ref.invalidate(scheduleProvider), child: const Text('日历加载失败，点此重试')),
        for (int i = 1; i <= 7; i++)
          Builder(
            builder: (_) {
              final items = schedule.value?.where((r) => r['weekday']?['id'] == i).firstOrNull?['items'] ?? [];
              final ids = [
                for (final item in items)
                  if (follows.containsKey('${item["id"]}')) '${item["id"]}',
              ];
              return ListTile(
                selected: i == now.weekday,
                title: Text('星期${"一二三四五六日"[i - 1]}'),
                subtitle: ids.isEmpty
                    ? const Text('—')
                    : Wrap(
                        children: [
                          for (final id in ids)
                            TextButton(
                              onPressed: () => openAnime(context, id, follows[id]!),
                              child: Text(follows[id]!),
                            ),
                        ],
                      ),
              );
            },
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: const Text('阅读统计')),
      body: LayoutBuilder(
        builder: (_, box) => box.maxWidth >= 800
            ? Row(
                children: [
                  for (final w in [stats, calendar])
                    Expanded(
                      child: ListView(padding: const EdgeInsets.all(20), children: [w]),
                    ),
                ],
              )
            : ListView(padding: const EdgeInsets.all(16), children: [stats, const Divider(), calendar]),
      ),
    );
  }
}
