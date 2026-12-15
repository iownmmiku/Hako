import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/network/client.dart';
import '../../source/api/manga_source.dart';
import '../../source/api/source_spec.dart';
import '../../source/host/source_host.dart';
import '../../source/providers.dart';
import '../shared/error_view.dart';
import 'source_install.dart';

/// 调试台里可以直接调用的一个方法，带一份示例参数。
class DebugMethod {
  const DebugMethod(this.path, this.label, this.sampleArgs);

  /// 特殊值 `describe` 表示只看源声明的区块。
  final String path;
  final String label;
  final List<Object?> sampleArgs;

  /// 按源声明了哪些区块，列出能调的方法。
  static List<DebugMethod> forSpec(SourceSpec spec) => <DebugMethod>[
    const DebugMethod('describe', '查看声明（describe）', <Object?>[]),
    for (final part in spec.explore) DebugMethod('explore.${part.index}.load', '探索：${part.title}', const <Object?>[1]),
    if (spec.canSearch) const DebugMethod('search.load', '搜索', <Object?>['关键词', <Object?>[], 1]),
    if (spec.categoryOptions != null)
      const DebugMethod('categoryComics.load', '分类', <Object?>['分类名', null, <Object?>[], 1]),
    if (spec.hasCategoryRanking)
      DebugMethod('categoryComics.ranking.load', '排行', <Object?>[
        spec.rankingOptions.isEmpty ? '' : spec.rankingOptions.first.value,
        1,
      ]),
    if (spec.canLoadInfo) const DebugMethod('comic.loadInfo', '详情', <Object?>['漫画 id']),
    if (spec.canLoadPages) const DebugMethod('comic.loadPages', '图片列表', <Object?>['漫画 id', '章节 id']),
    if (spec.hasResolvePage)
      const DebugMethod('comic.resolvePage', '解析图片', <Object?>[
        '漫画 id',
        '章节 id',
        <String, Object?>{'index': 0, 'url': ''},
      ]),
    if (spec.canLogin)
      DebugMethod('login.loginWithCookies.validate', '校验登录', <Object?>[
        <String, Object?>{for (final field in spec.cookieLoginFields!) field: ''},
      ]),
    if (spec.canTrack) ...const <DebugMethod>[
      DebugMethod('tracking.search', '追踪：搜索', <Object?>['关键词']),
      DebugMethod('tracking.pull', '追踪：拉取', <Object?>['条目 id']),
      DebugMethod('tracking.push', '追踪：推送', <Object?>[
        '条目 id',
        <String, Object?>{'status': 3, 'progress': 1, 'score': 0},
      ]),
    ],
  ];
}

/// 源调试台：选源 → 选方法 → 填参数 → 运行，看返回值、请求记录和控制台输出。
class SourceDebuggerPage extends ConsumerStatefulWidget {
  const SourceDebuggerPage({super.key, this.initialSourceId});

  final String? initialSourceId;

  @override
  ConsumerState<SourceDebuggerPage> createState() => _SourceDebuggerPageState();
}

class _SourceDebuggerPageState extends ConsumerState<SourceDebuggerPage> with SingleTickerProviderStateMixin {
  static const JsonEncoder _pretty = JsonEncoder.withIndent('  ');

  late final TabController _tabs = TabController(length: 3, vsync: this);
  final TextEditingController _args = TextEditingController();
  String? _sourceId;
  MangaSource? _source;
  List<DebugMethod> _methods = const <DebugMethod>[];
  DebugMethod? _method;
  Object? _loadError;

  bool _running = false;
  String? _result;
  bool _resultIsError = false;
  Duration? _elapsed;

  /// 只显示进入调试台之后的记录。
  late final DateTime _since = DateTime.now();
  final List<StreamSubscription<Object?>> _subscriptions = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    _sourceId = widget.initialSourceId;
    _subscriptions
      ..add(ref.read(requestLogProvider).onRequest.listen((_) => _refresh()))
      ..add(ref.read(sourceConsoleProvider).onEntry.listen((_) => _refresh()));
    if (_sourceId != null) _open(_sourceId!);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _tabs.dispose();
    _args.dispose();
    super.dispose();
  }

  Future<void> _open(String id) async {
    setState(() {
      _sourceId = id;
      _source = null;
      _methods = const <DebugMethod>[];
      _method = null;
      _loadError = null;
    });
    try {
      await ref.read(sourcesReadyProvider.future);
      // 与阅读页共用源管理器，停用的源不能执行。
      final source = await ref.read(sourceManagerProvider).open(id);
      final spec = await source.spec();
      if (!mounted || _sourceId != id) return;
      final methods = DebugMethod.forSpec(spec);
      setState(() {
        _source = source;
        _methods = methods;
      });
      _select(methods.length > 1 ? methods[1] : methods.first);
    } catch (error) {
      if (mounted && _sourceId == id) setState(() => _loadError = error);
    }
  }

  void _select(DebugMethod method) {
    setState(() {
      _method = method;
      _args.text = method.sampleArgs.isEmpty ? '[]' : _pretty.convert(method.sampleArgs);
    });
  }

  Future<void> _run() async {
    final source = _source;
    final method = _method;
    if (source == null || method == null) return;
    final List<Object?> args;
    try {
      final decoded = jsonDecode(_args.text.trim().isEmpty ? '[]' : _args.text);
      if (decoded is! List) throw const FormatException('参数应该是 JSON 数组');
      args = decoded;
    } on FormatException catch (error) {
      setState(() {
        _result = '参数不是合法的 JSON 数组：${error.message}';
        _resultIsError = true;
      });
      return;
    }
    setState(() => _running = true);
    final stopwatch = Stopwatch()..start();
    try {
      final Object? value = method.path == 'describe' ? (await source.spec()).raw : await source.call(method.path, args);
      _result = _pretty.convert(value);
      _resultIsError = false;
    } catch (error) {
      _result = '${describeError(error)}\n\n$error';
      _resultIsError = true;
    } finally {
      _elapsed = stopwatch.elapsed;
      if (mounted) {
        setState(() => _running = false);
        _tabs.animateTo(0);
      }
    }
  }

  Future<void> _reload() async {
    final id = _sourceId;
    if (id == null) return;
    await ref.read(sourceManagerProvider).reload(id);
    ref.invalidate(mangaSourceProvider(id));
    await _open(id);
    if (mounted) showMessage(context, '已重新加载脚本');
  }

  Future<void> _reloadFromZip() async {
    await installSourceFromFile(context, ref);
    final id = _sourceId;
    if (id != null) await _open(id);
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(installedSourcesProvider).value ?? const [];
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    final requests = ref
        .read(requestLogProvider)
        .records
        .where((r) => r.sourceId == _sourceId && !r.time.isBefore(_since))
        .toList()
        .reversed
        .toList();
    final console = ref
        .read(sourceConsoleProvider)
        .entries
        .where((e) => e.sourceId == _sourceId && !e.time.isBefore(_since))
        .toList()
        .reversed
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('源调试台'),
        actions: <Widget>[
          IconButton(tooltip: '重新加载脚本', onPressed: _sourceId == null ? null : _reload, icon: const Icon(Icons.refresh)),
          IconButton(tooltip: '从 zip 重装', onPressed: _reloadFromZip, icon: const Icon(Icons.unarchive_outlined)),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    hint: const Text('选择内容源'),
                    value: rows.any((row) => row.id == _sourceId) ? _sourceId : null,
                    items: <DropdownMenuItem<String>>[
                      for (final row in rows)
                        DropdownMenuItem(enabled: row.enabled, value: row.id, child: Text('${row.name} (${row.id})${row.enabled ? '' : ' · 已停用'}')),
                    ],
                    onChanged: (id) => id == null ? null : _open(id),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButton<DebugMethod>(
                    isExpanded: true,
                    hint: const Text('方法'),
                    value: _method,
                    items: <DropdownMenuItem<DebugMethod>>[
                      for (final method in _methods) DropdownMenuItem(value: method, child: Text(method.label)),
                    ],
                    onChanged: (method) => method == null ? null : _select(method),
                  ),
                ),
              ],
            ),
          ),
          if (_loadError != null) ErrorView(error: _loadError!, compact: true, onRetry: () => _open(_sourceId!)),
          if (_method != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(_method!.path, style: mono?.copyWith(color: theme.colorScheme.primary)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _args,
              minLines: 2,
              maxLines: 6,
              style: mono,
              decoration: const InputDecoration(labelText: '参数（JSON 数组）', border: OutlineInputBorder()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                if (_elapsed != null)
                  Text('用时 ${_elapsed!.inMilliseconds} ms', style: theme.textTheme.labelMedium),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _running || _source == null ? null : _run,
                  icon: _running
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.play_arrow),
                  label: const Text('运行'),
                ),
              ],
            ),
          ),
          TabBar(
            controller: _tabs,
            tabs: <Widget>[
              const Tab(text: '结果'),
              Tab(text: '请求 (${requests.length})'),
              Tab(text: '控制台 (${console.length})'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: <Widget>[
                _result == null
                    ? const Center(child: Text('运行后在这里显示返回值'))
                    : Stack(
                        children: <Widget>[
                          SingleChildScrollView(
                            padding: const EdgeInsets.all(12),
                            child: SelectableText(
                              _result!,
                              style: mono?.copyWith(color: _resultIsError ? theme.colorScheme.error : null),
                            ),
                          ),
                          Positioned(
                            right: 8,
                            top: 8,
                            child: IconButton.filledTonal(
                              tooltip: '复制',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _result!));
                                showMessage(context, '已复制');
                              },
                              icon: const Icon(Icons.copy),
                            ),
                          ),
                        ],
                      ),
                ListView.builder(
                  itemCount: requests.length,
                  itemBuilder: (context, index) => _RequestTile(record: requests[index], style: mono),
                ),
                ListView.builder(
                  itemCount: console.length,
                  itemBuilder: (context, index) => _ConsoleTile(entry: console[index], style: mono),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({required this.record, required this.style});

  final RequestRecord record;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = record.statusCode?.toString() ?? '失败';
    return ListTile(
      dense: true,
      leading: Text(
        status,
        style: style?.copyWith(color: record.ok ? scheme.primary : scheme.error, fontWeight: FontWeight.bold),
      ),
      title: SelectableText('${record.method} ${record.url}', style: style),
      subtitle: Text(
        <String>[
          '${record.duration.inMilliseconds} ms',
          if (record.responseBytes case final bytes?) '$bytes B',
          ?record.error,
        ].join(' · '),
      ),
    );
  }
}

class _ConsoleTile extends StatelessWidget {
  const _ConsoleTile({required this.entry, required this.style});

  final SourceConsoleEntry entry;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (entry.level) {
      'error' => scheme.error,
      'warn' => const Color(0xFFB8860B),
      _ => scheme.onSurfaceVariant,
    };
    final time = entry.time.toIso8601String().substring(11, 19);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: SelectableText('$time [${entry.level}] ${entry.text}', style: style?.copyWith(color: color)),
    );
  }
}
