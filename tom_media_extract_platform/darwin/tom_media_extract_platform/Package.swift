// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "tom_media_extract_platform",
  platforms: [.iOS("13.0"), .macOS("10.15")],
  products: [
    .library(name: "tom-media-extract-platform", targets: ["tom_media_extract_platform"])
  ],
  dependencies: [],
  targets: [
    .target(name: "tom_media_extract_platform", dependencies: [], resources: [])
  ]
)
