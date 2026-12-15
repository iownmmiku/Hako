import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart' show getCrc32;
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/reader/reader_image.dart';
import 'package:hako/features/reader/reader_logic.dart';
import 'package:material_ui/material_ui.dart';

/// 直接编码 PNG，生成样本时也不要求测试设备支持 20000 高的纹理。
/// 8 位样本每行首像素的红、绿通道记录行号，能检查实际解码了哪些块。
Uint8List _longPng({int bitDepth = 8}) {
  const width = 800;
  const height = 20000;
  final stride = 1 + width * 3 * (bitDepth ~/ 8);
  final rows = ByteData(stride * height);
  for (var row = 0; row < height; row++) {
    rows.setUint16(row * stride + 1, row);
  }
  final png = BytesBuilder()..add(const <int>[137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final crc = getCrc32(data, getCrc32(type.codeUnits));
    png
      ..add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List())
      ..add(type.codeUnits)
      ..add(data)
      ..add((ByteData(4)..setUint32(0, crc)).buffer.asUint8List());
  }

  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, bitDepth)
    ..setUint8(9, 2);
  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', zlib.encode(rows.buffer.asUint8List()));
  chunk('IEND', const <int>[]);
  return png.takeBytes();
}

List<ui.Image> _trackImages(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final created = <ui.Image>[];
  final previous = ui.Image.onCreate;
  ui.Image.onCreate = (image) {
    previous?.call(image);
    created.add(image);
  };
  addTearDown(() => ui.Image.onCreate = previous);
  return created;
}

Future<void> _waitForImages(WidgetTester tester, List<ui.Image> created, int total) async {
  for (var attempt = 0; attempt < 500 && created.length < total; attempt++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('重试'), findsNothing);
  }
  await tester.pump();
  expect(created, hasLength(total));
}

Future<void> _checkFallback(WidgetTester tester, {required bool afterScroll}) async {
  final created = _trackImages(tester);
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  await tester.runAsync(() async {
    final directory = await Directory.systemTemp.createTemp('hako-fallback-');
    try {
      final file = File('${directory.path}/long.png');
      await file.writeAsBytes(_longPng(bitDepth: afterScroll ? 8 : 16));
      var loads = 0;
      Future<void> show(ReaderImageFit fit) async {
        final image = ReaderImage(
          identity: 'fallback',
          load: ({bool forceRefresh = false}) async {
            loads++;
            return file;
          },
          fit: fit,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: fit == ReaderImageFit.contain ? image : SingleChildScrollView(controller: scroll, child: image),
          ),
        );
      }

      await show(ReaderImageFit.width);
      if (afterScroll) {
        await _waitForImages(tester, created, 2);
        expect(created.every((image) => !image.debugDisposed && image.width == 800), isTrue);
        // 首屏两块已显示，换成同尺寸的 16 位 PNG，让滚动后首次请求的新块解码失败。
        await file.writeAsBytes(_longPng(bitDepth: 16));
        scroll.jumpTo(ReaderTileLayout.tileHeight + 100.0);
        await tester.pump();
      }
      await _waitForImages(tester, created, afterScroll ? 3 : 1);
      expect(find.textContaining('加载失败'), findsNothing);
      expect(find.descendant(of: find.byType(ReaderImage), matching: find.byType(CustomPaint)), findsOneWidget);
      expect(loads, 1);
      final image = created.where((image) => !image.debugDisposed).single;
      expect(image.width, decodeWidthFor(800, 20000, 800));
      expect(image.height, inInclusiveRange(1, 8192));
      if (afterScroll) {
        // 换回可分块的文件，再像翻页模式一样增删滚动容器，已回退的页仍应只用单纹理。
        await file.writeAsBytes(_longPng());
        await show(ReaderImageFit.contain);
        await _waitForImages(tester, created, 4);
        await show(ReaderImageFit.width);
        await _waitForImages(tester, created, 5);
        expect(created.where((image) => !image.debugDisposed).single.width, decodeWidthFor(800, 20000, 800));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      expect(created.every((image) => image.debugDisposed), isTrue);
    } finally {
      await directory.delete(recursive: true);
    }
  });
}

void main() {
  testWidgets('同页从整页适应切到铺满宽度再切回，按可用宽度解码并释放旧纹理', (tester) async {
    final created = _trackImages(tester);
    await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp('hako-fit-');
      try {
        final file = await File('${directory.path}/long.png').writeAsBytes(_longPng());
        Future<void> show(ReaderImageFit fit, {double width = 800}) => tester.pumpWidget(
          MaterialApp(
            home: SingleChildScrollView(
              child: Center(
                child: SizedBox(
                  width: width,
                  height: fit == ReaderImageFit.contain ? 900 : null,
                  child: ReaderImage(
                    identity: 'fit',
                    load: ({bool forceRefresh = false}) async => file,
                    fit: fit,
                  ),
                ),
              ),
            ),
          ),
        );

        await show(ReaderImageFit.contain);
        await _waitForImages(tester, created, 1);
        expect(created.single.height, inInclusiveRange(1, 8192));
        expect(created.single.width, decodeWidthFor(800, 20000, 800));

        await show(ReaderImageFit.width);
        await _waitForImages(tester, created, 3);
        expect(created.first.debugDisposed, isTrue);
        for (final tile in created.skip(1)) {
          expect(tile.debugDisposed, isFalse);
          expect(tile.width, 800);
          expect(tile.height, ReaderTileLayout.tileHeight);
        }

        await show(ReaderImageFit.width, width: 320);
        await _waitForImages(tester, created, 4);
        expect(created.take(3).every((image) => image.debugDisposed), isTrue);
        expect(created.last.width, 320);
        expect(created.last.height, inInclusiveRange(1, 8192));

        await show(ReaderImageFit.width);
        await _waitForImages(tester, created, 6);
        await show(ReaderImageFit.contain);
        await _waitForImages(tester, created, 7);
        expect(created.take(6).every((image) => image.debugDisposed), isTrue);
        expect(created.last.width, decodeWidthFor(800, 20000, 800));
        expect(created.last.height, inInclusiveRange(1, 8192));
        await tester.pumpWidget(const SizedBox.shrink());
        expect(created.every((image) => image.debugDisposed), isTrue);
      } finally {
        await directory.delete(recursive: true);
      }
    });
  });

  testWidgets('16 位超长 PNG 直接显示单张缩小纹理', (tester) => _checkFallback(tester, afterScroll: false));

  testWidgets('滚动后新块解码失败时整页回退并释放旧块', (tester) => _checkFallback(tester, afterScroll: true));

  testWidgets('加载文件失败仍显示错误页，点击重试才强制刷新', (tester) async {
    final attempts = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderImage(
            identity: 'missing',
            load: ({bool forceRefresh = false}) async {
              attempts.add(forceRefresh);
              throw const FileSystemException('文件不存在');
            },
            fit: ReaderImageFit.contain,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('加载失败'), findsOneWidget);
    expect(attempts, <bool>[false]);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(attempts, <bool>[false, true]);
  });

  testWidgets('超长 PNG 仅解码视口和上下各一块，滚动和离开页面释放旧纹理', (tester) async {
    final created = _trackImages(tester);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);

    await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp('hako-tiles-');
      try {
        final file = await File('${directory.path}/long.png').writeAsBytes(_longPng());
        await tester.pumpWidget(
          MaterialApp(
            home: SingleChildScrollView(
              controller: scroll,
              child: ReaderImage(
                identity: 'long',
                load: ({bool forceRefresh = false}) async => file,
                fit: ReaderImageFit.width,
              ),
            ),
          ),
        );

        Future<void> checkTiles(List<int> expected, int total) async {
          await _waitForImages(tester, created, total);
          final rows = <int>[];
          for (final image in created.where((image) => !image.debugDisposed)) {
            expect(image.width, 800);
            expect(image.height, inInclusiveRange(1, 8192));
            final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
            final top = data!.getUint16(0);
            rows.add(top);
            expect(data.getUint16((image.height - 1) * 800 * 4), top + image.height - 1);
          }
          expect(rows, unorderedEquals(expected));
        }

        const step = ReaderTileLayout.tileHeight;
        await checkTiles(<int>[0, step], 2);
        expect(tester.getSize(find.byType(ReaderImage)), const Size(800, 20000));
        scroll.jumpTo(5 * step + 100);
        await tester.pump();
        await checkTiles(<int>[4 * step, 5 * step, 6 * step], 5);
        expect(created.take(2).every((image) => image.debugDisposed), isTrue);
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await tester.pump();
        await checkTiles(<int>[8 * step, 9 * step], 7);
        expect(created.any((image) => image.height == 20000 - 9 * step), isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
        expect(created.every((image) => image.debugDisposed), isTrue);
      } finally {
        await directory.delete(recursive: true);
      }
    });
  });
}
