import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../source/api/models.dart';
import '../../source/providers.dart';
import '../shared/error_view.dart';
import '../tracking/tracking_service.dart';
import 'airtime.dart';
import 'bangumi_cache.dart';
import 'media_data.dart';
import 'hub.dart';

final _linkedProvider = FutureProvider.autoDispose.family<SourceComicDetails, String>((ref, id) async {
  final source = await ref.watch(mangaSourceProvider('bangumi').future);
  return ref.read(bangumiCacheProvider).details(source, id);
});

class SubjectPanel extends ConsumerWidget {
  const SubjectPanel({
    super.key,
    required this.sourceId,
    required this.id,
    required this.title,
    required this.details,
    this.preview,
  });
  final String sourceId, id, title;
  final SourceComicDetails? details;
  final SourceComic? preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = sourceId == 'bangumi';
    final linked = own
        ? null
        : ref.watch(comicTracksProvider('$sourceId/$id')).value?.where((t) => t.trackerId == 'bangumi').firstOrNull;
    final subjectId = own ? id : linked?.remoteId;
    if (subjectId == null) {
      return ListTile(
        leading: const Icon(Icons.reviews_outlined),
        title: const Text('查找 Bangumi 评分与短评'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(AppRoutes.search(sourceId: 'bangumi', query: title)),
      );
    }
    final subject = own
        ? details
        : ref.watch(_linkedProvider(subjectId)).value ?? ref.watch(cachedDetailsProvider(subjectId)).value;
    final medium = subject?.extra['medium'] ?? preview?.extra['medium'];
    final anime = medium == 'anime';
    final book = medium == 'novel';
    Map<String, String>? sites;
    if (anime) {
      final index = ref.watch(animeIndexProvider).value;
      if (index != null) sites = index[subjectId]?.sites;
    }
    final votes = subject?.extra['votes'] ?? 0;
    final score = subject?.score;
    final dist = subject?.extra['distribution'];
    final counts = <int>[
      for (int i = 10; i > 0; i--)
        if (dist is Map) int.tryParse('${dist['$i']}') ?? 0 else 0,
    ];
    final max = counts.fold(0, (int n, int value) => value > n ? value : n);
    // 长评和讨论在详情页的标签里，这里只放播放平台、资料入口和评分。
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        children: [
          if (anime || book)
            ListTile(
              leading: Icon(anime ? Icons.play_circle_outline : Icons.menu_book_outlined),
              title: Text(anime ? '选择播放平台' : '选择阅读平台'),
              subtitle: Text(
                sites != null && sites.isNotEmpty ? sites.keys.join(' · ') : '在官方平台查找同名作品',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  showSites(
                    context,
                    ref,
                    title,
                    anime: anime,
                    subjectId: subjectId,
                    direct: sites ?? const {},
                    names: <String>[
                      for (final name in subject?.extra['crossSearch'] is List ? subject!.extra['crossSearch'] as List : const <Object?>[])
                        if (name is String) name,
                    ],
                  ),
            ),
          if (anime) _AirTile(id: subjectId),
          if (subject?.extra['cachedAt'] != null) Text('缓存于 ${commentDate(subject!.extra["cachedAt"])}'),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                if (anime)
                  Consumer(
                    builder: (ctx, r, _) {
                      final followed =
                          r.watch(watchListProvider).value?.any((e) => e['id'] == subjectId && e['follow'] == true) ??
                          false;
                      return TextButton.icon(
                        icon: Icon(followed ? Icons.bookmark : Icons.bookmark_outline),
                        label: Text(followed ? '已追番' : '追番'),
                        onPressed: () => saveWatch(r, subjectId, title, follow: !followed),
                      );
                    },
                  ),
                for (final entry in <String, String>{
                  if (anime) 'episodes': '选集与进度',
                  'subjects': '关联作品',
                  'characters': '角色',
                  'persons': '制作人员',
                }.entries)
                  TextButton(
                    onPressed: () => Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => InfoPage(id: subjectId, title: title, kind: entry.key, label: entry.value),
                      ),
                    ),
                    child: Text(entry.value),
                  ),
              ],
            ),
          ),
          ExpansionTile(
            leading: const Icon(Icons.star_rounded, color: Colors.amber),
            title: Text(score == null ? 'Bangumi 评分' : 'Bangumi  ${score.toStringAsFixed(1)} / 10'),
            subtitle: Text(
              subject == null ? '查看条目与讨论' : '$votes 人评分${subject.rank == null ? "" : "   ·   排名 #${subject.rank}"}',
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
              if (max == 0)
                const Text('暂无评分分布')
              else
                for (int i = 0; i < 10; i++)
                  SizedBox(
                    height: 23,
                    child: Row(
                      children: [
                        SizedBox(width: 42, child: Text('${10 - i} 分')),
                        Expanded(
                          child: LinearProgressIndicator(
                            value: counts[i] / max,
                            minHeight: 7,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        SizedBox(width: 62, child: Text('${counts[i]}', textAlign: TextAlign.end)),
                      ],
                    ),
                  ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              TextButton.icon(
                onPressed: () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CommentPage(id: subjectId, title: subject?.title ?? title),
                  ),
                ),
                icon: const Icon(Icons.forum_outlined),
                label: const Text('查看短评'),
              ),
              TextButton.icon(
                onPressed: () => own
                    ? openSite(context, ref, 'https://bgm.tv/subject/$subjectId', mode: 'community')
                    : context.push(AppRoutes.comic('bangumi', subjectId)),
                icon: Icon(own ? Icons.open_in_new : Icons.info_outline),
                label: Text(own ? '条目原页' : '关联条目'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 还在播的番：什么时候更新、下一集是哪天。播完或没有时刻数据时不占位置。
class _AirTile extends ConsumerWidget {
  const _AirTile({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(airtimeProvider).value?.items[id];
    final next = info?.nextAfter(DateTime.now());
    if (info == null || next == null) return const SizedBox.shrink();
    final day = next.toLocal();
    final episode = info.episodeAt(next);
    final online = info.online;
    final release = online == null ? null : info.nextAfter(DateTime.now(), online);
    return ListTile(
      leading: const Icon(Icons.schedule),
      title: Text('${airRule(info.tv, next)} 首播'),
      subtitle: Text(
        <String>[
          '下一集 ${day.month} 月 ${day.day} 日${episode == null ? '' : '，预计第 $episode 集'}',
          if (release != null) '${info.platform} ${airRule(online!, release)}',
        ].join(' · '),
      ),
    );
  }
}

String commentDate(Object? value) {
  final number = int.tryParse('$value');
  final date = number == null
      ? DateTime.tryParse('$value')
      : DateTime.fromMillisecondsSinceEpoch(number < 100000000000 ? number * 1000 : number);
  return date?.toLocal().toString().split(' ').first ?? '';
}

class CommentPage extends ConsumerStatefulWidget {
  const CommentPage({super.key, required this.id, required this.title});
  final String id, title;
  @override
  ConsumerState<CommentPage> createState() => _CommentState();
}

class _CommentState extends ConsumerState<CommentPage> {
  final _items = <Map>[];
  int _page = 1;
  int? _total;
  String? _cachedAt;
  bool _loading = false, _more = true;
  Object? _error;
  bool _failedRefresh = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final source = await ref.read(mangaSourceProvider('bangumi').future);
      final page = refresh ? 1 : _page;
      if (!mounted) return;
      final cache = ref.read(bangumiCacheProvider);
      if (page == 1 && !refresh && _items.isEmpty) {
        final saved = await cache.peek('comments:${widget.id}:1');
        if (!mounted) return;
        if (saved != null && saved['data'] is List) {
          setState(() {
            _cachedAt = saved['cachedAt'];
            _items.addAll((saved['data'] as List).whereType<Map>());
          });
        }
      }
      final result = await cache.fetch('comments:${widget.id}:$page', () async {
        final response = await source.call('community.comments', [
          widget.id,
          page,
        ], timeout: const Duration(seconds: 12));
        return Map<String, dynamic>.from(response as Map);
      });
      final rows = (result['data'] as List).cast<Map>();
      if (!mounted) return;
      if (page == 1) {
        _items.clear();
        _cachedAt = null;
      }
      _cachedAt ??= result['cachedAt'] as String?;
      _total = result['total'] as int?;
      final ids = _items.map((e) => e['id']).toSet();
      for (final row in rows) {
        if (ids.add(row['id'])) _items.add(row);
      }
      _page = page + 1;
      _more = rows.isNotEmpty && (_total == null ? rows.length == 20 : page * 20 < _total!);
    } catch (e) {
      _failedRefresh = refresh;
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('短评${_total == null ? "" : " · $_total"}'),
        actions: [
          PopupMenuButton<String>(
            tooltip: '网页查看',
            icon: const Icon(Icons.open_in_browser),
            onSelected: (host) =>
                openSite(context, ref, 'https://$host/subject/${widget.id}/comments', mode: 'community'),
            itemBuilder: (_) => [
              for (final host in ['bgm.tv', 'bangumi.tv', 'chii.in']) PopupMenuItem(value: host, child: Text(host)),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(refresh: true),
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 40),
          itemCount: _items.length + 2,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
                  if (_cachedAt != null) Text('含缓存短评 · ${commentDate(_cachedAt)} · 下拉重试'),
                ],
              );
            }
            if (i > _items.length) {
              if (_loading) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (_error != null) {
                return Column(
                  children: [
                    ErrorView(
                      error: _error!,
                      compact: true,
                      onRetry: () => _load(refresh: _failedRefresh),
                    ),
                    TextButton(
                      onPressed: () =>
                          openSite(context, ref, 'https://bgm.tv/subject/${widget.id}/comments', mode: 'community'),
                      child: const Text('在应用内查看网页短评'),
                    ),
                  ],
                );
              }
              return _more
                  ? TextButton(onPressed: _load, child: const Text('加载更多短评'))
                  : Center(child: Text(_items.isEmpty ? '暂无短评' : '已显示全部短评'));
            }
            final row = _items[i - 1];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: Text('${row["user"]}', style: Theme.of(context).textTheme.titleSmall)),
                    if (row['rate'] != 0)
                      Text('★ ${row["rate"]}   ', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                    Text(commentDate(row['updatedAt']), style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
                const SizedBox(height: 6),
                SelectableText('${row["comment"]}', style: const TextStyle(height: 1.55)),
                const Divider(height: 22),
              ],
            );
          },
        ),
      ),
    );
  }
}
