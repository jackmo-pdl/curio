import SwiftUI
import TipKit

// MARK: - Native Apple TipKit Configuration & Eligibility Coordinator

/// Lightweight, HIG-compliant `TipKit` coordinator for Curio across macOS, iOS, and iPadOS.
///
/// Following Apple's Human Interface Guidelines (*Offering Help*), Curio defines only **three**
/// quiet, single-card native `TipKit` tips across the entire app—never multi-step `[1/2]` mini-tours,
/// never category quizzes, never modal-sheet banners, and never more than one tip on screen at once:
/// 1. ``CurioHomeGettingStartedTip`` — Shown on Home / Sidebar only when the user skipped the
///    first-launch Welcome sheet without opening *Getting Started*.
/// 2. ``CurioCollectionLayoutsTip`` — Shown once inside a collection workspace to highlight
///    switching between List, Gallery, Table, Kanban, and Calendar views.
/// 3. ``CurioBarcodeQuickScanTip`` — Ordered after ``CurioCollectionLayoutsTip`` via `TipGroup(.ordered)`
///    and only eligible after the user interacts with a collection without yet opening Barcode Studio.
@MainActor
public enum CurioTipKitCoordinator {
    private static var didConfigure = false
    private static var lastOnboardingVisible = false
    private static var lastWalkthroughActive = false
    private static var lastHasCompletedOnboarding = false
    private static var lastDidSkipGettingStarted = false

    /// Configures Apple's native `TipKit` datastore once per process launch.
    public static func configureIfNeeded(resetForTesting: Bool = false) {
        if resetForTesting && !didConfigure {
            try? Tips.resetDatastore()
        }
        guard !didConfigure else { return }
        do {
            try Tips.configure([
                .displayFrequency(.immediate)
            ])
            didConfigure = true
        } catch {
            // Safe fallback in unit test or preview contexts where TipKit was already configured.
            didConfigure = true
        }
    }

    /// Synchronizes onboarding state into TipKit `@Parameter` rules so contextual tips never
    /// compete with the Welcome sheet or an active spotlight walkthrough.
    public static func syncEligibility(
        isOnboardingVisible: Bool,
        isWalkthroughActive: Bool = false,
        hasCompletedOnboarding: Bool,
        didSkipGettingStarted: Bool = false,
        hasGettingStartedCollection: Bool = true
    ) {
        configureIfNeeded()

        lastOnboardingVisible = isOnboardingVisible
        lastWalkthroughActive = isWalkthroughActive
        lastHasCompletedOnboarding = hasCompletedOnboarding
        lastDidSkipGettingStarted = didSkipGettingStarted

        let canShowContextualTips = hasCompletedOnboarding && !isOnboardingVisible && !isWalkthroughActive

        CurioHomeGettingStartedTip.isEligible =
            canShowContextualTips && didSkipGettingStarted && hasGettingStartedCollection
        CurioCollectionLayoutsTip.isPostOnboardingReady = canShowContextualTips
        CurioBarcodeQuickScanTip.isPostOnboardingReady = canShowContextualTips
    }

    // MARK: - Organic Feature Discovery Invalidations (HIG: Never Explain What Was Already Used)

    /// Invalidates the Home *Getting Started* tip once the user opens *Getting Started* or starts a walkthrough.
    public static func markGettingStartedOpened() {
        configureIfNeeded()
        lastDidSkipGettingStarted = false
        CurioHomeGettingStartedTip.isEligible = false
        CurioHomeGettingStartedTip().invalidate(reason: .actionPerformed)
    }

    /// Invalidates the collection layouts tip as soon as the user switches layouts organically,
    /// and records collection interaction so subsequent discovery can unlock naturally later.
    public static func markViewSwitcherUsed() {
        configureIfNeeded()
        CurioCollectionLayoutsTip().invalidate(reason: .actionPerformed)
        CurioBarcodeQuickScanTip.hasInteractedWithCollection = true
    }

    /// Records that the user added or edited a collection item.
    public static func markAddItemUsed() {
        configureIfNeeded()
        CurioBarcodeQuickScanTip.hasInteractedWithCollection = true
    }

    /// Records that the user created or linked a note.
    public static func markNoteLinkUsed() {
        configureIfNeeded()
        CurioBarcodeQuickScanTip.hasInteractedWithCollection = true
    }

    /// Resets post-Welcome collection interaction state when replaying the Welcome sheet.
    public static func resetPostWelcomeInteractionState() {
        configureIfNeeded()
        CurioBarcodeQuickScanTip.hasInteractedWithCollection = false
    }

    /// Invalidates the Barcode Studio discovery tip immediately when the user opens Barcode Studio organically.
    public static func markBarcodeStudioUsed() {
        configureIfNeeded()
        CurioBarcodeQuickScanTip().invalidate(reason: .actionPerformed)
    }

    /// Resets all native `TipKit` tips so they can become eligible again when requested from Settings -> Help.
    public static func resetAllTips(
        hasCompletedOnboarding: Bool? = nil,
        didSkipGettingStarted: Bool? = nil,
        hasGettingStartedCollection: Bool = true
    ) {
        if !didConfigure {
            try? Tips.resetDatastore()
        }
        configureIfNeeded()

        let completed = hasCompletedOnboarding ?? lastHasCompletedOnboarding
        let skipped = didSkipGettingStarted ?? lastDidSkipGettingStarted
        if let didSkipGettingStarted {
            lastDidSkipGettingStarted = didSkipGettingStarted
        }
        let canShow = completed && !lastOnboardingVisible && !lastWalkthroughActive

        CurioBarcodeQuickScanTip.hasInteractedWithCollection = false
        CurioHomeGettingStartedTip.isEligible = canShow && skipped && hasGettingStartedCollection
        CurioCollectionLayoutsTip.isPostOnboardingReady = canShow
        CurioBarcodeQuickScanTip.isPostOnboardingReady = canShow

        Task { @MainActor in
            if #available(iOS 26.0, macOS 26.0, *) {
                await CurioHomeGettingStartedTip().resetEligibility()
                await CurioCollectionLayoutsTip().resetEligibility()
                await CurioBarcodeQuickScanTip().resetEligibility()
            } else {
                try? Tips.resetDatastore()
            }

            CurioHomeGettingStartedTip.isEligible = canShow && skipped && hasGettingStartedCollection
            CurioCollectionLayoutsTip.isPostOnboardingReady = canShow
            CurioBarcodeQuickScanTip.isPostOnboardingReady = canShow
        }
    }
}

// MARK: - 1. Home / Sidebar Getting Started Tip (Only When Welcome Was Skipped)

public struct CurioHomeGettingStartedTip: Tip {
    public static let openGettingStartedActionID = "curio.tip.action.openGettingStarted"

    @Parameter
    public static var isEligible: Bool = false

    public init() {}

    public var id: String { "curio.tip.home.gettingStarted.v3" }

    public var title: Text {
        Text("Getting Started Guide")
    }

    public var message: Text? {
        Text("Explore 5 short interactive items in your library whenever you want a quick tour of fields, layouts, and barcodes.")
    }

    public var image: Image? {
        Image(systemName: "sparkles")
    }

    public var actions: [Action] {
        Action(id: Self.openGettingStartedActionID, title: "Open Getting Started")
    }

    public var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
    }

    public var options: [TipOption] {
        Tips.MaxDisplayCount(2)
    }
}

// MARK: - 2. Collection Layouts Tip (Shown Once Inside a Collection)

public struct CurioCollectionLayoutsTip: Tip {
    @Parameter
    public static var isPostOnboardingReady: Bool = false

    public init() {}

    public var id: String { "curio.tip.collection.layouts.v3" }

    public var title: Text {
        Text("Switch Collection Layouts")
    }

    public var message: Text? {
        Text("View the same items as a list, gallery, table, kanban board, or calendar without duplicating data.")
    }

    public var image: Image? {
        Image(systemName: "rectangle.3.group")
    }

    public var rules: [Rule] {
        #Rule(Self.$isPostOnboardingReady) { $0 == true }
    }

    public var options: [TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

// MARK: - 3. Barcode Quick Scan Tip (Sequenced After Layouts + First Interaction)

public struct CurioBarcodeQuickScanTip: Tip {
    public static let openStudioActionID = "curio.tip.action.openBarcodeStudio"

    @Parameter
    public static var isPostOnboardingReady: Bool = false

    @Parameter
    public static var hasInteractedWithCollection: Bool = false

    public init() {}

    public var id: String { "curio.tip.collection.barcodeQuickScan.v3" }

    public var title: Text {
        Text("Scan Barcodes & QR Codes")
    }

    public var message: Text? {
        Text("Catalog books, gear, or packages in seconds by scanning ISBN, UPC, or QR codes with your camera.")
    }

    public var image: Image? {
        Image(systemName: "barcode.viewfinder")
    }

    public var actions: [Action] {
        Action(id: Self.openStudioActionID, title: "Open Barcode Studio")
    }

    public var rules: [Rule] {
        #Rule(Self.$isPostOnboardingReady) { $0 == true }
        #Rule(Self.$hasInteractedWithCollection) { $0 == true }
    }

    public var options: [TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

// MARK: - Native SwiftUI TipView Embeds (Zero Custom Chrome)

/// Native `TipView` for ``CurioHomeGettingStartedTip`` on macOS or iOS Home `List`.
public struct CurioNativeHomeGettingStartedTipView: View {
    private let tip = CurioHomeGettingStartedTip()
    private let onOpenGettingStarted: () -> Void

    public init(onOpenGettingStarted: @escaping () -> Void) {
        self.onOpenGettingStarted = onOpenGettingStarted
    }

    public var body: some View {
        TipView(tip) { action in
            if action.id == CurioHomeGettingStartedTip.openGettingStartedActionID {
                CurioTipKitCoordinator.markGettingStartedOpened()
                onOpenGettingStarted()
            }
        }
    }
}

/// Native ordered `TipGroup` (`CurioCollectionLayoutsTip` -> `CurioBarcodeQuickScanTip`)
/// rendered via Apple's standard `TipView`, applying optional outer insets only while a tip is active.
public struct CurioNativeCollectionTipGroupView: View {
    private let insets: EdgeInsets
    private let onOpenBarcodeStudio: () -> Void

    @State private var tipGroup = TipGroup(.ordered) {
        CurioCollectionLayoutsTip()
        CurioBarcodeQuickScanTip()
    }

    public init(
        insets: EdgeInsets = EdgeInsets(),
        onOpenBarcodeStudio: @escaping () -> Void
    ) {
        self.insets = insets
        self.onOpenBarcodeStudio = onOpenBarcodeStudio
    }

    public var body: some View {
        if let currentTip = tipGroup.currentTip {
            TipView(currentTip) { action in
                if action.id == CurioBarcodeQuickScanTip.openStudioActionID {
                    CurioTipKitCoordinator.markBarcodeStudioUsed()
                    onOpenBarcodeStudio()
                }
            }
            .padding(insets)
        }
    }
}

/// Native ordered `TipGroup` row for SwiftUI `List` containers on iOS/iPadOS.
/// Emits zero rows and zero sections when no tip is currently eligible.
public struct CurioNativeCollectionTipListRow: View {
    private let onOpenBarcodeStudio: () -> Void

    @State private var tipGroup = TipGroup(.ordered) {
        CurioCollectionLayoutsTip()
        CurioBarcodeQuickScanTip()
    }

    public init(onOpenBarcodeStudio: @escaping () -> Void) {
        self.onOpenBarcodeStudio = onOpenBarcodeStudio
    }

    public var body: some View {
        TipView(tipGroup.currentTip) { action in
            if action.id == CurioBarcodeQuickScanTip.openStudioActionID {
                CurioTipKitCoordinator.markBarcodeStudioUsed()
                onOpenBarcodeStudio()
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }
}
