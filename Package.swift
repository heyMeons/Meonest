// swift-tools-version: 6.0

import Foundation
import PackageDescription

let cltFrameworks = "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
let cltUsrLib = "/Library/Developer/CommandLineTools/Library/Developer/usr/lib"
let cltTestingPlugin = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
let useCLTTestingPaths = !FileManager.default.fileExists(atPath: "/Applications/Xcode.app")
    && FileManager.default.fileExists(atPath: "\(cltFrameworks)/Testing.framework")

let cltTestSwiftSettings: [SwiftSetting] = useCLTTestingPaths ? [
    .unsafeFlags(["-F", cltFrameworks, "-plugin-path", cltTestingPlugin]),
] : []

let cltTestLinkerSettings: [LinkerSetting] = useCLTTestingPaths ? [
    .unsafeFlags([
        "-F", cltFrameworks,
        "-L", cltUsrLib,
        "-Xlinker", "-rpath", "-Xlinker", cltFrameworks,
        "-Xlinker", "-rpath", "-Xlinker", cltUsrLib,
    ]),
] : []

let package = Package(
    name: "MeonBar",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "MeonBarModulesCore",
            targets: ["MeonBarModulesCore"]
        ),
        .executable(
            name: "MeonBar",
            targets: ["MeonBar"]
        ),
    ],
    targets: [
        .target(
            name: "MeonBarGlassBridge",
            path: "Sources/MeonBarGlassBridge",
            publicHeadersPath: "include",
            cSettings: [
                .unsafeFlags(["-fobjc-arc"]),
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("QuartzCore"),
            ]
        ),
        .target(
            name: "MeonBarModulesCore",
            path: "Sources/MeonBarModulesCore"
        ),
        .executableTarget(
            name: "MeonBar",
            dependencies: [
                "MeonBarGlassBridge",
                "MeonBarModulesCore",
            ],
            path: "Sources/MeonBar",
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreImage"),
                .linkedFramework("IOKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("Network"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ServiceManagement"),
                .linkedLibrary("sqlite3"),
            ]
        ),
        .executableTarget(
            name: "MeonBarModulesCoreSelfTests",
            dependencies: ["MeonBarModulesCore"],
            path: "Tests/MeonBarModulesCoreTests"
        ),
        .testTarget(
            name: "MeonBarSwiftTests",
            dependencies: ["MeonBarModulesCore"],
            path: "Tests/MeonBarSwiftTests",
            swiftSettings: cltTestSwiftSettings,
            linkerSettings: cltTestLinkerSettings
        ),
    ]
)
