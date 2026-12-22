import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'reader_logic.dart';
import 'reader_tile_decoder.dart';

export 'reader_logic.dart' show ReaderImageFit;

part 'reader_tile_view.dart';

/// 阅读器的一页图片：按可用宽度降采样解码，可选裁掉四周白边，失败可重试。
class ReaderImage extends StatelessWidget {
  const ReaderImage({
    super.key,
    required this.identity,
    required this.load,
    required this.fit,
    this.cropBorders = false,
    this.placeholderExtent,
    this.onAlternative,
    this.pageNumber,
  });

  /// 这一页的身份；变了就重新加载。
  final String identity;
  final Future<File> Function({bool forceRefresh}) load;
  final ReaderImageFit fit;
  final bool cropBorders;

  /// 还没加载好时占的高度（连续模式里不给的话一页一屏高）。
  final double? placeholderExtent;

  /// 加载中显示的页码。
  final VoidCallback? onAlternative;
  final int? pageNumber;

  @override
  Widget build(BuildContext context) {
    final view = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // 条漫留白和分屏都会压缩可用宽度，不能用屏幕短边或最小解码宽度代替。
        final widthPx = fit == ReaderImageFit.width && constraints.hasBoundedWidth
            ? (constraints.maxWidth * view.devicePixelRatio).round().clamp(1, 2160)
            : (view.size.shortestSide * view.devicePixelRatio).round().clamp(480, 2160);
        return _ReaderImageView(this, widthPx);
      },
    );
  }
}

class _ReaderImageView extends StatefulWidget {
  const _ReaderImageView(this.config, this.widthPx);

  final ReaderImage config;
  final int widthPx;

  @override
  State<_ReaderImageView> createState() => _ReaderImageState();
}

typedef _ReaderPageImage = ({ui.Image? image, ReaderTileLayout? tiles, String path, Rect source});

class _ReaderImageState extends State<_ReaderImageView> {
  ReaderImage get _config => widget.config;

  _ReaderPageImage? _page;
  Object? _error;
  int _generation = 0;

  // 翻页模式切换适应方式时会增删滚动容器，按页保存真正的解码失败，不能把整页适应当作失败。
  late final PageStorageBucket _storage = PageStorage.maybeOf(context) ?? PageStorageBucket();
  (Type, String) get _fallbackKey => (ReaderImage, _config.identity);
  bool get _singleTextureOnly => _storage.readState(context, identifier: _fallbackKey) == true;
  void _rememberFallback() => _storage.writeState(context, true, identifier: _fallbackKey);

  @override
  void initState() {
    super.initState();
    _start(false);
  }

  @override
  void didUpdateWidget(_ReaderImageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.config;
    if (previous.identity != _config.identity ||
        previous.cropBorders != _config.cropBorders ||
        previous.fit != _config.fit ||
        oldWidget.widthPx != widget.widthPx) {
      _start(false);
    }
  }

  @override
  void dispose() {
    _generation++;
    _page?.image?.dispose();
    super.dispose();
  }

  void _start(bool force, {String? fallbackPath}) {
    final generation = ++_generation;
    _error = null;
    if (fallbackPath == null) {
      _page?.image?.dispose();
      _page = null;
    } else {
      // 保留原有布局和已显示的块，整图就绪后一次替换，避免滚动位置跳回占位高度。
      _rememberFallback();
    }
    _decode(force, widget.widthPx, _config.cropBorders, fallbackPath: fallbackPath).then(
      (result) {
        if (!mounted || generation != _generation) {
          result.image?.dispose();
          return;
        }
        setState(() => _page = result);
      },
      onError: (Object error) {
        if (!mounted || generation != _generation) return;
        setState(() {
          _page = null;
          _error = error;
        });
      },
    );
  }

  static Future<ui.Image> _frame(ui.ImageDescriptor descriptor, int width) async {
    final codec = await descriptor.instantiateCodec(targetWidth: width);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<_ReaderPageImage> _decode(bool force, int widthPx, bool crop, {String? fallbackPath}) async {
    final generation = _generation;
    final fit = _config.fit;
    final singleTextureOnly = _singleTextureOnly;
    final file = fallbackPath == null ? await _config.load(forceRefresh: force) : File(fallbackPath);
    final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
    ui.ImageDescriptor? descriptor;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      var tiles = singleTextureOnly ? null : readerTilesFor(descriptor.width, descriptor.height, widthPx, fit: fit);
      if (tiles != null && !await supportsReaderTiles(file, descriptor.width, descriptor.height)) {
        if (generation == _generation) _rememberFallback();
        tiles = null;
      }
      final image = tiles == null
          ? await _frame(descriptor, decodeWidthFor(descriptor.width, descriptor.height, widthPx))
          : null;
      final width = (tiles?.width ?? image!.width).toDouble();
      final height = (tiles?.height ?? image!.height).toDouble();
      var source = Rect.fromLTWH(0, 0, width, height);
      if (crop) {
        final bounds = await _detectBounds(descriptor);
        if (bounds != null) {
          final (box, smallWidth, smallHeight) = bounds;
          final sx = width / smallWidth;
          final sy = height / smallHeight;
          source = Rect.fromLTRB(
            (box.left * sx - 2).clamp(0, width),
            (box.top * sy - 2).clamp(0, height),
            (box.right * sx + 2).clamp(0, width),
            (box.bottom * sy + 2).clamp(0, height),
          );
        }
      }
      return (image: image, tiles: tiles, path: file.path, source: source);
    } finally {
      descriptor?.dispose();
      buffer.dispose();
    }
  }

  /// 在一张缩小的副本上找白边，便宜得多。
  static Future<(ContentBounds, int, int)?> _detectBounds(ui.ImageDescriptor descriptor) async {
    ui.Image? preview;
    try {
      final target = decodeWidthFor(descriptor.width, descriptor.height, 240, maxHeight: 2048);
      if (target <= 2) return null;
      preview = await _frame(descriptor, target);
      final data = await preview.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      final width = preview.width;
      final height = preview.height;
      final pixels = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final bounds = await Isolate.run(() => detectContentBounds(pixels, width, height));
      return bounds == null ? null : (bounds, width, height);
    } catch (error) {
      // 裁边失败仍可阅读原图。
      debugPrint('裁边检测失败：$error');
      return null;
    } finally {
      preview?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final size = MediaQuery.sizeOf(context);
    if (page == null) {
      final extent =
          _config.placeholderExtent ?? (_config.fit == ReaderImageFit.height ? size.width * 0.7 : size.height);
      final child = _error != null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 40),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    '${_config.pageNumber == null ? '' : '第 ${_config.pageNumber} 页'}加载失败',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(onPressed: () => setState(() => _start(true)), child: const Text('重试')),
                if (_config.onAlternative != null)
                  TextButton(onPressed: _config.onAlternative, child: const Text('换源')),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox.square(dimension: 32, child: CircularProgressIndicator(strokeWidth: 3)),
                if (_config.pageNumber != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text('${_config.pageNumber}', style: const TextStyle(color: Colors.white54)),
                ],
              ],
            );
      return switch (_config.fit) {
        ReaderImageFit.height => SizedBox(
          width: extent,
          child: Center(child: child),
        ),
        ReaderImageFit.contain => Center(child: child),
        _ => SizedBox(
          height: extent,
          child: Center(child: child),
        ),
      };
    }
    final source = page.source;
    final aspect = source.width / source.height;
    final tiles = page.tiles;
    final paint = tiles == null
        ? CustomPaint(painter: _ImagePainter(page.image!, source))
        : _TileView(
            path: page.path,
            layout: tiles,
            source: source,
            onError: (error) {
              if (!mounted || _page?.tiles != tiles) return;
              debugPrint('分块解码失败，改用整图：$error');
              _start(false, fallbackPath: page.path);
            },
          );
    switch (_config.fit) {
      case ReaderImageFit.contain:
        return Center(
          child: AspectRatio(aspectRatio: aspect, child: paint),
        );
      case ReaderImageFit.width:
      case ReaderImageFit.height:
        return AspectRatio(aspectRatio: aspect, child: paint);
      case ReaderImageFit.original:
        final ratio = MediaQuery.devicePixelRatioOf(context);
        return LayoutBuilder(
          builder: (context, constraints) {
            var width = source.width / ratio;
            if (constraints.hasBoundedWidth && width > constraints.maxWidth) width = constraints.maxWidth;
            return Center(
              child: SizedBox(width: width, height: width / aspect, child: paint),
            );
          },
        );
    }
  }
}

class _ImagePainter extends CustomPainter {
  _ImagePainter(this.image, this.source);

  final ui.Image image;
  final Rect source;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(image, source, Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_ImagePainter oldDelegate) => oldDelegate.image != image || oldDelegate.source != source;
}
