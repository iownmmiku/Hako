import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../app/providers.dart';
import '../../core/database/daos/source_kv_dao.dart';
import '../../core/network/rate_limiter.dart';
import '../../source/api/models.dart';
import '../../source/api/source_spec.dart';
import '../../source/providers.dart';
import '../explore/explore_page.dart';
import '../search/title_index.dart';
import '../shared/option_bar.dart';

String sourceFailure(Object e) {
  final s = e.toString().toLowerCase();
  if (e is TimeoutException || s.contains('timeout') || s.contains('超时')) return '响应超时';
  if (RegExp('429|频繁|限流').hasMatch(s)) return '访问频率受限';
  if (RegExp('401|403|登录|验证码|cloudflare').hasMatch(s)) return '需要登录或验证';
  if (RegExp('socket|network|网络|handshake|dns').hasMatch(s)) return '网络连接失败';
  if (e is FormatException || RegExp('解析|format|parse').hasMatch(s)) return '内容解析失败';
  return '源调用失败';
}

Future<T> measureSource<T>(SourceKvDao Function() store, String id, Future<T> Function() request) async {
  final sw = Stopwatch()..start();
  String? error;
  try {
    return await request().timeout(const Duration(seconds: 25));
  } catch (e) {
    error = sourceFailure(e);
    rethrow;
  } finally {
    sw.stop();
    try {
      final dao = store();
      await dao.attachedDatabase.transaction(() async {
        final previous = jsonDecode(await dao.read('_health', 'source:$id') ?? '{}');
        await dao.write(
          '_health',
          'source:$id',
          jsonEncode({
            'ms': sw.elapsedMilliseconds,
            'error': error,
            'ok': error == null ? DateTime.now().millisecondsSinceEpoch : previous['ok'],
          }),
        );
      });
    } catch (_) {
      /* Diagnostics must never change the search result. */
    }
  }
}

void showSources(BuildContext context, {String? title, String? exclude, String? chapter}) {
  Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => _Health(title, exclude, chapter)));
}

class _Health extends ConsumerStatefulWidget {
  const _Health(this.title, this.exclude, this.chapter);
  final String? title, exclude, chapter;
  @override
  ConsumerState<_Health> createState() => _HealthState();
}

class _HealthState extends ConsumerState<_Health> {
  final records = <String, dynamic>{};
  final hits = <String, SourceComic>{};
  final running = <String>{};
  final pool = ConcurrencyLimiter(3);
  final checked = <String>{};
  bool started = false;
  @override
  void initState() {
    super.initState();
    ref.read(sourceKvDaoProvider).readWithPrefix('_health', 'source:').then((rows) {
      if (mounted) {
        setState(() {
          for (final row in rows.entries) {
            records.putIfAbsent(row.key, () => jsonDecode(row.value));
          }
        });
      }
    });
  }

  Future<void> check(String id) async {
    if (!running.add(id)) return;
    setState(() => hits.remove(id));
    final dao = ref.read(sourceKvDaoProvider);
    try {
      await pool.run(() async {
        if (!mounted) return;
        final page = await measureSource(() => dao, id, () async {
          final source = await ref.read(mangaSourceProvider(id).future);
          final spec = await source.spec();
          return source.search(
            widget.title ?? '海贼王',
            defaultOptionValues(spec.searchOptions ?? const <SourceOption>[]),
            1,
          );
        });
        if (widget.title != null) {
          final query = foldedTitle(widget.title!);
          final candidates = page.comics
              .where((c) => !['anime', 'novel'].contains(c.extra['medium']) && TitleIndex([c.title]).rank(query) < 3)
              .toList();
          if (candidates.isNotEmpty) {
            hits[id] = candidates.firstWhere((c) => foldedTitle(c.title) == query, orElse: () => candidates.first);
          }
        }
      });
    } catch (_) {
      /* The classified failure is shown below. */
    } finally {
      if (mounted) {
        final row = await dao.read('_health', 'source:$id');
        if (mounted) {
          setState(() {
            running.remove(id);
            checked.add(id);
            if (row != null) records[id] = jsonDecode(row);
          });
        }
      }
    }
  }

  int rank(String id) => hits[id] == null
      ? 2
      : foldedTitle(hits[id]!.title) == foldedTitle(widget.title!)
      ? 0
      : 1;
  @override
  Widget build(BuildContext context) {
    final sources = (ref.watch(enabledSourcesProvider).value ?? [])
        .where((m) => m.id != widget.exclude && (widget.title == null || m.canRead))
        .toList();
    if (!started && widget.title != null && sources.isNotEmpty) {
      started = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          for (final source in sources) {
            check(source.id);
          }
        }
      });
    }
    sources.sort((a, b) {
      final d = rank(a.id).compareTo(rank(b.id));
      return d != 0 ? d : ((records[a.id]?['ms'] ?? 99999) as int).compareTo(records[b.id]?['ms'] ?? 99999);
    });
    return Scaffold(
      appBar: AppBar(title: Text(widget.title == null ? '源健康检测' : '推荐其他来源')),
      body: ListView(
        children: [
          ListTile(
            title: Text(widget.title ?? '使用「海贼王」测试搜索接口'),
            subtitle: Text(
              widget.title == null ? '仅检测已启用的源，成功不代表每一章都可阅读' : '当前章节 ${widget.chapter ?? ''} · 选择匹配结果后核对章节',
            ),
            trailing: FilledButton(
              onPressed: running.isNotEmpty || sources.isEmpty
                  ? null
                  : () {
                      for (final m in sources) {
                        check(m.id);
                      }
                    },
              child: Text(widget.title == null ? '全部检测' : '查找同名'),
            ),
          ),
          if (sources.isEmpty) const Center(child: Text('暂无其他可用源')),
          for (final m in sources)
            Builder(
              builder: (context) {
                final r = records[m.id], hit = hits[m.id];
                final last = r?['ok'];
                return ListTile(
                  title: Text(hit == null ? m.name : '${hit.title} · ${m.name}'),
                  subtitle: Text(
                    r == null
                        ? '尚未检测'
                        : '${r['error'] ?? (checked.contains(m.id) && widget.title != null && hit == null ? '未找到同名漫画' : '搜索可用')} · ${r['ms']} ms\n最近成功 ${last == null ? "无" : DateTime.fromMillisecondsSinceEpoch(last).toString().substring(0, 16)}',
                  ),
                  trailing: running.contains(m.id)
                      ? const CircularProgressIndicator()
                      : IconButton(
                          icon: Icon(hit == null ? Icons.refresh : Icons.open_in_new),
                          onPressed: () => hit == null ? check(m.id) : openComic(context, m.id, hit),
                        ),
                  onTap: running.contains(m.id)
                      ? null
                      : () => hit == null ? check(m.id) : openComic(context, m.id, hit),
                );
              },
            ),
        ],
      ),
    );
  }
}
