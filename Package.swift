// swift-tools-version: 6.2

import PackageDescription

/// The rules every target follows. See CONTRIBUTING.md for what they mean.
let strictSettings: [SwiftSetting] = [
  .swiftLanguageMode(.v6),
  .strictMemorySafety(),
  .treatAllWarnings(as: .error),
]

let package = Package(
  name: "Cropt",
  platforms: [.macOS(.v26)],
  targets: [
    // All behaviour. No direct access to the screen, clipboard, disk or clock.
    .target(name: "CroptCore", swiftSettings: strictSettings),
    // The thin app: gives CroptCore access to macOS and draws the windows.
    .target(name: "CroptApp", dependencies: ["CroptCore"], swiftSettings: strictSettings),
    // What ships. It only starts CroptApp.
    .executableTarget(name: "Cropt", dependencies: ["CroptApp"], swiftSettings: strictSettings),
    // Uses the real app as a person does. Never shipped. scripts/e2e.sh runs it.
    .executableTarget(
      name: "CroptEndToEnd", dependencies: ["CroptApp", "CroptCore"], swiftSettings: strictSettings),
    // Technical checks that need a real macOS session. Never shipped.
    .executableTarget(name: "CroptProbe", swiftSettings: strictSettings),
    .testTarget(
      name: "CroptCoreTests", dependencies: ["CroptCore"], swiftSettings: strictSettings),
    // Only for the parts of CroptApp that work on real files. Never opens a window.
    .testTarget(
      name: "CroptAppTests", dependencies: ["CroptApp", "CroptCore"],
      swiftSettings: strictSettings),
  ]
)
