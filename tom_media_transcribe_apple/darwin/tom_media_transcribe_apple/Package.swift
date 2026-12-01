// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "tom_media_transcribe_apple",
  platforms: [.iOS("13.0"), .macOS("10.15")],
  products: [
    .library(name: "tom-media-transcribe-apple", targets: ["tom_media_transcribe_apple"])
  ],
  dependencies: [],
  targets: [
    .target(name: "tom_media_transcribe_apple", dependencies: [], resources: [])
  ]
)
