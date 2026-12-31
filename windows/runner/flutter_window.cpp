#include "flutter_window.h"

#include <algorithm>
#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "opliplayer/platform",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) { HandleCall(call, std::move(result)); });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::HandleCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const flutter::EncodableValue* argument = call.arguments();
  if (method == "setAlwaysOnTop") {
    const bool* on = argument ? std::get_if<bool>(argument) : nullptr;
    always_on_top_ = on && *on;
    ApplyTopmost();
    result->Success();
  } else if (method == "canPip") {
    result->Success(flutter::EncodableValue(true));
  } else if (method == "enterPip") {
    const double* aspect = argument ? std::get_if<double>(argument) : nullptr;
    EnterPip(aspect ? *aspect : 16.0 / 9.0);
    result->Success(flutter::EncodableValue(true));
  } else if (method == "exitPip") {
    ExitPip();
    result->Success();
  } else if (method == "dragWindow") {
    ::ReleaseCapture();
    ::PostMessage(GetHandle(), WM_SYSCOMMAND, SC_MOVE | HTCAPTION, 0);
    result->Success();
  } else if (method == "freeSpace") {
    const std::string* path = argument ? std::get_if<std::string>(argument) : nullptr;
    std::wstring wide;
    if (path) {
      int length = ::MultiByteToWideChar(CP_UTF8, 0, path->data(),
                                         static_cast<int>(path->size()), nullptr, 0);
      wide.resize(length);
      ::MultiByteToWideChar(CP_UTF8, 0, path->data(), static_cast<int>(path->size()),
                            wide.data(), length);
    }
    ULARGE_INTEGER available{};
    if (!wide.empty() && ::GetDiskFreeSpaceExW(wide.c_str(), &available, nullptr, nullptr)) {
      result->Success(flutter::EncodableValue(static_cast<int64_t>(available.QuadPart)));
    } else {
      result->Success();
    }
  } else {
    result->NotImplemented();
  }
}

void FlutterWindow::ApplyTopmost() {
  ::SetWindowPos(GetHandle(), always_on_top_ || pip_ ? HWND_TOPMOST : HWND_NOTOPMOST,
                 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void FlutterWindow::EnterPip(double aspect) {
  if (pip_) {
    return;
  }
  HWND window = GetHandle();
  pip_ = true;
  placement_.length = sizeof(placement_);
  ::GetWindowPlacement(window, &placement_);
  style_ = ::GetWindowLongPtr(window, GWL_STYLE);
  if (::IsZoomed(window)) {
    ::ShowWindow(window, SW_RESTORE);
  }
  // No title bar, but edges that still resize.
  ::SetWindowLongPtr(window, GWL_STYLE,
                     (style_ & ~(WS_CAPTION | WS_MAXIMIZE | WS_SYSMENU)) | WS_THICKFRAME);

  MONITORINFO monitor{sizeof(MONITORINFO)};
  ::GetMonitorInfo(::MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor);
  const double scale = ::GetDpiForWindow(window) / 96.0;
  aspect = std::clamp(aspect, 0.5, 3.0);
  const int width = static_cast<int>(480 * scale);
  const int height = static_cast<int>(width / aspect);
  const int margin = static_cast<int>(24 * scale);
  ::SetWindowPos(window, HWND_TOPMOST, monitor.rcWork.right - width - margin,
                 monitor.rcWork.bottom - height - margin, width, height,
                 SWP_FRAMECHANGED | SWP_NOACTIVATE);
}

void FlutterWindow::ExitPip() {
  if (!pip_) {
    return;
  }
  pip_ = false;
  HWND window = GetHandle();
  ::SetWindowLongPtr(window, GWL_STYLE, style_);
  ::SetWindowPlacement(window, &placement_);
  ::SetWindowPos(window, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
  ApplyTopmost();
}

void FlutterWindow::OnDestroy() {
  channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_COPYDATA: {
      auto data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
      if (data && data->dwData == kOpenFile && data->cbData > 0 &&
          data->cbData < 32768 && channel_) {
        channel_->InvokeMethod(
            "openFile", std::make_unique<flutter::EncodableValue>(std::string(
                            static_cast<const char*>(data->lpData), data->cbData)));
        return TRUE;
      }
      break;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
