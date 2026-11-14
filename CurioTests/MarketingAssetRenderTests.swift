import AppKit
import CoreGraphics
import CoreText
import CurioCore
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import Curio

@Suite("Marketing & App Store Asset Renderer")
@MainActor
struct MarketingAssetRenderTests {

    private struct BackdropPalette {
        let topHex: String
        let midHex: String
        let bottomHex: String
        let glowPrimaryHex: String
        let glowSecondaryHex: String
        let inkHex: String
    }

    @Test("Generate Mac App Store, IAP, CPP, and Website Screenshots from Live Curio Views")
    func generateAllMarketingAssets() throws {
        guard ProcessInfo.processInfo.environment["CURIO_GENERATE_SCREENSHOTS"] == "1" else {
            return
        }

        let repoRoot = URL(fileURLWithPath: "/Users/jack/Projects/CollectionsApp", isDirectory: true)
        let marketingDir = repoRoot.appendingPathComponent("marketing/screenshots", isDirectory: true)
        let defaultDir = marketingDir.appendingPathComponent("default", isDirectory: true)
        let cppCollectorsDir = marketingDir.appendingPathComponent("cpp-collectors", isDirectory: true)
        let cppPrivacyDir = marketingDir.appendingPathComponent("cpp-privacy-vault", isDirectory: true)
        let cppPowerDir = marketingDir.appendingPathComponent("cpp-automation-power", isDirectory: true)
        let cppInventoryDir = marketingDir.appendingPathComponent("cpp-inventory-assets", isDirectory: true)
        let webAssetsDir = repoRoot.appendingPathComponent("website/assets", isDirectory: true)
        let webScreensDir = webAssetsDir.appendingPathComponent("screens", isDirectory: true)

        for dir in [defaultDir, cppCollectorsDir, cppPrivacyDir, cppPowerDir, cppInventoryDir, webScreensDir] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        CurioPrivacyPolicy.shared.blockScreenCapture = false
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true
        CurioPrivacyPolicy.shared.stripImageMetadataOnImport = true
        CurioPrivacyPolicy.shared.blurWhenInactive = true
        CurioPrivacyPolicy.shared.autoLockTimeoutSeconds = 300
        CurioImageMemoryCache.evictAll()

        NSApp.setActivationPolicy(.regular)
        NSApp.appearance = NSAppearance(named: .aqua)

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-marketing-seed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proUnlockedStore = CurioProStore(
            channel: .appStore,
            secretStore: memSecrets,
            testingOverrideUnlocked: true
        )
        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: memSecrets,
            proStore: proUnlockedStore
        )
        CurioAppEnvironment.shared.setTestingStoreOverride(store)

        // Clear initial starter collections and seed business-forward + everyday workspace
        for existing in store.collections {
            try store.database.deleteCollection(id: existing.id)
        }
        try store.reloadFromDatabase()

        let seeded = try seedBusinessAndEverydayWorkspace(into: store)
        let expandedProjects: Set<UUID> = [seeded.projectsColID]

        // Harmonious minimalist frosted-glass palettes
        let sapphirePalette = BackdropPalette(
            topHex: "#F7F9FC",
            midHex: "#EDF2F9",
            bottomHex: "#E1E9F4",
            glowPrimaryHex: "#007AFF",
            glowSecondaryHex: "#5856D6",
            inkHex: "#0F172A"
        )
        let indigoPalette = BackdropPalette(
            topHex: "#F7F8FC",
            midHex: "#ECEFF8",
            bottomHex: "#E2E6F4",
            glowPrimaryHex: "#5856D6",
            glowSecondaryHex: "#007AFF",
            inkHex: "#0F172A"
        )
        let tealPalette = BackdropPalette(
            topHex: "#F6FAFB",
            midHex: "#EBF3F6",
            bottomHex: "#DFECEF",
            glowPrimaryHex: "#00A3A8",
            glowSecondaryHex: "#007AFF",
            inkHex: "#0F172A"
        )
        let silverSlatePalette = BackdropPalette(
            topHex: "#F8F9FB",
            midHex: "#EEF1F6",
            bottomHex: "#E3E8F0",
            glowPrimaryHex: "#475569",
            glowSecondaryHex: "#007AFF",
            inkHex: "#0F172A"
        )
        let emeraldSlatePalette = BackdropPalette(
            topHex: "#F6FAF9",
            midHex: "#ECF3F2",
            bottomHex: "#E1ECEB",
            glowPrimaryHex: "#1E9E6A",
            glowSecondaryHex: "#3B82F6",
            inkHex: "#0F172A"
        )

        let windowSize = NSSize(width: 1236, height: 702)

        // =========================================================================
        // 1. HERO: 3-Column Client Projects Workspace
        // =========================================================================
        store.showingFavoritesOnly = false
        store.searchQuery = ""
        store.selectCollection(seeded.projectsColID, selectingDocumentID: seeded.meridianBrandDocID, recordHistory: false)
        store.isSummaryCollapsed = false

        let heroWindowImg = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects)
        }
        try renderAppStorePoster(
            headline: "Everything you track, structured.",
            windowImage: heroWindowImg,
            palette: sapphirePalette,
            to: defaultDir.appendingPathComponent("01-hero-workspace.png")
        )
        try renderWebsiteShowcaseCard(
            windowImage: heroWindowImg,
            palette: sapphirePalette,
            to: webScreensDir.appendingPathComponent("workspace-overview.png")
        )

        // =========================================================================
        // 2. RELATIONAL LINKS & LIVE FORMULAS: Clients & Contacts -> Meridian Health
        // =========================================================================
        store.selectCollection(seeded.clientsColID, selectingDocumentID: seeded.meridianClientDocID, recordHistory: false)
        store.isSummaryCollapsed = false

        let relationalWindowImg = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects)
        }
        try renderAppStorePoster(
            headline: "Connected records and live formulas.",
            windowImage: relationalWindowImg,
            palette: indigoPalette,
            to: defaultDir.appendingPathComponent("02-formulas-relationships.png")
        )
        try renderAppStorePoster(
            headline: "Connected records and live formulas.",
            windowImage: relationalWindowImg,
            palette: indigoPalette,
            to: cppPowerDir.appendingPathComponent("01-power-hero.png")
        )
        try renderWebsiteShowcaseCard(
            windowImage: relationalWindowImg,
            palette: indigoPalette,
            to: webScreensDir.appendingPathComponent("power-formulas.png")
        )

        // =========================================================================
        // 3. EXPLORER & SWIFT CHARTS: Equipment & Assets Analytics
        // =========================================================================
        store.selectCollection(seeded.assetsColID, selectingDocumentID: seeded.macBookAssetDocID, recordHistory: false)
        store.activeLayout = .charts

        let explorerChartsWindowImg = try captureWorkspaceWindow(size: windowSize) {
            modalSheetComposite(
                background: MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects),
                sheetWidth: 1020,
                sheetHeight: 616
            ) {
                CollectionExplorerSheet(store: store)
            }
        }
        try renderAppStorePoster(
            headline: "Tables, boards, and visual insights.",
            windowImage: explorerChartsWindowImg,
            palette: tealPalette,
            to: defaultDir.appendingPathComponent("03-explorer-charts.png")
        )
        try renderAppStorePoster(
            headline: "Instant asset and category breakdowns.",
            windowImage: explorerChartsWindowImg,
            palette: tealPalette,
            to: cppInventoryDir.appendingPathComponent("02-inventory-charts.png")
        )
        try renderWebsiteShowcaseCard(
            windowImage: explorerChartsWindowImg,
            palette: tealPalette,
            to: webScreensDir.appendingPathComponent("explorer-charts.png")
        )

        // =========================================================================
        // 4. TEMPLATES & CSV IMPORT: Start from Templates or Import Spreadsheets
        // =========================================================================
        store.activeLayout = .table
        store.selectCollection(seeded.assetsColID, selectingDocumentID: seeded.macBookAssetDocID, recordHistory: false)

        let templatesWindowImg = try captureWorkspaceWindow(size: windowSize) {
            modalSheetComposite(
                background: MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects),
                sheetWidth: 472,
                sheetHeight: 570
            ) {
                NewCollectionSheet(store: store, editingCollection: nil)
            }
        }
        try renderAppStorePoster(
            headline: "Start from templates or import CSV.",
            windowImage: templatesWindowImg,
            palette: silverSlatePalette,
            to: defaultDir.appendingPathComponent("04-templates-csv.png")
        )
        try renderAppStorePoster(
            headline: "Start from templates or build your own.",
            windowImage: templatesWindowImg,
            palette: silverSlatePalette,
            to: cppCollectorsDir.appendingPathComponent("04-collectors-links.png")
        )

        // =========================================================================
        // 5. PRIVACY & SECURITY: Touch ID Locked Vault + Offline-by-Default Settings
        // =========================================================================
        store.lockAllProtectedCollections()
        store.selectCollection(seeded.projectsColID, selectingDocumentID: seeded.meridianBrandDocID, recordHistory: false)
        store.isSummaryCollapsed = false
        store.settingsInitialSubpage = "security"

        let privacyWindowImg = try captureWorkspaceWindow(size: windowSize) {
            modalSheetComposite(
                background: MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects),
                sheetWidth: 476,
                sheetHeight: 590
            ) {
                SettingsModalSheet(store: store)
            }
        }
        try renderAppStorePoster(
            headline: "Local by default. Locked with Touch ID.",
            windowImage: privacyWindowImg,
            palette: emeraldSlatePalette,
            to: defaultDir.appendingPathComponent("05-privacy-security.png")
        )
        try renderAppStorePoster(
            headline: "Local by default. Locked with Touch ID.",
            windowImage: privacyWindowImg,
            palette: emeraldSlatePalette,
            to: cppPrivacyDir.appendingPathComponent("01-privacy-hero.png")
        )
        try renderAppStorePoster(
            headline: "Keep policies and serials offline.",
            windowImage: privacyWindowImg,
            palette: emeraldSlatePalette,
            to: cppInventoryDir.appendingPathComponent("03-inventory-privacy.png")
        )
        try renderWebsiteShowcaseCard(
            windowImage: privacyWindowImg,
            palette: emeraldSlatePalette,
            to: webScreensDir.appendingPathComponent("privacy-vault.png")
        )

        // =========================================================================
        // 6. SHORTCUTS & SPREADSHEETS: Siri & Apple Shortcuts over Software & Vendors
        // =========================================================================
        store.selectCollection(seeded.softwareColID, selectingDocumentID: seeded.figmaVendorDocID, recordHistory: false)
        store.isSummaryCollapsed = false
        store.settingsInitialSubpage = "shortcuts"

        let shortcutsWindowImg = try captureWorkspaceWindow(size: windowSize) {
            ZStack {
                MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects)
                Color(red: 0.06, green: 0.09, blue: 0.16)
                    .opacity(0.15)
                    .ignoresSafeArea()
                HStack {
                    Spacer()
                    modalCardContainer(width: 476, height: 590) {
                        SettingsModalSheet(store: store)
                    }
                    .padding(.trailing, 56)
                }
            }
        }
        try renderAppStorePoster(
            headline: "Automate with Shortcuts and spreadsheets.",
            windowImage: shortcutsWindowImg,
            palette: indigoPalette,
            to: defaultDir.appendingPathComponent("06-shortcuts-automation.png")
        )
        try renderAppStorePoster(
            headline: "Automate with Apple Shortcuts.",
            windowImage: shortcutsWindowImg,
            palette: indigoPalette,
            to: cppPowerDir.appendingPathComponent("02-power-shortcuts.png")
        )
        try renderWebsiteShowcaseCard(
            windowImage: shortcutsWindowImg,
            palette: indigoPalette,
            to: webScreensDir.appendingPathComponent("automation-shortcuts.png")
        )

        // =========================================================================
        // 7. ADDITIONAL SPECIALIZED VIEWS FOR CPPs, WEBSITE, AND IAP REVIEW
        // =========================================================================

        // 7A. Equipment & Assets 3-Column Hero (Inventory CPP + Website)
        store.selectCollection(seeded.assetsColID, selectingDocumentID: seeded.macBookAssetDocID, recordHistory: false)
        store.isSummaryCollapsed = false
        let inventoryHeroImg = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects)
        }
        try renderAppStorePoster(
            headline: "Track equipment, serials, and value.",
            windowImage: inventoryHeroImg,
            palette: tealPalette,
            to: cppInventoryDir.appendingPathComponent("01-inventory-hero.png")
        )
        try renderWebsiteShowcaseCard(
            windowImage: inventoryHeroImg,
            palette: tealPalette,
            to: webScreensDir.appendingPathComponent("inventory-gear.png")
        )

        // 7B. Spreadsheets, Import & Export Sheet (Inventory & Privacy Portability)
        store.selectCollection(seeded.assetsColID, selectingDocumentID: seeded.macBookAssetDocID, recordHistory: false)
        store.settingsInitialSubpage = "spreadsheetsAndExport"
        let spreadsheetsExportImg = try captureWorkspaceWindow(size: windowSize) {
            modalSheetComposite(
                background: MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects),
                sheetWidth: 476,
                sheetHeight: 590
            ) {
                SettingsModalSheet(store: store)
            }
        }
        try renderAppStorePoster(
            headline: "One-click CSV exports and backups.",
            windowImage: spreadsheetsExportImg,
            palette: silverSlatePalette,
            to: cppInventoryDir.appendingPathComponent("04-inventory-export.png")
        )
        try renderAppStorePoster(
            headline: "Portable CSV exports and encrypted backups.",
            windowImage: spreadsheetsExportImg,
            palette: silverSlatePalette,
            to: cppPrivacyDir.appendingPathComponent("04-privacy-portability.png")
        )

        // 7C. Kanban Board Explorer on Client Projects (Power CPP)
        store.selectCollection(seeded.projectsColID, selectingDocumentID: seeded.meridianBrandDocID, recordHistory: false)
        store.activeLayout = .kanban
        store.activeKanbanFieldID = seeded.projectStatusFieldID
        let kanbanBoardImg = try captureWorkspaceWindow(size: windowSize) {
            modalSheetComposite(
                background: MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects),
                sheetWidth: 1040,
                sheetHeight: 618
            ) {
                CollectionExplorerSheet(store: store)
            }
        }
        try renderAppStorePoster(
            headline: "Multi-column tables, boards, and charts.",
            windowImage: kanbanBoardImg,
            palette: sapphirePalette,
            to: cppPowerDir.appendingPathComponent("03-power-charts.png")
        )
        store.activeLayout = .table

        // 7D. Fields & Schema Designer Sheet (22 Structured Field Types)
        store.selectCollection(seeded.projectsColID, selectingDocumentID: seeded.meridianBrandDocID, recordHistory: false)
        let fieldsSheetImg = try captureWorkspaceWindow(size: windowSize) {
            modalSheetComposite(
                background: MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects),
                sheetWidth: 452,
                sheetHeight: 590
            ) {
                FieldsManagerSheet(store: store, initialEditMode: false)
            }
        }
        try renderAppStorePoster(
            headline: "22 field types, formulas, and rollups.",
            windowImage: fieldsSheetImg,
            palette: indigoPalette,
            to: cppPowerDir.appendingPathComponent("04-power-autofill.png")
        )
        try renderAppStorePoster(
            headline: "22 field types, including AES-256 secrets.",
            windowImage: fieldsSheetImg,
            palette: emeraldSlatePalette,
            to: cppPrivacyDir.appendingPathComponent("03-privacy-charts.png")
        )

        // 7E. Software & Vendors 3-Column Clean View (Privacy Workspace)
        store.selectCollection(seeded.softwareColID, selectingDocumentID: seeded.figmaVendorDocID, recordHistory: false)
        let softwareWorkspaceImg = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects)
        }
        try renderAppStorePoster(
            headline: "Everything stays on your Mac.",
            windowImage: softwareWorkspaceImg,
            palette: silverSlatePalette,
            to: cppPrivacyDir.appendingPathComponent("02-privacy-workspace.png")
        )

        // 7F. Reading & Research 3-Column + Gallery + Command-K Search (Collectors & Everyday Use)
        store.selectCollection(seeded.readingColID, selectingDocumentID: seeded.designEverydayDocID, recordHistory: false)
        let readingHeroImg = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects)
        }
        try renderAppStorePoster(
            headline: "Every book, note, and library, organized.",
            windowImage: readingHeroImg,
            palette: emeraldSlatePalette,
            to: cppCollectorsDir.appendingPathComponent("01-collectors-hero.png")
        )
        try renderWebsiteShowcaseCard(
            windowImage: readingHeroImg,
            palette: emeraldSlatePalette,
            to: webScreensDir.appendingPathComponent("collectors-vinyl.png")
        )

        let commandSearchImg = try captureWorkspaceWindow(size: windowSize) {
            modalSheetComposite(
                background: MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects),
                sheetWidth: 612,
                sheetHeight: 470
            ) {
                CommandAndCatalogSheet(store: store, initialTab: 0)
            }
        }
        try renderAppStorePoster(
            headline: "Instant search across every collection.",
            windowImage: commandSearchImg,
            palette: sapphirePalette,
            to: cppCollectorsDir.appendingPathComponent("02-collectors-autofill.png")
        )
        try renderWebsiteShowcaseCard(
            windowImage: commandSearchImg,
            palette: sapphirePalette,
            to: webScreensDir.appendingPathComponent("catalog-autofill.png")
        )

        store.activeLayout = .grid
        let readingGalleryImg = try captureWorkspaceWindow(size: windowSize) {
            modalSheetComposite(
                background: MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects),
                sheetWidth: 1020,
                sheetHeight: 616
            ) {
                CollectionExplorerSheet(store: store)
            }
        }
        try renderAppStorePoster(
            headline: "Gallery grids, tables, and visual stats.",
            windowImage: readingGalleryImg,
            palette: silverSlatePalette,
            to: cppCollectorsDir.appendingPathComponent("03-collectors-charts.png")
        )
        store.activeLayout = .table

        // 7G. App Store Connect IAP Review Screenshot (Real StoreKit 2 CurioProPaywallSheet)
        let freeAppStorePro = CurioProStore(
            channel: .appStore,
            secretStore: InMemorySecretStore(),
            testingOverrideUnlocked: nil
        )
        store.selectCollection(seeded.projectsColID, selectingDocumentID: seeded.meridianBrandDocID, recordHistory: false)
        let iapReviewWindowImg = try captureWorkspaceWindow(size: windowSize) {
            modalSheetComposite(
                background: MainWorkspaceView(store: store, initialExpandedParentIDs: expandedProjects),
                sheetWidth: 468,
                sheetHeight: 500
            ) {
                CurioProPaywallSheet(
                    proStore: freeAppStorePro,
                    activeCollectionName: "Client Projects",
                    activeCollectionDocCount: 42
                )
            }
        }
        try renderAppStorePoster(
            headline: "One-time purchase. Unlimited records.",
            windowImage: iapReviewWindowImg,
            palette: indigoPalette,
            to: marketingDir.appendingPathComponent("iap-review-curio-pro-2880x1800.png")
        )

        // 7H. App Store Promoted IAP Icon (1024x1024 opaque RGB PNG) + Website Icons
        let appIconSourceURL = repoRoot.appendingPathComponent("Curio/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png")
        try renderIAPricePromoIcon(
            appIconURL: appIconSourceURL,
            to: marketingDir.appendingPathComponent("iap-curio-pro-1024x1024.png")
        )
        try syncWebsiteAppIcons(
            logosRoot: repoRoot.appendingPathComponent("logos", isDirectory: true),
            webAssetsDir: webAssetsDir
        )

        CurioAppEnvironment.shared.setTestingStoreOverride(nil)
    }

    // MARK: - Modal Sheet Framing Helpers

    @ViewBuilder
    private func modalCardContainer<SheetContent: View>(
        width: CGFloat,
        height: CGFloat,
        @ViewBuilder content: () -> SheetContent
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack {
            CurioColumnBackground()
            content()
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(Color.white.opacity(0.75), lineWidth: 1.0)
        )
        .overlay(
            shape.strokeBorder(Color.black.opacity(0.11), lineWidth: 0.75)
        )
        .shadow(color: Color.black.opacity(0.20), radius: 34, x: 0, y: 18)
        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 3)
    }

    @ViewBuilder
    private func modalSheetComposite<Bg: View, SheetContent: View>(
        background: Bg,
        sheetWidth: CGFloat,
        sheetHeight: CGFloat,
        @ViewBuilder sheet: () -> SheetContent
    ) -> some View {
        ZStack {
            background
            Color(red: 0.06, green: 0.09, blue: 0.16)
                .opacity(0.17)
                .ignoresSafeArea()
            modalCardContainer(width: sheetWidth, height: sheetHeight, content: sheet)
        }
    }

    // MARK: - 2x Retina NSWindow View Capture

    private func captureWorkspaceWindow<Content: View>(
        size: NSSize,
        @ViewBuilder content: () -> Content
    ) throws -> CGImage {
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: 60, y: 60), size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.alphaValue = 0.01

        let hosting = NSHostingView(
            rootView: content()
                .environment(\.colorScheme, .light)
                .environment(\.controlActiveState, .key)
                .environment(\.curioStaticSnapshotMode, true)
                .frame(width: size.width, height: size.height)
        )
        hosting.appearance = NSAppearance(named: .aqua)
        hosting.frame = NSRect(origin: .zero, size: size)
        window.contentView = hosting
        window.setContentSize(size)
        window.orderBack(nil)
        window.displayIfNeeded()

        for _ in 0..<12 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.035))
        }
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()

        let bounds = hosting.bounds
        let pxW = Int(bounds.width * 2)
        let pxH = Int(bounds.height * 2)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxW,
            pixelsHigh: pxH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            window.orderOut(nil)
            throw NSError(domain: "MarketingAssetRenderTests", code: 1)
        }

        rep.size = bounds.size
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            hosting.cacheDisplay(in: bounds, to: rep)
        }
        window.orderOut(nil)

        guard let rawCG = rep.cgImage else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 2)
        }

        // Composite crisp active macOS traffic lights onto the exact y = 23pt toolbar axis
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: pxW * 4,
            space: sRGB,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return rawCG
        }

        ctx.draw(rawCG, in: CGRect(x: 0, y: 0, width: pxW, height: pxH))

        // Coordinate origin in CGContext is bottom-left; top bar centerline y_top = 23pt -> 46px from top
        let centerY = CGFloat(pxH) - 46.0
        let lights: [(xPt: CGFloat, fillHex: String, borderHex: String)] = [
            (20, "#FF5F57", "#E0443E"),
            (40, "#FEBC2E", "#D89E24"),
            (60, "#28C840", "#1AAB29")
        ]
        for light in lights {
            let cx = light.xPt * 2.0
            let r: CGFloat = 12.0 // 6pt radius = 12px @ 2x
            let circleRect = CGRect(x: cx - r, y: centerY - r, width: r * 2, height: r * 2)
            ctx.setFillColor(cgColor(hex: light.fillHex))
            ctx.fillEllipse(in: circleRect)
            ctx.setStrokeColor(cgColor(hex: light.borderHex, alpha: 0.75))
            ctx.setLineWidth(1.0)
            ctx.strokeEllipse(in: circleRect.insetBy(dx: 0.5, dy: 0.5))
        }

        return ctx.makeImage() ?? rawCG
    }

    // MARK: - 2880 x 1800 Minimalist Refractive Glass App Store Poster (24-bit Opaque RGB)

    private func renderAppStorePoster(
        headline: String,
        windowImage: CGImage,
        palette: BackdropPalette,
        to destinationURL: URL
    ) throws {
        let width = 2880
        let height = 1800
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

        // noneSkipLast guarantees a 24-bit opaque PNG (`hasAlpha: no`) via ImageIO
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: sRGB,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 3)
        }

        ctx.interpolationQuality = .high
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        // 1. Base studio architectural gradient (top -> mid -> bottom)
        let baseColors = [
            cgColor(hex: palette.topHex),
            cgColor(hex: palette.midHex),
            cgColor(hex: palette.bottomHex)
        ] as CFArray
        let baseLocations: [CGFloat] = [0.0, 0.52, 1.0]
        if let grad = CGGradient(colorsSpace: sRGB, colors: baseColors, locations: baseLocations) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: CGFloat(width) * 0.5, y: CGFloat(height)),
                end: CGPoint(x: CGFloat(width) * 0.5, y: 0),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }

        // 2. Restrained atmospheric color caustics (soft, luminous, zero clutter)
        drawRadialBloom(
            in: ctx,
            space: sRGB,
            center: CGPoint(x: CGFloat(width) * 0.18, y: CGFloat(height) * 0.84),
            radius: 1050,
            hex: palette.glowPrimaryHex,
            alpha: 0.105
        )
        drawRadialBloom(
            in: ctx,
            space: sRGB,
            center: CGPoint(x: CGFloat(width) * 0.84, y: CGFloat(height) * 0.22),
            radius: 1120,
            hex: palette.glowSecondaryHex,
            alpha: 0.095
        )
        drawRadialBloom(
            in: ctx,
            space: sRGB,
            center: CGPoint(x: CGFloat(width) * 0.50, y: CGFloat(height) * 0.94),
            radius: 900,
            hex: "#FFFFFF",
            alpha: 0.65
        )

        // 3. Subtle refractive glass arcs echoing Curio's sculpted ribbon geometry
        drawRefractiveGlassArcs(in: ctx, space: sRGB, width: CGFloat(width), height: CGFloat(height))

        // 4. Minimalist single-line SF Pro Display headline (centered, tight optical tracking, zero eyebrow text)
        drawCenteredHeadline(
            headline,
            in: ctx,
            canvasWidth: CGFloat(width),
            baselineYFromBottom: CGFloat(height) - 188,
            fontSizePx: 84,
            inkHex: palette.inkHex
        )

        // 5. Window geometry: 2472 x 1404 px centered horizontally, anchored cleanly with generous air
        let winW: CGFloat = 2472
        let winH: CGFloat = 1404
        let winX = (CGFloat(width) - winW) / 2.0
        let winY: CGFloat = 86.0 // 43pt bottom margin @ 2x
        let winRect = CGRect(x: winX, y: winY, width: winW, height: winH)

        drawElevatedGlassFramedWindow(
            windowImage,
            in: ctx,
            space: sRGB,
            winRect: winRect,
            innerCornerRadius: 24.0,
            glassBezelPadding: 14.0
        )

        guard let finalImage = ctx.makeImage() else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 4)
        }
        try writeOpaquePNG(finalImage, to: destinationURL)
    }

    private func renderWebsiteShowcaseCard(
        windowImage: CGImage,
        palette: BackdropPalette,
        to destinationURL: URL
    ) throws {
        let width = 2440
        let height = 1360
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: sRGB,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 5)
        }

        ctx.interpolationQuality = .high
        let baseColors = [
            cgColor(hex: palette.topHex),
            cgColor(hex: palette.midHex),
            cgColor(hex: palette.bottomHex)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: sRGB, colors: baseColors, locations: [0.0, 0.5, 1.0]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: CGFloat(width) * 0.5, y: CGFloat(height)),
                end: CGPoint(x: CGFloat(width) * 0.5, y: 0),
                options: []
            )
        }
        drawRadialBloom(
            in: ctx,
            space: sRGB,
            center: CGPoint(x: CGFloat(width) * 0.16, y: CGFloat(height) * 0.85),
            radius: 900,
            hex: palette.glowPrimaryHex,
            alpha: 0.10
        )
        drawRadialBloom(
            in: ctx,
            space: sRGB,
            center: CGPoint(x: CGFloat(width) * 0.86, y: CGFloat(height) * 0.18),
            radius: 900,
            hex: palette.glowSecondaryHex,
            alpha: 0.09
        )
        drawRefractiveGlassArcs(in: ctx, space: sRGB, width: CGFloat(width), height: CGFloat(height))

        let scale: CGFloat = 0.90
        let winW = 2472.0 * scale
        let winH = 1404.0 * scale
        let winRect = CGRect(
            x: (CGFloat(width) - winW) / 2.0,
            y: (CGFloat(height) - winH) / 2.0,
            width: winW,
            height: winH
        )
        drawElevatedGlassFramedWindow(
            windowImage,
            in: ctx,
            space: sRGB,
            winRect: winRect,
            innerCornerRadius: 22.0,
            glassBezelPadding: 12.0
        )

        if let outImg = ctx.makeImage() {
            try writeOpaquePNG(outImg, to: destinationURL)
        }
    }

    // MARK: - Optical Glass Pedestal, Arcs, Shadows & Typography

    private func drawRefractiveGlassArcs(
        in ctx: CGContext,
        space: CGColorSpace,
        width: CGFloat,
        height: CGFloat
    ) {
        ctx.saveGState()

        // Left-top sweeping frosted ribbon plane
        let arc1 = CGMutablePath()
        arc1.move(to: CGPoint(x: -120, y: height * 0.62))
        arc1.addCurve(
            to: CGPoint(x: width * 0.46, y: height + 120),
            control1: CGPoint(x: width * 0.10, y: height * 0.78),
            control2: CGPoint(x: width * 0.28, y: height * 0.96)
        )
        arc1.addLine(to: CGPoint(x: -120, y: height + 120))
        arc1.closeSubpath()

        ctx.saveGState()
        ctx.addPath(arc1)
        ctx.clip()
        if let g1 = CGGradient(
            colorsSpace: space,
            colors: [
                cgColor(hex: "#FFFFFF", alpha: 0.42),
                cgColor(hex: "#FFFFFF", alpha: 0.04)
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(
                g1,
                start: CGPoint(x: width * 0.30, y: height * 0.95),
                end: CGPoint(x: 0, y: height * 0.60),
                options: []
            )
        }
        ctx.restoreGState()

        let edge1 = CGMutablePath()
        edge1.move(to: CGPoint(x: -120, y: height * 0.62))
        edge1.addCurve(
            to: CGPoint(x: width * 0.46, y: height + 120),
            control1: CGPoint(x: width * 0.10, y: height * 0.78),
            control2: CGPoint(x: width * 0.28, y: height * 0.96)
        )
        ctx.addPath(edge1)
        ctx.setStrokeColor(cgColor(hex: "#FFFFFF", alpha: 0.62))
        ctx.setLineWidth(2.0)
        ctx.strokePath()

        // Right-bottom subtle specular glass plane
        let arc2 = CGMutablePath()
        arc2.move(to: CGPoint(x: width * 0.58, y: -100))
        arc2.addCurve(
            to: CGPoint(x: width + 140, y: height * 0.48),
            control1: CGPoint(x: width * 0.76, y: height * 0.08),
            control2: CGPoint(x: width * 0.92, y: height * 0.28)
        )
        arc2.addLine(to: CGPoint(x: width + 140, y: -100))
        arc2.closeSubpath()

        ctx.saveGState()
        ctx.addPath(arc2)
        ctx.clip()
        if let g2 = CGGradient(
            colorsSpace: space,
            colors: [
                cgColor(hex: "#FFFFFF", alpha: 0.34),
                cgColor(hex: "#FFFFFF", alpha: 0.02)
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(
                g2,
                start: CGPoint(x: width * 0.72, y: height * 0.24),
                end: CGPoint(x: width, y: 0),
                options: []
            )
        }
        ctx.restoreGState()

        let edge2 = CGMutablePath()
        edge2.move(to: CGPoint(x: width * 0.58, y: -100))
        edge2.addCurve(
            to: CGPoint(x: width + 140, y: height * 0.48),
            control1: CGPoint(x: width * 0.76, y: height * 0.08),
            control2: CGPoint(x: width * 0.92, y: height * 0.28)
        )
        ctx.addPath(edge2)
        ctx.setStrokeColor(cgColor(hex: "#FFFFFF", alpha: 0.50))
        ctx.setLineWidth(1.75)
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func drawElevatedGlassFramedWindow(
        _ windowImage: CGImage,
        in ctx: CGContext,
        space: CGColorSpace,
        winRect: CGRect,
        innerCornerRadius: CGFloat,
        glassBezelPadding: CGFloat
    ) {
        let outerRect = winRect.insetBy(dx: -glassBezelPadding, dy: -glassBezelPadding)
        let outerRadius = innerCornerRadius + glassBezelPadding
        let outerPath = CGPath(
            roundedRect: outerRect,
            cornerWidth: outerRadius,
            cornerHeight: outerRadius,
            transform: nil
        )
        let innerPath = CGPath(
            roundedRect: winRect,
            cornerWidth: innerCornerRadius,
            cornerHeight: innerCornerRadius,
            transform: nil
        )

        // Multi-layer physically-based elevation shadows
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -44),
            blur: 92,
            color: cgColor(hex: "#0F172A", alpha: 0.145)
        )
        ctx.addPath(outerPath)
        ctx.setFillColor(cgColor(hex: "#FFFFFF", alpha: 0.42))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -14),
            blur: 28,
            color: cgColor(hex: "#0F172A", alpha: 0.075)
        )
        ctx.addPath(outerPath)
        ctx.setFillColor(cgColor(hex: "#FFFFFF", alpha: 0.28))
        ctx.fillPath()
        ctx.restoreGState()

        // Outer translucent refractive glass bezel gradient
        ctx.saveGState()
        ctx.addPath(outerPath)
        ctx.clip()
        if let glassGrad = CGGradient(
            colorsSpace: space,
            colors: [
                cgColor(hex: "#FFFFFF", alpha: 0.72),
                cgColor(hex: "#F8FAFC", alpha: 0.36),
                cgColor(hex: "#E2E8F0", alpha: 0.42)
            ] as CFArray,
            locations: [0.0, 0.55, 1.0]
        ) {
            ctx.drawLinearGradient(
                glassGrad,
                start: CGPoint(x: outerRect.minX, y: outerRect.maxY),
                end: CGPoint(x: outerRect.maxX, y: outerRect.minY),
                options: []
            )
        }
        ctx.restoreGState()

        // Specular outer glass rim highlight
        ctx.saveGState()
        ctx.addPath(outerPath)
        ctx.setStrokeColor(cgColor(hex: "#FFFFFF", alpha: 0.88))
        ctx.setLineWidth(2.0)
        ctx.strokePath()
        ctx.restoreGState()

        ctx.saveGState()
        let outerHairline = CGPath(
            roundedRect: outerRect.insetBy(dx: -0.75, dy: -0.75),
            cornerWidth: outerRadius + 0.75,
            cornerHeight: outerRadius + 0.75,
            transform: nil
        )
        ctx.addPath(outerHairline)
        ctx.setStrokeColor(cgColor(hex: "#0F172A", alpha: 0.065))
        ctx.setLineWidth(1.2)
        ctx.strokePath()
        ctx.restoreGState()

        // Clip and draw real 2x Retina Curio window
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()
        ctx.draw(windowImage, in: winRect)
        ctx.restoreGState()

        // Crisp inner window border hairline
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.setStrokeColor(cgColor(hex: "#0F172A", alpha: 0.10))
        ctx.setLineWidth(1.5)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawCenteredHeadline(
        _ text: String,
        in ctx: CGContext,
        canvasWidth: CGFloat,
        baselineYFromBottom: CGFloat,
        fontSizePx: CGFloat,
        inkHex: String
    ) {
        let font = NSFont.systemFont(ofSize: fontSizePx, weight: .semibold)
        let nsColor = nsColorFromHex(inkHex)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: nsColor,
            .kern: -1.2 // crisp Apple SF Pro Display tracking @ 84px
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let ctLine = CTLineCreateWithAttributedString(attrStr)
        let bounds = CTLineGetBoundsWithOptions(ctLine, [.useOpticalBounds])
        let x = (canvasWidth - bounds.width) / 2.0 - bounds.origin.x

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: x, y: baselineYFromBottom)
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()
    }

    private func drawRadialBloom(
        in ctx: CGContext,
        space: CGColorSpace,
        center: CGPoint,
        radius: CGFloat,
        hex: String,
        alpha: CGFloat
    ) {
        guard let grad = CGGradient(
            colorsSpace: space,
            colors: [
                cgColor(hex: hex, alpha: alpha),
                cgColor(hex: hex, alpha: 0.0)
            ] as CFArray,
            locations: [0.0, 1.0]
        ) else { return }

        ctx.drawRadialGradient(
            grad,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: radius,
            options: []
        )
    }

    // MARK: - 1024x1024 Promoted IAP Icon & Website App Icons

    private func renderIAPricePromoIcon(appIconURL: URL, to destinationURL: URL) throws {
        let size = 1024
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: sRGB,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 6)
        }

        ctx.interpolationQuality = .high

        // Minimalist luminous pearl-silver glass studio tile
        if let grad = CGGradient(
            colorsSpace: sRGB,
            colors: [
                cgColor(hex: "#F8FAFC"),
                cgColor(hex: "#EBEEF5"),
                cgColor(hex: "#DDE4F0")
            ] as CFArray,
            locations: [0.0, 0.55, 1.0]
        ) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 512, y: 1024),
                end: CGPoint(x: 512, y: 0),
                options: []
            )
        }

        drawRadialBloom(
            in: ctx,
            space: sRGB,
            center: CGPoint(x: 240, y: 820),
            radius: 620,
            hex: "#007AFF",
            alpha: 0.14
        )
        drawRadialBloom(
            in: ctx,
            space: sRGB,
            center: CGPoint(x: 800, y: 200),
            radius: 620,
            hex: "#5856D6",
            alpha: 0.14
        )
        drawRefractiveGlassArcs(in: ctx, space: sRGB, width: 1024, height: 1024)

        // Frosted pedestal ring
        let cardRect = CGRect(x: 152, y: 214, width: 720, height: 680)
        let cardPath = CGPath(roundedRect: cardRect, cornerWidth: 148, cornerHeight: 148, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -28), blur: 60, color: cgColor(hex: "#0F172A", alpha: 0.14))
        ctx.addPath(cardPath)
        ctx.setFillColor(cgColor(hex: "#FFFFFF", alpha: 0.62))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.setStrokeColor(cgColor(hex: "#FFFFFF", alpha: 0.90))
        ctx.setLineWidth(3.0)
        ctx.strokePath()
        ctx.restoreGState()

        // Draw new Curio App Icon centered inside glass pedestal
        if let iconData = try? Data(contentsOf: appIconURL),
           let src = CGImageSourceCreateWithData(iconData as CFData, nil),
           let iconCG = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            let iconRect = CGRect(x: 252, y: 318, width: 520, height: 520)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: cgColor(hex: "#0F172A", alpha: 0.24))
            ctx.draw(iconCG, in: iconRect)
            ctx.restoreGState()
        }

        // Minimalist obsidian-graphite "PRO" pill below pedestal
        let pillRect = CGRect(x: 362, y: 96, width: 300, height: 74)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 37, cornerHeight: 37, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 20, color: cgColor(hex: "#0F172A", alpha: 0.16))
        ctx.addPath(pillPath)
        ctx.setFillColor(cgColor(hex: "#18191E"))
        ctx.fillPath()
        ctx.restoreGState()

        let proFont = NSFont.systemFont(ofSize: 34, weight: .semibold)
        let proAttr = NSAttributedString(
            string: "Curio Pro",
            attributes: [
                .font: proFont,
                .foregroundColor: NSColor.white,
                .kern: -0.6
            ]
        )
        let proLine = CTLineCreateWithAttributedString(proAttr)
        let proBounds = CTLineGetBoundsWithOptions(proLine, [.useOpticalBounds])
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(
            x: (1024.0 - proBounds.width) / 2.0 - proBounds.origin.x,
            y: pillRect.midY - proBounds.height / 2.0 - proBounds.origin.y + 1
        )
        CTLineDraw(proLine, ctx)
        ctx.restoreGState()

        if let outImg = ctx.makeImage() {
            try writeOpaquePNG(outImg, to: destinationURL)
        }
    }

    private func syncWebsiteAppIcons(logosRoot: URL, webAssetsDir: URL) throws {
        let icon1024 = logosRoot.appendingPathComponent("Curio Exports 2/Curio-iOS-Default-512x512@2x.png")
        let icon128 = logosRoot.appendingPathComponent("Curio Exports/Curio-iOS-Default-128x128@1x.png")
        let icon64 = logosRoot.appendingPathComponent("Curio Exports 2/Curio-iOS-Default-32x32@2x.png")

        if FileManager.default.fileExists(atPath: icon1024.path) {
            try Data(contentsOf: icon1024).write(to: webAssetsDir.appendingPathComponent("app-icon-1024.png"), options: .atomic)
        }
        if FileManager.default.fileExists(atPath: icon128.path) {
            try Data(contentsOf: icon128).write(to: webAssetsDir.appendingPathComponent("app-icon.png"), options: .atomic)
        }
        if FileManager.default.fileExists(atPath: icon64.path) {
            try Data(contentsOf: icon64).write(to: webAssetsDir.appendingPathComponent("favicon.png"), options: .atomic)
        }
    }

    // MARK: - PNG & Color Utilities

    private func writeOpaquePNG(_ cgImage: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 7)
        }
        let props: [CFString: Any] = [
            kCGImagePropertyHasAlpha: false
        ]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 8)
        }
    }

    private func nsColorFromHex(_ hex: String, alpha: CGFloat = 1.0) -> NSColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    private func cgColor(hex: String, alpha: CGFloat = 1.0) -> CGColor {
        nsColorFromHex(hex, alpha: alpha).cgColor
    }

    // MARK: - Custom Crisp Emblem Generator for MediaVault Thumbnails

    private func ingestEmblem(
        into vault: MediaVault,
        slug: String,
        topHex: String,
        bottomHex: String,
        symbolName: String
    ) throws -> MediaReference {
        let px = 320
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(
            data: nil,
            width: px,
            height: px,
            bitsPerComponent: 8,
            bytesPerRow: px * 4,
            space: sRGB,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 9)
        }

        let fullRect = CGRect(x: 0, y: 0, width: px, height: px)
        if let grad = CGGradient(
            colorsSpace: sRGB,
            colors: [cgColor(hex: topHex), cgColor(hex: bottomHex)] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: CGFloat(px)),
                end: CGPoint(x: CGFloat(px), y: 0),
                options: []
            )
        }

        // Subtle inner luminous glass ring
        let ringRect = fullRect.insetBy(dx: 28, dy: 28)
        let ringPath = CGPath(roundedRect: ringRect, cornerWidth: 64, cornerHeight: 64, transform: nil)
        ctx.addPath(ringPath)
        ctx.setFillColor(cgColor(hex: "#FFFFFF", alpha: 0.13))
        ctx.fillPath()
        ctx.addPath(ringPath)
        ctx.setStrokeColor(cgColor(hex: "#FFFFFF", alpha: 0.28))
        ctx.setLineWidth(3.0)
        ctx.strokePath()

        // Draw crisp white SF Symbol centered
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        let config = NSImage.SymbolConfiguration(pointSize: 118, weight: .semibold)
            .applying(.init(paletteColors: [.white]))
        if let sym = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            let symSize = sym.size
            let drawRect = NSRect(
                x: (CGFloat(px) - symSize.width) / 2.0,
                y: (CGFloat(px) - symSize.height) / 2.0,
                width: symSize.width,
                height: symSize.height
            )
            sym.draw(in: drawRect)
        }
        NSGraphicsContext.restoreGraphicsState()

        guard let cgImg = ctx.makeImage() else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 10)
        }
        let rep = NSBitmapImageRep(cgImage: cgImg)
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 11)
        }
        return try vault.ingestImageData(pngData, originalFilename: "\(slug).png", stripMetadata: false)
    }

    // MARK: - Seeded Business + Everyday Workspace

    private struct SeededIDs {
        let projectsColID: UUID
        let clientsColID: UUID
        let assetsColID: UUID
        let softwareColID: UUID
        let vaultColID: UUID
        let homeColID: UUID
        let readingColID: UUID

        let projectStatusFieldID: UUID

        let meridianBrandDocID: UUID
        let meridianClientDocID: UUID
        let macBookAssetDocID: UUID
        let figmaVendorDocID: UUID
        let designEverydayDocID: UUID
    }

    private func makeDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return comps.date ?? Date()
    }

    private func seedBusinessAndEverydayWorkspace(into store: WorkspaceStore) throws -> SeededIDs {
        let vault = store.mediaVault

        // 1. Collections (Business-skewed lead + accessible everyday collections)
        var projectsCol = CollectionSchema(
            name: "Client Projects",
            subtitle: "Active deliverables, budgets & client links",
            iconName: "briefcase",
            accentHex: "#007AFF",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 0
        )

        var clientsCol = CollectionSchema(
            parentID: projectsCol.id,
            name: "Clients & Contacts",
            subtitle: "Organizations, contacts & linked project rollups",
            iconName: "person.crop.circle",
            accentHex: "#5856D6",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 2
        )

        let vaultCol = CollectionSchema(
            name: "Contracts & Vault",
            subtitle: "Touch ID protected agreements & credentials",
            iconName: "key",
            accentHex: "#64748B",
            isLocked: true,
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            sortOrder: 1
        )

        var assetsCol = CollectionSchema(
            name: "Equipment & Assets",
            subtitle: "Workstations, studio hardware & serial numbers",
            iconName: "shippingbox",
            accentHex: "#00C7BE",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 3
        )

        var softwareCol = CollectionSchema(
            name: "Software & Vendors",
            subtitle: "Team tools & personal subscriptions",
            iconName: "clock.arrow.circlepath",
            accentHex: "#5856D6",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 4
        )

        var homeCol = CollectionSchema(
            name: "Home & Warranties",
            subtitle: "Everyday appliances, policies & receipts",
            iconName: "house",
            accentHex: "#FF9500",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 5
        )

        let readingCol = CollectionSchema(
            name: "Reading & Research",
            subtitle: "Books, industry reports & reference notes",
            iconName: "book.closed",
            accentHex: "#34C759",
            defaultLayout: .grid,
            catalogCategory: .books,
            autoFillEnabled: true,
            showSummaryRibbon: false,
            sortOrder: 6
        )

        // --- Fields for Client Projects ---
        let pTitle = FieldDefinition(collectionID: projectsCol.id, name: "Project", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let pCover = FieldDefinition(collectionID: projectsCol.id, name: "Badge", kind: .image, sortOrder: 1, isCoverImage: true, showInTable: false, configuration: FieldConfiguration(isHiddenInDetail: true))
        let pClientRef = FieldDefinition(
            collectionID: projectsCol.id,
            name: "Client",
            kind: .documentReference,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(targetCollectionID: clientsCol.id, addDividerAfter: true)
        )
        let pStatus = FieldDefinition(
            collectionID: projectsCol.id,
            name: "Status",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "In Progress", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "In Review", colorHex: "#FF9500", sortOrder: 1),
                PicklistOption(name: "Completed", colorHex: "#34C759", sortOrder: 2),
                PicklistOption(name: "Scoping", colorHex: "#5856D6", sortOrder: 3)
            ])
        )
        let pCategory = FieldDefinition(
            collectionID: projectsCol.id,
            name: "Practice",
            kind: .select,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Brand & Design", colorHex: "#5856D6", sortOrder: 0),
                PicklistOption(name: "Product & Web", colorHex: "#007AFF", sortOrder: 1),
                PicklistOption(name: "Strategy & Audit", colorHex: "#00C7BE", sortOrder: 2),
                PicklistOption(name: "Packaging", colorHex: "#FF9500", sortOrder: 3)
            ])
        )
        let pPriority = FieldDefinition(collectionID: projectsCol.id, name: "Priority", kind: .rating, sortOrder: 5, showInTable: false)
        let pKickoff = FieldDefinition(
            collectionID: projectsCol.id,
            name: "Kickoff",
            kind: .date,
            sortOrder: 6,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let pHours = FieldDefinition(collectionID: projectsCol.id, name: "Billable Hours", kind: .integer, sortOrder: 7, showInTable: false, footerSummary: .sum)
        let pRate = FieldDefinition(
            collectionID: projectsCol.id,
            name: "Hourly Rate",
            kind: .currency,
            sortOrder: 8,
            showInTable: false,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let pTotal = FieldDefinition(
            collectionID: projectsCol.id,
            name: "Project Total",
            kind: .formula,
            sortOrder: 9,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND({Billable Hours} * {Hourly Rate}, 2)"
            )
        )
        let pSector = FieldDefinition(
            collectionID: projectsCol.id,
            name: "Client Sector",
            kind: .formula,
            sortOrder: 10,
            showInTable: false,
            configuration: FieldConfiguration(formulaExpression: "REF({Client}, \"Industry\")")
        )
        projectsCol.summaryEntries = [
            CollectionSummaryEntry(title: "Active Pipeline", fieldID: pTotal.id, function: .sum)
        ]

        // --- Fields for Clients & Contacts ---
        let cName = FieldDefinition(collectionID: clientsCol.id, name: "Organization", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let cLogo = FieldDefinition(collectionID: clientsCol.id, name: "Logo", kind: .image, sortOrder: 1, isCoverImage: true, showInTable: false, configuration: FieldConfiguration(isHiddenInDetail: true))
        let cContact = FieldDefinition(collectionID: clientsCol.id, name: "Primary Contact", kind: .text, sortOrder: 2, isSubtitle: true, showInTable: true)
        let cIndustry = FieldDefinition(
            collectionID: clientsCol.id,
            name: "Industry",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Healthcare", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(name: "Logistics", colorHex: "#00C7BE", sortOrder: 1),
                    PicklistOption(name: "Finance", colorHex: "#5856D6", sortOrder: 2),
                    PicklistOption(name: "Consumer", colorHex: "#34C759", sortOrder: 3),
                    PicklistOption(name: "Architecture", colorHex: "#FF9500", sortOrder: 4)
                ],
                addDividerAfter: true
            )
        )
        let cEmail = FieldDefinition(collectionID: clientsCol.id, name: "Email", kind: .email, sortOrder: 4, showInTable: false)
        let cWeb = FieldDefinition(
            collectionID: clientsCol.id,
            name: "Website",
            kind: .url,
            sortOrder: 5,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let cProjectsBacklink = FieldDefinition(
            collectionID: clientsCol.id,
            name: "Active Engagements",
            kind: .inverseRelationship,
            sortOrder: 6,
            showInTable: false,
            configuration: FieldConfiguration(
                inverseSourceCollectionID: projectsCol.id,
                inverseSourceFieldID: pClientRef.id,
                addDividerAfter: true
            )
        )
        let cLifetimeRollup = FieldDefinition(
            collectionID: clientsCol.id,
            name: "Total Contract Value",
            kind: .summary,
            sortOrder: 7,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                rollupLinkFieldID: cProjectsBacklink.id,
                rollupTargetFieldName: "Project Total",
                rollupFunction: .sum
            )
        )
        let cCountRollup = FieldDefinition(
            collectionID: clientsCol.id,
            name: "Linked Projects",
            kind: .summary,
            sortOrder: 8,
            showInTable: false,
            configuration: FieldConfiguration(
                formulaFormat: "integer",
                rollupLinkFieldID: cProjectsBacklink.id,
                rollupTargetFieldName: "Project",
                rollupFunction: .count
            )
        )
        clientsCol.summaryEntries = [
            CollectionSummaryEntry(title: "Total Contract Value", fieldID: cLifetimeRollup.id, function: .sum)
        ]

        // --- Fields for Equipment & Assets ---
        let aItem = FieldDefinition(collectionID: assetsCol.id, name: "Asset", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let aPhoto = FieldDefinition(collectionID: assetsCol.id, name: "Icon", kind: .image, sortOrder: 1, isCoverImage: true, showInTable: false, configuration: FieldConfiguration(isHiddenInDetail: true))
        let aCat = FieldDefinition(
            collectionID: assetsCol.id,
            name: "Category",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Workstations", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(name: "Displays", colorHex: "#5856D6", sortOrder: 1),
                    PicklistOption(name: "Camera & Video", colorHex: "#FF9500", sortOrder: 2),
                    PicklistOption(name: "Audio", colorHex: "#AF52DE", sortOrder: 3),
                    PicklistOption(name: "Office & Ergonomics", colorHex: "#34C759", sortOrder: 4)
                ],
                addDividerAfter: true
            )
        )
        let aOwner = FieldDefinition(collectionID: assetsCol.id, name: "Assigned To", kind: .text, sortOrder: 3, showInTable: true)
        let aSerial = FieldDefinition(collectionID: assetsCol.id, name: "Serial Number", kind: .text, sortOrder: 4, showInTable: false)
        let aPurchased = FieldDefinition(
            collectionID: assetsCol.id,
            name: "Acquired",
            kind: .date,
            sortOrder: 5,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let aQty = FieldDefinition(collectionID: assetsCol.id, name: "Quantity", kind: .integer, sortOrder: 6, showInTable: false, footerSummary: .sum)
        let aUnitCost = FieldDefinition(
            collectionID: assetsCol.id,
            name: "Unit Cost",
            kind: .currency,
            sortOrder: 7,
            showInTable: false,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let aTotalVal = FieldDefinition(
            collectionID: assetsCol.id,
            name: "Replacement Value",
            kind: .formula,
            sortOrder: 8,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND({Quantity} * {Unit Cost}, 2)",
                addDividerAfter: true
            )
        )
        let aInsured = FieldDefinition(collectionID: assetsCol.id, name: "Insured", kind: .checkbox, sortOrder: 9, showInTable: false)
        assetsCol.summaryEntries = [
            CollectionSummaryEntry(title: "Replacement Value", fieldID: aTotalVal.id, function: .sum)
        ]

        // --- Fields for Software & Vendors ---
        let sName = FieldDefinition(collectionID: softwareCol.id, name: "Service", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let sIcon = FieldDefinition(collectionID: softwareCol.id, name: "Icon", kind: .image, sortOrder: 1, isCoverImage: true, showInTable: false, configuration: FieldConfiguration(isHiddenInDetail: true))
        let sPlan = FieldDefinition(collectionID: softwareCol.id, name: "Tier", kind: .text, sortOrder: 2, isSubtitle: true, showInTable: true)
        let sCycle = FieldDefinition(
            collectionID: softwareCol.id,
            name: "Cycle",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Monthly", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(name: "Yearly", colorHex: "#34C759", sortOrder: 1)
                ],
                addDividerAfter: true
            )
        )
        let sAmount = FieldDefinition(
            collectionID: softwareCol.id,
            name: "Billed Amount",
            kind: .currency,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let sMonthly = FieldDefinition(
            collectionID: softwareCol.id,
            name: "Monthly Cost",
            kind: .formula,
            sortOrder: 5,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "IF({Cycle} == \"Monthly\", {Billed Amount}, ROUND({Billed Amount} / 12, 2))"
            )
        )
        let sAnnual = FieldDefinition(
            collectionID: softwareCol.id,
            name: "Annual Cost",
            kind: .formula,
            sortOrder: 6,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "IF({Cycle} == \"Yearly\", {Billed Amount}, ROUND({Billed Amount} * 12, 2))"
            )
        )
        softwareCol.summaryEntries = [
            CollectionSummaryEntry(title: "Monthly Spend", fieldID: sMonthly.id, function: .sum)
        ]

        // --- Fields for Contracts & Vault ---
        let vTitle = FieldDefinition(collectionID: vaultCol.id, name: "Document", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let vType = FieldDefinition(collectionID: vaultCol.id, name: "Type", kind: .text, sortOrder: 1, showInTable: true)

        // --- Fields for Home & Warranties ---
        let hTitle = FieldDefinition(collectionID: homeCol.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let hCoverage = FieldDefinition(collectionID: homeCol.id, name: "Coverage", kind: .currency, sortOrder: 1, showInTable: true, configuration: FieldConfiguration(currencyCode: "USD"))
        homeCol.summaryEntries = [
            CollectionSummaryEntry(title: "Covered Total", fieldID: hCoverage.id, function: .sum)
        ]

        // --- Fields for Reading & Research ---
        let rTitle = FieldDefinition(collectionID: readingCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let rCover = FieldDefinition(collectionID: readingCol.id, name: "Cover", kind: .image, sortOrder: 1, isCoverImage: true, showInTable: false)
        let rAuthor = FieldDefinition(collectionID: readingCol.id, name: "Author", kind: .text, sortOrder: 2, isSubtitle: true, showInTable: true, configuration: FieldConfiguration(addDividerAfter: true))
        let rTopic = FieldDefinition(
            collectionID: readingCol.id,
            name: "Topic",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Design", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Strategy", colorHex: "#5856D6", sortOrder: 1),
                PicklistOption(name: "Engineering", colorHex: "#00C7BE", sortOrder: 2),
                PicklistOption(name: "Everyday", colorHex: "#34C759", sortOrder: 3)
            ])
        )
        let rRating = FieldDefinition(collectionID: readingCol.id, name: "Rating", kind: .rating, sortOrder: 4, showInTable: false)
        let rYear = FieldDefinition(collectionID: readingCol.id, name: "Published", kind: .integer, sortOrder: 5, showInTable: false, configuration: FieldConfiguration(addDividerAfter: true))
        let rTakeaway = FieldDefinition(collectionID: readingCol.id, name: "Key Takeaway", kind: .multilineText, sortOrder: 6, showInTable: false)

        // --- Generate Crisp Emblems in MediaVault ---
        let embMeridian = try ingestEmblem(into: vault, slug: "meridian", topHex: "#0A84FF", bottomHex: "#1D4ED8", symbolName: "cross.case.fill")
        let embNorthstar = try ingestEmblem(into: vault, slug: "northstar", topHex: "#5856D6", bottomHex: "#3730A3", symbolName: "location.north.line.fill")
        let embKestrel = try ingestEmblem(into: vault, slug: "kestrel", topHex: "#0F766E", bottomHex: "#115E59", symbolName: "chart.line.uptrend.xyaxis")
        let embVesper = try ingestEmblem(into: vault, slug: "vesper", topHex: "#16A34A", bottomHex: "#15803D", symbolName: "leaf.fill")
        let embAudit = try ingestEmblem(into: vault, slug: "portal", topHex: "#2563EB", bottomHex: "#4F46E5", symbolName: "checkmark.shield.fill")
        let embSolstice = try ingestEmblem(into: vault, slug: "solstice", topHex: "#EA580C", bottomHex: "#C2410C", symbolName: "sun.max.fill")

        let embMacBook = try ingestEmblem(into: vault, slug: "mbp", topHex: "#334155", bottomHex: "#0F172A", symbolName: "laptopcomputer")
        let embDisplay = try ingestEmblem(into: vault, slug: "display", topHex: "#4F46E5", bottomHex: "#1E1B4B", symbolName: "display")
        let embCamera = try ingestEmblem(into: vault, slug: "fx3", topHex: "#0284C7", bottomHex: "#0C4A6E", symbolName: "video.fill")
        let embStudio = try ingestEmblem(into: vault, slug: "macstudio", topHex: "#475569", bottomHex: "#1E293B", symbolName: "macstudio.fill")
        let embChair = try ingestEmblem(into: vault, slug: "aeron", topHex: "#0D9488", bottomHex: "#134E4A", symbolName: "chair.lounge.fill")
        let embAudio = try ingestEmblem(into: vault, slug: "neumann", topHex: "#7C3AED", bottomHex: "#4C1D95", symbolName: "hifispeaker.2.fill")

        let embFigma = try ingestEmblem(into: vault, slug: "figma", topHex: "#7C3AED", bottomHex: "#EC4899", symbolName: "paintbrush.pointed.fill")
        let embLinear = try ingestEmblem(into: vault, slug: "linear", topHex: "#4F46E5", bottomHex: "#1E1B4B", symbolName: "bolt.horizontal.circle.fill")
        let embCloudflare = try ingestEmblem(into: vault, slug: "cloudflare", topHex: "#F97316", bottomHex: "#C2410C", symbolName: "network")
        let emb1Password = try ingestEmblem(into: vault, slug: "1password", topHex: "#0284C7", bottomHex: "#1E3A8A", symbolName: "key.radiowaves.forward.fill")
        let embICloud = try ingestEmblem(into: vault, slug: "icloud", topHex: "#38BDF8", bottomHex: "#0284C7", symbolName: "icloud.fill")

        let embBook1 = try ingestEmblem(into: vault, slug: "book1", topHex: "#0F172A", bottomHex: "#334155", symbolName: "cube.transparent.fill")
        let embBook2 = try ingestEmblem(into: vault, slug: "book2", topHex: "#1D4ED8", bottomHex: "#312E81", symbolName: "sparkles")
        let embBook3 = try ingestEmblem(into: vault, slug: "book3", topHex: "#0F766E", bottomHex: "#134E4A", symbolName: "compass.drawing")
        let embBook4 = try ingestEmblem(into: vault, slug: "book4", topHex: "#B45309", bottomHex: "#78350F", symbolName: "lightbulb.max.fill")

        // --- Documents: Clients ---
        let meridianClient = DocumentRecord(
            collectionID: clientsCol.id,
            values: [
                cName.id: .text("Meridian Health"),
                cLogo.id: .media(embMeridian),
                cContact.id: .text("Dr. Hannah Sato"),
                cIndustry.id: .select("Healthcare"),
                cEmail.id: .text("hsato@meridianhealth.org"),
                cWeb.id: .text("https://meridianhealth.org")
            ]
        )
        let northstarClient = DocumentRecord(
            collectionID: clientsCol.id,
            values: [
                cName.id: .text("Northstar Logistics"),
                cLogo.id: .media(embNorthstar),
                cContact.id: .text("David Lindqvist"),
                cIndustry.id: .select("Logistics"),
                cEmail.id: .text("dlindqvist@northstar.io"),
                cWeb.id: .text("https://northstar.io")
            ]
        )
        let kestrelClient = DocumentRecord(
            collectionID: clientsCol.id,
            values: [
                cName.id: .text("Kestrel Capital"),
                cLogo.id: .media(embKestrel),
                cContact.id: .text("Claire Beaumont"),
                cIndustry.id: .select("Finance"),
                cEmail.id: .text("cbeaumont@kestrelcap.com"),
                cWeb.id: .text("https://kestrelcap.com")
            ]
        )
        let vesperClient = DocumentRecord(
            collectionID: clientsCol.id,
            values: [
                cName.id: .text("Vesper Botanicals"),
                cLogo.id: .media(embVesper),
                cContact.id: .text("Maya Lin"),
                cIndustry.id: .select("Consumer"),
                cEmail.id: .text("maya@vesperbotanicals.com"),
                cWeb.id: .text("https://vesperbotanicals.com")
            ]
        )
        let solsticeClient = DocumentRecord(
            collectionID: clientsCol.id,
            values: [
                cName.id: .text("Solstice Studio"),
                cLogo.id: .media(embSolstice),
                cContact.id: .text("Julian Park"),
                cIndustry.id: .select("Architecture"),
                cEmail.id: .text("jpark@solsticestudio.co"),
                cWeb.id: .text("https://solsticestudio.co")
            ]
        )

        // --- Documents: Client Projects ---
        let meridianBrandDoc = DocumentRecord(
            collectionID: projectsCol.id,
            isFavorite: true,
            values: [
                pTitle.id: .text("Meridian Brand System"),
                pCover.id: .media(embMeridian),
                pClientRef.id: .documentRef(meridianClient.id),
                pStatus.id: .select("In Progress"),
                pCategory.id: .select("Brand & Design"),
                pPriority.id: .integer(5),
                pKickoff.id: .date(makeDate(2026, 9, 14)),
                pHours.id: .integer(160),
                pRate.id: .decimal(240.00)
            ]
        )
        let northstarAppDoc = DocumentRecord(
            collectionID: projectsCol.id,
            values: [
                pTitle.id: .text("Northstar Mobile Suite"),
                pCover.id: .media(embNorthstar),
                pClientRef.id: .documentRef(northstarClient.id),
                pStatus.id: .select("In Progress"),
                pCategory.id: .select("Product & Web"),
                pPriority.id: .integer(5),
                pKickoff.id: .date(makeDate(2026, 8, 4)),
                pHours.id: .integer(190),
                pRate.id: .decimal(250.00)
            ]
        )
        let kestrelReportDoc = DocumentRecord(
            collectionID: projectsCol.id,
            values: [
                pTitle.id: .text("Kestrel Annual Report"),
                pCover.id: .media(embKestrel),
                pClientRef.id: .documentRef(kestrelClient.id),
                pStatus.id: .select("In Review"),
                pCategory.id: .select("Strategy & Audit"),
                pPriority.id: .integer(4),
                pKickoff.id: .date(makeDate(2026, 10, 2)),
                pHours.id: .integer(95),
                pRate.id: .decimal(220.00)
            ]
        )
        let vesperPackDoc = DocumentRecord(
            collectionID: projectsCol.id,
            values: [
                pTitle.id: .text("Vesper Packaging Redesign"),
                pCover.id: .media(embVesper),
                pClientRef.id: .documentRef(vesperClient.id),
                pStatus.id: .select("Completed"),
                pCategory.id: .select("Packaging"),
                pPriority.id: .integer(5),
                pKickoff.id: .date(makeDate(2026, 6, 18)),
                pHours.id: .integer(85),
                pRate.id: .decimal(210.00)
            ]
        )
        let portalAuditDoc = DocumentRecord(
            collectionID: projectsCol.id,
            values: [
                pTitle.id: .text("Patient Portal UX Audit"),
                pCover.id: .media(embAudit),
                pClientRef.id: .documentRef(meridianClient.id),
                pStatus.id: .select("In Review"),
                pCategory.id: .select("Strategy & Audit"),
                pPriority.id: .integer(4),
                pKickoff.id: .date(makeDate(2026, 10, 19)),
                pHours.id: .integer(60),
                pRate.id: .decimal(240.00)
            ]
        )
        let solsticeWebDoc = DocumentRecord(
            collectionID: projectsCol.id,
            values: [
                pTitle.id: .text("Solstice Web Platform"),
                pCover.id: .media(embSolstice),
                pClientRef.id: .documentRef(solsticeClient.id),
                pStatus.id: .select("Scoping"),
                pCategory.id: .select("Product & Web"),
                pPriority.id: .integer(4),
                pKickoff.id: .date(makeDate(2026, 11, 3)),
                pHours.id: .integer(45),
                pRate.id: .decimal(210.00)
            ]
        )

        // --- Documents: Equipment & Assets ---
        let macBookDoc = DocumentRecord(
            collectionID: assetsCol.id,
            isFavorite: true,
            values: [
                aItem.id: .text("MacBook Pro 16\" M4 Max"),
                aPhoto.id: .media(embMacBook),
                aCat.id: .select("Workstations"),
                aOwner.id: .text("Design Lead"),
                aSerial.id: .text("C02Y94K8Q6L4"),
                aPurchased.id: .date(makeDate(2026, 2, 14)),
                aQty.id: .integer(2),
                aUnitCost.id: .decimal(3499.00),
                aInsured.id: .boolean(true)
            ]
        )
        let studioDisplayDoc = DocumentRecord(
            collectionID: assetsCol.id,
            values: [
                aItem.id: .text("Apple Studio Display"),
                aPhoto.id: .media(embDisplay),
                aCat.id: .select("Displays"),
                aOwner.id: .text("Design Studio"),
                aSerial.id: .text("DLX82N19P4K2"),
                aPurchased.id: .date(makeDate(2026, 3, 12)),
                aQty.id: .integer(3),
                aUnitCost.id: .decimal(1599.00),
                aInsured.id: .boolean(true)
            ]
        )
        let fx3CameraDoc = DocumentRecord(
            collectionID: assetsCol.id,
            values: [
                aItem.id: .text("Sony FX3 Cinema Kit"),
                aPhoto.id: .media(embCamera),
                aCat.id: .select("Camera & Video"),
                aOwner.id: .text("Media Team"),
                aSerial.id: .text("SN-8841209-FX"),
                aPurchased.id: .date(makeDate(2026, 5, 21)),
                aQty.id: .integer(2),
                aUnitCost.id: .decimal(3898.00),
                aInsured.id: .boolean(true)
            ]
        )
        let macStudioDoc = DocumentRecord(
            collectionID: assetsCol.id,
            values: [
                aItem.id: .text("Mac Studio M3 Ultra"),
                aPhoto.id: .media(embStudio),
                aCat.id: .select("Workstations"),
                aOwner.id: .text("Build & Render"),
                aSerial.id: .text("F5K91M40R8V1"),
                aPurchased.id: .date(makeDate(2026, 7, 9)),
                aQty.id: .integer(1),
                aUnitCost.id: .decimal(3999.00),
                aInsured.id: .boolean(true)
            ]
        )
        let aeronDoc = DocumentRecord(
            collectionID: assetsCol.id,
            values: [
                aItem.id: .text("Herman Miller Aeron"),
                aPhoto.id: .media(embChair),
                aCat.id: .select("Office & Ergonomics"),
                aOwner.id: .text("Studio Seating"),
                aSerial.id: .text("HM-AE2-40912"),
                aPurchased.id: .date(makeDate(2026, 8, 19)),
                aQty.id: .integer(2),
                aUnitCost.id: .decimal(1445.00),
                aInsured.id: .boolean(true)
            ]
        )
        let neumannDoc = DocumentRecord(
            collectionID: assetsCol.id,
            values: [
                aItem.id: .text("Neumann KH 120 II Pair"),
                aPhoto.id: .media(embAudio),
                aCat.id: .select("Audio"),
                aOwner.id: .text("Edit Suite"),
                aSerial.id: .text("NM-120II-7731"),
                aPurchased.id: .date(makeDate(2026, 10, 4)),
                aQty.id: .integer(2),
                aUnitCost.id: .decimal(970.00),
                aInsured.id: .boolean(true)
            ]
        )

        // --- Documents: Software & Vendors ---
        let figmaDoc = DocumentRecord(
            collectionID: softwareCol.id,
            isFavorite: true,
            values: [
                sName.id: .text("Figma Organization"),
                sIcon.id: .media(embFigma),
                sPlan.id: .text("Design & Dev Seats"),
                sCycle.id: .select("Monthly"),
                sAmount.id: .decimal(90.00)
            ]
        )
        let linearDoc = DocumentRecord(
            collectionID: softwareCol.id,
            values: [
                sName.id: .text("Linear"),
                sIcon.id: .media(embLinear),
                sPlan.id: .text("Business Plan"),
                sCycle.id: .select("Monthly"),
                sAmount.id: .decimal(64.00)
            ]
        )
        let cloudflareDoc = DocumentRecord(
            collectionID: softwareCol.id,
            values: [
                sName.id: .text("Cloudflare Pro"),
                sIcon.id: .media(embCloudflare),
                sPlan.id: .text("DNS & Edge Workers"),
                sCycle.id: .select("Yearly"),
                sAmount.id: .decimal(240.00)
            ]
        )
        let onePassDoc = DocumentRecord(
            collectionID: softwareCol.id,
            values: [
                sName.id: .text("1Password"),
                sIcon.id: .media(emb1Password),
                sPlan.id: .text("Team & Family Vault"),
                sCycle.id: .select("Yearly"),
                sAmount.id: .decimal(96.00)
            ]
        )
        let iCloudDoc = DocumentRecord(
            collectionID: softwareCol.id,
            values: [
                sName.id: .text("Apple iCloud+ 2TB"),
                sIcon.id: .media(embICloud),
                sPlan.id: .text("Personal & Family"),
                sCycle.id: .select("Monthly"),
                sAmount.id: .decimal(9.99)
            ]
        )

        // --- Documents: Vault & Home & Reading ---
        let ndaDoc = DocumentRecord(
            collectionID: vaultCol.id,
            values: [vTitle.id: .text("Master Services Agreement"), vType.id: .text("Signed PDF & Key")]
        )
        let domainKeyDoc = DocumentRecord(
            collectionID: vaultCol.id,
            values: [vTitle.id: .text("DNS Registrar Recovery"), vType.id: .text("Hardware 2FA Backup")]
        )

        let homePolicyDoc = DocumentRecord(
            collectionID: homeCol.id,
            isFavorite: true,
            values: [hTitle.id: .text("Homeowners & Studio Policy"), hCoverage.id: .decimal(450000.00)]
        )
        let espressoDoc = DocumentRecord(
            collectionID: homeCol.id,
            values: [hTitle.id: .text("Fellow Espresso Series 1"), hCoverage.id: .decimal(1495.00)]
        )
        let oledDoc = DocumentRecord(
            collectionID: homeCol.id,
            values: [hTitle.id: .text("LG C4 65\" OLED Warranty"), hCoverage.id: .decimal(1799.00)]
        )

        let bookDesignDoc = DocumentRecord(
            collectionID: readingCol.id,
            values: [
                rTitle.id: .text("The Design of Everyday Things"),
                rCover.id: .media(embBook1),
                rAuthor.id: .text("Don Norman"),
                rTopic.id: .select("Design"),
                rRating.id: .integer(5),
                rYear.id: .integer(2013),
                rTakeaway.id: .text("Clear signifiers, constraints, and immediate feedback make tools self-explanatory.")
            ]
        )
        let bookCreativeDoc = DocumentRecord(
            collectionID: readingCol.id,
            values: [
                rTitle.id: .text("Creative Selection"),
                rCover.id: .media(embBook2),
                rAuthor.id: .text("Ken Kocienda"),
                rTopic.id: .select("Engineering"),
                rRating.id: .integer(5),
                rYear.id: .integer(2018),
                rTakeaway.id: .text("Concrete interactive demos drive better product decisions than abstract specs.")
            ]
        )
        let bookStrategyDoc = DocumentRecord(
            collectionID: readingCol.id,
            values: [
                rTitle.id: .text("Good Strategy Bad Strategy"),
                rCover.id: .media(embBook3),
                rAuthor.id: .text("Richard Rumelt"),
                rTopic.id: .select("Strategy"),
                rRating.id: .integer(5),
                rYear.id: .integer(2011),
                rTakeaway.id: .text("Diagnosis, guiding policy, and coherent action form the kernel of real strategy.")
            ]
        )
        let bookSystemsDoc = DocumentRecord(
            collectionID: readingCol.id,
            values: [
                rTitle.id: .text("Thinking in Systems"),
                rCover.id: .media(embBook4),
                rAuthor.id: .text("Donella H. Meadows"),
                rTopic.id: .select("Everyday"),
                rRating.id: .integer(4),
                rYear.id: .integer(2008),
                rTakeaway.id: .text("Feedback loops, stocks, and leverage points shape resilient organizations.")
            ]
        )

        let rawDocuments: [DocumentRecord] = [
            meridianClient, northstarClient, kestrelClient, vesperClient, solsticeClient,
            meridianBrandDoc, northstarAppDoc, kestrelReportDoc, vesperPackDoc, portalAuditDoc, solsticeWebDoc,
            macBookDoc, studioDisplayDoc, fx3CameraDoc, macStudioDoc, aeronDoc, neumannDoc,
            figmaDoc, linearDoc, cloudflareDoc, onePassDoc, iCloudDoc,
            ndaDoc, domainKeyDoc,
            homePolicyDoc, espressoDoc, oledDoc,
            bookDesignDoc, bookCreativeDoc, bookStrategyDoc, bookSystemsDoc
        ]
        let anchorDate = makeDate(2026, 11, 12)
        let orderedDocuments: [DocumentRecord] = rawDocuments.enumerated().map { idx, doc in
            var copy = doc
            let ts = anchorDate.addingTimeInterval(-Double(idx) * 3600.0)
            copy.createdAt = ts
            copy.updatedAt = ts
            return copy
        }

        let archive = CurioWorkspaceArchive(
            collections: [projectsCol, clientsCol, vaultCol, assetsCol, softwareCol, homeCol, readingCol],
            picklists: [],
            fields: [
                pTitle, pCover, pClientRef, pStatus, pCategory, pPriority, pKickoff, pHours, pRate, pTotal, pSector,
                cName, cLogo, cContact, cIndustry, cEmail, cWeb, cProjectsBacklink, cLifetimeRollup, cCountRollup,
                aItem, aPhoto, aCat, aOwner, aSerial, aPurchased, aQty, aUnitCost, aTotalVal, aInsured,
                sName, sIcon, sPlan, sCycle, sAmount, sMonthly, sAnnual,
                vTitle, vType,
                hTitle, hCoverage,
                rTitle, rCover, rAuthor, rTopic, rRating, rYear, rTakeaway
            ],
            savedViews: [],
            documents: orderedDocuments
        )

        try store.importWorkspaceArchive(archive)

        return SeededIDs(
            projectsColID: projectsCol.id,
            clientsColID: clientsCol.id,
            assetsColID: assetsCol.id,
            softwareColID: softwareCol.id,
            vaultColID: vaultCol.id,
            homeColID: homeCol.id,
            readingColID: readingCol.id,
            projectStatusFieldID: pStatus.id,
            meridianBrandDocID: meridianBrandDoc.id,
            meridianClientDocID: meridianClient.id,
            macBookAssetDocID: macBookDoc.id,
            figmaVendorDocID: figmaDoc.id,
            designEverydayDocID: bookDesignDoc.id
        )
    }
}
