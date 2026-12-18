// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CurioCore",
    platforms: [
        .macOS(.v15),
        .iOS(.v18)
    ],
    products: [
        .library(
            name: "CurioCore",
            targets: ["CurioCore"]
        )
    ],
    targets: [
        .target(
            name: "CurioCore",
            resources: [
                .process("PrivacyInfo.xcprivacy"),
                .process("Resources/CurioSeedCatalogPack.json")
            ],
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedLibrary("z")
            ]
        ),
        .testTarget(
            name: "CurioCoreTests",
            dependencies: ["CurioCore"]
        )
    ]
)
