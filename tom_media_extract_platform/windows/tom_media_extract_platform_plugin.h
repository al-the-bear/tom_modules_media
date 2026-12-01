#ifndef FLUTTER_PLUGIN_TOM_MEDIA_EXTRACT_PLATFORM_PLUGIN_H_
#define FLUTTER_PLUGIN_TOM_MEDIA_EXTRACT_PLATFORM_PLUGIN_H_

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>

#include <memory>

namespace tom_media_extract_platform {

class Worker;
struct State;

// Sound and still frames out of media files with Media Foundation; the work
// runs on a thread of its own and its outcomes come back to the platform
// thread as a message to the top-level window.
class TomMediaExtractPlatformPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar);

  explicit TomMediaExtractPlatformPlugin(
      flutter::PluginRegistrarWindows* registrar);

  virtual ~TomMediaExtractPlatformPlugin();

  // Disallow copy and assign.
  TomMediaExtractPlatformPlugin(const TomMediaExtractPlatformPlugin&) = delete;
  TomMediaExtractPlatformPlugin& operator=(
      const TomMediaExtractPlatformPlugin&) = delete;

  // Called when a method is called on this plugin's channel from Dart.
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

 private:
  flutter::PluginRegistrarWindows* registrar_;
  std::unique_ptr<Worker> worker_;
  std::unique_ptr<State> state_;
  int delegate_ = 0;
};

}  // namespace tom_media_extract_platform

#endif  // FLUTTER_PLUGIN_TOM_MEDIA_EXTRACT_PLATFORM_PLUGIN_H_
