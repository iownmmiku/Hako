import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// 通过磁盘缓存加载的图片。
///
/// [loader] 负责给出本地文件（通常是 [ImageCacheService.fetch]），
/// [cacheKey] 决定内存缓存的键。[targetWidth] 给定时按宽度降采样解码，
/// 列表里的封面用它可以显著降低内存占用。
class CachedImageProvider extends ImageProvider<CachedImageProvider> {
  const CachedImageProvider({
    required this.cacheKey,
    required this.loader,
    this.targetWidth,
  });

  final String cacheKey;
  final Future<File> Function() loader;
  final int? targetWidth;

  @override
  Future<CachedImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<CachedImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    CachedImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _load(key, decode),
      scale: 1,
      debugLabel: cacheKey,
      informationCollector: () => <DiagnosticsNode>[
        StringProperty('cacheKey', cacheKey),
      ],
    );
  }

  Future<ui.Codec> _load(
    CachedImageProvider key,
    ImageDecoderCallback decode,
  ) async {
    final file = await key.loader();
    if (!await file.exists() || await file.length() == 0) {
      throw StateError('图片文件不存在或为空：$cacheKey');
    }
    final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
    final width = key.targetWidth;
    return decode(
      buffer,
      getTargetSize: width == null
          ? null
          : (int imageWidth, int imageHeight) =>
                ui.TargetImageSize(width: width),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is CachedImageProvider &&
        other.cacheKey == cacheKey &&
        other.targetWidth == targetWidth;
  }

  @override
  int get hashCode => Object.hash(cacheKey, targetWidth);
}

/// 带占位、淡入和失败重试的缓存图片。
class CachedImage extends StatefulWidget {
  const CachedImage({
    super.key,
    required this.cacheKey,
    required this.loader,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius = BorderRadius.zero,
    this.targetWidth,
    this.placeholder,
    this.errorBuilder,
  });

  final String cacheKey;

  /// 取得本地图片文件。[forceRefresh] 为 true 时必须跳过磁盘缓存重新下载，
  /// 重试就靠它来覆盖掉可能已损坏的缓存文件。
  final Future<File> Function({required bool forceRefresh}) loader;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final int? targetWidth;

  /// 自定义加载中的占位；不给时显示底色加一个转圈。
  final WidgetBuilder? placeholder;

  /// 自定义失败时的组件。第二个参数是“重试”回调。
  final Widget Function(BuildContext context, VoidCallback retry)?
  errorBuilder;

  @override
  State<CachedImage> createState() => _CachedImageState();
}

class _CachedImageState extends State<CachedImage> {
  /// 第一次失败后的重试会跳过磁盘缓存强制重新下载。
  int _attempt = 0;

  void _retry() => setState(() => _attempt++);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final attempt = _attempt;
    final provider = CachedImageProvider(
      cacheKey: '${widget.cacheKey}#$attempt',
      loader: () => widget.loader(forceRefresh: attempt > 0),
      targetWidth: widget.targetWidth,
    );
    final child = Image(
      image: provider,
      fit: widget.fit,
      width: widget.width,
      height: widget.height,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        if (frame == null) {
          return widget.placeholder?.call(context) ??
              ColoredBox(color: colors.surfaceContainerHighest);
        }
        // 第一帧到达后从透明淡入到不透明。
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: child,
        );
      },
      errorBuilder: (context, error, stackTrace) {
        return widget.errorBuilder?.call(context, _retry) ??
            ColoredBox(
              color: colors.surfaceContainerHighest,
              child: Center(
                child: IconButton(
                  tooltip: '加载失败，点击重试',
                  onPressed: _retry,
                  icon: const Icon(Icons.refresh),
                ),
              ),
            );
      },
    );
    final radius = widget.borderRadius;
    return radius == BorderRadius.zero
        ? child
        : ClipRRect(borderRadius: radius, child: child);
  }
}
