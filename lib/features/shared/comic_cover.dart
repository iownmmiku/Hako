import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/image/cached_image.dart';
import '../../core/image/image_cache.dart';
import 'media_kind.dart';

/// 漫画封面：走磁盘缓存，按宽度降采样；NSFW 且开启了模糊时加高斯模糊。
class ComicCover extends ConsumerWidget {
  const ComicCover({
    super.key,
    required this.sourceId,
    required this.url,
    this.headers = const <String, String>{},
    this.nsfw = false,
    this.borderRadius = 8,
    this.targetWidth = 300,
    this.placeholderTitle,
  });

  final String sourceId;
  final String? url;
  final Map<String, String> headers;
  final bool nsfw;
  final double borderRadius;
  final int targetWidth;

  /// 没有封面地址时，用书名生成的色块代替。
  final String? placeholderTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(borderRadius);
    final url = this.url;
    if (url == null || url.isEmpty) {
      if (placeholderTitle case final title?) return TitleCover(title: title, borderRadius: borderRadius);
      return ClipRRect(
        borderRadius: radius,
        child: ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: Center(child: Icon(Icons.image_not_supported_outlined, color: scheme.outline)),
        ),
      );
    }
    final cacheKey = 'cover|$sourceId|$url';
    Widget image = CachedImage(
      cacheKey: cacheKey,
      targetWidth: targetWidth,
      borderRadius: radius,
      loader: ({required forceRefresh}) => ref
          .read(imageCacheProvider)
          .fetch(ImageRequest(cacheKey: cacheKey, url: url, sourceId: sourceId, headers: headers), forceRefresh: forceRefresh),
    );
    final blur = nsfw && ref.watch(settingsProvider.select((s) => s.blurNsfwCovers));
    if (blur) {
      image = ClipRRect(
        borderRadius: radius,
        child: ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12), child: image),
      );
    }
    return image;
  }
}
