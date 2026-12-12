// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CurioCore",
    platforms: [
        .macOS(.v15),
        .iOS(.v18),
        .watchOS(.v11)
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
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .testTarget(
            name: "CurioCoreTests",
            dependencies: ["CurioCore"]
        )
    ]
)
