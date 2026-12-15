part of 'reader_image.dart';

/// 外层仍是一页，缩放、点击区、滤镜和进度计算都不需要感知分块。
class _TileView extends LeafRenderObjectWidget {
  _TileView({required this.path, required this.layout, required this.source, required this.onError})
      : super(key: ObjectKey(layout));

  final String path;
  final ReaderTileLayout layout;
  final Rect source;
  final ValueChanged<Object> onError;

  @override
  _RenderTileView createRenderObject(BuildContext context) => _RenderTileView(path, layout, source, onError);
}

class _RenderTileView extends RenderProxyBox {
  _RenderTileView(this.path, this.tiles, this.source, this.onError);

  final String path;
  final ReaderTileLayout tiles;
  final Rect source;
  final ValueChanged<Object> onError;
  final Map<int, ui.Image> _images = <int, ui.Image>{};
  Set<int> _wanted = <int>{};
  bool _decoding = false;
  bool _failed = false;
  bool _scheduled = false;
  VoidCallback? _unregister;

  @override
  bool get isRepaintBoundary => true;

  @override
  bool hitTestSelf(Offset position) => true;

  /// 祖先滚动、缩放时本层可能直接复用，并不会再次 paint。合成结束后再取最终变换，
  /// 既能看到嵌套滚动容器的裁剪，也能在整页离开视口但仍被列表缓存时释放纹理。
  void _onComposition(Layer layer) {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (_unregister == null || _failed) return;
      final visible = attached && layer.attached ? _visibleRect() : Rect.zero;
      final wanted = <int>{};
      if (!visible.isEmpty) {
        final scale = source.height / size.height;
        final top = source.top + visible.top * scale;
        final bottom = source.top + visible.bottom * scale;
        for (final index in tiles.visibleTiles(top, bottom)) {
          final tile = tiles.tile(index);
          if (tile.bottom > source.top && tile.top < source.bottom) wanted.add(index);
        }
      }
      _wanted = wanted;
      final oldCount = _images.length;
      _images.removeWhere((index, image) {
        if (wanted.contains(index)) return false;
        image.dispose();
        return true;
      });
      if (_images.length != oldCount) markNeedsPaint();
      if (!_decoding && wanted.length > _images.length) _decodeNext();
    });
  }

  Rect _visibleRect() {
    var visible = Offset.zero & size;
    RenderObject child = this;
    while (child.parent != null) {
      final ancestor = child.parent!;
      final clip = ancestor is RenderView ? ancestor.paintBounds : ancestor.describeApproximatePaintClip(child);
      if (clip != null) {
        visible = visible.intersect(MatrixUtils.inverseTransformRect(getTransformTo(ancestor), clip));
        if (visible.isEmpty) return Rect.zero;
      }
      child = ancestor;
    }
    return visible;
  }

  /// 每页只有一个在途请求。快速滚动不排队，每次都重新选取最新窗口中缺少的块。
  Future<void> _decodeNext() async {
    _decoding = true;
    try {
      while (_wanted.length > _images.length) {
        final index = _wanted.firstWhere((index) => !_images.containsKey(index));
        try {
          final pixels = await decodeTilePixels(path, tiles, index);
          if (!_wanted.contains(index)) continue;
          final tile = tiles.tile(index);
          final image = await createTileImage(pixels, tiles.width, tile.bottom - tile.top);
          if (!_wanted.contains(index)) {
            image.dispose();
            continue;
          }
          _images[index] = image;
          markNeedsPaint();
        } catch (error) {
          if (!_wanted.contains(index)) continue;
          _failed = true;
          onError(error);
          return;
        }
      }
    } finally {
      _decoding = false;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _unregister ??= context.addCompositionCallback(_onComposition);
    final paint = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.medium;
    final scale = size.height / source.height;
    for (final entry in _images.entries) {
      final tile = tiles.tile(entry.key);
      final bounds = Rect.fromLTRB(0, tile.top.toDouble(), tiles.width.toDouble(), tile.bottom.toDouble());
      final area = source.intersect(bounds);
      // 上一块的底和下一块的顶使用同一坐标，不对每块高度单独取整。
      final destination = Rect.fromLTRB(
        offset.dx,
        offset.dy + (area.top - source.top) * scale,
        offset.dx + size.width,
        offset.dy + (area.bottom - source.top) * scale,
      );
      context.canvas.drawImageRect(entry.value, area.translate(0, -tile.top.toDouble()), destination, paint);
    }
  }

  @override
  void dispose() {
    _unregister?.call();
    _unregister = null;
    _wanted.clear();
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    super.dispose();
  }
}
