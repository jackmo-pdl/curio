#!/usr/bin/env swift
import Foundation

// Curio Live-UI Marketing & Mac App Store Asset Generator
//
// Renders all Mac App Store screenshots (2880 x 1800, 24-bit opaque RGB PNG),
// Custom Product Page sets, Promoted IAP artwork (1024 x 1024), IAP Review screenshot,
// and website showcase assets directly from the real Curio AppStoreRelease SwiftUI views
// via `CurioTests/MarketingAssetRenderTests.swift`.

let repoRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/xcodebuild")
process.currentDirectoryURL = repoRoot

var env = ProcessInfo.processInfo.environment
env["TEST_RUNNER_CURIO_GENERATE_SCREENSHOTS"] = "1"
process.environment = env

process.arguments = [
    "test",
    "-project", "Curio.xcodeproj",
    "-scheme", "Curio",
    "-destination", "platform=macOS,arch=arm64",
    "-configuration", "AppStoreRelease",
    "-derivedDataPath", "/tmp/CurioMacMarketingBuild",
    "ENABLE_TESTABILITY=YES",
    "ONLY_ACTIVE_ARCH=YES",
    "CODE_SIGN_ENTITLEMENTS=",
    "-only-testing:CurioTests/MarketingAssetRenderTests"
]

print("Rendering authentic Curio Mac App Store & website screenshots via AppStoreRelease Views...")
try process.run()
process.waitUntilExit()

if process.terminationStatus != 0 {
    fputs("error: MarketingAssetRenderTests failed with exit code \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}

print("✅ All App Store (2880x1800), IAP (1024x1024), CPP, and website assets generated successfully.")
