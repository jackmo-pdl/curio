import AppKit
import Charts
import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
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

    @Test(
        "Generate Mac App Store, IAP, CPP, and Website Screenshots from Live Curio Views",
        .enabled(if: ProcessInfo.processInfo.environment["CURIO_GENERATE_SCREENSHOTS"] == "1")
    )
    func generateAllMarketingAssets() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let seedMediaDir = repoRoot.appendingPathComponent("marketing/assets/seed-media", isDirectory: true)
        let bezelsDir = repoRoot.appendingPathComponent("marketing/assets/bezels", isDirectory: true)
        let marketingDir = repoRoot.appendingPathComponent("marketing/screenshots", isDirectory: true)
        let defaultDir = marketingDir.appendingPathComponent("default", isDirectory: true)
        let cppCollectorsDir = marketingDir.appendingPathComponent("cpp-collectors", isDirectory: true)
        let cppPrivacyDir = marketingDir.appendingPathComponent("cpp-privacy-vault", isDirectory: true)
        let cppPowerDir = marketingDir.appendingPathComponent("cpp-automation-power", isDirectory: true)
        let cppInventoryDir = marketingDir.appendingPathComponent("cpp-inventory-assets", isDirectory: true)
        let cppSyncDir = marketingDir.appendingPathComponent("cpp-ios-sync", isDirectory: true)
        let webAssetsDir = repoRoot.appendingPathComponent("website/assets", isDirectory: true)
        let webScreensDir = webAssetsDir.appendingPathComponent("screens", isDirectory: true)
        let figmaScreensDir = repoRoot.appendingPathComponent("figma-site/assets/screens", isDirectory: true)

        for dir in [defaultDir, cppCollectorsDir, cppPrivacyDir, cppPowerDir, cppInventoryDir, cppSyncDir, webScreensDir, figmaScreensDir] {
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

        for existing in store.collections {
            try store.database.deleteCollection(id: existing.id)
        }
        try store.reloadFromDatabase()

        let seeded = try seedRealWorldWorkspace(into: store, seedMediaDir: seedMediaDir)
        let expandedParents: Set<UUID> = [seeded.inventoryColID]

        let appIconURL = repoRoot.appendingPathComponent("Curio/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png")
        let appIconImg = NSImage(contentsOf: appIconURL) ?? NSImage(size: NSSize(width: 128, height: 128))

        let chairImg = loadSeedNSImage("furniture-lounge-chair.png", from: seedMediaDir)
        let walnutImg = loadSeedNSImage("furniture-walnut-table.png", from: seedMediaDir)
        let travertineImg = loadSeedNSImage("furniture-travertine-table.png", from: seedMediaDir)
        let sofaImg = loadSeedNSImage("furniture-linen-sofa.png", from: seedMediaDir)
        let credenzaImg = loadSeedNSImage("furniture-ash-credenza.png", from: seedMediaDir)
        let lampImg = loadSeedNSImage("furniture-brass-lamp.png", from: seedMediaDir)
        let bookRamsImg = loadSeedNSImage("book-industrial-design.png", from: seedMediaDir)
        let bookEverydayImg = loadSeedNSImage("book-everyday-design.png", from: seedMediaDir)
        let bookGridImg = loadSeedNSImage("book-swiss-grid.png", from: seedMediaDir)

        let eqxLogo = loadSeedNSImage("logo-equinox.png", from: seedMediaDir)
        let qbLogo = loadSeedNSImage("logo-quickbooks.png", from: seedMediaDir)
        let appleOneLogo = loadSeedNSImage("logo-apple-one.png", from: seedMediaDir)
        let msNowLogo = loadSeedNSImage("logo-ms-now.png", from: seedMediaDir)
        let hubspotLogo = loadSeedNSImage("logo-hubspot.png", from: seedMediaDir)

        let bezels = try OfficialAppleBezelCatalog(bezelsDir: bezelsDir)

        // Native 16:10 Mac workspace proportion (1120 x 702 pt -> ar = 1.5954, zero stretching!)
        let windowSize = NSSize(width: 1120, height: 702)

        // =========================================================================
        // CAPTURE LIVE CURIO MAC WINDOWS & SHEETS AT TRUE 16:10 PROPORTION
        // =========================================================================

        store.showingFavoritesOnly = false
        store.searchQuery = ""
        store.inlineGalleryCollectionIDs = []
        store.selectCollection(seeded.inventoryColID, selectingDocumentID: seeded.chairDocID, recordHistory: false)
        store.isSummaryCollapsed = false
        let inventoryWindowCG = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedParents)
        }
        try? writeOpaquePNG(inventoryWindowCG, to: URL(fileURLWithPath: "/tmp/curio_mac_hero_window.png"))
        let inventoryWindowNS = nsImage(from: inventoryWindowCG)

        store.selectCollection(seeded.subscriptionsColID, selectingDocumentID: seeded.equinoxDocID, recordHistory: false)
        store.isSummaryCollapsed = false
        let subscriptionsWindowCG = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedParents)
        }
        try? writeOpaquePNG(subscriptionsWindowCG, to: URL(fileURLWithPath: "/tmp/curio_mac_subs_window.png"))
        let subscriptionsWindowNS = nsImage(from: subscriptionsWindowCG)

        store.selectCollection(seeded.makersColID, selectingDocumentID: seeded.nordicMakerDocID, recordHistory: false)
        store.isSummaryCollapsed = false
        let makersWindowCG = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedParents)
        }
        let makersWindowNS = nsImage(from: makersWindowCG)

        store.selectCollection(seeded.inventoryColID, selectingDocumentID: seeded.chairDocID, recordHistory: false)
        store.inlineGalleryCollectionIDs = [seeded.inventoryColID]
        store.isViewingDocumentFromGallery = false
        let galleryWindowCG = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedParents)
        }
        let galleryWindowNS = nsImage(from: galleryWindowCG)
        store.inlineGalleryCollectionIDs = []

        store.selectCollection(seeded.libraryColID, selectingDocumentID: seeded.ramsBookDocID, recordHistory: false)
        let libraryWindowCG = try captureWorkspaceWindow(size: windowSize) {
            MainWorkspaceView(store: store, initialExpandedParentIDs: expandedParents)
        }
        try? writeOpaquePNG(libraryWindowCG, to: URL(fileURLWithPath: "/tmp/curio_mac_library_window.png"))
        let libraryWindowNS = nsImage(from: libraryWindowCG)

        store.selectCollection(seeded.inventoryColID, selectingDocumentID: seeded.chairDocID, recordHistory: false)
        let newCollectionSheetCG = try captureRawSheetView(size: NSSize(width: 540, height: 472)) {
            NewCollectionSheet(store: store, editingCollection: nil)
        }
        let newCollectionSheetNS = nsImage(from: newCollectionSheetCG)

        let fieldsSheetCG = try captureRawSheetView(size: NSSize(width: 452, height: 548)) {
            FieldsManagerSheet(store: store, initialEditMode: false)
        }
        let fieldsSheetNS = nsImage(from: fieldsSheetCG)

        store.activeLayout = .kanban
        store.activeKanbanFieldID = seeded.inventoryCategoryFieldID
        let kanbanSheetCG = try captureRawSheetView(size: NSSize(width: 980, height: 580)) {
            MainWorkspaceView(store: store)
        }
        let kanbanSheetNS = nsImage(from: kanbanSheetCG)
        store.setInlineWorkspaceMode(.list, for: seeded.inventoryColID)

        store.settingsInitialSubpage = "spreadsheetsAndExport"
        let spreadsheetsSheetCG = try captureRawSheetView(size: NSSize(width: 500, height: 536)) {
            SettingsModalSheet(store: store)
        }
        let spreadsheetsSheetNS = nsImage(from: spreadsheetsSheetCG)

        store.settingsInitialSubpage = "security"
        let securitySheetCG = try captureRawSheetView(size: NSSize(width: 516, height: 504)) {
            SettingsModalSheet(store: store)
        }
        let securitySheetNS = nsImage(from: securitySheetCG)

        store.settingsInitialSubpage = "shortcuts"
        let shortcutsSheetCG = try captureRawSheetView(size: NSSize(width: 516, height: 504)) {
            SettingsModalSheet(store: store)
        }
        let shortcutsSheetNS = nsImage(from: shortcutsSheetCG)

        store.selectCollection(seeded.libraryColID, selectingDocumentID: seeded.ramsBookDocID, recordHistory: false)
        let commandSheetCG = try captureRawSheetView(size: NSSize(width: 596, height: 448)) {
            CommandAndCatalogSheet(store: store, initialTab: 1)
        }
        let commandSheetNS = nsImage(from: commandSheetCG)

        let (liveQRSession, _) = try store.syncKeyring.createPairingSession(localHost: "192.168.1.24", localPort: 51820)
        let qrCodeImg = makeCrispQRImage(payload: liveQRSession.qrURIString)

        let mediaBundle = MacMarketingMediaBundle(
            appIcon: appIconImg,
            bezels: bezels,
            inventoryWindow: inventoryWindowNS,
            subscriptionsWindow: subscriptionsWindowNS,
            makersWindow: makersWindowNS,
            galleryWindow: galleryWindowNS,
            libraryWindow: libraryWindowNS,
            newCollectionSheet: newCollectionSheetNS,
            securitySheet: securitySheetNS,
            shortcutsSheet: shortcutsSheetNS,
            spreadsheetsSheet: spreadsheetsSheetNS,
            chair: chairImg,
            walnut: walnutImg,
            travertine: travertineImg,
            sofa: sofaImg,
            credenza: credenzaImg,
            lamp: lampImg,
            bookRams: bookRamsImg,
            bookEveryday: bookEverydayImg,
            bookGrid: bookGridImg,
            eqxLogo: eqxLogo,
            qbLogo: qbLogo,
            appleOneLogo: appleOneLogo,
            msNowLogo: msNowLogo,
            hubspotLogo: hubspotLogo,
            qrCode: qrCodeImg
        )

        // =========================================================================
        // RENDER PASTE-INSPIRED 7-SLIDE MAC PANORAMA (10,080 x 900 pt @ 2x = 2880x1800)
        // =========================================================================
        let defaultFilenames = [
            "01-hero-workspace.png",
            "02-formulas-relationships.png",
            "03-explorer-charts.png",
            "04-templates-csv.png",
            "05-privacy-security.png",
            "06-shortcuts-automation.png",
            "07-qr-sync-ios.png"
        ]

        for (idx, filename) in defaultFilenames.enumerated() {
            let outURL = defaultDir.appendingPathComponent(filename)
            try renderPanoramicSlide1440x900(slideIndex: idx, totalSlides: 7, to: outURL) {
                MacPanoramicStripView(media: mediaBundle)
            }
        }

        // Mirror matching panoramic slides to Custom Product Pages
        try copyAsset(from: defaultDir.appendingPathComponent("02-formulas-relationships.png"), to: cppPowerDir.appendingPathComponent("01-power-hero.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("03-explorer-charts.png"), to: cppInventoryDir.appendingPathComponent("02-inventory-charts.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("03-explorer-charts.png"), to: cppCollectorsDir.appendingPathComponent("03-collectors-charts.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("04-templates-csv.png"), to: cppCollectorsDir.appendingPathComponent("04-collectors-links.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("05-privacy-security.png"), to: cppPrivacyDir.appendingPathComponent("01-privacy-hero.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("05-privacy-security.png"), to: cppInventoryDir.appendingPathComponent("03-inventory-privacy.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("05-privacy-security.png"), to: cppSyncDir.appendingPathComponent("03-sync-privacy.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("06-shortcuts-automation.png"), to: cppPowerDir.appendingPathComponent("02-power-shortcuts.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("07-qr-sync-ios.png"), to: cppSyncDir.appendingPathComponent("01-sync-hero.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("07-qr-sync-ios.png"), to: cppSyncDir.appendingPathComponent("02-sync-safety.png"))
        try copyAsset(from: defaultDir.appendingPathComponent("07-qr-sync-ios.png"), to: cppSyncDir.appendingPathComponent("04-sync-ecosystem.png"))

        // =========================================================================
        // ADDITIONAL CPP, IAP REVIEW, PROMOTED ICON & WEBSITE SHOWCASE SCREENS
        // =========================================================================

        try renderPoster1440x900(to: cppInventoryDir.appendingPathComponent("01-inventory-hero.png")) {
            PasteStudioPosterCanvas(accentHex: "#0D9488", secondaryHex: "#0284C7") {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    PasteSlideHeader(
                        eyebrow: "INVENTORY & SKUS",
                        eyebrowHex: "#0D9488",
                        headline: "Track showroom inventory,\nSKUs, and live stock value"
                    )
                    .frame(width: 1440)
                    .padding(.top, 44)

                    // True Apple family proportion: MacBook Pro 16" (bezelWidth 860 -> 572.8pt tall) + iPhone Pro Max (bezelWidth 196 -> 400.6pt tall = 70% of MBP!)
                    OfficialAppleBezel(asset: bezels.mbp16Silver, bezelWidth: 860) {
                        MacDesktopStageView(wallpaper: .warmAmberTeal, hasNotch: true) {
                            Image(nsImage: inventoryWindowNS)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                        }
                    }
                    .offset(x: 132, y: 222)

                    OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 196) {
                        ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                            MobileInventoryPreviewView(
                                chairImg: chairImg,
                                walnutImg: walnutImg,
                                travertineImg: travertineImg,
                                sofaImg: sofaImg,
                                credenzaImg: credenzaImg,
                                lampImg: lampImg
                            )
                        }
                    }
                    .offset(x: 1028, y: 382)

                    PasteColorBandCard(
                        bandHex: "#0D9488",
                        bandTitle: "SHOWROOM SUMMARY",
                        bandRight: "6 SKUs",
                        width: 268
                    ) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("$88,580.00")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F172A"))
                            Text("100% Local SQLite · Auto-Summed")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color(hex: "#64748B"))
                        }
                    }
                    .offset(x: 88, y: 696)
                }
            }
        }

        let exportPoster = PasteStudioPosterCanvas(accentHex: "#0284C7", secondaryHex: "#0D9488") {
            ZStack(alignment: .topLeading) {
                Color.clear
                PasteSlideHeader(
                    eyebrow: "PORTABLE DATA",
                    eyebrowHex: "#0284C7",
                    headline: "One-click CSV exports and\nencrypted .curioarchive backups"
                )
                .frame(width: 1440)
                .padding(.top, 44)

                OfficialAppleBezel(asset: bezels.mbp16SpaceBlack, bezelWidth: 880) {
                    MacDesktopStageView(wallpaper: .oceanAzure, hasNotch: true) {
                        MacWorkspaceModalComposite(
                            baseWindow: inventoryWindowNS,
                            modalSheet: spreadsheetsSheetNS,
                            modalWidthRatio: 0.44,
                            modalCenterOffsetXRatio: 0.04
                        )
                    }
                }
                .offset(x: 280, y: 220)

                PasteFloatingPill(icon: "externaldrive.badge.checkmark", tintHex: "#0284C7", text: "CSV · TSV · JSON · AES-256-GCM Archive")
                    .offset(x: 846, y: 786)
            }
        }
        try renderPoster1440x900(to: cppInventoryDir.appendingPathComponent("04-inventory-export.png")) { exportPoster }
        try renderPoster1440x900(to: cppPrivacyDir.appendingPathComponent("04-privacy-portability.png")) { exportPoster }

        try renderPoster1440x900(to: cppPowerDir.appendingPathComponent("03-power-charts.png")) {
            PasteStudioPosterCanvas(accentHex: "#007AFF", secondaryHex: "#4F46E5") {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    PasteSlideHeader(
                        eyebrow: "FLEXIBLE VIEWS",
                        eyebrowHex: "#007AFF",
                        headline: "Multi-column tables, boards,\nand native Swift Charts"
                    )
                    .frame(width: 1440)
                    .padding(.top, 44)

                    OfficialAppleBezel(asset: bezels.mbp16Silver, bezelWidth: 880) {
                        MacDesktopStageView(wallpaper: .oceanAzure, hasNotch: true) {
                            Image(nsImage: kanbanSheetNS)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                                .background(Color(hex: "#F6F8FC"))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .offset(x: 280, y: 220)

                    PasteFloatingPill(icon: "rectangle.3.group.fill", tintHex: "#007AFF", text: "⌘1 Table  ·  ⌘2 Gallery  ·  ⌘3 Board  ·  Charts")
                        .offset(x: 844, y: 786)
                }
            }
        }

        let fieldsPoster = PasteStudioPosterCanvas(accentHex: "#4F46E5", secondaryHex: "#007AFF") {
            ZStack(alignment: .topLeading) {
                Color.clear
                PasteSlideHeader(
                    eyebrow: "CUSTOM SCHEMA",
                    eyebrowHex: "#4F46E5",
                    headline: "22 field types, relational links,\nand live AST rollups"
                )
                .frame(width: 1440)
                .padding(.top, 44)

                OfficialAppleBezel(asset: bezels.mbp14Silver, bezelWidth: 870) {
                    MacDesktopStageView(wallpaper: .indigoSilk, hasNotch: true) {
                        MacWorkspaceModalComposite(
                            baseWindow: makersWindowNS,
                            modalSheet: fieldsSheetNS,
                            modalWidthRatio: 0.41,
                            modalCenterOffsetXRatio: 0.04
                        )
                    }
                }
                .offset(x: 285, y: 222)

                PasteFloatingPill(icon: "function", tintHex: "#4F46E5", text: "Inverse Backlinks  ·  Summary Rollups  ·  AST Math")
                    .offset(x: 830, y: 786)
            }
        }
        try renderPoster1440x900(to: cppPowerDir.appendingPathComponent("04-power-autofill.png")) { fieldsPoster }
        try renderPoster1440x900(to: cppPrivacyDir.appendingPathComponent("03-privacy-charts.png")) { fieldsPoster }

        try renderPoster1440x900(to: cppPrivacyDir.appendingPathComponent("02-privacy-workspace.png")) {
            PasteStudioPosterCanvas(accentHex: "#4F46E5", secondaryHex: "#0D9488") {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    PasteSlideHeader(
                        eyebrow: "LOCAL SQLITE",
                        eyebrowHex: "#4F46E5",
                        headline: "Everything stays on your Mac,\noffline by default"
                    )
                    .frame(width: 1440)
                    .padding(.top, 44)

                    OfficialAppleBezel(asset: bezels.mbp16SpaceBlack, bezelWidth: 880) {
                        MacDesktopStageView(wallpaper: .indigoSilk, hasNotch: true) {
                            Image(nsImage: subscriptionsWindowNS)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                        }
                    }
                    .offset(x: 280, y: 220)

                    PasteFloatingPill(icon: "checkmark.shield.fill", tintHex: "#4F46E5", text: "Offline Mode ON  ·  0 Outbound Packets")
                        .offset(x: 874, y: 786)
                }
            }
        }

        try renderPoster1440x900(to: cppCollectorsDir.appendingPathComponent("01-collectors-hero.png")) {
            PasteStudioPosterCanvas(accentHex: "#D97706", secondaryHex: "#0D9488") {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    PasteSlideHeader(
                        eyebrow: "LIBRARIES",
                        eyebrowHex: "#D97706",
                        headline: "Every book, edition, and\ncollection, organized"
                    )
                    .frame(width: 1440)
                    .padding(.top, 44)

                    OfficialAppleBezel(asset: bezels.mbaCitrus, bezelWidth: 870) {
                        MacDesktopStageView(wallpaper: .warmAmberTeal, hasNotch: false) {
                            Image(nsImage: libraryWindowNS)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                        }
                    }
                    .offset(x: 285, y: 226)

                    PasteFloatingPill(icon: "books.vertical.fill", tintHex: "#D97706", text: "Books · Vinyl · Cinema · Research Monographs")
                        .offset(x: 836, y: 786)
                }
            }
        }

        try renderPoster1440x900(to: cppCollectorsDir.appendingPathComponent("02-collectors-autofill.png")) {
            PasteStudioPosterCanvas(accentHex: "#D97706", secondaryHex: "#007AFF") {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    PasteSlideHeader(
                        eyebrow: "AUTO-FILL",
                        eyebrowHex: "#D97706",
                        headline: "Pull cover art and creator\nmetadata on demand"
                    )
                    .frame(width: 1440)
                    .padding(.top, 44)

                    OfficialAppleBezel(asset: bezels.mbp14Silver, bezelWidth: 870) {
                        MacDesktopStageView(wallpaper: .warmAmberTeal, hasNotch: true) {
                            MacWorkspaceModalComposite(
                                baseWindow: libraryWindowNS,
                                modalSheet: commandSheetNS,
                                modalWidthRatio: 0.50,
                                modalCenterOffsetXRatio: 0.0
                            )
                        }
                    }
                    .offset(x: 285, y: 222)

                    PasteFloatingPill(icon: "sparkles", tintHex: "#D97706", text: "OpenLibrary · Discogs · TMDB · iTunes · Wikipedia")
                        .offset(x: 814, y: 786)
                }
            }
        }

        let freeAppStorePro = CurioProStore(
            channel: .appStore,
            secretStore: InMemorySecretStore(),
            testingOverrideUnlocked: nil
        )
        let paywallSheetCG = try captureRawSheetView(size: NSSize(width: 468, height: 500)) {
            CurioProPaywallSheet(
                proStore: freeAppStorePro,
                activeCollectionName: "Showroom Inventory",
                activeCollectionDocCount: 48
            )
        }
        let paywallSheetNS = nsImage(from: paywallSheetCG)

        try renderPoster1440x900(to: marketingDir.appendingPathComponent("iap-review-curio-pro-2880x1800.png")) {
            PasteStudioPosterCanvas(accentHex: "#007AFF", secondaryHex: "#0D9488") {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    PasteSlideHeader(
                        eyebrow: "CURIO PRO",
                        eyebrowHex: "#007AFF",
                        headline: "One-time purchase,\nunlimited documents"
                    )
                    .frame(width: 1440)
                    .padding(.top, 44)

                    OfficialAppleBezel(asset: bezels.mbp16Silver, bezelWidth: 880) {
                        MacDesktopStageView(wallpaper: .warmAmberTeal, hasNotch: true) {
                            MacWorkspaceModalComposite(
                                baseWindow: inventoryWindowNS,
                                modalSheet: paywallSheetNS,
                                modalWidthRatio: 0.42,
                                modalCenterOffsetXRatio: 0.0
                            )
                        }
                    }
                    .offset(x: 280, y: 220)

                    PasteFloatingPill(icon: "infinity", tintHex: "#007AFF", text: "Universal Purchase  ·  Mac, iPhone & iPad  ·  Family Sharing")
                        .offset(x: 788, y: 786)
                }
            }
        }

        try renderIAPricePromoIcon(
            appIconImg: appIconImg,
            to: marketingDir.appendingPathComponent("iap-curio-pro-1024x1024.png")
        )

        let webMappings: [(String, NSImage, String, OfficialBezelAsset, MacDesktopWallpaperTheme, Bool)] = [
            ("workspace-overview.png", inventoryWindowNS, "#0D9488", bezels.mbp16Silver, .warmAmberTeal, true),
            ("power-formulas.png", subscriptionsWindowNS, "#16A34A", bezels.mbp14SpaceBlack, .indigoSilk, true),
            ("explorer-charts.png", galleryWindowNS, "#0284C7", bezels.mbp16Silver, .oceanAzure, true),
            ("privacy-vault.png", subscriptionsWindowNS, "#4F46E5", bezels.mbp16SpaceBlack, .indigoSilk, true),
            ("automation-shortcuts.png", subscriptionsWindowNS, "#7C3AED", bezels.mbaMidnight, .violetAurora, false),
            ("qr-sync-safety.png", inventoryWindowNS, "#007AFF", bezels.mbp14Silver, .oceanAzure, true),
            ("inventory-gear.png", inventoryWindowNS, "#0D9488", bezels.mbp16Silver, .warmAmberTeal, true),
            ("collectors-vinyl.png", libraryWindowNS, "#D97706", bezels.mbaCitrus, .warmAmberTeal, false),
            ("catalog-autofill.png", libraryWindowNS, "#D97706", bezels.mbp14Silver, .warmAmberTeal, true)
        ]
        for (filename, winNS, accent, bezelAsset, theme, notched) in webMappings {
            let webURL = webScreensDir.appendingPathComponent(filename)
            try renderWebShowcase2440x1360(
                windowImage: winNS,
                accentHex: accent,
                bezelAsset: bezelAsset,
                wallpaper: theme,
                hasNotch: notched,
                to: webURL
            )
            let figmaURL = figmaScreensDir.appendingPathComponent(filename)
            if FileManager.default.fileExists(atPath: figmaURL.path) {
                try? Data(contentsOf: webURL).write(to: figmaURL, options: .atomic)
            }
        }

        try syncWebsiteAppIcons(
            logosRoot: repoRoot.appendingPathComponent("logos", isDirectory: true),
            webAssetsDir: webAssetsDir
        )

        CurioAppEnvironment.shared.setTestingStoreOverride(nil)
    }

    // MARK: - SwiftUI Panoramic & High-Resolution Opaque Poster Renderers

    private func renderPanoramicSlide1440x900<Strip: View>(
        slideIndex: Int,
        totalSlides: Int,
        to url: URL,
        @ViewBuilder strip: () -> Strip
    ) throws {
        let slideW: CGFloat = 1440
        let slideH: CGFloat = 900
        let totalW = slideW * CGFloat(totalSlides)

        let view = ZStack(alignment: .topLeading) {
            strip()
                .frame(width: totalW, height: slideH, alignment: .topLeading)
                .offset(x: -CGFloat(slideIndex) * slideW, y: 0)
        }
        .frame(width: slideW, height: slideH, alignment: .topLeading)
        .clipped()
        .environment(\.colorScheme, .light)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        renderer.isOpaque = true
        guard let cg = renderer.cgImage else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 29)
        }
        try writeOpaquePNG(cg, to: url)
    }

    private func renderPoster1440x900<V: View>(to url: URL, @ViewBuilder content: () -> V) throws {
        let view = content()
            .frame(width: 1440, height: 900)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        renderer.isOpaque = true
        guard let cg = renderer.cgImage else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 30)
        }
        try writeOpaquePNG(cg, to: url)
    }

    private func copyAsset(from src: URL, to dst: URL) throws {
        let data = try Data(contentsOf: src)
        try data.write(to: dst, options: .atomic)
    }

    private func renderWebShowcase2440x1360(
        windowImage: NSImage,
        accentHex: String,
        bezelAsset: OfficialBezelAsset,
        wallpaper: MacDesktopWallpaperTheme,
        hasNotch: Bool,
        to url: URL
    ) throws {
        let view = PasteStudioPosterCanvas(accentHex: accentHex, secondaryHex: "#007AFF") {
            OfficialAppleBezel(asset: bezelAsset, bezelWidth: 940) {
                MacDesktopStageView(wallpaper: wallpaper, hasNotch: hasNotch) {
                    Image(nsImage: windowImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                }
            }
            .offset(y: 12)
        }
        .frame(width: 1220, height: 680)
        .environment(\.colorScheme, .light)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        renderer.isOpaque = true
        guard let cg = renderer.cgImage else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 31)
        }
        try writeOpaquePNG(cg, to: url)
    }

    private func renderIAPricePromoIcon(appIconImg: NSImage, to destinationURL: URL) throws {
        let view = ZStack {
            LinearGradient(
                colors: [Color(hex: "#F8FAFF"), Color(hex: "#EBF1FA")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color(hex: "#007AFF").opacity(0.14), .clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: 380
            )

            VStack(spacing: 24) {
                ZStack {
                    RoundedRectangle(cornerRadius: 72, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.92), Color.white.opacity(0.74)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 320, height: 320)
                        .shadow(color: Color(hex: "#007AFF").opacity(0.12), radius: 28, y: 12)
                        .shadow(color: Color.black.opacity(0.08), radius: 18, y: 8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 72, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [Color.white, Color(hex: "#007AFF").opacity(0.32), Color.white.opacity(0.85)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 2
                                )
                        )

                    Image(nsImage: appIconImg)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 244, height: 244)
                        .shadow(color: Color.black.opacity(0.18), radius: 16, y: 8)
                }

                Text("Curio Pro")
                    .font(.system(size: 19, weight: .bold))
                    .tracking(-0.3)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 10)
                    .background(Color(hex: "#14161B"), in: Capsule())
                    .shadow(color: Color.black.opacity(0.14), radius: 10, y: 4)
            }
        }
        .frame(width: 512, height: 512)
        .environment(\.colorScheme, .light)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        renderer.isOpaque = true
        guard let cg = renderer.cgImage else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 32)
        }
        try writeOpaquePNG(cg, to: destinationURL)
    }

    // MARK: - Live NSWindow & Sheet Capture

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

        let centerY = CGFloat(pxH) - (CurioTopBarMetrics.height * 2.0) * 0.5 * 2.0 // 26pt from top = 52px
        let lights: [(xPt: CGFloat, fillHex: String, borderHex: String)] = [
            (26, "#FF5F57", "#E0443E"),
            (49, "#FEBC2E", "#D89E24"),
            (72, "#28C840", "#1AAB29")
        ]
        for light in lights {
            let cx = light.xPt * 2.0
            let r: CGFloat = 13.5
            let circleRect = CGRect(x: cx - r, y: centerY - r, width: r * 2, height: r * 2)
            ctx.setFillColor(cgColor(hex: light.fillHex))
            ctx.fillEllipse(in: circleRect)
            ctx.setStrokeColor(cgColor(hex: light.borderHex, alpha: 0.75))
            ctx.setLineWidth(1.0)
            ctx.strokeEllipse(in: circleRect.insetBy(dx: 0.5, dy: 0.5))
        }

        return ctx.makeImage() ?? rawCG
    }

    private func captureRawSheetView<Content: View>(
        size: NSSize,
        @ViewBuilder content: () -> Content
    ) throws -> CGImage {
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: 80, y: 80), size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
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

        for _ in 0..<10 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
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
            throw NSError(domain: "MarketingAssetRenderTests", code: 21)
        }
        rep.size = bounds.size
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            hosting.cacheDisplay(in: bounds, to: rep)
        }
        window.orderOut(nil)
        guard let cg = rep.cgImage else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 22)
        }
        return cg
    }

    // MARK: - Media & Image Helpers

    private func nsImage(from cg: CGImage) -> NSImage {
        NSImage(cgImage: cg, size: NSSize(width: CGFloat(cg.width) / 2.0, height: CGFloat(cg.height) / 2.0))
    }

    private func loadSeedNSImage(_ filename: String, from dir: URL) -> NSImage {
        let url = dir.appendingPathComponent(filename)
        if let img = NSImage(contentsOf: url), img.isValid {
            return img
        }
        return NSImage(size: NSSize(width: 320, height: 320))
    }

    private func makeCrispQRImage(payload: String) -> NSImage {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        if let out = filter.outputImage {
            let scaled = out.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
            if let cg = context.createCGImage(scaled, from: scaled.extent) {
                return NSImage(cgImage: cg, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
            }
        }
        return NSImage(size: NSSize(width: 160, height: 160))
    }

    private func ingestSeedMedia(into vault: MediaVault, filename: String, dir: URL) throws -> MediaReference {
        let url = dir.appendingPathComponent(filename)
        let rawData = try Data(contentsOf: url)
        guard let src = CGImageSourceCreateWithData(rawData as CFData, nil),
              let thumbCG = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 800
              ] as CFDictionary) else {
            return try vault.ingestImageData(rawData, originalFilename: filename, stripMetadata: false)
        }
        let rep = NSBitmapImageRep(cgImage: thumbCG)
        let pngData = rep.representation(using: .png, properties: [:]) ?? rawData
        return try vault.ingestImageData(pngData, originalFilename: filename, stripMetadata: false)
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

    private func writeOpaquePNG(_ cgImage: CGImage, to url: URL) throws {
        let w = cgImage.width
        let h = cgImage.height
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let opaqueCtx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: sRGB,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 7)
        }
        opaqueCtx.setFillColor(CGColor(srgbRed: 0.965, green: 0.972, blue: 0.988, alpha: 1.0))
        opaqueCtx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        opaqueCtx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let opaqueImage = opaqueCtx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 8)
        }
        CGImageDestinationAddImage(dest, opaqueImage, [kCGImagePropertyHasAlpha: false] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "MarketingAssetRenderTests", code: 9)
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

    // MARK: - Seed Real-World Workspace

    private struct SeededIDs {
        let inventoryColID: UUID
        let makersColID: UUID
        let subscriptionsColID: UUID
        let libraryColID: UUID
        let homeColID: UUID
        let vaultColID: UUID
        let inventoryCategoryFieldID: UUID
        let chairDocID: UUID
        let equinoxDocID: UUID
        let quickBooksDocID: UUID
        let nordicMakerDocID: UUID
        let ramsBookDocID: UUID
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

    private func seedRealWorldWorkspace(into store: WorkspaceStore, seedMediaDir: URL) throws -> SeededIDs {
        let vault = store.mediaVault

        var inventoryCol = CollectionSchema(
            name: "Showroom Inventory",
            subtitle: "Furniture pieces, SKUs & showroom stock",
            iconName: "shippingbox",
            accentHex: "#0D9488",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 0
        )

        var makersCol = CollectionSchema(
            parentID: inventoryCol.id,
            name: "Makers & Suppliers",
            subtitle: "Workshops, lead times & linked SKUs",
            iconName: "person.crop.circle",
            accentHex: "#4F46E5",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 1
        )

        var subscriptionsCol = CollectionSchema(
            name: "Subscriptions",
            subtitle: "Business tools & personal memberships",
            iconName: "clock.arrow.circlepath",
            accentHex: "#007AFF",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 2
        )

        let libraryCol = CollectionSchema(
            name: "Design Library",
            subtitle: "Monographs, studio references & ISBNs",
            iconName: "book.closed",
            accentHex: "#D97706",
            defaultLayout: .grid,
            catalogCategory: .books,
            autoFillEnabled: true,
            showSummaryRibbon: false,
            sortOrder: 3
        )

        var homeCol = CollectionSchema(
            name: "Home Archive",
            subtitle: "Appliances, warranties & coverage",
            iconName: "house",
            accentHex: "#16A34A",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 4
        )

        let vaultCol = CollectionSchema(
            name: "Private Vault",
            subtitle: "Touch ID protected leases & accounts",
            iconName: "key",
            accentHex: "#64748B",
            isLocked: true,
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            sortOrder: 5
        )

        let iPiece = FieldDefinition(collectionID: inventoryCol.id, name: "Piece", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let iPhoto = FieldDefinition(
            collectionID: inventoryCol.id,
            name: "Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true, isHiddenInDetail: false)
        )
        let iSKU = FieldDefinition(
            collectionID: inventoryCol.id,
            name: "SKU",
            kind: .text,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: false)
        )
        let iCategory = FieldDefinition(
            collectionID: inventoryCol.id,
            name: "Category",
            kind: .select,
            sortOrder: 3,
            showInTable: false,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Seating", colorHex: "#0D9488", sortOrder: 0),
                PicklistOption(name: "Tables", colorHex: "#D97706", sortOrder: 1),
                PicklistOption(name: "Storage", colorHex: "#4F46E5", sortOrder: 2),
                PicklistOption(name: "Lighting", colorHex: "#CA8A04", sortOrder: 3)
            ])
        )
        let iMaker = FieldDefinition(
            collectionID: inventoryCol.id,
            name: "Maker",
            kind: .documentReference,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(targetCollectionID: makersCol.id, addDividerAfter: true)
        )
        let iStock = FieldDefinition(collectionID: inventoryCol.id, name: "In Stock", kind: .integer, sortOrder: 5, showInTable: false, footerSummary: .sum)
        let iPrice = FieldDefinition(
            collectionID: inventoryCol.id,
            name: "Unit Price",
            kind: .currency,
            sortOrder: 6,
            showInTable: true,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true, showCaptionInList: false)
        )
        let iStockValue = FieldDefinition(
            collectionID: inventoryCol.id,
            name: "Stock Value",
            kind: .formula,
            sortOrder: 7,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND({In Stock} * {Unit Price}, 2)"
            )
        )
        inventoryCol.summaryEntries = [
            CollectionSummaryEntry(title: "Inventory Value", fieldID: iStockValue.id, function: .sum)
        ]

        let mName = FieldDefinition(collectionID: makersCol.id, name: "Workshop", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let mOrigin = FieldDefinition(
            collectionID: makersCol.id,
            name: "Location",
            kind: .text,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(addDividerAfter: true, showCaptionInList: false)
        )
        let mLeadTime = FieldDefinition(collectionID: makersCol.id, name: "Lead Time", kind: .text, sortOrder: 2, showInTable: false, configuration: FieldConfiguration(addDividerAfter: true))
        let mPiecesBacklink = FieldDefinition(
            collectionID: makersCol.id,
            name: "Catalog SKUs",
            kind: .inverseRelationship,
            sortOrder: 3,
            showInTable: false,
            configuration: FieldConfiguration(
                inverseSourceCollectionID: inventoryCol.id,
                inverseSourceFieldID: iMaker.id,
                addDividerAfter: true
            )
        )
        let mCatalogValue = FieldDefinition(
            collectionID: makersCol.id,
            name: "Stock Value",
            kind: .summary,
            sortOrder: 4,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                rollupLinkFieldID: mPiecesBacklink.id,
                rollupTargetFieldName: "Stock Value",
                rollupFunction: .sum
            )
        )
        makersCol.summaryEntries = [
            CollectionSummaryEntry(title: "Active Stock", fieldID: mCatalogValue.id, function: .sum)
        ]

        let sService = FieldDefinition(collectionID: subscriptionsCol.id, name: "Service", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let sLogo = FieldDefinition(
            collectionID: subscriptionsCol.id,
            name: "Logo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(isHiddenInDetail: true)
        )
        let sPlan = FieldDefinition(
            collectionID: subscriptionsCol.id,
            name: "Plan",
            kind: .text,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: false)
        )
        let sCycle = FieldDefinition(
            collectionID: subscriptionsCol.id,
            name: "Billing Cycle",
            kind: .select,
            sortOrder: 3,
            showInTable: false,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Monthly", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(name: "Yearly", colorHex: "#16A34A", sortOrder: 1)
                ],
                addDividerAfter: true
            )
        )
        let sBilled = FieldDefinition(
            collectionID: subscriptionsCol.id,
            name: "Billed Amount",
            kind: .currency,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let sMonthly = FieldDefinition(
            collectionID: subscriptionsCol.id,
            name: "Monthly Cost",
            kind: .formula,
            sortOrder: 5,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "IF({Billing Cycle} == \"Monthly\", {Billed Amount}, ROUND({Billed Amount} / 12, 2))"
            )
        )
        let sAnnual = FieldDefinition(
            collectionID: subscriptionsCol.id,
            name: "Annual Spend",
            kind: .formula,
            sortOrder: 6,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "IF({Billing Cycle} == \"Yearly\", {Billed Amount}, ROUND({Billed Amount} * 12, 2))"
            )
        )
        subscriptionsCol.summaryEntries = [
            CollectionSummaryEntry(title: "Monthly Spend", fieldID: sMonthly.id, function: .sum)
        ]

        let bTitle = FieldDefinition(collectionID: libraryCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let bCover = FieldDefinition(
            collectionID: libraryCol.id,
            name: "Cover",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true, isHiddenInDetail: false)
        )
        let bAuthor = FieldDefinition(
            collectionID: libraryCol.id,
            name: "Author",
            kind: .text,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: false)
        )
        let bISBN = FieldDefinition(
            collectionID: libraryCol.id,
            name: "ISBN",
            kind: .text,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(addDividerAfter: true, showCaptionInList: false)
        )
        let bYear = FieldDefinition(collectionID: libraryCol.id, name: "Published", kind: .integer, sortOrder: 4, showInTable: false)

        let hItem = FieldDefinition(collectionID: homeCol.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let hPhoto = FieldDefinition(collectionID: homeCol.id, name: "Photo", kind: .image, sortOrder: 1, isCoverImage: true, showInTable: false)
        let hCoverage = FieldDefinition(collectionID: homeCol.id, name: "Value", kind: .currency, sortOrder: 2, showInTable: true, configuration: FieldConfiguration(currencyCode: "USD", showCaptionInList: false))
        homeCol.summaryEntries = [
            CollectionSummaryEntry(title: "Insured Value", fieldID: hCoverage.id, function: .sum)
        ]

        let vTitle = FieldDefinition(collectionID: vaultCol.id, name: "Document", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let vType = FieldDefinition(collectionID: vaultCol.id, name: "Category", kind: .text, sortOrder: 1, showInTable: true, configuration: FieldConfiguration(showCaptionInList: false))

        let mediaChair = try ingestSeedMedia(into: vault, filename: "furniture-lounge-chair.png", dir: seedMediaDir)
        let mediaWalnut = try ingestSeedMedia(into: vault, filename: "furniture-walnut-table.png", dir: seedMediaDir)
        let mediaTravertine = try ingestSeedMedia(into: vault, filename: "furniture-travertine-table.png", dir: seedMediaDir)
        let mediaSofa = try ingestSeedMedia(into: vault, filename: "furniture-linen-sofa.png", dir: seedMediaDir)
        let mediaCredenza = try ingestSeedMedia(into: vault, filename: "furniture-ash-credenza.png", dir: seedMediaDir)
        let mediaLamp = try ingestSeedMedia(into: vault, filename: "furniture-brass-lamp.png", dir: seedMediaDir)

        let mediaEquinox = try ingestSeedMedia(into: vault, filename: "logo-equinox.png", dir: seedMediaDir)
        let mediaQB = try ingestSeedMedia(into: vault, filename: "logo-quickbooks.png", dir: seedMediaDir)
        let mediaAppleOne = try ingestSeedMedia(into: vault, filename: "logo-apple-one.png", dir: seedMediaDir)
        let mediaMSNow = try ingestSeedMedia(into: vault, filename: "logo-ms-now.png", dir: seedMediaDir)
        let mediaHubSpot = try ingestSeedMedia(into: vault, filename: "logo-hubspot.png", dir: seedMediaDir)

        let mediaBookRams = try ingestSeedMedia(into: vault, filename: "book-industrial-design.png", dir: seedMediaDir)
        let mediaBookEveryday = try ingestSeedMedia(into: vault, filename: "book-everyday-design.png", dir: seedMediaDir)
        let mediaBookGrid = try ingestSeedMedia(into: vault, filename: "book-swiss-grid.png", dir: seedMediaDir)
        let mediaEspresso = try ingestSeedMedia(into: vault, filename: "object-espresso-machine.png", dir: seedMediaDir)

        let nordicMaker = DocumentRecord(
            collectionID: makersCol.id,
            values: [
                mName.id: .text("Nordic Timber Studio"),
                mOrigin.id: .text("Aarhus, Denmark"),
                mLeadTime.id: .text("4–6 Weeks")
            ]
        )
        let pietraMaker = DocumentRecord(
            collectionID: makersCol.id,
            values: [
                mName.id: .text("Atelier Pietra"),
                mOrigin.id: .text("Vicenza, Italy"),
                mLeadTime.id: .text("6–8 Weeks")
            ]
        )
        let kansoMaker = DocumentRecord(
            collectionID: makersCol.id,
            values: [
                mName.id: .text("Kanso Living"),
                mOrigin.id: .text("Portland, OR"),
                mLeadTime.id: .text("3 Weeks")
            ]
        )

        let chairDoc = DocumentRecord(
            collectionID: inventoryCol.id,
            isFavorite: true,
            values: [
                iPiece.id: .text("Oslo Bouclé Chair"),
                iPhoto.id: .media(mediaChair),
                iSKU.id: .text("FRN-2041 · White Oak"),
                iCategory.id: .select("Seating"),
                iMaker.id: .documentRef(nordicMaker.id),
                iStock.id: .integer(14),
                iPrice.id: .decimal(1280.00)
            ]
        )
        let walnutTableDoc = DocumentRecord(
            collectionID: inventoryCol.id,
            values: [
                iPiece.id: .text("Soren Walnut Table"),
                iPhoto.id: .media(mediaWalnut),
                iSKU.id: .text("FRN-1088 · Solid Walnut"),
                iCategory.id: .select("Tables"),
                iMaker.id: .documentRef(nordicMaker.id),
                iStock.id: .integer(6),
                iPrice.id: .decimal(2850.00)
            ]
        )
        let travertineDoc = DocumentRecord(
            collectionID: inventoryCol.id,
            values: [
                iPiece.id: .text("Verona Travertine Table"),
                iPhoto.id: .media(mediaTravertine),
                iSKU.id: .text("FRN-3102 · Roman Stone"),
                iCategory.id: .select("Tables"),
                iMaker.id: .documentRef(pietraMaker.id),
                iStock.id: .integer(8),
                iPrice.id: .decimal(1640.00)
            ]
        )
        let sofaDoc = DocumentRecord(
            collectionID: inventoryCol.id,
            values: [
                iPiece.id: .text("Kanso Linen Sofa"),
                iPhoto.id: .media(mediaSofa),
                iSKU.id: .text("FRN-4015 · Belgian Flax"),
                iCategory.id: .select("Seating"),
                iMaker.id: .documentRef(kansoMaker.id),
                iStock.id: .integer(4),
                iPrice.id: .decimal(3950.00)
            ]
        )
        let credenzaDoc = DocumentRecord(
            collectionID: inventoryCol.id,
            values: [
                iPiece.id: .text("Arden Ash Credenza"),
                iPhoto.id: .media(mediaCredenza),
                iSKU.id: .text("FRN-2190 · Smoked Ash"),
                iCategory.id: .select("Storage"),
                iMaker.id: .documentRef(pietraMaker.id),
                iStock.id: .integer(5),
                iPrice.id: .decimal(2480.00)
            ]
        )
        let lampDoc = DocumentRecord(
            collectionID: inventoryCol.id,
            values: [
                iPiece.id: .text("Aurelia Brass Lamp"),
                iPhoto.id: .media(mediaLamp),
                iSKU.id: .text("LGT-5012 · Warm Brass"),
                iCategory.id: .select("Lighting"),
                iMaker.id: .documentRef(kansoMaker.id),
                iStock.id: .integer(18),
                iPrice.id: .decimal(680.00)
            ]
        )

        let equinoxDoc = DocumentRecord(
            collectionID: subscriptionsCol.id,
            isFavorite: true,
            values: [
                sService.id: .text("Equinox"),
                sLogo.id: .media(mediaEquinox),
                sPlan.id: .text("All-Access Club"),
                sCycle.id: .select("Monthly"),
                sBilled.id: .decimal(310.00)
            ]
        )
        let quickBooksDoc = DocumentRecord(
            collectionID: subscriptionsCol.id,
            values: [
                sService.id: .text("QuickBooks Online"),
                sLogo.id: .media(mediaQB),
                sPlan.id: .text("Plus Accounting"),
                sCycle.id: .select("Monthly"),
                sBilled.id: .decimal(99.00)
            ]
        )
        let hubspotDoc = DocumentRecord(
            collectionID: subscriptionsCol.id,
            values: [
                sService.id: .text("HubSpot"),
                sLogo.id: .media(mediaHubSpot),
                sPlan.id: .text("Starter CRM Suite"),
                sCycle.id: .select("Monthly"),
                sBilled.id: .decimal(45.00)
            ]
        )
        let appleOneDoc = DocumentRecord(
            collectionID: subscriptionsCol.id,
            values: [
                sService.id: .text("Apple One"),
                sLogo.id: .media(mediaAppleOne),
                sPlan.id: .text("Premier Family"),
                sCycle.id: .select("Monthly"),
                sBilled.id: .decimal(37.95)
            ]
        )
        let msNowDoc = DocumentRecord(
            collectionID: subscriptionsCol.id,
            values: [
                sService.id: .text("MS NOW"),
                sLogo.id: .media(mediaMSNow),
                sPlan.id: .text("Annual Membership"),
                sCycle.id: .select("Yearly"),
                sBilled.id: .decimal(119.88)
            ]
        )

        let ramsBookDoc = DocumentRecord(
            collectionID: libraryCol.id,
            isFavorite: true,
            values: [
                bTitle.id: .text("As Little Design as Possible"),
                bCover.id: .media(mediaBookRams),
                bAuthor.id: .text("Sophie Lovell · Dieter Rams"),
                bISBN.id: .text("ISBN 978-0-7148-4918-8"),
                bYear.id: .integer(2011)
            ]
        )
        let everydayBookDoc = DocumentRecord(
            collectionID: libraryCol.id,
            values: [
                bTitle.id: .text("The Design of Everyday Things"),
                bCover.id: .media(mediaBookEveryday),
                bAuthor.id: .text("Don Norman"),
                bISBN.id: .text("ISBN 978-0-4650-5065-9"),
                bYear.id: .integer(2013)
            ]
        )
        let gridBookDoc = DocumentRecord(
            collectionID: libraryCol.id,
            values: [
                bTitle.id: .text("Grid Systems in Graphic Design"),
                bCover.id: .media(mediaBookGrid),
                bAuthor.id: .text("Josef Müller-Brockmann"),
                bISBN.id: .text("ISBN 978-3-7212-0145-1"),
                bYear.id: .integer(1981)
            ]
        )

        let espressoDoc = DocumentRecord(
            collectionID: homeCol.id,
            values: [
                hItem.id: .text("La Marzocco Linea Micra"),
                hPhoto.id: .media(mediaEspresso),
                hCoverage.id: .decimal(3900.00)
            ]
        )
        let leaseVaultDoc = DocumentRecord(
            collectionID: vaultCol.id,
            values: [
                vTitle.id: .text("Mercer St Showroom Lease"),
                vType.id: .text("Signed Commercial Agreement")
            ]
        )
        let bankVaultDoc = DocumentRecord(
            collectionID: vaultCol.id,
            values: [
                vTitle.id: .text("Operating Wire & Resale Cert"),
                vType.id: .text("Encrypted Account Details")
            ]
        )

        let rawDocs: [DocumentRecord] = [
            nordicMaker, pietraMaker, kansoMaker,
            chairDoc, walnutTableDoc, travertineDoc, sofaDoc, credenzaDoc, lampDoc,
            equinoxDoc, quickBooksDoc, hubspotDoc, appleOneDoc, msNowDoc,
            ramsBookDoc, everydayBookDoc, gridBookDoc,
            espressoDoc, leaseVaultDoc, bankVaultDoc
        ]
        let anchorDate = makeDate(2026, 11, 15)
        let orderedDocs: [DocumentRecord] = rawDocs.enumerated().map { idx, doc in
            var copy = doc
            let ts = anchorDate.addingTimeInterval(-Double(idx) * 3600.0)
            copy.createdAt = ts
            copy.updatedAt = ts
            return copy
        }

        let archive = CurioWorkspaceArchive(
            collections: [inventoryCol, makersCol, subscriptionsCol, libraryCol, homeCol, vaultCol],
            picklists: [],
            fields: [
                iPiece, iPhoto, iSKU, iCategory, iMaker, iStock, iPrice, iStockValue,
                mName, mOrigin, mLeadTime, mPiecesBacklink, mCatalogValue,
                sService, sLogo, sPlan, sCycle, sBilled, sMonthly, sAnnual,
                bTitle, bCover, bAuthor, bISBN, bYear,
                hItem, hPhoto, hCoverage,
                vTitle, vType
            ],
            savedViews: [],
            documents: orderedDocs
        )
        try store.importWorkspaceArchive(archive)

        return SeededIDs(
            inventoryColID: inventoryCol.id,
            makersColID: makersCol.id,
            subscriptionsColID: subscriptionsCol.id,
            libraryColID: libraryCol.id,
            homeColID: homeCol.id,
            vaultColID: vaultCol.id,
            inventoryCategoryFieldID: iCategory.id,
            chairDocID: chairDoc.id,
            equinoxDocID: equinoxDoc.id,
            quickBooksDocID: quickBooksDoc.id,
            nordicMakerDocID: nordicMaker.id,
            ramsBookDocID: ramsBookDoc.id
        )
    }
}

// MARK: - Calibrated Official Apple Bezels (Locked Hardware Proportions, Zero Stretching)

private struct OfficialBezelAsset {
    let bezelImage: NSImage
    let maskImage: NSImage
    let canvasW: CGFloat
    let canvasH: CGFloat
    let screenX: CGFloat
    let screenY: CGFloat
    let screenW: CGFloat
    let screenH: CGFloat

    func bezelHeight(forWidth width: CGFloat) -> CGFloat {
        width * (canvasH / canvasW)
    }
}

private struct OfficialAppleBezelCatalog {
    let mbaMidnight: OfficialBezelAsset
    let mbaCitrus: OfficialBezelAsset
    let mbp14Silver: OfficialBezelAsset
    let mbp14SpaceBlack: OfficialBezelAsset
    let mbp16Silver: OfficialBezelAsset
    let mbp16SpaceBlack: OfficialBezelAsset
    let ipad13Landscape: OfficialBezelAsset
    let ipad13Portrait: OfficialBezelAsset
    let ipad11SpaceBlackPortrait: OfficialBezelAsset
    let iphoneProRosePortrait: OfficialBezelAsset
    let iphoneProBlueLandscape: OfficialBezelAsset
    let iphoneProMaxTitaniumLandscape: OfficialBezelAsset
    let iphoneProMaxSilverPortrait: OfficialBezelAsset

    init(bezelsDir: URL) throws {
        func load(_ name: String, w: CGFloat, h: CGFloat, sx: CGFloat, sy: CGFloat, sw: CGFloat, sh: CGFloat) throws -> OfficialBezelAsset {
            let bezelURL = bezelsDir.appendingPathComponent(name)
            let maskName = name.replacingOccurrences(of: ".png", with: "-mask.png")
            let maskURL = bezelsDir.appendingPathComponent(maskName)
            guard let bezelImg = NSImage(contentsOf: bezelURL), bezelImg.isValid,
                  let maskImg = NSImage(contentsOf: maskURL), maskImg.isValid else {
                throw NSError(domain: "OfficialAppleBezelCatalog", code: 404, userInfo: [NSLocalizedDescriptionKey: "Missing bezel \(name)"])
            }
            return OfficialBezelAsset(
                bezelImage: bezelImg,
                maskImage: maskImg,
                canvasW: w,
                canvasH: h,
                screenX: sx,
                screenY: sy,
                screenW: sw,
                screenH: sh
            )
        }

        self.mbaMidnight = try load("macbook-air-midnight.png", w: 1024, h: 667, sx: 129, sy: 94, sw: 766, sh: 480)
        self.mbaCitrus = try load("macbook-air-citrus.png", w: 1024, h: 667, sx: 129, sy: 94, sw: 766, sh: 480)
        self.mbp14Silver = try load("macbook-pro-14-silver.png", w: 1024, h: 673, sx: 111, sy: 73, sw: 802, sh: 528)
        self.mbp14SpaceBlack = try load("macbook-pro-14-space-black.png", w: 1024, h: 673, sx: 111, sy: 73, sw: 802, sh: 528)
        self.mbp16Silver = try load("macbook-pro-16-silver.png", w: 1024, h: 682, sx: 94, sy: 69, sw: 836, sh: 545)
        self.mbp16SpaceBlack = try load("macbook-pro-16-space-black.png", w: 1024, h: 682, sx: 94, sy: 69, sw: 836, sh: 545)
        self.ipad13Landscape = try load("ipad-pro-13-silver-landscape.png", w: 1024, h: 785, sx: 42, sy: 40, sw: 940, sh: 705)
        self.ipad13Portrait = try load("ipad-pro-13-silver-portrait.png", w: 785, h: 1024, sx: 40, sy: 42, sw: 705, sh: 940)
        self.ipad11SpaceBlackPortrait = try load("ipad-pro-11-space-black-portrait.png", w: 729, h: 1024, sx: 41, sy: 42, sw: 647, sh: 940)
        self.iphoneProRosePortrait = try load("iphone-pro-rose-portrait.png", w: 500, h: 1024, sx: 27, sy: 25, sw: 447, sh: 974)
        self.iphoneProBlueLandscape = try load("iphone-pro-blue-landscape.png", w: 1024, h: 500, sx: 25, sy: 27, sw: 974, sh: 447)
        self.iphoneProMaxTitaniumLandscape = try load("iphone-pro-max-titanium-landscape.png", w: 1024, h: 501, sx: 22, sy: 26, sw: 980, sh: 451)
        self.iphoneProMaxSilverPortrait = try load("iphone-pro-max-silver-portrait.png", w: 501, h: 1024, sx: 25, sy: 22, sw: 452, sh: 980)
    }
}

/// Renders an official Apple hardware bezel strictly at its exact `canvasW : canvasH` aspect ratio.
/// `bezelHeight` is derived solely from `bezelWidth` so stretching is mathematically impossible.
private struct OfficialAppleBezel<Screen: View>: View {
    let asset: OfficialBezelAsset
    let bezelWidth: CGFloat
    var shadowOpacity: Double = 0.20
    var shadowRadius: CGFloat = 30
    var shadowY: CGFloat = 16
    @ViewBuilder var screen: () -> Screen

    var body: some View {
        let scale = bezelWidth / asset.canvasW
        let bezelHeight = asset.canvasH * scale
        let bleed: CGFloat = 2.0 * scale
        let sx = asset.screenX * scale - bleed
        let sy = asset.screenY * scale - bleed
        let sw = asset.screenW * scale + bleed * 2.0
        let sh = asset.screenH * scale + bleed * 2.0

        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Color.clear
                    .frame(width: bezelWidth, height: bezelHeight)

                screen()
                    .frame(width: sw, height: sh)
                    .clipped()
                    .offset(x: sx, y: sy)
            }
            .frame(width: bezelWidth, height: bezelHeight, alignment: .topLeading)
            .mask(
                Image(nsImage: asset.maskImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: bezelWidth, height: bezelHeight)
            )

            Image(nsImage: asset.bezelImage)
                .resizable()
                .interpolation(.high)
                .frame(width: bezelWidth, height: bezelHeight)
        }
        .frame(width: bezelWidth, height: bezelHeight)
        .shadow(color: Color(hex: "#0F172A").opacity(shadowOpacity), radius: shadowRadius, y: shadowY)
        .shadow(color: Color(hex: "#0F172A").opacity(shadowOpacity * 0.32), radius: 6, y: 2)
    }
}

/// Uniformly scales a fixed-resolution logical screen view into any target hardware cutout size without reflow or distortion.
private struct ScaledNativeScreen<Content: View>: View {
    let nativeWidth: CGFloat
    let nativeHeight: CGFloat
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { geo in
            let scaleX = geo.size.width / nativeWidth
            let scaleY = geo.size.height / nativeHeight
            let uniformScale = max(scaleX, scaleY)
            let scaledW = nativeWidth * uniformScale
            let scaledH = nativeHeight * uniformScale
            content()
                .frame(width: nativeWidth, height: nativeHeight)
                .scaleEffect(uniformScale, anchor: .topLeading)
                .frame(width: scaledW, height: scaledH, alignment: .topLeading)
                .offset(x: (geo.size.width - scaledW) * 0.5, y: (geo.size.height - scaledH) * 0.5)
        }
    }
}

// MARK: - Paste-Style Vibrant Silk Desktop Stage Inside Mac Bezels

private enum MacDesktopWallpaperTheme {
    case warmAmberTeal
    case oceanAzure
    case indigoSilk
    case violetAurora

    var gradientColors: [Color] {
        switch self {
        case .warmAmberTeal:
            return [Color(hex: "#F59E0B"), Color(hex: "#F97316"), Color(hex: "#0D9488"), Color(hex: "#0F172A")]
        case .oceanAzure:
            return [Color(hex: "#38BDF8"), Color(hex: "#0284C7"), Color(hex: "#0D9488"), Color(hex: "#0F172A")]
        case .indigoSilk:
            return [Color(hex: "#818CF8"), Color(hex: "#4F46E5"), Color(hex: "#1E1B4B"), Color(hex: "#0F172A")]
        case .violetAurora:
            return [Color(hex: "#C084FC"), Color(hex: "#7C3AED"), Color(hex: "#2563EB"), Color(hex: "#1E1B4B")]
        }
    }

    var glowHex: String {
        switch self {
        case .warmAmberTeal: return "#FDE68A"
        case .oceanAzure: return "#BAE6FD"
        case .indigoSilk: return "#C7D2FE"
        case .violetAurora: return "#F5D0FE"
        }
    }
}

/// Frames a 1:1 unstretched macOS Curio window over a rich Apple-style silk desktop wallpaper + top Menu Bar,
/// matching Paste's signature vibrant screen contrast while keeping the bezel camera notch clear.
private struct MacDesktopStageView<WindowContent: View>: View {
    let wallpaper: MacDesktopWallpaperTheme
    let hasNotch: Bool
    var windowHorizontalInsetRatio: CGFloat = 0.026
    @ViewBuilder var windowContent: () -> WindowContent

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let menuH = max(18, h * (hasNotch ? 0.044 : 0.038))
            let padX = w * windowHorizontalInsetRatio
            let padTop = menuH + h * 0.018
            let padBot = h * 0.024

            ZStack(alignment: .topLeading) {
                // Silk macOS wallpaper
                LinearGradient(
                    colors: wallpaper.gradientColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                RadialGradient(
                    colors: [Color(hex: wallpaper.glowHex).opacity(0.68), .clear],
                    center: UnitPoint(x: 0.24, y: 0.18),
                    startRadius: 4,
                    endRadius: w * 0.58
                )

                RadialGradient(
                    colors: [Color.white.opacity(0.26), .clear],
                    center: UnitPoint(x: 0.82, y: 0.85),
                    startRadius: 8,
                    endRadius: w * 0.48
                )

                // Translucent macOS Menu Bar (clears the hardware camera pill cleanly in center)
                HStack(spacing: max(8, w * 0.013)) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: max(8.5, menuH * 0.46), weight: .semibold))
                    Text("Curio")
                        .font(.system(size: max(8.5, menuH * 0.46), weight: .bold))
                    Text("File")
                    Text("Edit")
                    Text("View")
                    Text("Window")
                    Spacer()
                    Image(systemName: "wifi")
                        .font(.system(size: max(8, menuH * 0.42), weight: .semibold))
                    Text("Mon 9:41 AM")
                }
                .font(.system(size: max(8.5, menuH * 0.45), weight: .medium))
                .foregroundStyle(Color.white.opacity(0.95))
                .padding(.horizontal, max(12, w * 0.020))
                .frame(width: w, height: menuH)
                .background(Color.black.opacity(0.18))

                // Framed Curio macOS window (100% unstretched scaledToFit!)
                ZStack {
                    windowContent()
                        .clipShape(RoundedRectangle(cornerRadius: max(8, w * 0.011), style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: max(8, w * 0.011), style: .continuous)
                                .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8)
                        )
                        .shadow(color: Color.black.opacity(0.32), radius: max(12, w * 0.020), y: max(6, h * 0.014))
                }
                .frame(width: w - padX * 2, height: h - padTop - padBot)
                .offset(x: padX, y: padTop)
            }
            .frame(width: w, height: h)
        }
    }
}

// MARK: - Media Bundle & Paste-Inspired Editorial Primitives

private struct MacMarketingMediaBundle {
    let appIcon: NSImage
    let bezels: OfficialAppleBezelCatalog
    let inventoryWindow: NSImage
    let subscriptionsWindow: NSImage
    let makersWindow: NSImage
    let galleryWindow: NSImage
    let libraryWindow: NSImage
    let newCollectionSheet: NSImage
    let securitySheet: NSImage
    let shortcutsSheet: NSImage
    let spreadsheetsSheet: NSImage
    let chair: NSImage
    let walnut: NSImage
    let travertine: NSImage
    let sofa: NSImage
    let credenza: NSImage
    let lamp: NSImage
    let bookRams: NSImage
    let bookEveryday: NSImage
    let bookGrid: NSImage
    let eqxLogo: NSImage
    let qbLogo: NSImage
    let appleOneLogo: NSImage
    let msNowLogo: NSImage
    let hubspotLogo: NSImage
    let qrCode: NSImage
}

/// Paste-style signature card with a vibrant colored top header band + crisp white elevated body.
private struct PasteColorBandCard<Content: View>: View {
    let bandHex: String
    let bandTitle: String
    var bandRight: String = ""
    let width: CGFloat
    var cornerRadius: CGFloat = 18
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(bandTitle)
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.white)
                Spacer(minLength: 4)
                if !bandRight.isEmpty {
                    Text(bandRight)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                LinearGradient(
                    colors: [Color(hex: bandHex), Color(hex: bandHex).opacity(0.86)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )

            content()
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.97))
        }
        .frame(width: width)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
        )
        .shadow(color: Color(hex: bandHex).opacity(0.14), radius: 18, y: 10)
        .shadow(color: Color(hex: "#0F172A").opacity(0.13), radius: 24, y: 12)
    }
}

private struct PasteFloatingPill: View {
    let icon: String
    let tintHex: String
    let text: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(Color(hex: tintHex))
            Text(text)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(Color.white.opacity(0.94), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white, Color(hex: tintHex).opacity(0.32)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )
        )
        .shadow(color: Color(hex: "#0F172A").opacity(0.11), radius: 18, y: 8)
    }
}

/// Two-compartment panoramic glass shelf engineered to split cleanly across `x = seamX` (`offset.x = seamX - leftWidth`).
private struct SeamBridgeGlassShelf: View {
    let leftWidth: CGFloat
    let rightWidth: CGFloat
    let leftIcon: String
    let leftHex: String
    let leftTitle: String
    let leftSub: String
    let rightIcon: String
    let rightHex: String
    let rightTitle: String
    let rightSub: String

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color(hex: leftHex).opacity(0.14))
                        .frame(width: 32, height: 32)
                    Image(systemName: leftIcon)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Color(hex: leftHex))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(leftTitle)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                        .lineLimit(1)
                    Text(leftSub)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: leftHex))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .frame(width: leftWidth, height: 54, alignment: .leading)

            Rectangle()
                .fill(Color(hex: "#0F172A").opacity(0.10))
                .frame(width: 1, height: 30)

            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color(hex: rightHex).opacity(0.14))
                        .frame(width: 32, height: 32)
                    Image(systemName: rightIcon)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Color(hex: rightHex))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(rightTitle)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                        .lineLimit(1)
                    Text(rightSub)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: rightHex))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 14)
            .padding(.trailing, 16)
            .frame(width: rightWidth - 1, height: 54, alignment: .leading)
        }
        .background(Color.white.opacity(0.95), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
        .shadow(color: Color(hex: "#0F172A").opacity(0.11), radius: 18, y: 8)
    }
}

private struct PasteTrustBadgeRow: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle()
                    .fill(Color(hex: "#0F172A").opacity(0.06))
                    .frame(width: 32, height: 32)
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#334155"))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: "#1E293B"))
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color(hex: "#64748B"))
            }
        }
    }
}

private struct PasteSlideHeader: View {
    let eyebrow: String
    let eyebrowHex: String
    let headline: String

    var body: some View {
        VStack(spacing: 8) {
            Text(eyebrow)
                .font(.system(size: 13.5, weight: .bold))
                .tracking(1.8)
                .foregroundStyle(Color(hex: eyebrowHex))

            Text(headline)
                .font(.system(size: 42, weight: .bold))
                .tracking(-1.35)
                .lineSpacing(2)
                .foregroundStyle(Color(hex: "#0F141C"))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PasteStudioPosterCanvas<Content: View>: View {
    let accentHex: String
    let secondaryHex: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "#F7F8FC"),
                    Color(hex: "#EFF3FA"),
                    Color(hex: "#EAEFF8")
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [Color(hex: accentHex).opacity(0.10), .clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: 680
            )

            RadialGradient(
                colors: [Color(hex: secondaryHex).opacity(0.09), .clear],
                center: .bottomTrailing,
                startRadius: 10,
                endRadius: 720
            )

            content()
        }
        .clipped()
    }
}

/// Composites a live captured macOS sheet cleanly inside a live captured 16:10 Curio workspace window (zero stretching!).
private struct MacWorkspaceModalComposite: View {
    let baseWindow: NSImage
    let modalSheet: NSImage
    let modalWidthRatio: CGFloat
    var modalCenterOffsetXRatio: CGFloat = 0.0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let sheetAspect = max(0.5, modalSheet.size.height / max(1, modalSheet.size.width))
            let targetW = w * modalWidthRatio
            let maxH = h * 0.84
            let rawH = targetW * sheetAspect
            let finalH = min(maxH, rawH)
            let finalW = finalH / sheetAspect

            ZStack {
                Image(nsImage: baseWindow)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: w, height: h)

                Color(hex: "#0F172A").opacity(0.16)

                Image(nsImage: modalSheet)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: finalW, height: finalH)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.85), lineWidth: 1)
                    )
                    .shadow(color: Color(hex: "#0F172A").opacity(0.26), radius: 24, y: 12)
                    .offset(x: w * modalCenterOffsetXRatio, y: 4)
            }
            .frame(width: w, height: h)
        }
    }
}

// MARK: - Paste-Inspired 10,080 x 900 Panoramic 7-Slide Mac Strip

private struct MacPanoramicStripView: View {
    let media: MacMarketingMediaBundle

    private let slideW: CGFloat = 1440
    private let totalW: CGFloat = 10080
    private let canvasH: CGFloat = 900

    var body: some View {
        let bezels = media.bezels

        Color.clear
            .frame(width: totalW, height: canvasH)
            .background {
                panoramicAtmosphere
            }
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    Color.clear.frame(width: totalW, height: canvasH)

                    // =========================================================
                    // EDITORIAL HEADERS (Slide 1 Left Lockup + Slides 2..7 Centered)
                    // =========================================================
                    slide1HeroEditorialColumn
                        .offset(x: 0, y: 0)

                    PasteSlideHeader(
                        eyebrow: "FORMULAS & BACKLINKS",
                        eyebrowHex: "#0D9488",
                        headline: "Connected records and\nlive formulas that compute"
                    )
                    .frame(width: slideW)
                    .offset(x: slideW * 1, y: 44)

                    PasteSlideHeader(
                        eyebrow: "EXPLORER & CHARTS",
                        eyebrowHex: "#0284C7",
                        headline: "Switch instantly between\ntables, boards, and charts"
                    )
                    .frame(width: slideW)
                    .offset(x: slideW * 2, y: 44)

                    PasteSlideHeader(
                        eyebrow: "TEMPLATES & AUTO-FILL",
                        eyebrowHex: "#D97706",
                        headline: "Start from templates, CSV,\nor instant catalog lookup"
                    )
                    .frame(width: slideW)
                    .offset(x: slideW * 3, y: 44)

                    PasteSlideHeader(
                        eyebrow: "ZERO-CLOUD VAULT",
                        eyebrowHex: "#4F46E5",
                        headline: "100% local SQLite, locked\nwith Touch ID and AES-256"
                    )
                    .frame(width: slideW)
                    .offset(x: slideW * 4, y: 44)

                    PasteSlideHeader(
                        eyebrow: "AUTOMATION & SPREADSHEETS",
                        eyebrowHex: "#7C3AED",
                        headline: "Automate with Shortcuts\nand two-way CSV upsert"
                    )
                    .frame(width: slideW)
                    .offset(x: slideW * 5, y: 44)

                    PasteSlideHeader(
                        eyebrow: "POST-QUANTUM SYNC",
                        eyebrowHex: "#007AFF",
                        headline: "Everything connected,\neverything private"
                    )
                    .frame(width: slideW)
                    .offset(x: slideW * 6, y: 44)

                    // =========================================================
                    // SLIDE 1 -> SLIDE 2: HERO ECOSYSTEM FAMILY STAGE (Spans Seam 1 at x = 1440!)
                    // True Physical Proportions:
                    // - MacBook Pro 16" Silver: bezelWidth 800 -> 532.8pt tall (x = 500..1300)
                    // - iPad Pro 13" Silver Portrait: bezelWidth 336 -> 438.3pt tall = 82% of MBP! (x = 1244..1580, spans Seam 1 cleanly!)
                    // - iPhone Pro Max Silver Portrait: bezelWidth 180 -> 367.9pt tall = 69% of MBP! (x = 1108..1288)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.ipad13Portrait, bezelWidth: 336) {
                        ScaledNativeScreen(nativeWidth: 840, nativeHeight: 1120) {
                            IPadShowroomSplitPreviewView(media: media)
                        }
                    }
                    .offset(x: 1244, y: 318)

                    OfficialAppleBezel(asset: bezels.mbp16Silver, bezelWidth: 800) {
                        MacDesktopStageView(wallpaper: .warmAmberTeal, hasNotch: true) {
                            Image(nsImage: media.inventoryWindow)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                        }
                    }
                    .offset(x: 500, y: 248)

                    OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 180) {
                        ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                            MobileInventoryPreviewView(
                                chairImg: media.chair,
                                walnutImg: media.walnut,
                                travertineImg: media.travertine,
                                sofaImg: media.sofa,
                                credenzaImg: media.credenza,
                                lampImg: media.lamp
                            )
                        }
                    }
                    .offset(x: 1108, y: 434)

                    PasteColorBandCard(
                        bandHex: "#0D9488",
                        bandTitle: "ITEM · FRN-2041",
                        bandRight: "14 in stock",
                        width: 248
                    ) {
                        HStack(spacing: 11) {
                            Image(nsImage: media.chair)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Oslo Bouclé Chair")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                Text("$17,920.00 Stock")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0D9488"))
                            }
                        }
                    }
                    .offset(x: 454, y: 652)

                    // =========================================================
                    // SLIDE 2 -> SLIDE 3: LIVE FORMULAS + PASTE-STYLE PANORAMIC CARD STREAM (Spans Seam 2 at x = 2880!)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.mbp14SpaceBlack, bezelWidth: 740) {
                        MacDesktopStageView(wallpaper: .indigoSilk, hasNotch: true) {
                            Image(nsImage: media.subscriptionsWindow)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                        }
                    }
                    .offset(x: 1628, y: 242)

                    // Panoramic Paste-style Color-Header Card Shelf flowing from Slide 2 across Seam 2 (x = 2880) into Slide 3!
                    // Card 1 (x = 2328..2584): Maker Backlink Rollup
                    PasteColorBandCard(
                        bandHex: "#4F46E5",
                        bandTitle: "LINKED MAKER",
                        bandRight: "2 SKUs",
                        width: 256
                    ) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Nordic Timber Studio")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F172A"))
                            Text("Aarhus, Denmark · 4–6 Wks")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color(hex: "#64748B"))
                            Divider()
                            HStack {
                                Text("Rollup Sum")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#64748B"))
                                Spacer()
                                Text("$35,020.00")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Color(hex: "#4F46E5"))
                            }
                        }
                    }
                    .offset(x: 2328, y: 318)

                    // Card 2 (x = 2602..2858, cleanly inside Slide 2 right edge): AST Formula Card
                    PasteColorBandCard(
                        bandHex: "#007AFF",
                        bandTitle: "LIVE FORMULA",
                        bandRight: "AST Engine",
                        width: 256
                    ) {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 9) {
                                Image(nsImage: media.eqxLogo)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 34, height: 34)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Monthly Spend")
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(Color(hex: "#0F172A"))
                                    Text("$501.94 / mo")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundStyle(Color(hex: "#007AFF"))
                                }
                            }
                            Text("IF(Cycle == \"Monthly\", Amount, ROUND(Amount / 12, 2))")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color(hex: "#334155"))
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(hex: "#F1F5F9"), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .offset(x: 2602, y: 504)

                    // Seam 2 Panoramic Shelf Bridge (x = 2880): Zero sliced text!
                    SeamBridgeGlassShelf(
                        leftWidth: 252,
                        rightWidth: 262,
                        leftIcon: "function",
                        leftHex: "#007AFF",
                        leftTitle: "22 Field Types & Links",
                        leftSub: "AST Formulas · Rollups",
                        rightIcon: "chart.bar.xaxis",
                        rightHex: "#0284C7",
                        rightTitle: "120Hz Explorer Views",
                        rightSub: "Table · Gallery · Board · Charts"
                    )
                    .offset(x: 2880 - 252, y: 786)

                    // Slide 3 Foreground Highlight Card (cleanly inside Slide 3 overlapping lower-left of MBP!)
                    PasteColorBandCard(
                        bandHex: "#0284C7",
                        bandTitle: "TOP VALUATION SKU",
                        bandRight: "20.2%",
                        width: 246
                    ) {
                        HStack(spacing: 11) {
                            Image(nsImage: media.walnut)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(width: 50, height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Soren Walnut Table")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                Text("$17,100.00 Stock")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0284C7"))
                            }
                        }
                    }
                    .offset(x: 2948, y: 636)

                    // =========================================================
                    // SLIDE 3: EXPLORER & SWIFT CHARTS STAGE (x = 2880..4320) + Seam 3 Bridge
                    // =========================================================

                    // Paste-style Interactive Mode Pill Bar above MacBook Pro
                    HStack(spacing: 6) {
                        ForEach([
                            ("tablecells", "Table", false),
                            ("square.grid.2x2", "Gallery", false),
                            ("rectangle.3.group", "Board", false),
                            ("chart.bar.xaxis", "Swift Charts", true)
                        ], id: \.1) { item in
                            HStack(spacing: 6) {
                                Image(systemName: item.0)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(item.1)
                                    .font(.system(size: 13, weight: item.2 ? .bold : .semibold))
                            }
                            .foregroundStyle(item.2 ? .white : Color(hex: "#475569"))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(item.2 ? Color(hex: "#0284C7") : Color.clear, in: Capsule())
                        }
                    }
                    .padding(5)
                    .background(Color.white.opacity(0.94), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
                    .shadow(color: Color(hex: "#0F172A").opacity(0.08), radius: 14, y: 6)
                    .frame(width: slideW)
                    .offset(x: slideW * 2, y: 172)

                    OfficialAppleBezel(asset: bezels.mbp16Silver, bezelWidth: 820) {
                        MacDesktopStageView(wallpaper: .oceanAzure, hasNotch: true) {
                            ScaledNativeScreen(nativeWidth: 1000, nativeHeight: 626) {
                                MacExplorerChartsScreenView(media: media)
                            }
                        }
                    }
                    .offset(x: 3156, y: 236)

                    // Seam 3 Panoramic Shelf Bridge (x = 4320): Explorer -> Templates & Auto-Fill
                    SeamBridgeGlassShelf(
                        leftWidth: 244,
                        rightWidth: 256,
                        leftIcon: "rectangle.3.group.fill",
                        leftHex: "#0284C7",
                        leftTitle: "Kanban & Gallery",
                        leftSub: "⌘1 · ⌘2 · ⌘3 Switcher",
                        rightIcon: "sparkles",
                        rightHex: "#D97706",
                        rightTitle: "⌘K Catalog Auto-Fill",
                        rightSub: "ISBN · Vinyl · Cinema · CSV"
                    )
                    .offset(x: 4320 - 244, y: 786)

                    // =========================================================
                    // SLIDE 4: TEMPLATES, CSV & FANNED BOOK CARDS (x = 4320..5760, Spans Seam 3 & 4!)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.mbaCitrus, bezelWidth: 740) {
                        MacDesktopStageView(wallpaper: .warmAmberTeal, hasNotch: false) {
                            MacWorkspaceModalComposite(
                                baseWindow: media.libraryWindow,
                                modalSheet: media.newCollectionSheet,
                                modalWidthRatio: 0.48,
                                modalCenterOffsetXRatio: 0.02
                            )
                        }
                    }
                    .offset(x: 4388, y: 248)

                    // Paste Slide 5-inspired Joyful Fanned Catalog Cover Cards with generous horizontal breathing room!
                    ZStack {
                        fannedCatalogCard(
                            img: media.bookGrid,
                            bandHex: "#0284C7",
                            tag: "ISBN · 1981",
                            title: "Grid Systems"
                        )
                        .rotationEffect(.degrees(-11))
                        .offset(x: -116, y: 28)

                        fannedCatalogCard(
                            img: media.bookEveryday,
                            bandHex: "#0D9488",
                            tag: "ISBN · 2013",
                            title: "Everyday Things"
                        )
                        .rotationEffect(.degrees(0))
                        .offset(x: 0, y: -14)

                        fannedCatalogCard(
                            img: media.bookRams,
                            bandHex: "#D97706",
                            tag: "⌘K AUTO-FILL",
                            title: "Dieter Rams"
                        )
                        .rotationEffect(.degrees(11))
                        .offset(x: 116, y: 28)
                    }
                    .offset(x: 5346, y: 382)

                    // Seam 4 Panoramic Shelf Bridge (x = 5760): CSV Import -> Zero-Cloud Vault
                    SeamBridgeGlassShelf(
                        leftWidth: 256,
                        rightWidth: 256,
                        leftIcon: "tablecells.fill",
                        leftHex: "#D97706",
                        leftTitle: "One-Click CSV & TSV",
                        leftSub: "OpenLibrary · Discogs · TMDB",
                        rightIcon: "lock.shield.fill",
                        rightHex: "#4F46E5",
                        rightTitle: "Zero-Cloud SQLite",
                        rightSub: "Touch ID · AES-256-GCM"
                    )
                    .offset(x: 5760 - 256, y: 786)

                    // =========================================================
                    // SLIDE 5: ZERO-CLOUD TOUCH ID VAULT (x = 5760..7200)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.mbp16SpaceBlack, bezelWidth: 820) {
                        MacDesktopStageView(wallpaper: .indigoSilk, hasNotch: true) {
                            MacWorkspaceModalComposite(
                                baseWindow: media.inventoryWindow,
                                modalSheet: media.securitySheet,
                                modalWidthRatio: 0.45,
                                modalCenterOffsetXRatio: 0.02
                            )
                        }
                    }
                    .offset(x: 6110, y: 232)

                    PasteColorBandCard(
                        bandHex: "#4F46E5",
                        bandTitle: "AT-REST ENCRYPTION",
                        bandRight: "AES-256-GCM",
                        width: 268
                    ) {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(spacing: 11) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color(hex: "#4F46E5").opacity(0.12))
                                        .frame(width: 42, height: 42)
                                    Image(systemName: "touchid")
                                        .font(.system(size: 22, weight: .medium))
                                        .foregroundStyle(Color(hex: "#4F46E5"))
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Touch ID Vault")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(Color(hex: "#0F172A"))
                                    Text("FTS5 Index Purged on Lock")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(Color(hex: "#64748B"))
                                }
                            }
                            HStack {
                                Text("Recovery Key")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#64748B"))
                                Spacer()
                                Text("CURIO-8K4M-••••")
                                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color(hex: "#F1F5F9"), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .offset(x: 5832, y: 416)

                    // Seam 5 Panoramic Shelf Bridge (x = 7200): Zero-Cloud Vault -> Shortcuts Automation
                    SeamBridgeGlassShelf(
                        leftWidth: 256,
                        rightWidth: 256,
                        leftIcon: "wifi.slash",
                        leftHex: "#4F46E5",
                        leftTitle: "Offline Mode ON",
                        leftSub: "0 Outbound Packets",
                        rightIcon: "square.stack.3d.up.fill",
                        rightHex: "#7C3AED",
                        rightTitle: "12 Siri Shortcuts",
                        rightSub: "AppIntents · Local API"
                    )
                    .offset(x: 7200 - 256, y: 786)

                    // =========================================================
                    // SLIDE 6 -> SLIDE 7: AUTOMATION & POST-QUANTUM SYNC FINALE (Spans Seam 6 at x = 8640!)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.mbaMidnight, bezelWidth: 760) {
                        MacDesktopStageView(wallpaper: .violetAurora, hasNotch: false) {
                            MacWorkspaceModalComposite(
                                baseWindow: media.subscriptionsWindow,
                                modalSheet: media.shortcutsSheet,
                                modalWidthRatio: 0.46,
                                modalCenterOffsetXRatio: -0.04
                            )
                        }
                    }
                    .offset(x: 7272, y: 244)

                    PasteColorBandCard(
                        bandHex: "#7C3AED",
                        bandTitle: "APPLE SHORTCUTS",
                        bandRight: "12 Actions",
                        width: 318
                    ) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                Text("Add")
                                    .foregroundStyle(Color(hex: "#64748B"))
                                Text("Subscription")
                                    .fontWeight(.bold)
                                    .foregroundStyle(Color(hex: "#7C3AED"))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color(hex: "#7C3AED").opacity(0.12), in: Capsule())
                                Text("to")
                                    .foregroundStyle(Color(hex: "#64748B"))
                                Text("Subscriptions")
                                    .fontWeight(.bold)
                                    .foregroundStyle(Color(hex: "#007AFF"))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color(hex: "#007AFF").opacity(0.12), in: Capsule())
                            }
                            .font(.system(size: 12.5))

                            Divider()

                            HStack(spacing: 8) {
                                Image(systemName: "bolt.horizontal.circle.fill")
                                    .foregroundStyle(Color(hex: "#7C3AED"))
                                Text("AppIntents · curio:// Deep Links")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#334155"))
                            }
                        }
                    }
                    .offset(x: 7984, y: 314)

                    PasteColorBandCard(
                        bandHex: "#0D9488",
                        bandTitle: "SPREADSHEET BRIDGE",
                        bandRight: "Two-Way",
                        width: 318
                    ) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Numbers, Excel & CSV Upsert")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F172A"))
                            Text("Copy TSV tables (⇧⌘C) or paste-and-upsert rows by Short ID (⌥⌘V)")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Color(hex: "#64748B"))
                        }
                    }
                    .offset(x: 7984, y: 502)

                    // Slide 7 Ecosystem Finale (Spans Seam 6 at x = 8640 just like Paste Mac Slide 6!):
                    // True Physical Proportions:
                    // - MacBook Pro 14" Silver: bezelWidth 720 -> 473.2pt tall (x = 8496..9216, seam 8640 crosses left sidebar cleanly!)
                    // - iPhone Pro Rose Titanium Portrait: bezelWidth 176 -> 360.4pt tall = 76% of MBP 14"! (x = 9244..9420)
                    // - iPad Pro 13" Silver Landscape: bezelWidth 544 -> 417.0pt tall = 88% of MBP 14"! (x = 9452..9996)
                    OfficialAppleBezel(asset: bezels.mbp14Silver, bezelWidth: 720) {
                        MacDesktopStageView(wallpaper: .oceanAzure, hasNotch: true) {
                            Image(nsImage: media.inventoryWindow)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                        }
                    }
                    .offset(x: 8496, y: 282)

                    OfficialAppleBezel(asset: bezels.iphoneProRosePortrait, bezelWidth: 176) {
                        ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                            MobileSubscriptionsPreviewView(
                                eqxLogo: media.eqxLogo,
                                qbLogo: media.qbLogo,
                                appleOneLogo: media.appleOneLogo,
                                msNowLogo: media.msNowLogo,
                                hubspotLogo: media.hubspotLogo
                            )
                        }
                    }
                    .offset(x: 9244, y: 398)

                    OfficialAppleBezel(asset: bezels.ipad13Landscape, bezelWidth: 544) {
                        ScaledNativeScreen(nativeWidth: 1080, nativeHeight: 810) {
                            IPadLandscapeShowroomView(media: media)
                        }
                    }
                    .offset(x: 9452, y: 344)

                    // Crisp Optical QR Pairing Card linking MacBook & iPhone on Slide 7
                    PasteColorBandCard(
                        bandHex: "#007AFF",
                        bandTitle: "OPTICAL QR PAIR",
                        bandRight: "ML-KEM-768",
                        width: 196,
                        cornerRadius: 18
                    ) {
                        VStack(spacing: 7) {
                            Image(nsImage: media.qrCode)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 112, height: 112)
                                .padding(6)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.black.opacity(0.07), lineWidth: 1))

                            Text("Zero Cloud Servers")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(Color(hex: "#007AFF"))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .offset(x: 9024, y: 556)
                }
            }
    }

    @ViewBuilder
    private func fannedCatalogCard(img: NSImage, bandHex: String, tag: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tag)
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.5)
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: bandHex))

            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 164, height: 172)
                .clipped()

            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .frame(width: 164, alignment: .leading)
                .background(Color.white)
        }
        .frame(width: 164)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.black.opacity(0.07), lineWidth: 1))
        .shadow(color: Color(hex: "#0F172A").opacity(0.16), radius: 20, y: 10)
    }

    private var panoramicAtmosphere: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [
                    Color(hex: "#F7F8FC"),
                    Color(hex: "#EFF3FA"),
                    Color(hex: "#E8EEF8")
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            ForEach(Array([
                (CGFloat(920), CGFloat(320), "#F59E0B", CGFloat(640)),
                (CGFloat(1440), CGFloat(580), "#0D9488", CGFloat(680)),
                (CGFloat(2280), CGFloat(360), "#4F46E5", CGFloat(660)),
                (CGFloat(2880), CGFloat(520), "#0284C7", CGFloat(640)),
                (CGFloat(3680), CGFloat(420), "#0284C7", CGFloat(700)),
                (CGFloat(4320), CGFloat(540), "#D97706", CGFloat(640)),
                (CGFloat(5160), CGFloat(400), "#F59E0B", CGFloat(680)),
                (CGFloat(6480), CGFloat(420), "#4F46E5", CGFloat(700)),
                (CGFloat(7820), CGFloat(420), "#7C3AED", CGFloat(680)),
                (CGFloat(8640), CGFloat(520), "#007AFF", CGFloat(660)),
                (CGFloat(9480), CGFloat(420), "#0D9488", CGFloat(680))
            ].enumerated()), id: \.offset) { _, orb in
                RadialGradient(
                    colors: [
                        Color(hex: orb.2).opacity(0.10),
                        Color(hex: orb.2).opacity(0.035),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 12,
                    endRadius: orb.3
                )
                .frame(width: orb.3 * 2, height: orb.3 * 2)
                .offset(x: orb.0 - orb.3, y: orb.1 - orb.3)
            }
        }
        .frame(width: totalW, height: canvasH)
        .clipped()
    }

    private var slide1HeroEditorialColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: media.appIcon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
                Text("Curio")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.7)
                    .foregroundStyle(Color(hex: "#0F141C"))
            }
            .padding(.bottom, 28)

            Text("Everything\nYou Track,\nStructured.")
                .font(.system(size: 58, weight: .bold))
                .tracking(-2.0)
                .lineSpacing(1)
                .foregroundStyle(Color(hex: "#0B1017"))
                .fixedSize(horizontal: false, vertical: true)

            Text("Organize inventory, subscriptions,\nbooks, and private vaults in one\nfast local SQLite workspace.")
                .font(.system(size: 18.5, weight: .medium))
                .lineSpacing(3.5)
                .foregroundStyle(Color(hex: "#475569"))
                .padding(.top, 18)

            Spacer()

            // Paste-inspired clean stacked editorial badges at bottom-left
            VStack(alignment: .leading, spacing: 12) {
                PasteTrustBadgeRow(icon: "internaldrive.fill", title: "100% Local SQLite", subtitle: "Offline by default · 0 cloud servers")
                PasteTrustBadgeRow(icon: "qrcode.viewfinder", title: "Post-Quantum QR Sync", subtitle: "Mac, iPhone & iPad continuity")
                PasteTrustBadgeRow(icon: "infinity", title: "Universal Lifetime Pro", subtitle: "Zero subscriptions · Family Sharing")
            }
        }
        .padding(.leading, 68)
        .padding(.top, 60)
        .padding(.bottom, 62)
        .frame(width: 460, height: 900, alignment: .topLeading)
    }
}

// MARK: - Native Screen Previews for Mac Explorer, iPad & iPhone Bezels

private struct MacExplorerChartsScreenView: View {
    let media: MacMarketingMediaBundle

    private struct SKUChartPoint: Identifiable {
        let id = UUID()
        let shortName: String
        let value: Double
        let formatted: String
        let hex: String
        let isSelected: Bool
    }

    private let skuPoints: [SKUChartPoint] = [
        .init(shortName: "Milano Bench", value: 9400, formatted: "$9.4k", hex: "#64748B", isSelected: false),
        .init(shortName: "Aurelia Lamp", value: 12240, formatted: "$12.2k", hex: "#CA8A04", isSelected: false),
        .init(shortName: "Ash Credenza", value: 12400, formatted: "$12.4k", hex: "#4F46E5", isSelected: false),
        .init(shortName: "Travertine", value: 13120, formatted: "$13.1k", hex: "#0284C7", isSelected: false),
        .init(shortName: "Oslo Chair", value: 17920, formatted: "$17.9k", hex: "#0D9488", isSelected: true),
        .init(shortName: "Walnut Table", value: 17100, formatted: "$17.1k", hex: "#D97706", isSelected: false),
        .init(shortName: "Linen Sofa", value: 15800, formatted: "$15.8k", hex: "#0D9488", isSelected: false)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                HStack(spacing: 8) {
                    Circle().fill(Color(hex: "#FF5F57")).frame(width: 11, height: 11)
                    Circle().fill(Color(hex: "#FEBC2E")).frame(width: 11, height: 11)
                    Circle().fill(Color(hex: "#28C840")).frame(width: 11, height: 11)
                    Text("Showroom Inventory — Explorer")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                        .padding(.leading, 8)
                }

                Spacer()

                HStack(spacing: 4) {
                    ForEach(["Table", "Gallery", "Board", "Charts"], id: \.self) { tab in
                        let active = (tab == "Charts")
                        Text(tab)
                            .font(.system(size: 12.5, weight: active ? .bold : .semibold))
                            .foregroundStyle(active ? Color(hex: "#0F172A") : Color(hex: "#64748B"))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 5.5)
                            .background(active ? Color.white : Color.clear, in: Capsule())
                    }
                }
                .padding(3)
                .background(Color(hex: "#0F172A").opacity(0.06), in: Capsule())

                Spacer()

                Text("$88,580 Total")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F766E"))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 5.5)
                    .background(Color(hex: "#0D9488").opacity(0.14), in: Capsule())
            }
            .padding(.horizontal, 22)
            .padding(.top, 16)

            Chart {
                ForEach(skuPoints) { item in
                    AreaMark(
                        x: .value("Piece", item.shortName),
                        y: .value("Stock Value", item.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hex: "#0D9488").opacity(0.18), Color(hex: "#0D9488").opacity(0.01)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("Piece", item.shortName),
                        y: .value("Stock Value", item.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Color(hex: "#0D9488").opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))

                    BarMark(
                        x: .value("Piece", item.shortName),
                        y: .value("Stock Value", item.value),
                        width: .fixed(48)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: item.isSelected
                                ? [Color(hex: "#0D9488"), Color(hex: "#0284C7")]
                                : [Color(hex: item.hex).opacity(0.80), Color(hex: item.hex).opacity(0.45)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .cornerRadius(10)
                    .annotation(position: .top, spacing: 5) {
                        Text(item.formatted)
                            .font(.system(size: 12, weight: item.isSelected ? .bold : .semibold))
                            .foregroundStyle(Color(hex: item.isSelected ? "#0F766E" : "#334155"))
                    }
                }

                RuleMark(y: .value("Average", 14763))
                    .foregroundStyle(Color(hex: "#0F172A").opacity(0.18))
                    .lineStyle(StrokeStyle(lineWidth: 1.1, dash: [5, 5]))
            }
            .chartYScale(domain: 0...22500)
            .frame(height: 270)
            .padding(.horizontal, 26)

            HStack(spacing: 14) {
                ExplorerGlassPhotoTile(img: media.lamp, title: "Aurelia Brass Lamp", sku: "SKU LGT-5012", total: "$12,240")
                ExplorerGlassPhotoTile(img: media.chair, title: "Oslo Bouclé Chair", sku: "SKU FRN-2041 · 14 units", total: "$17,920", highlighted: true)
                ExplorerGlassPhotoTile(img: media.walnut, title: "Soren Walnut Table", sku: "SKU FRN-1088 · 6 units", total: "$17,100")
                ExplorerGlassPhotoTile(img: media.sofa, title: "Kanso Linen Sofa", sku: "SKU FRN-4015 · 4 units", total: "$15,800")
            }
            .padding(.horizontal, 22)

            Spacer(minLength: 0)
        }
        .frame(width: 1000, height: 626)
        .background(Color(hex: "#F6F8FC"))
    }
}

private struct ExplorerGlassPhotoTile: View {
    let img: NSImage
    let title: String
    let sku: String
    let total: String
    var highlighted: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(height: 142)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            Text(title)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .lineLimit(1)

            HStack {
                Text(sku)
                    .font(.system(size: 11))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .lineLimit(1)
                Spacer()
                Text(total)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hex: "#0D9488"))
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    highlighted ? Color(hex: "#0D9488").opacity(0.55) : Color.black.opacity(0.06),
                    lineWidth: highlighted ? 1.6 : 0.8
                )
        )
    }
}

/// Native 430 x 932 pt iPhone Pro Max screen (NO fake Dynamic Island — official bezel PNG renders the real hardware island!)
private struct MobileSubscriptionsPreviewView: View {
    let eqxLogo: NSImage
    let qbLogo: NSImage
    let appleOneLogo: NSImage
    let msNowLogo: NSImage
    let hubspotLogo: NSImage

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(hex: "#F3F5FA")

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("9:41")
                        .font(.system(size: 15.5, weight: .semibold))
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "cellularbars")
                        Image(systemName: "wifi")
                        Image(systemName: "battery.100percent")
                    }
                    .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Color(hex: "#0F172A"))
                .padding(.horizontal, 30)
                .padding(.top, 18)
                .frame(height: 54)

                HStack {
                    Text("Subscriptions")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                    Spacer()
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(hex: "#007AFF"))
                        .frame(width: 34, height: 34)
                        .background(Color.white, in: Circle())
                }
                .padding(.horizontal, 20)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Monthly Spend")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(hex: "#64748B"))
                        Text("$501.94")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Color(hex: "#0F172A"))
                    }
                    Spacer()
                    Text("Annual · $6,023")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Color(hex: "#15803D"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(hex: "#DCFCE7"), in: Capsule())
                }
                .padding(16)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 20)

                VStack(spacing: 10) {
                    miniSubRow(eqxLogo, "Equinox", "All-Access Club", "$310.00")
                    miniSubRow(qbLogo, "QuickBooks Online", "Plus Accounting", "$99.00")
                    miniSubRow(hubspotLogo, "HubSpot", "Starter CRM Suite", "$45.00")
                    miniSubRow(appleOneLogo, "Apple One", "Premier Family", "$37.95")
                    miniSubRow(msNowLogo, "MS NOW", "Annual ($119.88/yr)", "$9.99")
                }
                .padding(.horizontal, 20)

                Spacer()
            }

            HStack(spacing: 28) {
                Image(systemName: "square.stack.3d.up.fill").foregroundStyle(Color(hex: "#007AFF"))
                Image(systemName: "pin.fill").foregroundStyle(Color(hex: "#94A3B8"))
                Image(systemName: "qrcode.viewfinder").foregroundStyle(Color(hex: "#94A3B8"))
                Image(systemName: "gearshape.fill").foregroundStyle(Color(hex: "#94A3B8"))
            }
            .font(.system(size: 16, weight: .semibold))
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.94), in: Capsule())
            .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
            .padding(.bottom, 26)
        }
        .frame(width: 430, height: 932)
    }

    @ViewBuilder
    private func miniSubRow(_ img: NSImage, _ name: String, _ plan: String, _ cost: String) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .lineLimit(1)
                Text(plan)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(cost)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Native 430 x 932 pt iPhone Pro Max Inventory screen (NO duplicate Dynamic Island!)
private struct MobileInventoryPreviewView: View {
    let chairImg: NSImage
    let walnutImg: NSImage
    let travertineImg: NSImage
    let sofaImg: NSImage
    let credenzaImg: NSImage
    let lampImg: NSImage

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(hex: "#F3F5FA")

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("9:41")
                        .font(.system(size: 15.5, weight: .semibold))
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "cellularbars")
                        Image(systemName: "wifi")
                        Image(systemName: "battery.100percent")
                    }
                    .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Color(hex: "#0F172A"))
                .padding(.horizontal, 30)
                .padding(.top, 18)
                .frame(height: 54)

                Text("Showroom Inventory")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .padding(.horizontal, 20)

                HStack {
                    Text("Inventory Value")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(hex: "#64748B"))
                    Spacer()
                    Text("$88,580.00")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color(hex: "#0D9488"))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 20)

                VStack(spacing: 10) {
                    invRow(chairImg, "Oslo Bouclé Chair", "FRN-2041 · 14 units", "$1,280")
                    invRow(walnutImg, "Soren Walnut Table", "FRN-1088 · 6 units", "$2,850")
                    invRow(travertineImg, "Verona Travertine", "FRN-3102 · 8 units", "$1,640")
                    invRow(sofaImg, "Kanso Linen Sofa", "FRN-4015 · 4 units", "$3,950")
                    invRow(credenzaImg, "Arden Ash Credenza", "FRN-2190 · 5 units", "$2,480")
                    invRow(lampImg, "Aurelia Brass Lamp", "LGT-5012 · 18 units", "$680")
                }
                .padding(.horizontal, 20)

                Spacer()
            }

            HStack(spacing: 28) {
                Image(systemName: "square.stack.3d.up.fill").foregroundStyle(Color(hex: "#0D9488"))
                Image(systemName: "pin.fill").foregroundStyle(Color(hex: "#94A3B8"))
                Image(systemName: "qrcode.viewfinder").foregroundStyle(Color(hex: "#94A3B8"))
                Image(systemName: "gearshape.fill").foregroundStyle(Color(hex: "#94A3B8"))
            }
            .font(.system(size: 16, weight: .semibold))
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.94), in: Capsule())
            .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
            .padding(.bottom, 26)
        }
        .frame(width: 430, height: 932)
    }

    @ViewBuilder
    private func invRow(_ img: NSImage, _ title: String, _ sub: String, _ price: String) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .lineLimit(1)
                Text(sub)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(price)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .fixedSize()
        }
        .padding(11)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Native 840 x 1120 pt (3:4) iPad Pro 13" Portrait Split View (Seam 1 bridges cleanly between Sidebar and Main List!)
private struct IPadShowroomSplitPreviewView: View {
    let media: MacMarketingMediaBundle

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("9:41 AM")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "wifi")
                    Image(systemName: "battery.100percent")
                }
                .font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(Color(hex: "#0F172A"))
            .padding(.horizontal, 24)
            .frame(height: 36)
            .background(Color.white)

            HStack(spacing: 0) {
                // Sidebar (width 260pt — in Slide 1/2 bridge, x = 1440 falls right near this divider!)
                VStack(alignment: .leading, spacing: 14) {
                    Text("Curio")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                        .padding(.top, 16)

                    ForEach([
                        ("Showroom Inventory", "#0D9488", true),
                        ("Makers & Suppliers", "#4F46E5", false),
                        ("Subscriptions", "#007AFF", false),
                        ("Design Library", "#D97706", false),
                        ("Private Vault", "#64748B", false)
                    ], id: \.0) { col in
                        HStack(spacing: 9) {
                            Circle()
                                .fill(col.2 ? .white : Color(hex: col.1))
                                .frame(width: 8, height: 8)
                            Text(col.0)
                                .font(.system(size: 14, weight: col.2 ? .bold : .medium))
                                .foregroundStyle(col.2 ? .white : Color(hex: "#1E293B"))
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(col.2 ? Color(hex: "#0D9488") : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .frame(width: 260)
                .background(Color(hex: "#F8FAFC"))

                Rectangle().fill(Color(hex: "#E2E8F0")).frame(width: 1)

                // Gallery Grid (width 579pt)
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Showroom Inventory")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Color(hex: "#0F172A"))
                        Spacer()
                        Text("$88,580")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color(hex: "#0D9488"))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color(hex: "#CCFBF1"), in: Capsule())
                    }
                    .padding(.top, 16)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        padTile(media.chair, "Oslo Bouclé Chair", "FRN-2041 · $1,280")
                        padTile(media.walnut, "Soren Walnut Table", "FRN-1088 · $2,850")
                        padTile(media.travertine, "Verona Travertine", "FRN-3102 · $1,640")
                        padTile(media.sofa, "Kanso Linen Sofa", "FRN-4015 · $3,950")
                        padTile(media.credenza, "Arden Ash Credenza", "FRN-2190 · $2,480")
                        padTile(media.lamp, "Aurelia Brass Lamp", "LGT-5012 · $680")
                    }
                    Spacer()
                }
                .padding(.horizontal, 22)
                .frame(width: 579)
                .background(Color(hex: "#F3F5FA"))
            }
        }
        .frame(width: 840, height: 1120)
    }

    @ViewBuilder
    private func padTile(_ img: NSImage, _ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(height: 184)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .lineLimit(1)
            Text(sub)
                .font(.system(size: 12.5))
                .foregroundStyle(Color(hex: "#64748B"))
                .lineLimit(1)
        }
        .padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Native 1080 x 810 pt (4:3) iPad Pro 13" Landscape Split View for Slide 7 Sync Finale
private struct IPadLandscapeShowroomView: View {
    let media: MacMarketingMediaBundle

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("9:41 AM")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "wifi")
                    Image(systemName: "battery.100percent")
                }
                .font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(Color(hex: "#0F172A"))
            .padding(.horizontal, 24)
            .frame(height: 34)
            .background(Color.white)

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Curio")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                        .padding(.top, 16)

                    ForEach([
                        ("Showroom Inventory", "#0D9488", true),
                        ("Makers & Suppliers", "#4F46E5", false),
                        ("Subscriptions", "#007AFF", false),
                        ("Design Library", "#D97706", false),
                        ("Private Vault", "#64748B", false)
                    ], id: \.0) { col in
                        HStack(spacing: 9) {
                            Circle()
                                .fill(col.2 ? .white : Color(hex: col.1))
                                .frame(width: 8, height: 8)
                            Text(col.0)
                                .font(.system(size: 14, weight: col.2 ? .bold : .medium))
                                .foregroundStyle(col.2 ? .white : Color(hex: "#1E293B"))
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(col.2 ? Color(hex: "#0D9488") : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .frame(width: 248)
                .background(Color(hex: "#F8FAFC"))

                Rectangle().fill(Color(hex: "#E2E8F0")).frame(width: 1)

                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Showroom Inventory")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Color(hex: "#0F172A"))
                        Spacer()
                        HStack(spacing: 6) {
                            Circle().fill(Color(hex: "#34C759")).frame(width: 8, height: 8)
                            Text("Synced via Post-Quantum QR  ·  $88,580")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F766E"))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color(hex: "#CCFBF1"), in: Capsule())
                    }
                    .padding(.top, 16)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        landTile(media.chair, "Oslo Bouclé Chair", "$1,280 · 14 units")
                        landTile(media.walnut, "Soren Walnut Table", "$2,850 · 6 units")
                        landTile(media.travertine, "Verona Travertine", "$1,640 · 8 units")
                        landTile(media.sofa, "Kanso Linen Sofa", "$3,950 · 4 units")
                        landTile(media.credenza, "Arden Ash Credenza", "$2,480 · 5 units")
                        landTile(media.lamp, "Aurelia Brass Lamp", "$680 · 18 units")
                    }
                    Spacer()
                }
                .padding(.horizontal, 22)
                .frame(width: 831)
                .background(Color(hex: "#F3F5FA"))
            }
        }
        .frame(width: 1080, height: 810)
    }

    @ViewBuilder
    private func landTile(_ img: NSImage, _ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(height: 196)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .lineLimit(1)
            Text(sub)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color(hex: "#0D9488"))
                .lineLimit(1)
        }
        .padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
