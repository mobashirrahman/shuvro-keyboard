// swift-tools-version: 6.2
// SPDX-License-Identifier: MPL-2.0
import PackageDescription

let engine: [LinkerSetting] = [.unsafeFlags(["-L../target/release", "-lshuvro_engine"])]

let package = Package(
    name: "Shuvro",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "CShuvro"),
        .target(name: "ShuvroKit", dependencies: ["CShuvro"], linkerSettings: engine),
        .target(name: "KeyboardCore", dependencies: ["ShuvroKit"]),
        .executableTarget(name: "ShuvroKeyboard", dependencies: ["KeyboardCore"]),
        .executableTarget(name: "Shuvro", dependencies: ["ShuvroKit", "KeyboardCore"]),
        .testTarget(name: "KeyboardTests", dependencies: ["KeyboardCore", "ShuvroKit"]),
    ],
    swiftLanguageModes: [.v5]
)
