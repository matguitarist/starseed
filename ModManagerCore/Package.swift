// swift-tools-version: 6.0
import PackageDescription

// Filesystem, manifest and Nexus/SMAPI logic, kept free of UI code so it can
// be tested on its own (`swift test` here, or ⌘U in Xcode).
let package = Package(
    name: "ModManagerCore",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ModManagerCore", targets: ["ModManagerCore"]),
    ],
    dependencies: [
        // SMAPI's log is parsed and shown with the log viewer the apps share.
        .package(url: "https://github.com/matguitarist/LogKit", from: "0.7.0"),
        // Runs ditto, zip, tar and SMAPI's installer without blocking on a full pipe.
        .package(url: "https://github.com/matguitarist/ProcessKit", from: "0.3.0"),
        // Mod archives and save backups: Zip Slip checks, nothing half-written.
        .package(url: "https://github.com/matguitarist/ArchiveKit", from: "0.3.1"),
        // Mod and SMAPI downloads that resume after a dropped connection; SMAPI's GitHub releases.
        .package(url: "https://github.com/matguitarist/DownloadKit", from: "0.3.0"),
        // Folder sizes that count hard links once (the tests measure kept versions with it).
        .package(url: "https://github.com/matguitarist/FileKit", from: "0.3.0"),
        // Steam's libraries and the game's manifest (where it is, whether an update waits).
        .package(url: "https://github.com/matguitarist/SteamKit", from: "0.2.0"),
        // Shared Nexus Mods client and filter rules.
        .package(url: "https://github.com/matguitarist/NexusKit", from: "0.2.0"),
    ],
    targets: [
        .target(name: "ModManagerCore",
                dependencies: [
                    .product(name: "LogKit", package: "LogKit"),
                    .product(name: "ProcessKit", package: "ProcessKit"),
                    .product(name: "ArchiveKit", package: "ArchiveKit"),
                    .product(name: "DownloadKit", package: "DownloadKit"),
                    .product(name: "SteamKit", package: "SteamKit"),
                    .product(name: "NexusKit", package: "NexusKit"),
                ],
                resources: [.process("Resources")]),
        .testTarget(name: "ModManagerCoreTests", dependencies: [
            "ModManagerCore",
            .product(name: "ProcessKit", package: "ProcessKit"),
            .product(name: "DownloadKit", package: "DownloadKit"),
            .product(name: "FileKit", package: "FileKit"),
            .product(name: "SteamKit", package: "SteamKit"),
            .product(name: "NexusKit", package: "NexusKit"),
        ]),
    ]
)
