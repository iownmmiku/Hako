#ifndef RUNNER_WINDOW_STATE_H_
#define RUNNER_WINDOW_STATE_H_

#include <windows.h>

// 主窗口的位置记忆和全屏切换。
//
// 关闭时把窗口的常规位置和是否最大化存进 %APPDATA%\com.miku\Hako\window.dat，
// 下次启动、窗口还没显示时按它摆好；记录不在任何屏幕上（例如拔掉了副屏）时用默认位置。
// 全屏是去掉边框后铺满当前屏幕，退出时恢复进入前的位置和最大化状态。
class WindowState {
 public:
  explicit WindowState(HWND window);

  WindowState(const WindowState&) = delete;
  WindowState& operator=(const WindowState&) = delete;

  // 窗口创建后、显示前调用。
  void Restore();

  // 第一次显示窗口：上次关闭时是最大化就最大化显示。
  void Show() const;

  // 关闭窗口前调用。全屏时记进入全屏前的位置。
  void Save() const;

  // 进入或退出全屏，返回切换后是不是全屏。
  bool SetFullScreen(bool on);

  // 恢复位置期间窗口可能跨到 DPI 不同的屏幕上，这时不按系统建议缩放，保持记下的像素大小。
  bool restoring() const { return restoring_; }

 private:
  HWND window_;
  bool restoring_ = false;
  bool show_maximized_ = false;
  bool full_screen_ = false;
  LONG_PTR saved_style_ = 0;
  WINDOWPLACEMENT saved_placement_ = {sizeof(WINDOWPLACEMENT)};
};

#endif  // RUNNER_WINDOW_STATE_H_
