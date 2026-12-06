#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

// appmodel.h 必须在 windows.h 之后（它依赖 Windows 的基本类型 / API 宏）。
#include <appmodel.h>

#include <string>

#include "app_links/app_links_plugin_c_api.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

/// 当前进程是不是 MSIX 包身份（打包安装后由系统声明协议，不需要自己写注册表）。
bool HasPackageIdentity() {
  UINT32 length = 0;
  return ::GetCurrentPackageFullName(&length, nullptr) !=
         APPMODEL_ERROR_NO_PACKAGE;
}

/// 把 `tieba://` / `com.baidu.tieba://` 注册到当前用户（HKCU），让系统知道
/// 这类链接归本程序处理。已经在指向同一个 exe 就不重复写。
///
/// 打包成 MSIX 时改由清单里的 protocol_activation 声明（卸载时自动清理），
/// 这里的写注册表只在免安装 zip 版起作用。
void RegisterUrlScheme(const std::wstring& scheme) {
  if (HasPackageIdentity()) {
    return;
  }
  wchar_t exe_path[MAX_PATH] = {};
  const DWORD exe_len = ::GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
  if (exe_len == 0 || exe_len >= MAX_PATH) {
    return;
  }

  const std::wstring key = L"Software\\Classes\\" + scheme;
  const std::wstring command_key = key + L"\\shell\\open\\command";
  const std::wstring command = L"\"" + std::wstring(exe_path) + L"\" \"%1\"";

  // 已经指向本程序就不动它（避免每次启动都写注册表）。
  wchar_t existing[MAX_PATH * 2] = {};
  DWORD existing_size = sizeof(existing);
  if (::RegGetValueW(HKEY_CURRENT_USER, command_key.c_str(), nullptr,
                     RRF_RT_REG_SZ, nullptr, existing, &existing_size) ==
          ERROR_SUCCESS &&
      command == existing) {
    return;
  }

  HKEY scheme_key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, key.c_str(), 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr,
                        &scheme_key, nullptr) != ERROR_SUCCESS) {
    return;
  }
  const wchar_t* empty = L"";
  ::RegSetValueExW(scheme_key, nullptr, 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(empty),
                   static_cast<DWORD>((wcslen(empty) + 1) * sizeof(wchar_t)));
  const wchar_t* url_protocol = L"URL Protocol";
  ::RegSetValueExW(scheme_key, url_protocol, 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(empty),
                   static_cast<DWORD>((wcslen(empty) + 1) * sizeof(wchar_t)));
  ::RegCloseKey(scheme_key);

  HKEY command_handle = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, command_key.c_str(), 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr,
                        &command_handle, nullptr) != ERROR_SUCCESS) {
    return;
  }
  ::RegSetValueExW(
      command_handle, nullptr, 0, REG_SZ,
      reinterpret_cast<const BYTE*>(command.c_str()),
      static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
  ::RegCloseKey(command_handle);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // 已经有一个实例在跑就把链接转发过去并退出（app_links 的 WM_COPYDATA 通道）：
  // 既实现了单实例，也让「点链接 → 已经打开的程序跳到对应帖子」成立。
  // 注意它要求命令行只有「exe + 一条链接」；flutter run 下参数更多，这里返回 false。
  if (SendAppLinkToInstance()) {
    return EXIT_SUCCESS;
  }

  RegisterUrlScheme(L"tieba");
  RegisterUrlScheme(L"com.baidu.tieba");

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  // WebView2 默认把用户数据（cookie / 缓存 / IndexedDB…）写在自己 exe 旁边
  // （`<exe>.WebView2\`）。装进 `C:\Program Files\` 之后那里不可写，登录页会
  // 直接白屏。用 WebView2 官方支持的环境变量把它指到
  // `%LOCALAPPDATA%\TiebaFrosted\WebView2`——刻意不走自定义 WebViewEnvironment：
  // 那条路径会让插件的退出 teardown 变成 0xC0000005 硬崩（见 docs 实施记录 §3.9）。
  wchar_t local_app_data[MAX_PATH] = {};
  const DWORD local_app_data_len =
      ::GetEnvironmentVariableW(L"LOCALAPPDATA", local_app_data, MAX_PATH);
  if (local_app_data_len > 0 && local_app_data_len < MAX_PATH) {
    const std::wstring base_dir =
        std::wstring(local_app_data) + L"\\TiebaFrosted";
    const std::wstring user_data_dir = base_dir + L"\\WebView2";
    ::CreateDirectoryW(base_dir.c_str(), nullptr);
    ::CreateDirectoryW(user_data_dir.c_str(), nullptr);
    ::SetEnvironmentVariableW(L"WEBVIEW2_USER_DATA_FOLDER",
                              user_data_dir.c_str());
  }

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  ::MSG msg;
  {
    // 窗口放进内层作用域：它的析构会把引擎和插件（含 WebView2 的
    // CoreMessaging 对象）一起销毁，这一步要在大括号里跑完，别拖到
    // wWinMain 返回之后。
    FlutterWindow window(project);
    Win32Window::Point origin(10, 10);
    // 1280×720 是平板档逻辑尺寸（短边 720 ≥ 600、宽 1280 ≥ 720），
    // prism_ui 会自动切到「侧栏 + 双栏」；窗口缩到 720 宽以下自动退回底栏单栏。
    Win32Window::Size size(1280, 720);
    if (!window.Create(L"TiebaFrosted", origin, size)) {
      return EXIT_FAILURE;
    }
    window.SetQuitOnClose(true);

    while (::GetMessage(&msg, nullptr, 0, 0)) {
      ::TranslateMessage(&msg);
      ::DispatchMessage(&msg);
    }
  }

  // 故意不调 ::CoUninitialize()：`flutter_inappwebview_windows` 0.6.0 的 C++ 侧
  // 在引擎卸载插件时还在销毁 WebView2 / CoreMessaging 的 COM 对象。先反初始化
  // COM 会让进程以 0xC0000005 结束；不反初始化则进程退出码 0（事件查看器里仍会
  // 留一条插件 teardown 的 APPCRASH 记录，见 docs 实施记录 §3.9）。
  // 进程马上就退出，让系统回收 COM 状态即可。
  return EXIT_SUCCESS;
}
