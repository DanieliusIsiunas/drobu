// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Drobu",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        .package(url: "https://github.com/soffes/HotKey.git", from: "0.2.1"),
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        // Leaf library shared by the app (DrobuCore) and the privileged daemon
        // (DrobuDaemon): XPC protocol, protocol version, constants, deadline
        // math, request validation, state-file codec. No dependencies — keeps
        // GRDB/HotKey/Sparkle/SwiftUI out of the root daemon process.
        .target(
            name: "DrobuShared",
            path: "Sources/DrobuShared"
        ),
        // Leaf library shared by the app and the `drobu` command: messages,
        // argument parsing and reply wording. Separate from DrobuShared, which
        // the root daemon links and which should not carry client code.
        .target(
            name: "DrobuControl",
            path: "Sources/DrobuControl"
        ),
        .target(
            name: "DrobuCore",
            dependencies: [
                "DrobuShared",
                "DrobuControl",
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "HotKey", package: "HotKey"),
            ],
            path: "Sources/DrobuCore",
            exclude: ["Info.plist", "Drobu.entitlements"]
        ),
        // Sparkle lives HERE, not in DrobuCore, so an App Store build can link
        // the core without linking an updater it is forbidden to ship
        // (Guideline 2.4.5(vii)). Only the direct-sale executable depends on it.
        .target(
            name: "DrobuUpdater",
            dependencies: [
                "DrobuCore",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            path: "Sources/DrobuUpdater"
        ),
        .executableTarget(
            name: "Drobu",
            dependencies: ["DrobuCore", "DrobuUpdater"],
            path: "Sources/Drobu"
        ),
        // Privileged root daemon. Thin wiring over DrobuShared; SPM does not
        // embed the launchd plist (build.sh copies it into the bundle), so it
        // is excluded from the source list.
        .executableTarget(
            name: "DrobuDaemon",
            dependencies: ["DrobuShared"],
            path: "Sources/DrobuDaemon",
            exclude: ["com.danielius.ClipboardHistory.daemon.plist"]
        ),
        // The `drobu` command. Built as DrobuCLI and renamed by build.sh: a
        // product called `drobu` would overwrite `Drobu` in .build/release on a
        // case-insensitive volume.
        .executableTarget(
            name: "DrobuCLI",
            dependencies: ["DrobuControl"],
            path: "Sources/DrobuCLI"
        ),
        .testTarget(
            name: "DrobuTests",
            dependencies: [
                "DrobuCore",
                "DrobuShared",
                "DrobuControl",
                .product(name: "GRDB", package: "GRDB.swift"),
            ],
            path: "Tests"
        ),
    ]
)
