import AppIntents
import CurioCore
import SwiftUI
import WidgetKit

// MARK: - Control Center, Lock Screen & Action Button Controls (iOS 18+ / macOS 26+)

@available(iOS 18.0, macOS 26.0, *)
public struct CurioQuickAddControl: ControlWidget {
    public static let kind: String = "com.curiodb.control.quickAdd"

    public init() {}

    public var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(
            kind: Self.kind,
            intent: CurioControlQuickAddConfiguration.self
        ) { configuration in
            let titleText = configuration.collection?.title ?? "Quick Add"
            let symbol = configuration.collection.map { CurioWidgetColor.outlineIcon($0.iconName) } ?? "plus.square.on.square"
            ControlWidgetButton(
                action: CurioControlQuickAddIntent(
                    collectionIDString: configuration.collection?.id.uuidString
                )
            ) {
                Label(titleText, systemImage: symbol)
            }
        }
        .displayName("Quick Add Item")
        .description("Create a new item in your chosen Curio collection with one tap.")
    }
}

@available(iOS 18.0, macOS 26.0, *)
public struct CurioScanBarcodeControl: ControlWidget {
    public static let kind: String = "com.curiodb.control.scanBarcode"

    public init() {}

    public var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: CurioControlScanBarcodeIntent()) {
                Label("Scan ISBN / Barcode", systemImage: "barcode.viewfinder")
            }
        }
        .displayName("Scan Barcode")
        .description("Open Curio's Barcode Studio to scan or look up books, vinyl, games, or media items.")
    }
}

@available(iOS 18.0, macOS 26.0, *)
public struct CurioSearchCollectionsControl: ControlWidget {
    public static let kind: String = "com.curiodb.control.searchCollections"

    public init() {}

    public var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: CurioControlSearchIntent()) {
                Label("Search Curio", systemImage: "magnifyingglass")
            }
        }
        .displayName("Search Collections")
        .description("Jump straight to global search across your unlocked Curio collections.")
    }
}

@available(iOS 18.0, macOS 26.0, *)
public struct CurioOpenHomeControl: ControlWidget {
    public static let kind: String = "com.curiodb.control.openHome"

    public init() {}

    public var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: CurioControlOpenHomeIntent()) {
                Label("Workspace Home", systemImage: "house")
            }
        }
        .displayName("Open Workspace Home")
        .description("Open Curio directly to your Workspace Home Bento overview.")
    }
}

@available(iOS 18.0, macOS 26.0, *)
public struct CurioOpenPinnedControl: ControlWidget {
    public static let kind: String = "com.curiodb.control.openPinned"

    public init() {}

    public var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: CurioControlOpenPinnedIntent()) {
                Label("Pinned Items", systemImage: "pin")
            }
        }
        .displayName("Open Pinned")
        .description("Jump straight to your Pinned items in Curio.")
    }
}

@available(iOS 18.0, macOS 26.0, *)
public struct CurioLockVaultsControl: ControlWidget {
    public static let kind: String = "com.curiodb.control.lockVaults"

    public init() {}

    public var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: CurioLockVaultsIntent()) {
                Label("Lock Collections", systemImage: "lock.shield")
            }
        }
        .displayName("Lock Protected Collections")
        .description("Immediately lock all biometric-protected Curio collections.")
    }
}
