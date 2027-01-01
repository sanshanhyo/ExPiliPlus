#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "app_links/app_links_plugin_c_api.h"
#include "flutter_window.h"
#include "utils.h"

namespace {
#ifdef YURI_DEV
constexpr wchar_t kTitle[] = L"Yuri Dev";
constexpr wchar_t kInstance[] = L"Local\\io.github.sanshanhyo.expiliplus.dev";
#else
constexpr wchar_t kTitle[] = L"Yuri";
constexpr wchar_t kLegacyTitle[] = L"ExPiliplus";
constexpr wchar_t kInstance[] = L"Local\\io.github.sanshanhyo.expiliplus";

// v1 locates an existing instance by its exact title before opening Hive.
// Keep a non-activating zero-size legacy target, forwarding links to Yuri.
class LegacyTarget final : public Win32Window {
 public:
  explicit LegacyTarget(HWND target) : target_(target) {}
 protected:
  LRESULT MessageHandler(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) noexcept override {
    if (msg == WM_COPYDATA) {
      return SendMessage(target_, msg, wp, lp);
    }
    if (msg == WM_WINDOWPOSCHANGING) {
      auto* pos = reinterpret_cast<WINDOWPOS*>(lp);
      if (pos->flags & SWP_SHOWWINDOW) {
        pos->flags = (pos->flags & ~SWP_SHOWWINDOW) | SWP_HIDEWINDOW | SWP_NOACTIVATE;
        ShowWindow(target_, SW_RESTORE);
        SetForegroundWindow(target_);
      }
    }
    return Win32Window::MessageHandler(hwnd, msg, wp, lp);
  }
 private:
  HWND target_;
};
#endif
}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Keep the handle open for this process lifetime, including engine startup.
  const HANDLE instance_lock = CreateMutexW(nullptr, FALSE, kInstance);
  if (!instance_lock) return EXIT_FAILURE;
  const bool duplicate = GetLastError() == ERROR_ALREADY_EXISTS;
  HWND hwnd = ::FindWindow(L"FLUTTER_RUNNER_WIN32_WINDOW", kTitle);
#ifndef YURI_DEV
  if (!hwnd) hwnd = ::FindWindow(L"FLUTTER_RUNNER_WIN32_WINDOW", kLegacyTitle);
#endif
  if (hwnd != NULL) {
    SendAppLink(hwnd);
    ::ShowWindow(hwnd, SW_NORMAL);
    ::SetForegroundWindow(hwnd);
    return EXIT_FAILURE;
  }

  if (duplicate) return EXIT_FAILURE;

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  // https://github.com/flutter/flutter/issues/188635
  // https://github.com/flutter/flutter/issues/191050
  // https://github.com/flutter/flutter/issues/191069
  project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(kTitle, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);
#ifndef YURI_DEV
  LegacyTarget legacy(window.GetHandle());
  if (!legacy.Create(kLegacyTitle, {0, 0}, {0, 0})) return EXIT_FAILURE;
  SetWindowLongPtr(legacy.GetHandle(), GWL_EXSTYLE, WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE);
  SetWindowLongPtr(legacy.GetHandle(), GWL_STYLE, WS_POPUP);
#endif

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
