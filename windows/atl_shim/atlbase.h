// atlbase.h —— 最小 ATL 兼容层。
//
// 背景：`flutter_local_notifications_windows` 的 `src/plugin.cpp` 里 `#include <atlbase.h>`，
// 并且用了 3 处 `CW2A(x, CP_UTF8)`（UT → UTF-8 的栈缓冲转换宏）。本机的 VS 生成工具
// 没装「C++ ATL for latest v143 build tools」组件，缺了 atlbase.h 整个 Windows 构建
// 直接死在 C1083。
//
// 这里按插件实际用到的最小面实现 `CW2A` / `CA2W` 的 `operator const char*|const wchar_t*`
// 用法，语义与 ATL 一致：小串走栈缓冲、大串退到堆上；转换对象是临时量，用完即失效。
// 一旦上游用到了别的 ATL 符号，这里会明确编译失败——那时请安装 ATL 组件，
// `windows/CMakeLists.txt` 探测到真 ATL 就不会再把本目录放进 include 路径。
#pragma once

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>

#include <string>

/// `CW2A(wide, code_page)`：宽字符 → 窄字符（ATL 同名宏的子集）。
class CW2A {
 public:
  explicit CW2A(const wchar_t* wide, UINT code_page = CP_ACP) {
    if (wide == nullptr) {
      stack_[0] = 0;
      return;
    }
    const int length = ::WideCharToMultiByte(code_page, 0, wide, -1, nullptr, 0,
                                             nullptr, nullptr);
    if (length <= 0) {
      stack_[0] = 0;
      return;
    }
    char* target = stack_;
    if (static_cast<size_t>(length) > sizeof(stack_)) {
      heap_.resize(static_cast<size_t>(length));
      target = heap_.data();
    }
    ::WideCharToMultiByte(code_page, 0, wide, -1, target, length, nullptr,
                          nullptr);
    buffer_ = target;
  }

  operator const char*() const { return buffer_; }

 private:
  char stack_[1024]{};
  std::string heap_;
  const char* buffer_ = stack_;
};

/// `CA2W(narrow, code_page)`：窄字符 → 宽字符（与 CW2A 对称；插件暂时没用到）。
class CA2W {
 public:
  explicit CA2W(const char* narrow, UINT code_page = CP_ACP) {
    if (narrow == nullptr) {
      stack_[0] = 0;
      return;
    }
    const int length = ::MultiByteToWideChar(code_page, 0, narrow, -1, nullptr, 0);
    if (length <= 0) {
      stack_[0] = 0;
      return;
    }
    wchar_t* target = stack_;
    if (static_cast<size_t>(length) > sizeof(stack_) / sizeof(wchar_t)) {
      heap_.resize(static_cast<size_t>(length));
      target = heap_.data();
    }
    ::MultiByteToWideChar(code_page, 0, narrow, -1, target, length);
    buffer_ = target;
  }

  operator const wchar_t*() const { return buffer_; }

 private:
  wchar_t stack_[1024]{};
  std::wstring heap_;
  const wchar_t* buffer_ = stack_;
};
