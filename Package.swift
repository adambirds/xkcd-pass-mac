// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "XKCDPass",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "XKCDPass", targets: ["XKCDPass"]),
        .library(name: "PassphraseKit", targets: ["PassphraseKit"]),
    ],
    dependencies: [
        // App updates from GitHub releases.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.7.0"),
    ],
    targets: [
        // The generator: word lists, options, case and padding rules, entropy.
        .target(name: "PassphraseKit"),
        .executableTarget(
            name: "XKCDPass",
            dependencies: [
                "PassphraseKit",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            // build-app.sh puts Sparkle.framework in Contents/Frameworks.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "PassphraseKitTests", dependencies: ["PassphraseKit"]),
    ]
)
