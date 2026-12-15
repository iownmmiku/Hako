import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../core/database/app_db.dart';
import '../../source/api/manga_source.dart';
import '../shared/comic_cover.dart';
import '../shared/error_view.dart';
import 'tracking_service.dart';

/// 一部漫画的追踪面板：每个追踪源一块，未登录 → 去登录，未绑定 → 搜索绑定，已绑定 → 改状态进度评分。
Future<void> showTrackingSheet(
  BuildContext context,
  WidgetRef ref, {
  required String comicKey,
  required String title,
  String medium = "book",
}) {
  ref.invalidate(trackersProvider);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.7,
      child: _TrackingSheet(medium: medium, comicKey: comicKey, title: title),
    ),
  );
}

class _TrackingSheet extends ConsumerWidget {
  const _TrackingSheet({required this.medium, required this.comicKey, required this.title});

  final String medium;
  final String comicKey;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackers = ref.watch(trackersProvider);
    final items = ref.watch(comicTracksProvider(comicKey)).value ?? const <TrackItem>[];
    return trackers.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(error: error, onRetry: () => ref.invalidate(trackersProvider)),
      data: (trackers) {
        if (trackers.isEmpty) {
          return const Padding(padding: EdgeInsets.all(24), child: Text('没有可用的追踪源。启用 Bangumi 等提供追踪功能的内容源后再来。'));
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            for (final tracker in trackers)
              _TrackerCard(
                medium: medium,
                tracker: tracker,
                item: items.where((item) => item.trackerId == tracker.id).firstOrNull,
                comicKey: comicKey,
                title: title,
              ),
          ],
        );
      },
    );
  }
}

class _TrackerCard extends ConsumerStatefulWidget {
  const _TrackerCard({
    required this.tracker,
    required this.item,
    required this.medium,
    required this.comicKey,
    required this.title,
  });

  final TrackerInfo tracker;
  final TrackItem? item;
  final String medium;
  final String comicKey;
  final String title;

  @override
  ConsumerState<_TrackerCard> createState() => _TrackerCardState();
}

class _TrackerCardState extends ConsumerState<_TrackerCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) showMessage(context, describeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get unit => widget.medium == 'anime'
      ? '集'
      : widget.medium == 'novel'
      ? '章'
      : '话';
  bool get _sameSubject => widget.tracker.id == 'bangumi' && widget.comicKey.startsWith('bangumi/');

  Future<void> _bind() async {
    final service = ref.read(trackingServiceProvider);
    final candidate = _sameSubject
        ? TrackCandidate(id: widget.comicKey.substring('bangumi/'.length), title: widget.title)
        : await showDialog<TrackCandidate>(
            context: context,
            builder: (context) => _SearchDialog(tracker: widget.tracker, initial: widget.title, search: service.search),
          );
    if (candidate == null) return;
    await _run(() async {
      await service.bind(widget.comicKey, widget.tracker.id, candidate);
      if (mounted) showMessage(context, '已绑定 ${candidate.title}');
    });
  }

  Future<void> _editProgress(TrackItem item) async {
    final controller = TextEditingController(text: item.progress.floor().toString());
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('进度到第几$unit'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(suffixText: item.remoteTotal == null ? unit : '/ ${item.remoteTotal} $unit'),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(context, int.tryParse(controller.text.trim())),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value < 0) return;
    await _run(() => ref.read(trackingServiceProvider).update(item, progress: value.toDouble()));
  }

  Future<void> _editScore(TrackItem item) async {
    final value = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('评分'),
        children: <Widget>[
          for (var score = 10; score >= 0; score--)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, score),
              child: Text(score == 0 ? '不评分' : '$score 分${score == (item.score ?? 0) ? '  ✓' : ''}'),
            ),
        ],
      ),
    );
    if (value == null) return;
    await _run(() => ref.read(trackingServiceProvider).update(item, score: value));
  }

  @override
  Widget build(BuildContext context) {
    final tracker = widget.tracker;
    final item = widget.item;
    final theme = Theme.of(context);
    final header = ListTile(
      title: Text(tracker.name, style: theme.textTheme.titleMedium),
      trailing: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
    );
    if (!tracker.loggedIn) {
      return Card(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          children: <Widget>[
            header,
            ListTile(
              title: const Text('还没有登录'),
              subtitle: const Text('在内容源设置里填写 Access Token 后才能同步'),
              trailing: FilledButton.tonal(
                onPressed: () {
                  Navigator.pop(context);
                  context.push(AppRoutes.sourceDetail(tracker.id));
                },
                child: const Text('去登录'),
              ),
            ),
          ],
        ),
      );
    }
    if (item == null) {
      return Card(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          children: <Widget>[
            header,
            ListTile(
              title: const Text('还没有绑定条目'),
              trailing: FilledButton(onPressed: _busy ? null : _bind, child: Text(_sameSubject ? '绑定本条目' : '搜索绑定')),
            ),
          ],
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          header,
          ListTile(
            leading: SizedBox(
              width: 40,
              height: 56,
              child: ComicCover(sourceId: tracker.id, url: item.remoteCover, borderRadius: 4, targetWidth: 120),
            ),
            title: Text(item.remoteTitle),
            subtitle: Text(
              item.lastSyncedAt == null ? '未同步' : '上次同步 ${item.lastSyncedAt!.toLocal().toString().substring(0, 16)}',
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                for (final status in tracker.statuses)
                  ChoiceChip(
                    label: Text(widget.medium == "anime" ? status.text.replaceAll("读", "看") : status.text),
                    selected: item.status == status.value,
                    onSelected: _busy
                        ? null
                        : (_) => _run(() => ref.read(trackingServiceProvider).update(item, status: status.value)),
                  ),
              ],
            ),
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: ListTile(
                  title: const Text('进度'),
                  subtitle: Text(
                    '${item.progress.floor()}${item.remoteTotal == null ? '' : ' / ${item.remoteTotal}'} $unit',
                  ),
                  onTap: _busy ? null : () => _editProgress(item),
                ),
              ),
              Expanded(
                child: ListTile(
                  title: const Text('评分'),
                  subtitle: Text(item.score == null || item.score == 0 ? '未评分' : '${item.score} 分'),
                  onTap: _busy ? null : () => _editScore(item),
                ),
              ),
            ],
          ),
          if (widget.medium != 'novel')
            SwitchListTile(
              title: Text(widget.medium == 'anime' ? '标记看过时同步进度' : '读完后自动同步进度'),
              value: item.autoSync,
              onChanged: (value) => ref.read(trackDaoProvider).updateState(item.id, autoSync: value),
            ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: _busy ? null : () => _run(() => ref.read(trackingServiceProvider).pull(item)),
                child: const Text('拉取远端'),
              ),
              TextButton(
                onPressed: _busy ? null : () => ref.read(trackDaoProvider).unbind(item.id),
                child: const Text('解除绑定'),
              ),
              if (item.remoteUrl case final url?)
                TextButton(onPressed: () => ref.read(systemBridgeProvider).openUrl(url), child: const Text('打开网页')),
            ],
          ),
        ],
      ),
    );
  }
}

class _SearchDialog extends StatefulWidget {
  const _SearchDialog({required this.tracker, required this.initial, required this.search});

  final TrackerInfo tracker;
  final String initial;
  final Future<List<TrackCandidate>> Function(String trackerId, String keyword) search;

  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  late final TextEditingController _input = TextEditingController(text: widget.initial);
  Future<List<TrackCandidate>>? _results;

  @override
  void initState() {
    super.initState();
    _submit();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final keyword = _input.text.trim();
    if (keyword.isEmpty) return;
    setState(() => _results = widget.search(widget.tracker.id, keyword));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('在 ${widget.tracker.name} 搜索'),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          children: <Widget>[
            TextField(
              controller: _input,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(onPressed: _submit, icon: const Icon(Icons.search)),
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: FutureBuilder<List<TrackCandidate>>(
                future: _results,
                builder: (context, snapshot) {
                  if (snapshot.hasError) return ErrorView(error: snapshot.error!, compact: true, onRetry: _submit);
                  if (snapshot.connectionState != ConnectionState.done) return const LoadingView();
                  final list = snapshot.data ?? const <TrackCandidate>[];
                  if (list.isEmpty) return const Center(child: Text('没有找到'));
                  return ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final candidate = list[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: SizedBox(
                          width: 40,
                          height: 56,
                          child: ComicCover(
                            sourceId: widget.tracker.id,
                            url: candidate.cover,
                            borderRadius: 4,
                            targetWidth: 120,
                          ),
                        ),
                        title: Text(candidate.title),
                        subtitle: candidate.subtitle == null ? null : Text(candidate.subtitle!, maxLines: 2),
                        onTap: () => Navigator.pop(context, candidate),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消'))],
    );
  }
}
