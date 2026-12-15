import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../source/providers.dart';
import '../shared/error_view.dart';
import 'bangumi_cache.dart';
import 'bbcode.dart';
import 'bbcode_text.dart';
import 'media_data.dart';

class ReviewListPage extends CommunityPage {
  const ReviewListPage({super.key, required super.id, required super.title}) : super._(_Section.reviews);
}

class TopicListPage extends CommunityPage {
  const TopicListPage({super.key, required super.id, required super.title}) : super._(_Section.topics);
}

class ReviewPage extends CommunityPage {
  const ReviewPage({super.key, required super.id}) : super._(_Section.review);
}

class TopicPage extends CommunityPage {
  const TopicPage({super.key, required super.id}) : super._(_Section.topic);
}

enum _Section {
  reviews('长评'),
  topics('讨论区'),
  review('长评详情'),
  topic('讨论详情');

  const _Section(this.label);

  final String label;

  bool get isList => this == reviews || this == topics;

  String webPath(String id) => switch (this) {
    _Section.reviews => 'subject/$id/reviews',
    _Section.topics => 'subject/$id/board',
    _Section.review => 'blog/$id',
    _Section.topic => 'subject/topic/$id',
  };
}

sealed class CommunityPage extends ConsumerStatefulWidget {
  const CommunityPage._(this._section, {super.key, required this.id, this.title = ''});

  final _Section _section;
  final String id, title;

  @override
  ConsumerState<CommunityPage> createState() => _CommunityState();
}

typedef _Row = Map<String, dynamic>;

String _time(Object? value) {
  if (value == null) return '';
  final n = int.tryParse('$value');
  final date = n == null
      ? DateTime.tryParse('$value')
      : DateTime.fromMillisecondsSinceEpoch(n < 100000000000 ? n * 1000 : n);
  return date?.toLocal().toString().substring(0, 16) ?? '';
}

class _CommunityState extends ConsumerState<CommunityPage> {
  static const _pageSize = 20;
  final _rows = <_Row>[];
  _Row? _detail;
  int? _total;
  int _next = 1;
  int _failedPage = 1;
  int _visibleReplies = _pageSize;
  bool _loading = false, _more = false;
  Object? _error;
  String? _cachedAt;

  _Section get _section => widget._section;
  String get _noun => _section == _Section.reviews ? '长评' : '讨论';

  @override
  void initState() {
    super.initState();
    _load(1, preview: true);
  }

  Future<void> _load(int page, {bool preview = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cache = ref.read(bangumiCacheProvider);
      final section = _section;
      final id = widget.id;
      final key = '${section.name}:$id${section.isList ? ":$page" : ""}';
      if (preview) {
        final saved = await cache.peek(key);
        if (!mounted) return;
        if (saved != null) setState(() => _accept(saved, page));
      }
      final result = await cache.fetch(key, () async {
        final source = await ref.read(mangaSourceProvider('bangumi').future);
        final response = await source.call(
          'community.${section.name}',
          <Object?>[id, if (section.isList) page],
          timeout: const Duration(seconds: 12),
        );
        return Map<String, dynamic>.from(response as Map);
      });
      if (!mounted) return;
      _accept(result, page);
    } catch (e) {
      _failedPage = page;
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _accept(_Row result, int page) {
    final items = (result[_section.isList ? 'data' : 'replies'] as List).cast<Map>();
    if (page == 1) {
      _rows.clear();
      _cachedAt = null;
    }
    _cachedAt ??= result['cachedAt'] as String?;
    if (_section.isList) {
      _total = result['total'] as int?;
      final ids = _rows.map((row) => row['id']).toSet();
      for (final item in items) {
        if (ids.add(item['id'])) _rows.add(Map<String, dynamic>.from(item));
      }
      _next = page + 1;
      _more = items.isNotEmpty && (_total == null ? items.length == _pageSize : page * _pageSize < _total!);
    } else {
      // 详情接口一次给出全部回复，按楼层顺序在本地分批展示。
      _detail = result;
      _rows.addAll(items.map((item) => Map<String, dynamic>.from(item)));
      _visibleReplies = _pageSize;
    }
  }

  void _openWeb() {
    openSite(context, ref, 'https://bgm.tv/${_section.webPath(widget.id)}', mode: 'community');
  }

  @override
  Widget build(BuildContext context) {
    final count = _section.isList && _total != null ? ' · $_total' : '';
    final limit = !_section.isList && _rows.length > _visibleReplies ? _visibleReplies : _rows.length;
    return Scaffold(
      appBar: AppBar(
        title: Text('${_section.label}$count'),
        actions: <Widget>[
          IconButton(tooltip: '网页查看', icon: const Icon(Icons.open_in_browser), onPressed: _openWeb),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(1),
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
          itemCount: limit + 2,
          itemBuilder: (context, index) {
            if (index == 0) return _header();
            if (index > limit) return _footer();
            final row = _rows[index - 1];
            return _section.isList ? _entry(row) : _reply(row);
          },
        ),
      ),
    );
  }

  Widget _header() {
    final theme = Theme.of(context).textTheme;
    final detail = _detail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (_cachedAt != null) Text('缓存于 ${_time(_cachedAt)} · 下拉刷新', style: theme.bodySmall),
        if (_section.isList) Text(widget.title, style: theme.titleLarge),
        if (detail != null) ...<Widget>[
          Text(detail['title'] ?? '', style: theme.titleLarge),
          const SizedBox(height: 6),
          _author(detail),
          const SizedBox(height: 16),
          _body(detail),
          const Divider(height: 32),
          Text(_rows.isEmpty ? '暂无回复' : '回复 · ${_rows.length}', style: theme.titleMedium),
        ],
      ],
    );
  }

  Widget _entry(_Row row) {
    final id = row['id'].toString();
    final summary = parseBBCode(row['summary'] ?? '')
        .map((block) => block.spans.map((part) => part.text).join())
        .join('\n')
        .trim();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(row['title'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (summary.isNotEmpty) Text(summary, maxLines: 3, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          _author(row),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _section == _Section.reviews ? ReviewPage(id: id) : TopicPage(id: id),
        ),
      ),
    );
  }

  Widget _author(_Row row) {
    final date = _time(row['updatedAt'] ?? row['createdAt']);
    final parts = <String>[
      row['user'] ?? '匿名',
      if (date.isNotEmpty) date,
      if (_section.isList) '${row["replyCount"] ?? 0} 条回复',
    ];
    return Text(parts.join(' · '), style: Theme.of(context).textTheme.bodySmall);
  }

  Widget _body(_Row row) {
    if ((row['state'] ?? 0) != 0) return const Text('该回复已删除');
    return BBCodeText(row['content'] ?? '');
  }

  Widget _reply(_Row row) {
    return Padding(
      key: ValueKey<String>('reply:${row["id"]}'),
      padding: EdgeInsets.only(left: row['nested'] == true ? 24 : 0, top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _author(row),
          const SizedBox(height: 6),
          _body(row),
          const Divider(height: 20),
        ],
      ),
    );
  }

  Widget _footer() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(24), child: LoadingView());
    }
    if (_error != null) {
      return Column(
        children: <Widget>[
          ErrorView(error: _error!, compact: true, onRetry: () => _load(_failedPage)),
          TextButton(onPressed: _openWeb, child: const Text('在应用内查看网页')),
        ],
      );
    }
    if (_section.isList) {
      return _more
          ? TextButton(onPressed: () => _load(_next), child: Text('加载更多$_noun'))
          : Center(child: Text(_rows.isEmpty ? '暂无$_noun' : '已显示全部$_noun'));
    }
    if (_visibleReplies < _rows.length) {
      return TextButton(
        onPressed: () => setState(() => _visibleReplies += _pageSize),
        child: const Text('加载更多回复'),
      );
    }
    return const SizedBox.shrink();
  }
}

/// 详情页里的长评、讨论预览：只取第一页的前几条，完整列表另开页面。
class CommunityPreview extends ConsumerStatefulWidget {
  const CommunityPreview({super.key, required this.id, required this.title, required this.reviews});

  final String id, title;

  /// true 是长评，false 是讨论区。
  final bool reviews;

  @override
  ConsumerState<CommunityPreview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<CommunityPreview> {
  static const _shown = 5;
  List<_Row>? _rows;
  int? _total;
  Object? _error;
  bool _loading = false;

  _Section get _section => widget.reviews ? _Section.reviews : _Section.topics;
  String get _noun => widget.reviews ? '长评' : '讨论';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CommunityPreview old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.reviews != widget.reviews) {
      _rows = null;
      _total = null;
      _load();
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cache = ref.read(bangumiCacheProvider);
      final section = _section;
      final key = '${section.name}:${widget.id}:1';
      final saved = await cache.peek(key);
      if (!mounted) return;
      if (saved != null) setState(() => _accept(saved));
      final result = await cache.fetch(key, () async {
        final source = await ref.read(mangaSourceProvider('bangumi').future);
        final response = await source.call(
          'community.${section.name}',
          <Object?>[widget.id, 1],
          timeout: const Duration(seconds: 12),
        );
        return Map<String, dynamic>.from(response as Map);
      });
      if (!mounted || section != _section) return;
      _accept(result);
    } catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _accept(_Row result) {
    _rows = [for (final item in (result['data'] as List).cast<Map>()) Map<String, dynamic>.from(item)];
    _total = result['total'] as int?;
  }

  void _push(Widget page) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = _rows;
    if (rows == null) {
      if (_error != null) {
        return Column(
          children: <Widget>[
            ErrorView(error: _error!, compact: true, onRetry: _load),
            TextButton(
              onPressed: () => openSite(context, ref, 'https://bgm.tv/${_section.webPath(widget.id)}', mode: 'community'),
              child: const Text('在应用内查看网页'),
            ),
          ],
        );
      }
      return const Padding(padding: EdgeInsets.all(32), child: LoadingView());
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text('暂无$_noun', textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
            ),
          for (final row in rows.take(_shown))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    final id = row['id'].toString();
                    _push(widget.reviews ? ReviewPage(id: id) : TopicPage(id: id));
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          row['title'] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          <String>[
                            row['user'] ?? '匿名',
                            if (_time(row['updatedAt'] ?? row['createdAt']) case final date when date.isNotEmpty)
                              date.substring(0, 10),
                            '${row["replyCount"] ?? 0} 回复',
                          ].join(' · '),
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                        if (_summary(row) case final summary when summary.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(summary, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.6)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          TextButton(
            onPressed: () => _push(
              widget.reviews
                  ? ReviewListPage(id: widget.id, title: widget.title)
                  : TopicListPage(id: widget.id, title: widget.title),
            ),
            child: Text(_total == null ? '查看全部$_noun' : '查看全部 $_total 条$_noun'),
          ),
        ],
      ),
    );
  }

  String _summary(_Row row) => parseBBCode(
    row['summary'] ?? '',
  ).map((block) => block.spans.map((part) => part.text).join()).join('\n').trim();
}