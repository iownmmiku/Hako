import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/network/client.dart';
import '../../source/api/models.dart';
import '../../source/engine/source_runtime.dart';

/// 把各种错误变成给用户看的一句话。
String describeError(Object error) {
  return switch (error) {
    SourceException(kind: 'loginRequired') => error.message.isEmpty ? '需要先登录' : error.message,
    SourceException(kind: 'timeout') => '内容源响应超时',
    SourceException(kind: 'notImplemented') => '这个内容源不支持该功能',
    SourceException(kind: 'engine') => '脚本运行出错：${error.message}',
    SourceException() => error.message,
    NetworkException() => describeNetworkError(error),
    SourceDataException() => '内容源返回的数据有误：${error.message}',
    StateError() => error.message,
    _ => '$error',
  };
}

bool isLoginRequired(Object? error) => error is SourceException && error.isLoginRequired;

/// 加载失败时的整页提示：错误原因 + 重试；需要登录时多一个“去登录”。
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry, this.sourceId, this.compact = false});

  final Object error;
  final VoidCallback? onRetry;

  /// 给了源 id 且错误是“需要登录”时，显示前往源设置的按钮。
  final String? sourceId;

  /// 列表底部等狭小位置用的紧凑样式。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final message = describeError(error);
    final actions = <Widget>[
      if (sourceId != null && isLoginRequired(error))
        FilledButton.tonal(
          onPressed: () => context.push(AppRoutes.sourceDetail(sourceId!)),
          child: const Text('去登录'),
        ),
      if (onRetry != null) FilledButton(onPressed: onRetry, child: const Text('重试')),
    ];
    if (compact) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(message,maxLines:3,overflow:TextOverflow.ellipsis, textAlign: TextAlign.center, style: text.bodyMedium?.copyWith(color: scheme.error)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: actions),
          ],
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.error_outline, size: 56, color: scheme.error),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center, style: text.bodyLarge),
            const SizedBox(height: 20),
            Wrap(spacing: 12, children: actions),
          ],
        ),
      ),
    );
  }
}

/// 页面主体加载中。
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}

/// 弹一条简短提示。
void showMessage(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
}
