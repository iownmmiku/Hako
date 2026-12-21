#ifndef RUNNER_SYSTEM_CHANNEL_H_
#define RUNNER_SYSTEM_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>

#include "window_state.h"

struct ISpVoice;

// 应用自己的 hako/system 通道在 Windows 上的实现。
//
// 安卓那边的 MainActivity.kt 处理同一个通道。这里只实现桌面上有意义的几项：
// 打开链接、选文件、存文件、读系统代理、剩余空间、阅读时保持亮屏、朗读、窗口全屏，
// 以及用外部播放器或浏览器打开视频。其余方法回 notImplemented，
// Dart 端会当作“当前平台做不到”处理。
class SystemChannel {
 public:
  // |window_state| 由窗口持有，要比通道活得久。
  SystemChannel(flutter::BinaryMessenger* messenger, HWND window, WindowState* window_state);
  ~SystemChannel();

  SystemChannel(const SystemChannel&) = delete;
  SystemChannel& operator=(const SystemChannel&) = delete;

  // 顶层窗口的消息先交给这里；处理了返回 true。
  bool HandleWindowMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  using Result = std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>;

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      Result result);

  void PickFile(const flutter::EncodableMap* args, Result result);
  void SaveFile(const flutter::EncodableMap* args, Result result);
  void ReadAloud(const std::wstring& text, Result result);
  void StopReading();
  void FinishReading(bool ok);

  HWND window_;
  WindowState* window_state_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  // 朗读：语音对象在平台线程上异步播报，读完通过窗口消息通知。
  ISpVoice* voice_ = nullptr;
  unsigned long speech_stream_ = 0;
  Result pending_speech_;
};

#endif  // RUNNER_SYSTEM_CHANNEL_H_
