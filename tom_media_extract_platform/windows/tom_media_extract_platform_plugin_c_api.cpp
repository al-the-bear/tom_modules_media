#include "include/tom_media_extract_platform/tom_media_extract_platform_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "tom_media_extract_platform_plugin.h"

void TomMediaExtractPlatformPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  tom_media_extract_platform::TomMediaExtractPlatformPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
