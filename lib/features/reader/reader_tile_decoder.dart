import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show BackgroundIsolateBinaryMessenger;

import '../../core/platform/system_bridge.dart';
import '../../core/platform/windows_image.dart';
import 'reader_logic.dart';

/// Android 交给系统区域解码器判断，Windows 先问系统解码器。其他情况只读到 PNG 的 IHDR 数据末尾。
Future<bool> supportsReaderTiles(File file, int imageWidth, int imageHeight) async {
  if (SystemBridge.supported) return true;
  if (Platform.isWindows && await _windowsSupports(file.path, imageWidth, imageHeight)) return true;
  final input = await file.open();
  try {
    return _supportsPngRegion(await input.read(29), imageWidth);
  } finally {
    await input.close();
  }
}

/// 单独成函数，传给 isolate 的闭包只带这几个参数。
Future<bool> _windowsSupports(String path, int width, int height) =>
    Isolate.run(() => WindowsImage.open()?.supports(path, width, height) ?? false);

bool _supportsPngRegion(Uint8List bytes, int imageWidth) {
  if (bytes.length < 29) return false;
  final header = ByteData.sublistView(bytes);
  return header.getUint32(0) == 0x89504e47 &&
      header.getUint32(4) == 0x0d0a1a0a &&
      header.getUint32(12) == 0x49484452 &&
      header.getUint32(16) == imageWidth &&
      bytes[24] == 8 &&
      (bytes[25] == 2 || bytes[25] == 6) &&
      bytes[28] == 0;
}

/// 一次只跨 isolate 传回一块预乘 RGBA，不传递整页像素或界面对象。
Future<Uint8List> decodeTilePixels(String path, ReaderTileLayout layout, int index) {
  final tile = layout.tile(index);
  final height = tile.bottom - tile.top;
  final token = ui.RootIsolateToken.instance!;
  return Isolate.run<Uint8List>(() async {
    if (SystemBridge.supported) {
      BackgroundIsolateBinaryMessenger.ensureInitialized(token);
      final region = await const SystemBridge().readImageRegion(
        path,
        tile.sourceTop,
        tile.sourceBottom,
        layout.width,
        height,
      );
      if (region != null) return region;
    }
    final region = WindowsImage.open()?.readRegion(
      path,
      imageWidth: layout.imageWidth,
      imageHeight: layout.imageHeight,
      top: tile.sourceTop,
      bottom: tile.sourceBottom,
      width: layout.width,
      height: height,
    );
    if (region != null) return region;
    return _pngRegion(path, layout.imageWidth, tile.sourceTop, tile.sourceBottom, layout.width, height);
  });
}

/// 仅在主 isolate 创建引擎纹理，不再解码或缩放原图。
Future<ui.Image> createTileImage(Uint8List pixels, int width, int height) async {
  if (pixels.length != width * height * 4) throw const FormatException('分块像素大小不匹配');
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  try {
    descriptor = ui.ImageDescriptor.raw(buffer, width: width, height: height, pixelFormat: ui.PixelFormat.rgba8888);
    codec = await descriptor.instantiateCodec();
    return (await codec.getNextFrame()).image;
  } finally {
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}

/// 没有系统区域解码器可用时，按扫描线读取非交错的 8 位 RGB/RGBA PNG。
/// PNG 的行滤波依赖上一行，必须从头推到目标行，但只需保留两行和输出块。
Future<Uint8List> _pngRegion(String path, int imageWidth, int top, int bottom, int width, int height) async {
  final bytes = File(path).readAsBytesSync();
  if (!_supportsPngRegion(bytes, imageWidth)) {
    throw const FormatException('当前平台不支持该格式的区域解码');
  }
  final channels = bytes[25] == 6 ? 4 : 3;
  var previous = Uint8List(imageWidth * channels + 1);
  var row = Uint8List(previous.length);
  final result = Uint8List(width * height * 4);
  var filled = 0;
  var sourceRow = 0;
  var targetRow = 0;
  await for (final chunk in zlib.decoder.bind(_pngData(bytes))) {
    var offset = 0;
    while (offset < chunk.length) {
      final length = math.min(row.length - filled, chunk.length - offset);
      row.setRange(filled, filled + length, chunk, offset);
      offset += length;
      filled += length;
      if (filled < row.length) continue;
      filled = 0;
      _unfilter(row, previous, channels);
      if (sourceRow == top + (2 * targetRow + 1) * (bottom - top) ~/ (2 * height)) {
        var dest = targetRow * width * 4;
        for (var column = 0; column < width; column++) {
          final pixel = 1 + ((2 * column + 1) * imageWidth ~/ (2 * width)) * channels;
          final alpha = channels == 4 ? row[pixel + 3] : 255;
          result[dest++] = (row[pixel] * alpha + 127) ~/ 255;
          result[dest++] = (row[pixel + 1] * alpha + 127) ~/ 255;
          result[dest++] = (row[pixel + 2] * alpha + 127) ~/ 255;
          result[dest++] = alpha;
        }
        if (++targetRow == height) return result;
      }
      (previous, row) = (row, previous);
      sourceRow++;
    }
  }
  throw const FormatException('PNG 数据不完整');
}

/// 将连续的 IDAT 交给同一个解压器，小批量输入，避免高压缩率图片一次展开整页。
Stream<List<int>> _pngData(Uint8List bytes) async* {
  final data = ByteData.sublistView(bytes);
  for (var offset = 8; offset + 12 <= bytes.length;) {
    final end = offset + 8 + data.getUint32(offset);
    if (data.getUint32(offset + 4) == 0x49444154) {
      for (var start = offset + 8; start < end; start += 4096) {
        yield Uint8List.sublistView(bytes, start, math.min(start + 4096, end));
      }
    }
    offset = end + 4;
  }
}

void _unfilter(Uint8List row, Uint8List previous, int channels) {
  final filter = row[0];
  if (filter == 0) return;
  for (var index = 1; index < row.length; index++) {
    final left = index > channels ? row[index - channels] : 0;
    final up = previous[index];
    final corner = index > channels ? previous[index - channels] : 0;
    row[index] += switch (filter) {
      1 => left,
      2 => up,
      3 => (left + up) ~/ 2,
      4 => _paeth(left, up, corner),
      _ => throw const FormatException('PNG 行滤波类型无效'),
    };
  }
}

int _paeth(int left, int up, int corner) {
  final prediction = left + up - corner;
  final fromLeft = (prediction - left).abs();
  final fromUp = (prediction - up).abs();
  final fromCorner = (prediction - corner).abs();
  if (fromLeft <= fromUp && fromLeft <= fromCorner) return left;
  return fromUp <= fromCorner ? up : corner;
}
