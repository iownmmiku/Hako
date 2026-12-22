import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/storage/settings.dart';

/// 点一下屏幕要做的事。
enum TapAction { previous, next, menu }

/// 按点击位置（相对坐标，0–1）判断该翻页还是开菜单。
///
/// 从右往左读的模式里左右镜像，这样“往阅读方向点”总是下一页；[invert] 再反转一次。
TapAction tapActionAt(
  double x,
  double y, {
  required TapZoneLayout layout,
  bool invert = false,
  bool rightToLeft = false,
}) {
  if (rightToLeft) x = 1 - x;
  final column = x < 1 / 3 ? 0 : (x < 2 / 3 ? 1 : 2);
  final row = y < 1 / 3 ? 0 : (y < 2 / 3 ? 1 : 2);
  final action = switch (layout) {
    TapZoneLayout.lShape => switch ((row, column)) {
      (1, 1) => TapAction.menu,
      (0, _) || (1, 0) => TapAction.previous,
      _ => TapAction.next,
    },
    TapZoneLayout.edge =>
      x < 0.2
          ? TapAction.previous
          : x > 0.8
          ? TapAction.next
          : TapAction.menu,
    TapZoneLayout.leftRight => switch (column) {
      0 => TapAction.previous,
      2 => TapAction.next,
      _ => TapAction.menu,
    },
  };
  if (!invert) return action;
  return switch (action) {
    TapAction.previous => TapAction.next,
    TapAction.next => TapAction.previous,
    TapAction.menu => TapAction.menu,
  };
}

/// 滤镜的颜色矩阵（5×4，按行排列，给 ColorFilter.matrix 用）。全部是默认值时返回 null。
///
/// [brightness]、[contrast]、[saturation] 都以 1 为原样。
List<double>? readerColorMatrix({
  double brightness = 1,
  double contrast = 1,
  double saturation = 1,
  bool grayscale = false,
  bool invert = false,
}) {
  final sat = grayscale ? 0.0 : saturation;
  if (brightness == 1 && contrast == 1 && sat == 1 && !invert) return null;

  // 饱和度：在亮度权重（Rec. 709）和原色之间插值。
  const lr = 0.2126, lg = 0.7152, lb = 0.0722;
  var m = <double>[
    lr * (1 - sat) + sat, lg * (1 - sat), lb * (1 - sat), 0, 0,
    lr * (1 - sat), lg * (1 - sat) + sat, lb * (1 - sat), 0, 0,
    lr * (1 - sat), lg * (1 - sat), lb * (1 - sat) + sat, 0, 0,
    0, 0, 0, 1, 0,
  ];
  // 对比度围绕中灰缩放，亮度整体乘。
  final scale = contrast * brightness;
  final offset = 128 * (1 - contrast) * brightness;
  m = _multiply(<double>[
    scale, 0, 0, 0, offset,
    0, scale, 0, 0, offset,
    0, 0, scale, 0, offset,
    0, 0, 0, 1, 0,
  ], m);
  if (invert) {
    m = _multiply(<double>[
      -1, 0, 0, 0, 255,
      0, -1, 0, 0, 255,
      0, 0, -1, 0, 255,
      0, 0, 0, 1, 0,
    ], m);
  }
  return m;
}

/// 两个 5×4 颜色矩阵相乘：先做 [b] 再做 [a]。
List<double> _multiply(List<double> a, List<double> b) {
  final out = List<double>.filled(20, 0);
  for (var row = 0; row < 4; row++) {
    for (var col = 0; col < 5; col++) {
      var value = col == 4 ? a[row * 5 + 4] : 0.0;
      for (var k = 0; k < 4; k++) {
        value += a[row * 5 + k] * b[k * 5 + col];
      }
      out[row * 5 + col] = value;
    }
  }
  return out;
}

/// 裁边检测的结果：内容区域（像素，含左上、不含右下）。
class ContentBounds {
  const ContentBounds(this.left, this.top, this.right, this.bottom);

  final int left;
  final int top;
  final int right;
  final int bottom;

  int get width => right - left;
  int get height => bottom - top;

  @override
  bool operator ==(Object other) =>
      other is ContentBounds && other.left == left && other.top == top && other.right == right && other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'ContentBounds($left, $top, $right, $bottom)';
}

/// 找出 RGBA 图片四周纯色（白边或黑边）以内的内容区域。
///
/// 以左上角像素为边框颜色，一行（列）里和它差得多的像素超过 [noiseRatio] 才算内容，
/// 能容忍扫描图上的少量噪点。找不到内容或裁掉的部分太少时返回 null（不裁）。
ContentBounds? detectContentBounds(
  Uint8List rgba,
  int width,
  int height, {
  int tolerance = 40,
  double noiseRatio = 0.005,
  double minCropRatio = 0.02,
}) {
  if (width <= 2 || height <= 2 || rgba.length < width * height * 4) return null;
  final br = rgba[0], bg = rgba[1], bb = rgba[2];

  bool isContent(int x, int y) {
    final i = (y * width + x) * 4;
    return (rgba[i] - br).abs() > tolerance ||
        (rgba[i + 1] - bg).abs() > tolerance ||
        (rgba[i + 2] - bb).abs() > tolerance;
  }

  bool rowHasContent(int y) {
    final limit = math.max(1, (width * noiseRatio).ceil());
    var count = 0;
    for (var x = 0; x < width; x++) {
      if (isContent(x, y) && ++count >= limit) return true;
    }
    return false;
  }

  bool columnHasContent(int x, int top, int bottom) {
    final limit = math.max(1, ((bottom - top) * noiseRatio).ceil());
    var count = 0;
    for (var y = top; y < bottom; y++) {
      if (isContent(x, y) && ++count >= limit) return true;
    }
    return false;
  }

  var top = 0;
  while (top < height && !rowHasContent(top)) {
    top++;
  }
  if (top >= height) return null;
  var bottom = height;
  while (bottom > top && !rowHasContent(bottom - 1)) {
    bottom--;
  }
  var left = 0;
  while (left < width && !columnHasContent(left, top, bottom)) {
    left++;
  }
  var right = width;
  while (right > left && !columnHasContent(right - 1, top, bottom)) {
    right--;
  }
  if (right <= left || bottom <= top) return null;
  final cropped = 1 - (right - left) * (bottom - top) / (width * height);
  if (cropped < minCropRatio) return null;
  return ContentBounds(left, top, right, bottom);
}

/// 读到第几页算读完这一话：倒数第二页（Mihon 的做法，最后一页常是广告或后记）。
bool reachedChapterEnd(int page, int pageCount) => pageCount > 0 && page >= math.max(0, pageCount - 2);

const int _textureLimit = 8192;

/// 单张纹理的目标宽度，普通页和裁边预览仍按高度上限缩小。
int decodeWidthFor(int imageWidth, int imageHeight, int screenWidthPx, {int maxHeight = _textureLimit}) {
  var width = math.min(imageWidth, screenWidthPx);
  if (imageWidth > 0 && imageHeight * width / imageWidth > maxHeight) {
    width = (maxHeight * imageWidth / imageHeight).floor();
  }
  return math.max(1, width);
}

/// 条漫每一侧的留白：至少占窗口宽度的 [percent]%，并让图片不超过 [maxWidth]（0 表示不限）。
double webtoonSideInset(double width, int percent, int maxWidth) {
  final inset = width * percent.clamp(0, 40) / 100;
  return maxWidth <= 0 ? inset : math.max(inset, (width - maxWidth) / 2);
}

/// 阅读器里图片的摆放方式。
enum ReaderImageFit {
  /// 整页放进可用区域（翻页模式的“适应屏幕”）。
  contain,

  /// 宽度占满，高度按比例（条漫、“适应宽度”）。
  width,

  /// 高度占满，宽度按比例（横向连续滚动）。
  height,

  /// 原始像素大小（太宽时缩到屏幕宽）。
  original,
}

/// 只有铺满页面宽度、纵向滚动的长图才分块。按实际可用像素宽计算，不放大原图。
ReaderTileLayout? readerTilesFor(
  int imageWidth,
  int imageHeight,
  int displayWidthPx, {
  ReaderImageFit fit = ReaderImageFit.width,
}) {
  if (fit != ReaderImageFit.width) return null;
  final width = displayWidthPx.clamp(1, imageWidth);
  final height = (imageHeight * width + imageWidth - 1) ~/ imageWidth;
  if (height <= _textureLimit) return null;
  return ReaderTileLayout._(imageWidth, imageHeight, width, height);
}

/// 纵向分块，所有区间均含上端、不含下端。只计算所需的块，不为整页预分配列表。
class ReaderTileLayout {
  const ReaderTileLayout._(this.imageWidth, this.imageHeight, this.width, this.height);

  static const int tileHeight = 2048;
  final int imageWidth;
  final int imageHeight;
  final int width;
  final int height;

  int get count => (height + tileHeight - 1) ~/ tileHeight;

  /// 从绝对边界映射回原图行号，避免逐块取整使误差累积。
  int _sourceRow(int row) => (row * imageHeight + height ~/ 2) ~/ height;

  ({int top, int bottom, int sourceTop, int sourceBottom}) tile(int index) {
    assert(index >= 0 && index < count);
    final top = index * tileHeight;
    final bottom = math.min(top + tileHeight, height);
    return (top: top, bottom: bottom, sourceTop: _sourceRow(top), sourceBottom: _sourceRow(bottom));
  }

  /// 先请求可见块，再预取上下各一块。完全离屏时不留缓存。
  Iterable<int> visibleTiles(double top, double bottom) sync* {
    if (bottom <= top || bottom <= 0 || top >= height) return;
    final first = math.max(0, (top / tileHeight).floor());
    final last = math.min(count, (bottom / tileHeight).ceil()) - 1;
    for (var index = first; index <= last; index++) {
      yield index;
    }
    if (first > 0) yield first - 1;
    if (last + 1 < count) yield last + 1;
  }
}
