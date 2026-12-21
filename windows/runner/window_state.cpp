#include "window_state.h"

#include <shlobj.h>

#include <cstdint>
#include <string>

namespace {

// window.dat：魔数、版本，然后是常规位置（工作区坐标、物理像素）和是否最大化。
struct SavedPlacement {
  uint32_t magic = 0;
  uint32_t version = 0;
  int32_t left = 0;
  int32_t top = 0;
  int32_t right = 0;
  int32_t bottom = 0;
  int32_t maximized = 0;
};

constexpr uint32_t kMagic = 0x57504B48;  // "HKPW"
constexpr uint32_t kVersion = 1;

// 太小的记录不用，免得窗口小到不好操作。
constexpr LONG kMinWidth = 360;
constexpr LONG kMinHeight = 240;

// 和 path_provider 在 Windows 上用的应用数据目录一致：%APPDATA%\<CompanyName>\<ProductName>，见 Runner.rc。
std::wstring StateFile(bool create_folders) {
  PWSTR roaming = nullptr;
  if (FAILED(::SHGetKnownFolderPath(FOLDERID_RoamingAppData, KF_FLAG_DEFAULT, nullptr, &roaming))) {
    return std::wstring();
  }
  std::wstring folder = std::wstring(roaming) + L"\\com.miku";
  ::CoTaskMemFree(roaming);
  if (create_folders) ::CreateDirectoryW(folder.c_str(), nullptr);
  folder += L"\\Hako";
  if (create_folders) ::CreateDirectoryW(folder.c_str(), nullptr);
  return folder + L"\\window.dat";
}

bool ReadPlacement(SavedPlacement* out) {
  const std::wstring path = StateFile(false);
  if (path.empty()) return false;
  HANDLE file = ::CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                              FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) return false;
  DWORD read = 0;
  const BOOL ok = ::ReadFile(file, out, sizeof(*out), &read, nullptr);
  ::CloseHandle(file);
  return ok && read == sizeof(*out) && out->magic == kMagic && out->version == kVersion;
}

void WritePlacement(const SavedPlacement& data) {
  const std::wstring path = StateFile(true);
  if (path.empty()) return;
  HANDLE file = ::CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL,
                              nullptr);
  if (file == INVALID_HANDLE_VALUE) return;
  DWORD written = 0;
  ::WriteFile(file, &data, sizeof(data), &written, nullptr);
  ::CloseHandle(file);
}

}  // namespace

WindowState::WindowState(HWND window) : window_(window) {}

void WindowState::Restore() {
  SavedPlacement saved;
  if (!ReadPlacement(&saved)) return;
  RECT rect = {};
  rect.left = saved.left;
  rect.top = saved.top;
  rect.right = saved.right;
  rect.bottom = saved.bottom;
  if (rect.right - rect.left < kMinWidth || rect.bottom - rect.top < kMinHeight) return;
  if (::MonitorFromRect(&rect, MONITOR_DEFAULTTONULL) == nullptr) return;

  WINDOWPLACEMENT placement = {sizeof(WINDOWPLACEMENT)};
  if (!::GetWindowPlacement(window_, &placement)) return;
  placement.flags = 0;
  placement.showCmd = SW_HIDE;
  placement.rcNormalPosition = rect;
  restoring_ = true;
  ::SetWindowPlacement(window_, &placement);
  restoring_ = false;
  show_maximized_ = saved.maximized != 0;
}

void WindowState::Show() const {
  ::ShowWindow(window_, show_maximized_ ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL);
}

void WindowState::Save() const {
  WINDOWPLACEMENT placement = saved_placement_;
  if (!full_screen_) {
    placement.length = sizeof(WINDOWPLACEMENT);
    if (!::GetWindowPlacement(window_, &placement)) return;
  }
  const bool maximized =
      placement.showCmd == SW_SHOWMAXIMIZED ||
      (placement.showCmd == SW_SHOWMINIMIZED && (placement.flags & WPF_RESTORETOMAXIMIZED) != 0);
  SavedPlacement data;
  data.magic = kMagic;
  data.version = kVersion;
  data.left = placement.rcNormalPosition.left;
  data.top = placement.rcNormalPosition.top;
  data.right = placement.rcNormalPosition.right;
  data.bottom = placement.rcNormalPosition.bottom;
  data.maximized = maximized ? 1 : 0;
  WritePlacement(data);
}

bool WindowState::SetFullScreen(bool on) {
  if (on == full_screen_) return full_screen_;
  if (on) {
    WINDOWPLACEMENT placement = {sizeof(WINDOWPLACEMENT)};
    MONITORINFO monitor = {sizeof(MONITORINFO)};
    if (!::GetWindowPlacement(window_, &placement) ||
        !::GetMonitorInfoW(::MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST), &monitor)) {
      return false;
    }
    saved_placement_ = placement;
    saved_style_ = ::GetWindowLongPtrW(window_, GWL_STYLE);
    ::SetWindowLongPtrW(window_, GWL_STYLE, saved_style_ & ~static_cast<LONG_PTR>(WS_OVERLAPPEDWINDOW));
    const RECT& area = monitor.rcMonitor;
    ::SetWindowPos(window_, HWND_TOP, area.left, area.top, area.right - area.left, area.bottom - area.top,
                   SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
    full_screen_ = true;
  } else {
    ::SetWindowLongPtrW(window_, GWL_STYLE, saved_style_);
    ::SetWindowPlacement(window_, &saved_placement_);
    ::SetWindowPos(window_, nullptr, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
    full_screen_ = false;
  }
  return full_screen_;
}
