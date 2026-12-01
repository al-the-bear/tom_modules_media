Pod::Spec.new do |s|
  s.name             = 'tom_media_transcribe_apple'
  s.version          = '0.1.0'
  s.summary          = 'Transcripts with Apple\'s Speech framework, on the device.'
  s.description      = 'The macOS and iOS code of tom_media_transcribe_apple.'
  s.homepage         = 'https://github.com/al-the-bear/tom_modules_media'
  s.license          = { :type => 'BSD-3-Clause', :file => '../LICENSE' }
  s.author           = { 'Tom' => 'noreply@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'tom_media_transcribe_apple/Sources/tom_media_transcribe_apple/**/*.swift'
  s.ios.dependency 'Flutter'
  s.osx.dependency 'FlutterMacOS'
  s.ios.deployment_target = '13.0'
  s.osx.deployment_target = '10.15'
  s.frameworks       = 'Speech', 'AVFoundation'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
