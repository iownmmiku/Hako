#include "system_channel.h"

#include <flutter/standard_method_codec.h>
#include <sapi.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <winhttp.h>

#include <cwchar>
#include <utility>
#include <variant>
#include <vector>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

// 语音读完时 SAPI 发给顶层窗口的消息。
constexpr UINT kSpeechMessage = WM_APP + 0x48;

std::wstring Widen(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int size = static_cast<int>(utf8.size());
  const int length = ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), size, nullptr, 0);
  if (length <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(length), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), size, out.data(), length);
  return out;
}

std::string Narrow(const std::wstring& utf16) {
  if (utf16.empty()) return std::string();
  const int size = static_cast<int>(utf16.size());
  const int length = ::WideCharToMultiByte(CP_UTF8, 0, utf16.data(), size, nullptr, 0, nullptr, nullptr);
  if (length <= 0) return std::string();
  std::string out(static_cast<size_t>(length), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, utf16.data(), size, out.data(), length, nullptr, nullptr);
  return out;
}

// ─────────────── 读参数 ───────────────

const EncodableValue* FindArg(const EncodableMap* args, const char* key) {
  if (args == nullptr) return nullptr;
  const auto it = args->find(EncodableValue(key));
  return it == args->end() ? nullptr : &it->second;
}

std::string StringArg(const EncodableMap* args, const char* key) {
  const auto* text = std::get_if<std::string>(FindArg(args, key));
  return text == nullptr ? std::string() : *text;
}

bool BoolArg(const EncodableMap* args, const char* key) {
  const auto* flag = std::get_if<bool>(FindArg(args, key));
  return flag != nullptr && *flag;
}

std::vector<std::string> StringListArg(const EncodableMap* args, const char* key) {
  std::vector<std::string> out;
  const auto* list = std::get_if<EncodableList>(FindArg(args, key));
  if (list == nullptr) return out;
  for (const auto& item : *list) {
    if (const auto* text = std::get_if<std::string>(&item)) out.push_back(*text);
  }
  return out;
}

std::vector<std::pair<std::wstring, std::wstring>> StringMapArg(const EncodableMap* args, const char* key) {
  std::vector<std::pair<std::wstring, std::wstring>> out;
  const auto* map = std::get_if<EncodableMap>(FindArg(args, key));
  if (map == nullptr) return out;
  for (const auto& [name, value] : *map) {
    const auto* name_text = std::get_if<std::string>(&name);
    const auto* value_text = std::get_if<std::string>(&value);
    if (name_text != nullptr && value_text != nullptr) out.emplace_back(Widen(*name_text), Widen(*value_text));
  }
  return out;
}

// ─────────────── 打开链接 ───────────────

bool StartsWithNoCase(const std::wstring& text, const wchar_t* prefix) {
  const size_t length = std::wcslen(prefix);
  return text.size() >= length && ::_wcsnicmp(text.c_str(), prefix, length) == 0;
}

bool IsWebUrl(const std::wstring& url) {
  return StartsWithNoCase(url, L"http://") || StartsWithNoCase(url, L"https://");
}

// 只放行网页、磁力和邮件链接。来源脚本给的地址不可信，不能把本地路径或别的协议交给系统去执行。
bool IsOpenableUrl(const std::wstring& url) {
  if (url.empty() || url.size() > 8192) return false;
  for (const wchar_t c : url) {
    if (c < 0x20 || c == 0x7f) return false;
  }
  return IsWebUrl(url) || StartsWithNoCase(url, L"magnet:?") || StartsWithNoCase(url, L"mailto:");
}

bool OpenWithShell(const std::wstring& url) {
  if (!IsOpenableUrl(url)) return false;
  const auto code = reinterpret_cast<INT_PTR>(
      ::ShellExecuteW(nullptr, L"open", url.c_str(), nullptr, nullptr, SW_SHOWNORMAL));
  return code > 32;
}

std::vector<std::wstring> SplitLines(const std::wstring& text) {
  std::vector<std::wstring> lines;
  size_t start = 0;
  while (start <= text.size()) {
    size_t end = text.find(L'\n', start);
    if (end == std::wstring::npos) end = text.size();
    std::wstring line = text.substr(start, end - start);
    while (!line.empty() && (line.back() == L'\r' || line.back() == L' ')) line.pop_back();
    if (!line.empty()) lines.push_back(std::move(line));
    start = end + 1;
  }
  return lines;
}

// ─────────────── 外部播放器 ───────────────

enum class Player { kNone, kMpv, kVlc, kPotPlayer };

struct PlayerPath {
  Player kind = Player::kNone;
  std::wstring path;
};

bool FileExists(const std::wstring& path) {
  if (path.empty()) return false;
  const DWORD attributes = ::GetFileAttributesW(path.c_str());
  return attributes != INVALID_FILE_ATTRIBUTES && (attributes & FILE_ATTRIBUTE_DIRECTORY) == 0;
}

std::wstring RegistryString(HKEY root, const wchar_t* key, const wchar_t* value) {
  wchar_t buffer[1024];
  DWORD size = sizeof(buffer);
  if (::RegGetValueW(root, key, value, RRF_RT_REG_SZ | RRF_RT_REG_EXPAND_SZ, nullptr, buffer, &size) !=
      ERROR_SUCCESS) {
    return std::wstring();
  }
  std::wstring text(buffer);
  if (text.size() >= 2 && text.front() == L'"' && text.back() == L'"') text = text.substr(1, text.size() - 2);
  return text;
}

// 安装程序在“App Paths”里登记的位置。
std::wstring AppPath(const wchar_t* exe) {
  std::wstring key = L"SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths\\";
  key += exe;
  for (HKEY root : {HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE}) {
    std::wstring path = RegistryString(root, key.c_str(), nullptr);
    if (FileExists(path)) return path;
  }
  return std::wstring();
}

// 只在 PATH 列出的目录里找，不找当前目录。
std::wstring FindInPath(const wchar_t* exe) {
  const DWORD needed = ::GetEnvironmentVariableW(L"PATH", nullptr, 0);
  if (needed == 0) return std::wstring();
  std::wstring paths(needed, L'\0');
  const DWORD written = ::GetEnvironmentVariableW(L"PATH", paths.data(), needed);
  paths.resize(written);
  size_t start = 0;
  while (start <= paths.size()) {
    size_t end = paths.find(L';', start);
    if (end == std::wstring::npos) end = paths.size();
    std::wstring dir = paths.substr(start, end - start);
    start = end + 1;
    if (dir.size() >= 2 && dir.front() == L'"' && dir.back() == L'"') dir = dir.substr(1, dir.size() - 2);
    if (dir.empty() || (dir[0] != L'\\' && (dir.size() < 3 || dir[1] != L':'))) continue;
    if (dir.back() != L'\\') dir += L'\\';
    std::wstring candidate = dir + exe;
    if (FileExists(candidate)) return candidate;
  }
  return std::wstring();
}

PlayerPath FindPlayer() {
  {
    std::wstring path = AppPath(L"mpv.exe");
    if (path.empty()) path = FindInPath(L"mpv.exe");
    if (!path.empty()) return {Player::kMpv, path};
  }
  {
    std::wstring path = AppPath(L"vlc.exe");
    if (path.empty()) {
      const std::wstring dir = RegistryString(HKEY_LOCAL_MACHINE, L"SOFTWARE\\VideoLAN\\VLC", L"InstallDir");
      if (!dir.empty() && FileExists(dir + L"\\vlc.exe")) path = dir + L"\\vlc.exe";
    }
    if (path.empty()) path = FindInPath(L"vlc.exe");
    if (!path.empty()) return {Player::kVlc, path};
  }
  for (const wchar_t* exe : {L"PotPlayerMini64.exe", L"PotPlayerMini.exe"}) {
    const std::wstring path = AppPath(exe);
    if (!path.empty()) return {Player::kPotPlayer, path};
  }
  const std::wstring pot = RegistryString(HKEY_CURRENT_USER, L"SOFTWARE\\DAUM\\PotPlayer64", L"ProgramPath");
  if (FileExists(pot)) return {Player::kPotPlayer, pot};
  return {};
}

// 按 CommandLineToArgvW 的规则给参数加引号。
void AppendArgument(std::wstring& line, const std::wstring& arg) {
  if (!line.empty()) line += L' ';
  line += L'"';
  size_t backslashes = 0;
  for (const wchar_t c : arg) {
    if (c == L'\\') {
      ++backslashes;
      continue;
    }
    if (c == L'"') {
      line.append(backslashes * 2 + 1, L'\\');
    } else {
      line.append(backslashes, L'\\');
    }
    line += c;
    backslashes = 0;
  }
  line.append(backslashes * 2, L'\\');
  line += L'"';
}

bool Launch(const std::wstring& exe, const std::vector<std::wstring>& args) {
  std::wstring line;
  AppendArgument(line, exe);
  for (const auto& arg : args) AppendArgument(line, arg);
  if (line.size() >= 32000) return false;
  std::vector<wchar_t> buffer(line.begin(), line.end());
  buffer.push_back(L'\0');
  STARTUPINFOW startup = {};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process = {};
  if (!::CreateProcessW(exe.c_str(), buffer.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr, &startup,
                        &process)) {
    return false;
  }
  ::CloseHandle(process.hThread);
  ::CloseHandle(process.hProcess);
  return true;
}

// 电脑版没有内置播放器：视频直链交给 mpv、VLC 或 PotPlayer，找不到就用浏览器打开第一集；
// 磁力链接交给系统里登记的 BT 软件；网页源打开对应网页。
bool OpenMedia(const EncodableMap* args) {
  const std::string mode = StringArg(args, "mode");
  const std::vector<std::wstring> urls = SplitLines(Widen(StringArg(args, "url")));
  if (urls.empty() || mode == "history") return false;
  if (mode != "video") return OpenWithShell(urls.front());

  std::vector<std::wstring> playable;
  for (const auto& url : urls) {
    if (IsWebUrl(url) && IsOpenableUrl(url)) playable.push_back(url);
  }
  if (playable.empty()) return false;
  const auto headers = StringMapArg(args, "headers");
  const PlayerPath player = FindPlayer();
  if (player.kind != Player::kNone) {
    std::vector<std::wstring> argv;
    for (const auto& [name, value] : headers) {
      if (player.kind == Player::kMpv) {
        argv.push_back(L"--http-header-fields-append=" + name + L": " + value);
      } else if (player.kind == Player::kVlc && ::_wcsicmp(name.c_str(), L"Referer") == 0) {
        argv.push_back(L"--http-referrer=" + value);
      } else if (player.kind == Player::kVlc && ::_wcsicmp(name.c_str(), L"User-Agent") == 0) {
        argv.push_back(L"--http-user-agent=" + value);
      }
    }
    if (player.kind == Player::kMpv) argv.push_back(L"--");
    std::vector<std::wstring> all = argv;
    all.insert(all.end(), playable.begin(), playable.end());
    if (Launch(player.path, all)) return true;
    argv.push_back(playable.front());
    if (Launch(player.path, argv)) return true;
  }
  return OpenWithShell(playable.front());
}

// ─────────────── 系统代理、剩余空间 ───────────────

// 读“设置 → 网络 → 代理”里的手动代理，形如 "127.0.0.1:7890" 或 "http=host:port;https=host:port"。
EncodableValue ReadSystemProxy() {
  WINHTTP_CURRENT_USER_IE_PROXY_CONFIG config = {};
  if (!::WinHttpGetIEProxyConfigForCurrentUser(&config)) return EncodableValue();
  const std::wstring proxy = config.lpszProxy != nullptr ? config.lpszProxy : L"";
  const std::wstring pac = config.lpszAutoConfigUrl != nullptr ? config.lpszAutoConfigUrl : L"";
  if (config.lpszProxy != nullptr) ::GlobalFree(config.lpszProxy);
  if (config.lpszProxyBypass != nullptr) ::GlobalFree(config.lpszProxyBypass);
  if (config.lpszAutoConfigUrl != nullptr) ::GlobalFree(config.lpszAutoConfigUrl);

  std::wstring chosen;
  std::wstring plain;
  size_t start = 0;
  while (start <= proxy.size()) {
    size_t end = proxy.find_first_of(L"; ", start);
    if (end == std::wstring::npos) end = proxy.size();
    const std::wstring entry = proxy.substr(start, end - start);
    start = end + 1;
    if (entry.empty()) continue;
    const size_t equals = entry.find(L'=');
    if (equals == std::wstring::npos) {
      if (plain.empty()) plain = entry;
      continue;
    }
    const std::wstring scheme = entry.substr(0, equals);
    if (::_wcsicmp(scheme.c_str(), L"https") == 0) {
      chosen = entry.substr(equals + 1);
    } else if (::_wcsicmp(scheme.c_str(), L"http") == 0 && chosen.empty()) {
      chosen = entry.substr(equals + 1);
    }
  }
  if (chosen.empty()) chosen = plain;
  const size_t scheme_end = chosen.find(L"://");
  if (scheme_end != std::wstring::npos) chosen = chosen.substr(scheme_end + 3);
  while (!chosen.empty() && chosen.back() == L'/') chosen.pop_back();

  const size_t colon = chosen.rfind(L':');
  if (colon == std::wstring::npos || colon == 0 || chosen.back() == L']') return EncodableValue();
  const std::wstring host = chosen.substr(0, colon);
  const int port = ::_wtoi(chosen.c_str() + colon + 1);
  if (port <= 0 || port > 65535) return EncodableValue();

  EncodableMap result;
  result[EncodableValue("host")] = EncodableValue(Narrow(host));
  result[EncodableValue("port")] = EncodableValue(port);
  if (!pac.empty()) result[EncodableValue("pacUrl")] = EncodableValue(Narrow(pac));
  return EncodableValue(result);
}

// 数据放在 %APPDATA% 下，按它所在的盘算。
EncodableValue FreeSpace() {
  PWSTR folder = nullptr;
  if (FAILED(::SHGetKnownFolderPath(FOLDERID_RoamingAppData, KF_FLAG_DEFAULT, nullptr, &folder))) {
    return EncodableValue();
  }
  ULARGE_INTEGER available = {};
  const BOOL ok = ::GetDiskFreeSpaceExW(folder, &available, nullptr, nullptr);
  ::CoTaskMemFree(folder);
  if (!ok) return EncodableValue();
  return EncodableValue(static_cast<int64_t>(available.QuadPart));
}

// ─────────────── 文件对话框 ───────────────

struct FileType {
  const char* mime;
  const wchar_t* label;
  const wchar_t* pattern;
  const wchar_t* extension;
};

constexpr FileType kFileTypes[] = {
    {"application/zip", L"ZIP 压缩包", L"*.zip", L"zip"},
    {"text/plain", L"文本文件", L"*.txt", L"txt"},
    {"application/epub+zip", L"EPUB 电子书", L"*.epub", L"epub"},
    {"application/json", L"JSON 文件", L"*.json", L"json"},
};

const FileType* FileTypeOf(const std::string& mime) {
  for (const auto& type : kFileTypes) {
    if (mime == type.mime) return &type;
  }
  return nullptr;
}

std::wstring ResultPath(IFileDialog* dialog) {
  std::wstring path;
  IShellItem* item = nullptr;
  if (SUCCEEDED(dialog->GetResult(&item))) {
    PWSTR name = nullptr;
    if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &name))) {
      path = name;
      ::CoTaskMemFree(name);
    }
    item->Release();
  }
  return path;
}

// 选一个中文语音来朗读；系统里没有中文语音时用默认语音。
void SelectChineseVoice(ISpVoice* voice) {
  ISpObjectTokenCategory* category = nullptr;
  if (FAILED(::CoCreateInstance(__uuidof(SpObjectTokenCategory), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&category)))) {
    return;
  }
  IEnumSpObjectTokens* tokens = nullptr;
  if (SUCCEEDED(category->SetId(SPCAT_VOICES, FALSE)) &&
      SUCCEEDED(category->EnumTokens(L"Language=804", nullptr, &tokens)) && tokens != nullptr) {
    ISpObjectToken* token = nullptr;
    if (tokens->Next(1, &token, nullptr) == S_OK && token != nullptr) {
      voice->SetVoice(token);
      token->Release();
    }
    tokens->Release();
  }
  category->Release();
}

void ClearSpeechEvent(SPEVENT& event) {
  switch (event.elParamType) {
    case SPET_LPARAM_IS_POINTER:
    case SPET_LPARAM_IS_STRING:
      ::CoTaskMemFree(reinterpret_cast<void*>(event.lParam));
      break;
    case SPET_LPARAM_IS_TOKEN:
    case SPET_LPARAM_IS_OBJECT:
      reinterpret_cast<IUnknown*>(event.lParam)->Release();
      break;
    default:
      break;
  }
  event.lParam = 0;
}

}  // namespace

SystemChannel::SystemChannel(flutter::BinaryMessenger* messenger, HWND window, WindowState* window_state)
    : window_(window), window_state_(window_state) {
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "hako/system", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const flutter::MethodCall<EncodableValue>& call, Result result) {
    HandleMethodCall(call, std::move(result));
  });
}

SystemChannel::~SystemChannel() {
  channel_->SetMethodCallHandler(nullptr);
  StopReading();
  if (voice_ != nullptr) {
    voice_->SetNotifySink(nullptr);
    voice_->Release();
    voice_ = nullptr;
  }
  ::SetThreadExecutionState(ES_CONTINUOUS);
}

void SystemChannel::HandleMethodCall(const flutter::MethodCall<EncodableValue>& call, Result result) {
  const std::string& method = call.method_name();
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  if (method == "openUrl") {
    result->Success(EncodableValue(OpenWithShell(Widen(StringArg(args, "url")))));
  } else if (method == "openMedia") {
    result->Success(EncodableValue(OpenMedia(args)));
  } else if (method == "pickFile") {
    PickFile(args, std::move(result));
  } else if (method == "saveFile") {
    SaveFile(args, std::move(result));
  } else if (method == "freeSpace") {
    result->Success(FreeSpace());
  } else if (method == "getProxy") {
    result->Success(ReadSystemProxy());
  } else if (method == "setKeepScreenOn") {
    const EXECUTION_STATE state = BoolArg(args, "on")
                                      ? (ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED)
                                      : ES_CONTINUOUS;
    ::SetThreadExecutionState(state);
    result->Success();
  } else if (method == "readAloud") {
    ReadAloud(Widen(StringArg(args, "text")), std::move(result));
  } else if (method == "stopReading") {
    StopReading();
    result->Success();
  } else if (method == "setFullScreen") {
    result->Success(EncodableValue(window_state_ != nullptr && window_state_->SetFullScreen(BoolArg(args, "on"))));
  } else {
    result->NotImplemented();
  }
}

void SystemChannel::PickFile(const EncodableMap* args, Result result) {
  std::vector<std::wstring> patterns;
  std::vector<COMDLG_FILTERSPEC> specs;
  for (const auto& mime : StringListArg(args, "mimeTypes")) {
    if (const FileType* type = FileTypeOf(mime)) {
      patterns.push_back(type->pattern);
      specs.push_back({type->label, type->pattern});
    }
  }
  std::wstring supported;
  for (const auto& pattern : patterns) {
    if (!supported.empty()) supported += L';';
    supported += pattern;
  }
  if (specs.size() > 1) {
    const COMDLG_FILTERSPEC all_supported = {L"支持的文件", supported.c_str()};
    specs.insert(specs.begin(), all_supported);
  }
  specs.push_back({L"所有文件", L"*.*"});

  IFileOpenDialog* dialog = nullptr;
  if (FAILED(::CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog)))) {
    result->Success();
    return;
  }
  FILEOPENDIALOGOPTIONS options = 0;
  dialog->GetOptions(&options);
  dialog->SetOptions(options | FOS_FORCEFILESYSTEM | FOS_FILEMUSTEXIST | FOS_PATHMUSTEXIST);
  dialog->SetFileTypes(static_cast<UINT>(specs.size()), specs.data());
  std::wstring path;
  if (SUCCEEDED(dialog->Show(window_))) path = ResultPath(dialog);
  dialog->Release();
  if (path.empty()) {
    result->Success();
  } else {
    result->Success(EncodableValue(Narrow(path)));
  }
}

void SystemChannel::SaveFile(const EncodableMap* args, Result result) {
  const std::wstring source = Widen(StringArg(args, "path"));
  const std::wstring name = Widen(StringArg(args, "name"));
  const FileType* type = FileTypeOf(StringArg(args, "mimeType"));
  if (!FileExists(source)) {
    result->Success(EncodableValue(false));
    return;
  }
  IFileSaveDialog* dialog = nullptr;
  if (FAILED(::CoCreateInstance(CLSID_FileSaveDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog)))) {
    result->Success(EncodableValue(false));
    return;
  }
  FILEOPENDIALOGOPTIONS options = 0;
  dialog->GetOptions(&options);
  dialog->SetOptions(options | FOS_FORCEFILESYSTEM | FOS_OVERWRITEPROMPT | FOS_PATHMUSTEXIST);
  std::vector<COMDLG_FILTERSPEC> specs;
  if (type != nullptr) {
    specs.push_back({type->label, type->pattern});
    dialog->SetDefaultExtension(type->extension);
  }
  specs.push_back({L"所有文件", L"*.*"});
  dialog->SetFileTypes(static_cast<UINT>(specs.size()), specs.data());
  if (!name.empty()) dialog->SetFileName(name.c_str());
  std::wstring target;
  if (SUCCEEDED(dialog->Show(window_))) target = ResultPath(dialog);
  dialog->Release();
  const bool ok = !target.empty() && ::CopyFileW(source.c_str(), target.c_str(), FALSE) != 0;
  result->Success(EncodableValue(ok));
}

// ─────────────── 朗读 ───────────────

void SystemChannel::ReadAloud(const std::wstring& text, Result result) {
  StopReading();
  if (text.empty()) {
    result->Success(EncodableValue(false));
    return;
  }
  if (voice_ == nullptr) {
    if (FAILED(::CoCreateInstance(__uuidof(SpVoice), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&voice_)))) {
      voice_ = nullptr;
      result->Success(EncodableValue(false));
      return;
    }
    SelectChineseVoice(voice_);
    const ULONGLONG interest = SPFEI(SPEI_END_INPUT_STREAM);
    voice_->SetInterest(interest, interest);
    voice_->SetNotifyWindowMessage(window_, kSpeechMessage, 0, 0);
  }
  ULONG stream = 0;
  if (FAILED(voice_->Speak(text.c_str(), SPF_ASYNC | SPF_PURGEBEFORESPEAK | SPF_IS_NOT_XML, &stream))) {
    result->Success(EncodableValue(false));
    return;
  }
  speech_stream_ = stream;
  pending_speech_ = std::move(result);
}

void SystemChannel::StopReading() {
  if (voice_ != nullptr && pending_speech_) voice_->Speak(nullptr, SPF_PURGEBEFORESPEAK, nullptr);
  FinishReading(true);
}

void SystemChannel::FinishReading(bool ok) {
  speech_stream_ = 0;
  if (!pending_speech_) return;
  Result result = std::move(pending_speech_);
  pending_speech_.reset();
  result->Success(EncodableValue(ok));
}

bool SystemChannel::HandleWindowMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (message != kSpeechMessage) return false;
  if (voice_ == nullptr) return true;
  SPEVENT event = {};
  ULONG fetched = 0;
  while (voice_->GetEvents(1, &event, &fetched) == S_OK && fetched == 1) {
    const bool finished = event.eEventId == SPEI_END_INPUT_STREAM && event.ulStreamNum == speech_stream_;
    ClearSpeechEvent(event);
    if (finished) FinishReading(true);
  }
  return true;
}
