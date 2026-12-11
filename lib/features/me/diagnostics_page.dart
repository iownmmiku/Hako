import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/log/logger.dart';

/// 诊断页：实时查看运行日志。真机上的问题靠这里导出的日志来排查。
class DiagnosticsPage extends ConsumerStatefulWidget {
  const DiagnosticsPage({super.key});

  @override
  ConsumerState<DiagnosticsPage> createState() => _DiagnosticsPageState();
}

class _DiagnosticsPageState extends ConsumerState<DiagnosticsPage> {
  StreamSubscription<LogEntry>? _subscription;

  @override
  void initState() {
    super.initState();
    final logger = ref.read(loggerProvider);
    _subscription = logger.onLog.listen((_) => _markDirty());
  }

  void _markDirty() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logger = ref.watch(loggerProvider);
    final entries = logger.entries.reversed.toList(growable: false);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('诊断'),
        actions: <Widget>[
          IconButton(
            tooltip: '清空日志',
            onPressed: entries.isEmpty
                ? null
                : () => setState(logger.clear),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: entries.isEmpty
          ? Center(
              child: Text(
                '暂无日志',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                return SelectableText(
                  entry.format(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: switch (entry.level) {
                      LogLevel.error => theme.colorScheme.error,
                      LogLevel.warning => const Color(0xFFB8860B),
                      _ => theme.colorScheme.onSurfaceVariant,
                    },
                  ),
                );
              },
            ),
    );
  }
}
