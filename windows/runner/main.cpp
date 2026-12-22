#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

// 窗口标题“次元匣”。
constexpr wchar_t kWindowTitle[] = L"\u6B21\u5143\u5323";

// 和 win32_window.cpp 里注册的窗口类同名。
constexpr wchar_t kWindowClass[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

// 切到已经打开的窗口；最小化时先还原，开着文件对话框时切到对话框。
void ActivateWindow(HWND window) {
  if (::IsIconic(window)) {
    ::ShowWindowAsync(window, SW_RESTORE);
  }
  ::SetForegroundWindow(::GetLastActivePopup(window));
}

// 同一个用户只运行一份：两份程序共用一个数据库，同时写会报错，下载队列也会重复执行。
//
// 返回 true 表示本进程可以继续启动。已经有一份在运行时切到它的窗口并返回 false。
// 互斥量不主动释放，进程退出时由系统收回。
bool AcquireSingleInstance() {
  const HANDLE mutex = ::CreateMutexW(nullptr, FALSE, L"Local\\com.miku.hako");
  if (mutex == nullptr) {
    return true;
  }
  // 拿不到互斥量又没有窗口，说明那一份正在启动或正在退出，等它出现窗口或退出。
  for (int attempt = 0; attempt < 100; ++attempt) {
    const DWORD wait = ::WaitForSingleObject(mutex, attempt == 0 ? 0 : 100);
    if (wait == WAIT_OBJECT_0 || wait == WAIT_ABANDONED) {
      return true;
    }
    const HWND window = ::FindWindowW(kWindowClass, kWindowTitle);
    if (window != nullptr && ::IsWindowVisible(window)) {
      ActivateWindow(window);
      return false;
    }
  }
  return false;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  if (!AcquireSingleInstance()) {
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(80, 60);
  Win32Window::Size size(1280, 820);
  if (!window.Create(kWindowTitle, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
