import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

typedef _ReadRegionNative = Int32 Function(Pointer<Uint16>, Int32, Int32, Int32, Int32, Int32, Int32, Pointer<Uint8>);
typedef _ReadRegion = int Function(Pointer<Uint16>, int, int, int, int, int, int, Pointer<Uint8>);

/// Windows 上用系统解码器（WIC）读取长图的一段，原生部分在 windows/runner/image_region.cpp。
///
/// 支持系统装有解码器的格式：JPEG 和 PNG 自带，WebP 要靠系统的「WebP 映像扩展」。
/// 方法都是同步的，解码要花上百毫秒，请在后台 isolate 里创建和调用。
class WindowsImage {
  WindowsImage._(this._read);

  final _ReadRegion _read;

  static final DynamicLibrary _ole = DynamicLibrary.open('ole32.dll');
  static final _alloc = _ole.lookupFunction<Pointer<Void> Function(Size), Pointer<Void> Function(int)>(
    'CoTaskMemAlloc',
  );
  static final _free = _ole.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('CoTaskMemFree');

  /// 不是 Windows，或者程序里没有这个函数（例如跑测试的 flutter_tester）时返回 null。
  static WindowsImage? open([DynamicLibrary? library]) {
    if (!Platform.isWindows) return null;
    final program = library ?? DynamicLibrary.executable();
    const name = 'HakoReadImageRegion';
    if (!program.providesSymbol(name)) return null;
    return WindowsImage._(program.lookupFunction<_ReadRegionNative, _ReadRegion>(name));
  }

  /// 这张图能不能分块读。[width]、[height] 是 Flutter 解析出的原图大小。
  bool supports(String path, int width, int height) =>
      _withPath(path, (name) => _read(name, width, height, 0, 0, 0, 0, nullptr)) != 0;

  /// 读取原图的 [top, bottom) 行，返回缩放成 [width] x [height] 的预乘 RGBA 像素；读不了时返回 null。
  Uint8List? readRegion(
    String path, {
    required int imageWidth,
    required int imageHeight,
    required int top,
    required int bottom,
    required int width,
    required int height,
  }) {
    final length = width * height * 4;
    final pixels = _allocate<Uint8>(length);
    try {
      final ok = _withPath(path, (name) => _read(name, imageWidth, imageHeight, top, bottom, width, height, pixels));
      return ok == 0 ? null : Uint8List.fromList(pixels.asTypedList(length));
    } finally {
      _free(pixels.cast());
    }
  }

  static int _withPath(String path, int Function(Pointer<Uint16> name) body) {
    final units = path.codeUnits;
    final name = _allocate<Uint16>((units.length + 1) * 2);
    try {
      name.asTypedList(units.length + 1)
        ..setAll(0, units)
        ..[units.length] = 0;
      return body(name);
    } finally {
      _free(name.cast());
    }
  }

  static Pointer<T> _allocate<T extends NativeType>(int bytes) {
    final memory = _alloc(bytes);
    if (memory == nullptr) throw const OutOfMemoryError();
    return memory.cast();
  }
}
