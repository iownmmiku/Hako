import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../shared/comic_cover.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../sources/source_install.dart';
import 'download_service.dart';

String humanBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

/// 下载：队列（暂停、继续、重试、取消）和已下载的存储占用。
class DownloadsPage extends ConsumerWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(downloadServiceProvider);
    final queue = ref.watch(downloadQueueProvider).value ?? const <DownloadTask>[];
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('下载'),
          actions: <Widget>[
            if (queue.isNotEmpty)
              StatefulBuilder(
                builder: (context, setState) => IconButton(
                  tooltip: service.isPaused ? '全部继续' : '全部暂停',
                  onPressed: () => setState(() => service.isPaused ? service.resumeAll() : service.pauseAll()),
                  icon: Icon(service.isPaused ? Icons.play_arrow : Icons.pause),
                ),
              ),
            if (queue.isNotEmpty)
              IconButton(
                tooltip: '清空队列',
                onPressed: () async {
                  if (await confirm(context, title: '取消全部下载？', message: '已下载的部分会被删除。', action: '全部取消', destructive: true)) {
                    await service.clearQueue();
                  }
                },
                icon: const Icon(Icons.clear_all),
              ),
          ],
          bottom: TabBar(tabs: <Widget>[Tab(text: '队列 (${queue.length})'), const Tab(text: '已下载')]),
        ),
        body: const TabBarView(children: <Widget>[_QueueTab(), _StorageTab()]),
      ),
    );
  }
}

class _QueueTab extends ConsumerWidget {
  const _QueueTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final queue = ref.watch(downloadQueueProvider);
    final service = ref.read(downloadServiceProvider);
    final update = ref.read(settingsProvider.notifier).update;
    return ListView(
      children: <Widget>[
        ListTile(
          title: Text('同时下载 ${settings.downloadConcurrency} 话'),
          subtitle: Slider(
            value: settings.downloadConcurrency.toDouble().clamp(1, 5),
            min: 1,
            max: 5,
            divisions: 4,
            label: '${settings.downloadConcurrency}',
            onChanged: (value) => update((s) => s.copyWith(downloadConcurrency: value.round())),
          ),
        ),
        SwitchListTile(
          title: const Text('仅在 Wi-Fi 下下载'),
          value: settings.downloadWifiOnly,
          onChanged: (value) async {
            await update((s) => s.copyWith(downloadWifiOnly: value));
            if (!value) service.resumeAll();
          },
        ),
        const Divider(),
        ...queue.when(
          loading: () => const <Widget>[LoadingView()],
          error: (error, _) => <Widget>[ErrorView(error: error, compact: true)],
          data: (tasks) => tasks.isEmpty
              ? const <Widget>[
                  Padding(
                    padding: EdgeInsets.only(top: 80),
                    child: EmptyState(icon: Icons.download_done, title: '没有正在进行的下载'),
                  ),
                ]
              : <Widget>[for (final task in tasks) _TaskTile(task: task)],
        ),
      ],
    );
  }
}

class _TaskTile extends ConsumerWidget {
  const _TaskTile({required this.task});

  final DownloadTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(downloadServiceProvider);
    final theme = Theme.of(context);
    final progress = task.totalPages == 0 ? null : task.downloadedPages / task.totalPages;
    final stateText = switch (task.state) {
      DownloadState.downloading => '下载中 ${task.downloadedPages}/${task.totalPages} · ${humanBytes(task.downloadedBytes)}',
      DownloadState.paused => '已暂停',
      DownloadState.error => '失败：${task.error ?? '未知原因'}',
      _ => task.error ?? '排队中',
    };
    return ListTile(
      leading: SizedBox(
        width: 40,
        height: 56,
        child: ComicCover(sourceId: task.sourceId, url: task.cover, borderRadius: 4, targetWidth: 120),
      ),
      title: Text('${task.comicTitle} · ${task.chapterName}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            stateText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: task.state == DownloadState.error ? TextStyle(color: theme.colorScheme.error) : null,
          ),
          if (task.state == DownloadState.downloading)
            Padding(padding: const EdgeInsets.only(top: 4), child: LinearProgressIndicator(value: progress)),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          switch (task.state) {
            DownloadState.downloading || DownloadState.queued => IconButton(
              tooltip: '暂停',
              onPressed: () => service.pause(task.id),
              icon: const Icon(Icons.pause),
            ),
            DownloadState.error => IconButton(tooltip: '重试', onPressed: () => service.resume(task.id), icon: const Icon(Icons.refresh)),
            _ => IconButton(tooltip: '继续', onPressed: () => service.resume(task.id), icon: const Icon(Icons.play_arrow)),
          },
          IconButton(tooltip: '取消', onPressed: () => service.cancel(task.id), icon: const Icon(Icons.close)),
        ],
      ),
    );
  }
}

class _StorageTab extends ConsumerStatefulWidget {
  const _StorageTab();

  @override
  ConsumerState<_StorageTab> createState() => _StorageTabState();
}

class _StorageTabState extends ConsumerState<_StorageTab> {
  late Future<List<DownloadedComic>> _comics = ref.read(downloadServiceProvider).downloadedComics();

  void _reload() => setState(() => _comics = ref.read(downloadServiceProvider).downloadedComics());

  @override
  Widget build(BuildContext context) {
    // 队列有变化（下完一话）时刷新占用。
    ref.listen(downloadQueueProvider, (previous, next) {
      if (previous?.value?.length != next.value?.length) _reload();
    });
    return FutureBuilder<List<DownloadedComic>>(
      future: _comics,
      builder: (context, snapshot) {
        if (snapshot.hasError) return ErrorView(error: snapshot.error!, onRetry: _reload);
        if (!snapshot.hasData) return const LoadingView();
        final comics = snapshot.data!;
        if (comics.isEmpty) return const EmptyState(icon: Icons.folder_off_outlined, title: '还没有下载过漫画');
        final total = comics.fold<int>(0, (sum, comic) => sum + comic.bytes);
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.sd_storage_outlined),
                title: Text('共占用 ${humanBytes(total)}'),
                subtitle: Text('${comics.length} 部漫画，${comics.fold<int>(0, (sum, c) => sum + c.chapters)} 话'),
              ),
              const Divider(),
              for (final comic in comics)
                ListTile(
                  title: Text(comic.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${comic.chapters} 话 · ${humanBytes(comic.bytes)}'),
                  trailing: IconButton(
                    tooltip: '删除',
                    onPressed: () async {
                      final ok = await confirm(
                        context,
                        title: '删除《${comic.title}》的全部下载？',
                        action: '删除',
                        destructive: true,
                      );
                      if (!ok) return;
                      await ref.read(downloadServiceProvider).deleteComic(comic);
                      _reload();
                    },
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
