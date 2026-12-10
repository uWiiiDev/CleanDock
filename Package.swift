// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CleanDock",
    defaultLocalization: "de",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "CleanDock", targets: ["CleanDock"])
    ],
    targets: [
        .executableTarget(
            name: "CleanDock",
            path: "CleanDock",
            exclude: [
                "Info.plist",
                "CleanDock.entitlements",
                "Assets.xcassets"
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        )
    ]
)
