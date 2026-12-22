// 长图分块解码：用系统自带的 WIC 只取原图的若干行，供阅读器按块显示。
//
// 安卓上同样的事由 MainActivity.kt 的 readImageRegion 做。这里不走 hako/system 通道，
// 而是导出一个 C 函数，由 Dart 的后台 isolate 经 dart:ffi 直接调用
// （lib/core/platform/windows_image.dart），解码期间不占用界面线程。

#include <wincodec.h>
#include <windows.h>
#include <wrl/client.h>

#include <cstdint>

namespace {

using Microsoft::WRL::ComPtr;

// 单块输出的边长上限，防止参数出错时申请过大的内存。
constexpr int32_t kMaxSide = 16384;

// 调用方是 Dart 的线程池线程，COM 需要自己初始化；已经按别的方式初始化过时直接沿用。
class ComScope {
 public:
  ComScope() : owned_(SUCCEEDED(::CoInitializeEx(nullptr, COINIT_MULTITHREADED))) {}
  ~ComScope() {
    if (owned_) ::CoUninitialize();
  }
  ComScope(const ComScope&) = delete;
  ComScope& operator=(const ComScope&) = delete;

 private:
  const bool owned_;
};

// 带旋转标记的照片：Flutter 会先摆正再显示，WIC 给的是未摆正的行，两边对不上。
bool IsRotated(IWICBitmapFrameDecode* frame) {
  ComPtr<IWICMetadataQueryReader> metadata;
  if (FAILED(frame->GetMetadataQueryReader(&metadata))) return false;
  PROPVARIANT value;
  ::PropVariantInit(&value);
  const bool rotated = SUCCEEDED(metadata->GetMetadataByName(L"System.Photo.Orientation", &value)) &&
                       value.vt == VT_UI2 && value.uiVal > 1;
  ::PropVariantClear(&value);
  return rotated;
}

bool ReadRegion(IWICImagingFactory* factory, IWICBitmapFrameDecode* frame, const WICRect& area, UINT width,
                UINT height, uint8_t* pixels) {
  // 先统一成预乘 RGBA 再裁剪和缩放：调色板图片不能直接缩放。WIC 逐级按需取行，不会展开整张图。
  ComPtr<IWICBitmapSource> source;
  if (FAILED(::WICConvertBitmapSource(GUID_WICPixelFormat32bppPRGBA, frame, &source))) return false;
  ComPtr<IWICBitmapClipper> clipper;
  if (FAILED(factory->CreateBitmapClipper(&clipper)) || FAILED(clipper->Initialize(source.Get(), &area))) {
    return false;
  }
  source = clipper;
  if (width != static_cast<UINT>(area.Width) || height != static_cast<UINT>(area.Height)) {
    ComPtr<IWICBitmapScaler> scaler;
    if (FAILED(factory->CreateBitmapScaler(&scaler)) ||
        FAILED(scaler->Initialize(source.Get(), width, height, WICBitmapInterpolationModeFant)) ||
        FAILED(::WICConvertBitmapSource(GUID_WICPixelFormat32bppPRGBA, scaler.Get(), source.ReleaseAndGetAddressOf()))) {
      return false;
    }
  }
  const UINT stride = width * 4;
  return SUCCEEDED(source->CopyPixels(nullptr, stride, stride * height, pixels));
}

}  // namespace

// 读取 |path| 的 [top, bottom) 行，缩放成 |width| x |height| 的预乘 RGBA 写进 |pixels|，成功返回 1。
//
// |image_width|、|image_height| 是 Flutter 解析出的原图大小，和 WIC 看到的不一致时返回 0。
// |pixels| 为空时只检查这张图能不能分块读，不解码。
extern "C" __declspec(dllexport) int32_t HakoReadImageRegion(const wchar_t* path, int32_t image_width,
                                                             int32_t image_height, int32_t top, int32_t bottom,
                                                             int32_t width, int32_t height, uint8_t* pixels) {
  const ComScope com;
  ComPtr<IWICImagingFactory> factory;
  ComPtr<IWICBitmapDecoder> decoder;
  ComPtr<IWICBitmapFrameDecode> frame;
  UINT actual_width = 0;
  UINT actual_height = 0;
  if (FAILED(::CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory))) ||
      FAILED(factory->CreateDecoderFromFilename(path, nullptr, GENERIC_READ, WICDecodeMetadataCacheOnDemand,
                                                &decoder)) ||
      FAILED(decoder->GetFrame(0, &frame)) || FAILED(frame->GetSize(&actual_width, &actual_height))) {
    return 0;
  }
  if (image_width <= 0 || image_height <= 0 || actual_width != static_cast<UINT>(image_width) ||
      actual_height != static_cast<UINT>(image_height) || IsRotated(frame.Get())) {
    return 0;
  }
  if (pixels == nullptr) return 1;
  if (top < 0 || bottom <= top || bottom > image_height || width <= 0 || width > kMaxSide || height <= 0 ||
      height > kMaxSide) {
    return 0;
  }
  const WICRect area = {0, top, image_width, bottom - top};
  return ReadRegion(factory.Get(), frame.Get(), area, static_cast<UINT>(width), static_cast<UINT>(height), pixels) ? 1
                                                                                                                 : 0;
}
