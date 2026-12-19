// Files dragged onto the app from Explorer or the desktop and dropped, for
// editor_flutter's EditorView: reported on the "editor_flutter/drop"
// channel while Dart has asked for them. Windows only says where files
// were dropped (WM_DROPFILES), not where a drag is on its way.

#include "include/editor_flutter/editor_flutter_plugin_c_api.h"

// This must be included before many other Windows headers.
#include <windows.h>

#include <shellapi.h>

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <fstream>
#include <memory>
#include <optional>
#include <string>
#include <vector>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

// Files larger than this aren't read (the editor takes up to 10 MB).
constexpr uintmax_t kMaxBytes = 20 * 1024 * 1024;

std::string Utf8(const std::wstring& text) {
  if (text.empty()) return {};
  const int size = WideCharToMultiByte(CP_UTF8, 0, text.data(),
                                       static_cast<int>(text.size()), nullptr,
                                       0, nullptr, nullptr);
  std::string out(size, '\0');
  WideCharToMultiByte(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      out.data(), size, nullptr, nullptr);
  return out;
}

// The file's bytes; nothing if it can't be read or is too large.
std::optional<std::vector<uint8_t>> ReadFile(const std::wstring& path) {
  std::ifstream file(path, std::ios::binary | std::ios::ate);
  if (!file) return std::nullopt;
  const std::streamoff size = file.tellg();
  if (size < 0 || static_cast<uintmax_t>(size) > kMaxBytes) {
    return std::nullopt;
  }
  std::vector<uint8_t> bytes(static_cast<size_t>(size));
  file.seekg(0);
  if (!file.read(reinterpret_cast<char*>(bytes.data()), size)) {
    return std::nullopt;
  }
  return bytes;
}

class EditorFlutterPlugin : public flutter::Plugin {
 public:
  explicit EditorFlutterPlugin(flutter::PluginRegistrarWindows* registrar)
      : registrar_(registrar),
        channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
            registrar->messenger(), "editor_flutter/drop",
            &flutter::StandardMethodCodec::GetInstance())) {
    channel_->SetMethodCallHandler([this](const auto& call, auto result) {
      HandleMethodCall(call, std::move(result));
    });
  }

  ~EditorFlutterPlugin() override { Stop(); }

  EditorFlutterPlugin(const EditorFlutterPlugin&) = delete;
  EditorFlutterPlugin& operator=(const EditorFlutterPlugin&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
    if (call.method_name() == "start") {
      Start();
      result->Success();
    } else if (call.method_name() == "stop") {
      Stop();
      result->Success();
    } else {
      result->NotImplemented();
    }
  }

  HWND View() const {
    return registrar_->GetView() ? registrar_->GetView()->GetNativeWindow()
                                 : nullptr;
  }

  void Start() {
    if (proc_id_) return;
    const HWND view = View();
    if (!view) return;
    window_ = GetAncestor(view, GA_ROOT);
    DragAcceptFiles(window_, TRUE);
    proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
        [this](HWND hwnd, UINT message, WPARAM wparam,
               LPARAM lparam) -> std::optional<LRESULT> {
          if (message != WM_DROPFILES) return std::nullopt;
          Dropped(hwnd, reinterpret_cast<HDROP>(wparam));
          return 0;
        });
  }

  void Stop() {
    if (!proc_id_) return;
    registrar_->UnregisterTopLevelWindowProcDelegate(*proc_id_);
    proc_id_.reset();
    if (window_) DragAcceptFiles(window_, FALSE);
    window_ = nullptr;
  }

  void Dropped(HWND window, HDROP drop) {
    // Where, in the Flutter view's logical pixels.
    POINT point{};
    DragQueryPoint(drop, &point);
    ClientToScreen(window, &point);
    const HWND view = View();
    double scale = 1;
    if (view) {
      ScreenToClient(view, &point);
      scale = GetDpiForWindow(view) / 96.0;
    }

    EncodableList files;
    const UINT count = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
    for (UINT i = 0; i < count; i++) {
      const UINT length = DragQueryFileW(drop, i, nullptr, 0);
      std::wstring path(length + 1, L'\0');
      DragQueryFileW(drop, i, path.data(), length + 1);
      path.resize(length);
      auto bytes = ReadFile(path);
      if (!bytes) continue;
      const size_t slash = path.find_last_of(L"\\/");
      const std::wstring name =
          slash == std::wstring::npos ? path : path.substr(slash + 1);
      files.push_back(EncodableValue(EncodableMap{
          {EncodableValue("name"), EncodableValue(Utf8(name))},
          {EncodableValue("bytes"), EncodableValue(std::move(*bytes))},
      }));
    }
    DragFinish(drop);
    if (files.empty()) return;
    channel_->InvokeMethod(
        "drop", std::make_unique<EncodableValue>(EncodableMap{
                    {EncodableValue("x"), EncodableValue(point.x / scale)},
                    {EncodableValue("y"), EncodableValue(point.y / scale)},
                    {EncodableValue("files"), EncodableValue(files)},
                }));
  }

  flutter::PluginRegistrarWindows* registrar_;
  std::unique_ptr<flutter::MethodChannel<EncodableValue>> channel_;
  std::optional<int> proc_id_;
  HWND window_ = nullptr;
};

}  // namespace

void EditorFlutterPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar_ref) {
  auto* registrar =
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar_ref);
  registrar->AddPlugin(std::make_unique<EditorFlutterPlugin>(registrar));
}
