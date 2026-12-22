import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/storage/settings.dart';
import 'package:hako/features/reader/reader_logic.dart';

/// 生成一张 [w]×[h] 的白底 RGBA 图，[content] 范围内涂黑。
Uint8List canvas(int w, int h, {(int, int, int, int)? content, List<(int, int)> noise = const <(int, int)>[]}) {
  final data = Uint8List(w * h * 4)..fillRange(0, w * h * 4, 255);
  void paint(int x, int y) {
    final i = (y * w + x) * 4;
    data[i] = 0;
    data[i + 1] = 0;
    data[i + 2] = 0;
  }

  if (content case (final l, final t, final r, final b)) {
    for (var y = t; y < b; y++) {
      for (var x = l; x < r; x++) {
        paint(x, y);
      }
    }
  }
  for (final (x, y) in noise) {
    paint(x, y);
  }
  return data;
}

void main() {
  group('点击区域', () {
    test('L 形：中间开菜单，上方和左中是上一页，其余是下一页', () {
      TapAction at(double x, double y) => tapActionAt(x, y, layout: TapZoneLayout.lShape);
      expect(at(0.5, 0.5), TapAction.menu);
      expect(at(0.9, 0.1), TapAction.previous);
      expect(at(0.1, 0.5), TapAction.previous);
      expect(at(0.9, 0.5), TapAction.next);
      expect(at(0.1, 0.9), TapAction.next);
    });

    test('左右与边缘布局', () {
      expect(tapActionAt(0.1, 0.5, layout: TapZoneLayout.leftRight), TapAction.previous);
      expect(tapActionAt(0.5, 0.1, layout: TapZoneLayout.leftRight), TapAction.menu);
      expect(tapActionAt(0.9, 0.9, layout: TapZoneLayout.leftRight), TapAction.next);
      expect(tapActionAt(0.15, 0.5, layout: TapZoneLayout.edge), TapAction.previous);
      expect(tapActionAt(0.3, 0.5, layout: TapZoneLayout.edge), TapAction.menu);
      expect(tapActionAt(0.85, 0.5, layout: TapZoneLayout.edge), TapAction.next);
    });

    test('从右往左读时镜像，反转点击再翻一次', () {
      expect(tapActionAt(0.1, 0.5, layout: TapZoneLayout.leftRight, rightToLeft: true), TapAction.next);
      expect(tapActionAt(0.1, 0.5, layout: TapZoneLayout.leftRight, invert: true), TapAction.next);
      expect(
        tapActionAt(0.1, 0.5, layout: TapZoneLayout.leftRight, rightToLeft: true, invert: true),
        TapAction.previous,
      );
      expect(tapActionAt(0.5, 0.5, layout: TapZoneLayout.lShape, invert: true), TapAction.menu);
    });
  });

  group('颜色矩阵', () {
    List<double> apply(List<double> m, List<double> rgba) => <double>[
      for (var row = 0; row < 4; row++)
        m[row * 5] * rgba[0] + m[row * 5 + 1] * rgba[1] + m[row * 5 + 2] * rgba[2] + m[row * 5 + 3] * rgba[3] + m[row * 5 + 4],
    ];

    test('全部默认时不加滤镜', () {
      expect(readerColorMatrix(), isNull);
    });

    test('灰度让三个通道相等，透明度不变', () {
      final out = apply(readerColorMatrix(grayscale: true)!, <double>[200, 50, 10, 255]);
      expect(out[0], closeTo(out[1], 0.001));
      expect(out[1], closeTo(out[2], 0.001));
      expect(out[3], closeTo(255, 0.001));
    });

    test('反色把白变黑、黑变白', () {
      final m = readerColorMatrix(invert: true)!;
      expect(apply(m, <double>[255, 255, 255, 255]).take(3), everyElement(closeTo(0, 0.001)));
      expect(apply(m, <double>[0, 0, 0, 255]).take(3), everyElement(closeTo(255, 0.001)));
    });

    test('调暗降低亮度', () {
      final out = apply(readerColorMatrix(brightness: 0.5)!, <double>[200, 200, 200, 255]);
      expect(out[0], lessThan(200));
    });
  });

  group('裁白边', () {
    test('找到四周白边以内的内容', () {
      final bounds = detectContentBounds(canvas(100, 100, content: (10, 20, 90, 70)), 100, 100);
      expect(bounds, const ContentBounds(10, 20, 90, 70));
    });

    test('零星噪点不算内容', () {
      final bounds = detectContentBounds(
        canvas(400, 400, content: (50, 50, 350, 350), noise: const <(int, int)>[(2, 2), (397, 397)]),
        400,
        400,
      );
      expect(bounds, const ContentBounds(50, 50, 350, 350));
    });

    test('全白、几乎没有白边或尺寸太小时不裁', () {
      expect(detectContentBounds(canvas(50, 50), 50, 50), isNull);
      expect(detectContentBounds(canvas(100, 100, content: (0, 1, 100, 100)), 100, 100), isNull);
      expect(detectContentBounds(canvas(2, 2), 2, 2), isNull);
    });
  });

  test('倒数第二页算读完', () {
    expect(reachedChapterEnd(2, 5), isFalse);
    expect(reachedChapterEnd(3, 5), isTrue);
    expect(reachedChapterEnd(0, 1), isTrue);
    expect(reachedChapterEnd(0, 0), isFalse);
  });

  group('超长图分块', () {
    test('800×20000 只有按宽度铺满时才分块', () {
      for (final fit in ReaderImageFit.values) {
        final tiles = readerTilesFor(800, 20000, 800, fit: fit);
        expect(tiles?.count, fit == ReaderImageFit.width ? 10 : null, reason: fit.name);
      }
    });

    test('按实际可用宽度判定，缩窄到 327 像素时不再分块', () {
      expect(readerTilesFor(800, 20000, 327, fit: ReaderImageFit.width), isNull);
      expect(readerTilesFor(800, 20000, 328, fit: ReaderImageFit.width)?.width, 328);
    });

    test('目标高度刚好 8192 或宽图仍整页解码', () {
      expect(readerTilesFor(800, 8192, 1080), isNull);
      expect(readerTilesFor(1600, 16384, 800), isNull);
      expect(readerTilesFor(20000, 9000, 1080), isNull);
    });

    test('8193 分块，最后一行不丢失', () {
      final layout = readerTilesFor(800, 8193, 1080)!;
      expect(layout.width, 800);
      expect(layout.count, 5);
      expect(layout.tile(4), (top: 8192, bottom: 8193, sourceTop: 8192, sourceBottom: 8193));
    });

    test('极窄长图不放大，原图与目标的每行都只覆盖一次', () {
      final layout = readerTilesFor(100, 60000, 1080)!;
      expect(layout.width, 100);
      expect(layout.height, 60000);
      expect(layout.count, 30);
      var next = 0;
      for (var index = 0; index < layout.count; index++) {
        final tile = layout.tile(index);
        expect(tile.top, next);
        expect(tile.bottom - tile.top, inInclusiveRange(1, 8192));
        expect(tile.sourceTop, tile.top);
        expect(tile.sourceBottom, tile.bottom);
        next = tile.bottom;
      }
      expect(next, 60000);
    });

    test('非整数缩放以整页比例换算原图边界', () {
      final layout = readerTilesFor(1500, 30001, 800)!;
      expect(layout.width, 800);
      expect(layout.height, 16001);
      var next = 0;
      for (var index = 0; index < layout.count; index++) {
        final tile = layout.tile(index);
        expect(tile.sourceTop, next);
        expect(tile.sourceBottom, closeTo(tile.bottom * 30001 / 16001, 0.5));
        next = tile.sourceBottom;
      }
      expect(next, 30001);
    });

    test('可见区间不含下界行，前后各加一块，离屏时为空', () {
      final layout = readerTilesFor(800, 20000, 800)!;
      expect(layout.visibleTiles(0, 2048), <int>[0, 1]);
      expect(layout.visibleTiles(2048, 4096), <int>[1, 0, 2]);
      expect(layout.visibleTiles(4095, 4097), <int>[1, 2, 0, 3]);
      expect(layout.visibleTiles(19999, 20001), <int>[9, 8]);
      expect(layout.visibleTiles(20000, 21000), isEmpty);
      expect(layout.visibleTiles(-400, 0), isEmpty);
    });
  });

  test('条漫留白：电脑上限制最大宽度，百分比留白更大时按百分比', () {
    // 手机和「不限」传 0，只看百分比。
    expect(webtoonSideInset(400, 0, 0), 0);
    expect(webtoonSideInset(400, 10, 0), 40);
    expect(webtoonSideInset(1920, 0, 900), 510);
    expect(webtoonSideInset(1920, 40, 900), 768);
    // 窗口比上限窄时铺满。
    expect(webtoonSideInset(800, 0, 900), 0);
  });

  test('解码宽度：不超过屏幕，超长图的单纹理预览按上限缩', () {
    expect(decodeWidthFor(800, 1200, 1080), 800);
    expect(decodeWidthFor(2000, 3000, 1080), 1080);
    // 800×20000 的条漫：宽 800 时高 20000 > 8192，宽要缩到 327。
    expect(decodeWidthFor(800, 20000, 1080), 327);
  });
}
