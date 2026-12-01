//
//  Generated file. Do not edit.
//

// clang-format off

#include "generated_plugin_registrant.h"

#include <tom_media_extract_platform/tom_media_extract_platform_plugin.h>

void fl_register_plugins(FlPluginRegistry* registry) {
  g_autoptr(FlPluginRegistrar) tom_media_extract_platform_registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "TomMediaExtractPlatformPlugin");
  tom_media_extract_platform_plugin_register_with_registrar(tom_media_extract_platform_registrar);
}
