//
//  Generated file. Do not edit.
//

import FlutterMacOS
import Foundation

import camera_desktop
import device_info_plus
import package_info_plus
import record_darwin
import tom_media_extract_platform
import tom_media_transcribe_apple

func RegisterGeneratedPlugins(registry: FlutterPluginRegistry) {
  CameraDesktopPlugin.register(with: registry.registrar(forPlugin: "CameraDesktopPlugin"))
  DeviceInfoPlusMacosPlugin.register(with: registry.registrar(forPlugin: "DeviceInfoPlusMacosPlugin"))
  FPPPackageInfoPlusPlugin.register(with: registry.registrar(forPlugin: "FPPPackageInfoPlusPlugin"))
  RecordDarwinPlugin.register(with: registry.registrar(forPlugin: "RecordDarwinPlugin"))
  TomMediaExtractPlatformPlugin.register(with: registry.registrar(forPlugin: "TomMediaExtractPlatformPlugin"))
  TomMediaTranscribeApplePlugin.register(with: registry.registrar(forPlugin: "TomMediaTranscribeApplePlugin"))
}
