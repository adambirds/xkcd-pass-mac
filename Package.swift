// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "XKCDPass",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "XKCDPass", targets: ["XKCDPass"]),
        // Installed as `xkcdpass`; built under another name because the
        // file system ignores case and would clash with XKCDPass.
        .executable(name: "xkcdpass-cli", targets: ["XKCDPassCLI"]),
        .library(name: "PassphraseKit", targets: ["PassphraseKit"]),
    ],
    dependencies: [
        // App updates from GitHub releases.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.7.0"),
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        // The generator: word lists, options, case and padding rules, entropy.
        .target(name: "PassphraseKit"),
        // Shared by the app and the CLI: profiles and settings, Keychain,
        // concealed pasteboard.
        .target(name: "XKCDPassCore", dependencies: ["PassphraseKit"]),
        .executableTarget(
            name: "XKCDPassCLI",
            dependencies: [
                "PassphraseKit", "XKCDPassCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .executableTarget(
            name: "XKCDPass",
            dependencies: [
                "PassphraseKit", "XKCDPassCore",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            // build-app.sh puts Sparkle.framework in Contents/Frameworks.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "PassphraseKitTests", dependencies: ["PassphraseKit"]),
        .testTarget(name: "XKCDPassCLITests", dependencies: ["XKCDPassCLI", "PassphraseKit", "XKCDPassCore"]),
    ]
)
