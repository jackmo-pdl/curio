import CryptoKit
import CurioCore
import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Curio

@Suite("CurioiOS MobileWorkspaceStore, Vault Lock, Deep Links & Spool Suite", .serialized)
@MainActor
struct CurioiOSAppTests {

    @Test("MobileWorkspaceStore creates collections, updates documents incrementally, and redacts locked vaults")
    func mobileWorkspaceCRUDAndVaultRedaction() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let secrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: secrets, testingOverrideUnlocked: true)
        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: secrets, proStore: proStore)
        defer { store.coreStore.close() }

        let col = try store.coreStore.createBlankCollection(
            name: "Private Travel Vault",
            isLocked: true,
            scheduleSync: false
        )
        let titleField = try #require(store.fields(for: col.id).first(where: { $0.isPrimaryTitle }))
        let doc = try #require(
            try store.coreStore.createDocument(
                in: col.id,
                initialValues: [titleField.id: .text("Kyoto Passport Copy")],
                scheduleSync: false
            )
        )
        #expect(store.documentsByID[doc.id]?.values[titleField.id] == .text("Kyoto Passport Copy"))

        store.lockCollectionSession(col.id)
        #expect(!store.coreStore.isCollectionUnlocked(col))
        #expect(store.documentsByID[doc.id]?.values.isEmpty == true)
    }

    @Test("MobileWorkspaceStore routes curio:// search deep links and enforces Free Tier 100-item cap")
    func mobileDeepLinkRoutingAndFreeTierCap() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-cap-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let prevExternal = CurioPrivacyPolicy.shared.allowExternalURLScheme
        defer { CurioPrivacyPolicy.shared.allowExternalURLScheme = prevExternal }
        CurioPrivacyPolicy.shared.allowExternalURLScheme = true

        let secrets = InMemorySecretStore()
        let freeProStore = CurioProStore(channel: .appStore, secretStore: secrets, testingOverrideUnlocked: false)
        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: secrets, proStore: freeProStore)
        defer { store.coreStore.close() }

        var csvRows = ["Title,Price"]
        for i in 1...108 {
            csvRows.append("Item \(i),\(i).50")
        }
        let imported = try store.coreStore.importCSVDataAsCollection(
            Data(csvRows.joined(separator: "\n").utf8),
            suggestedName: "Gear List",
            freeTierCapPerCollection: CurioProStore.freeDocumentCapPerCollection,
            scheduleSync: false
        )
        #expect(imported.didCapRows)
        #expect(store.documents(in: imported.collection.id).count == 100)

        let searchURL = try #require(URL(string: "curio://search?q=Item%2042"))
        store.handleIncomingURL(searchURL)
        #expect(store.pendingGlobalSearchQuery == "Item 42")
        #expect(store.isGlobalSearchPresented)
    }

    @Test("WidgetConfigurationIntent convenience initializers bind @Parameter wrappers cleanly without WidgetKit assertion traps")
    func widgetConfigurationIntentsInitializeCleanly() {
        let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
        let firstCol = sample.unlockedCollections.first.map(CurioWidgetCollectionEntity.init(summary:))

        let selectIntent = SelectWidgetCollectionIntent(collection: firstCol)
        #expect(selectIntent.collection?.id == firstCol?.id)

        let galleryIntent = CurioGalleryWidgetConfigurationIntent(collection: firstCol, layoutStyle: .coverShelf)
        #expect(galleryIntent.layoutStyle == .coverShelf)

        let statsIntent = CurioStatsWidgetConfigurationIntent(collection: firstCol, smallFocus: .rediscoverPrompt)
        #expect(statsIntent.smallFocus == .rediscoverPrompt)

        let binderIntent = CurioBinderWidgetConfigurationIntent(target: nil, showWebClips: true, topBarColor: .blue)
        #expect(binderIntent.showWebClips == true)
        #expect(binderIntent.topBarColor == .blue)
    }

    @Test("iPad compact multitasking size-class transitions reconcile Pinned & Search tabs, parent deletion promotes sub-collections, and vault lock pops locked routes")
    func ipadCompactMultitaskingSubcollectionPromotionAndLockNavigation() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-multitask-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.coreStore.close() }

        // 1. Regular -> Compact iPad multitasking transitions
        store.updateHorizontalSizeClass(isCompact: false)
        store.vaultSessionOpenPinned()
        #expect(store.selectedTab == 1)

        // Resize iPad window into compact Split View / Slide Over -> tab 1 must migrate to tab 0 + .allPinned
        store.updateHorizontalSizeClass(isCompact: true)
        #expect(store.selectedTab == 0)
        #expect(store.collectionsNavPath.last == .allPinned)

        // Expand back to regular iPad width -> migrates back to tab 1 cleanly
        store.updateHorizontalSizeClass(isCompact: false)
        #expect(store.selectedTab == 1)

        // 2. Deleting parent collection promotes child sub-collection to rootCollections immediately
        let parent = try store.coreStore.createBlankCollection(name: "Media Hub", isLocked: false, scheduleSync: false)
        var child = try store.coreStore.createBlankCollection(name: "Audiophile Vinyl", isLocked: false, scheduleSync: false)
        child.parentID = parent.id
        try store.coreStore.updateCollection(child, scheduleSync: false)
        #expect(!store.rootCollections.contains(where: { $0.id == child.id }))

        try store.coreStore.deleteCollection(parent.id, scheduleSync: false)
        #expect(store.rootCollections.contains(where: { $0.id == child.id }))

        // 3. Vault lock scrubs locked collection/document from collectionsNavPath and selectedDocumentID
        let vault = try store.coreStore.createBlankCollection(name: "Private Passport Vault", isLocked: true, scheduleSync: false)
        let titleF = try #require(store.fields(for: vault.id).first(where: { $0.isPrimaryTitle }))
        let secretDoc = try #require(
            try store.coreStore.createDocument(in: vault.id, initialValues: [titleF.id: .text("Passport")], scheduleSync: false)
        )
        store.selectedDocumentID = secretDoc.id
        store.collectionsNavPath = [.collection(vault.id), .document(secretDoc.id)]

        store.lockAllProtectedCollections()
        #expect(store.selectedDocumentID == nil)
        #expect(store.collectionsNavPath.isEmpty)
    }

    @Test("MobileWorkspaceStore drives the real-app 8-step Sneaker Collection tutorial and exposes Help settings category")
    func mobileOnboardingTutorialAndHelpSettings() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-onboarding-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let prevOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        defer { CurioPrivacyPolicy.shared.isOfflineModeEnabled = prevOffline }
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true

        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.coreStore.close() }
        store.updateHorizontalSizeClass(isCompact: true)

        #expect(!store.isDefaultAppStorageRoot)
        store.presentInitialOnboardingTutorialIfNeeded()
        #expect(!store.isOnboardingTutorialActive)

        // Step 1: Create Sneaker Collection
        store.openOnboardingTutorial()
        #expect(store.isOnboardingTutorialActive)
        #expect(store.tourCoordinator.activeStep == .makeCollection)
        let sneakerCol = try #require(
            store.createTutorialSneakerCollectionFromSheet(
                name: SneakerTutorialSpec.defaultCollectionName,
                iconName: SneakerTutorialSpec.defaultIconName,
                accentHex: SneakerTutorialSpec.defaultAccentHex,
                parentID: nil
            )
        )
        #expect(store.tourCoordinator.activeStep == .configureFieldsAndSummary)

        // Step 2: Add Condition, Photo, and Total Value summary -> auto-seeds 2 filled sneakers ($630)
        let condField = try #require(
            store.coreStore.makeTutorialPrefilledFieldDraft(kind: .select, in: sneakerCol.id, activeStep: .configureFieldsAndSummary)
        )
        store.saveField(condField)
        let photoField = try #require(
            store.coreStore.makeTutorialPrefilledFieldDraft(kind: .image, in: sneakerCol.id, activeStep: .configureFieldsAndSummary)
        )
        store.saveField(photoField)
        let costField = try #require(store.fields(for: sneakerCol.id).first(where: { $0.kind == .currency }))
        var updatedCol = try #require(store.collections.first(where: { $0.id == sneakerCol.id }))
        updatedCol.summaryEntries = [CollectionSummaryEntry(title: "Total Value", fieldID: costField.id, function: .sum)]
        updatedCol.showSummaryRibbon = true
        store.updateCollection(updatedCol)
        #expect(store.tourCoordinator.activeStep == .addThirdDocument)
        #expect(store.documents(in: sneakerCol.id).count == 2)

        // Step 3: Save 3rd sneaker with $300 cost -> advances to Step 4 (Cycle Views)
        var thirdDraft = try #require(store.makeTutorialNewDocumentDraftIfApplicable(in: sneakerCol.id))
        thirdDraft.values[costField.id] = .currency(Decimal(300))
        #expect(store.saveDocument(thirdDraft, isNew: true))
        #expect(store.tourCoordinator.activeStep == .cycleViews)
        #expect(store.documents(in: sneakerCol.id).count == 3)

        // Step 4 -> Step 5 -> Step 6 -> Step 7 -> Step 8
        store.setInlineMode(.table, for: sneakerCol.id)
        #expect(store.tourCoordinator.canManuallyAdvance)
        store.notifyTutorialChartsSheetVisibilityChanged(isOpen: true)
        store.notifyTutorialChartsSheetVisibilityChanged(isOpen: false)
        #expect(store.tourCoordinator.activeStep == .addLinkedNote)

        let focusDoc = try #require(store.resolvedTutorialFocusDocument(in: sneakerCol.id))
        store.createAndOpenLinkedNote(for: focusDoc, isSplitView: false)
        #expect(store.tourCoordinator.canManuallyAdvance)
        store.notifyTutorialNavigatedToDocument(focusDoc.id)
        #expect(store.tourCoordinator.activeStep == .addBarcodeField)

        let barcodeField = try #require(
            store.coreStore.makeTutorialPrefilledFieldDraft(kind: .barcode, in: sneakerCol.id, activeStep: .addBarcodeField)
        )
        store.saveField(barcodeField)
        #expect(store.tourCoordinator.activeStep == .generateBarcode)

        store.openBarcodeGeneratorForDocumentField(doc: focusDoc, field: barcodeField)
        store.barcodeStudioRequest?.onApplyPayload?(SneakerTutorialSpec.thirdSneakerBarcodeSKU, .code128)
        #expect(store.tourCoordinator.canManuallyAdvance)

        // Finish returns cleanly to Sneaker Collection
        store.finishOnboardingTutorial()
        #expect(!store.isOnboardingTutorialActive)
        #expect(store.selectedTab == 0)
        #expect(store.selectedCollectionID == sneakerCol.id)

        #expect(PadSettingsCategory.allCases.contains(.quickGuide))
        #expect(PadSettingsCategory.allCases.contains(.help))
        #expect(PadSettingsCategory.help.title == "Help")
    }

    @Test("Overflowing gallery card titles, subtitles, and scroll fades synchronize SwiftUI mask layers to native Retina scale")
    func galleryCardOverflowTextRetinaSharpness() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-sharpness-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.coreStore.close() }

        let qn = try store.coreStore.ensureQuickNotesInitialized(scheduleSync: false)
        let fields = store.fields(for: qn.id)
        let titleField = try #require(fields.first(where: { $0.isPrimaryTitle }))
        let bodyField = try #require(fields.first(where: { $0.kind == .multilineText }))

        let longDoc = try #require(
            try store.coreStore.createDocument(
                in: qn.id,
                initialValues: [
                    titleField.id: .text("Account: COMENITYBANK/MAURICES"),
                    bodyField.id: .text("Account: COMENITYBANK/MAURICES STATEMENT")
                ],
                scheduleSync: false
            )
        )
        let shortDoc = try #require(
            try store.coreStore.createDocument(
                in: qn.id,
                initialValues: [
                    titleField.id: .text("NYC Pizza"),
                    bodyField.id: .text("Notes")
                ],
                scheduleSync: false
            )
        )

        let testView = VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Button {} label: {
                    MobileUniformGalleryCardView(
                        store: store,
                        document: longDoc,
                        collection: qn,
                        fields: fields,
                        cardStyle: .framed
                    )
                }
                .buttonStyle(CurioMobileInteractiveCardButtonStyle())

                Button {} label: {
                    MobileUniformGalleryCardView(
                        store: store,
                        document: shortDoc,
                        collection: qn,
                        fields: fields,
                        cardStyle: .framed
                    )
                }
                .buttonStyle(CurioMobileInteractiveCardButtonStyle())
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(0..<12, id: \.self) { idx in
                        Text("Filter Chip \(idx)")
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                    }
                }
            }
            .curioSmoothScrollFade(axes: .horizontal, fadeLength: 20)
        }
        .padding(14)
        .frame(width: 393, height: 340)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 340))
        let host = UIHostingController(rootView: testView)
        host.loadViewIfNeeded()
        host.view.frame = window.bounds
        window.addSubview(host.view)
        window.isHidden = false
        defer {
            host.view.removeFromSuperview()
            window.isHidden = true
        }

        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))

        let expectedMinScale: CGFloat = 2.0
        var maskedLayerCount = 0

        func verifyMaskScales(in layer: CALayer) {
            if let mask = layer.mask {
                maskedLayerCount += 1
                #expect(layer.contentsScale >= expectedMinScale)
                if layer.shouldRasterize {
                    #expect(layer.rasterizationScale >= expectedMinScale)
                }

                func checkMaskSubtree(_ m: CALayer) {
                    #expect(m.contentsScale >= expectedMinScale)
                    if m.shouldRasterize {
                        #expect(m.rasterizationScale >= expectedMinScale)
                    }
                    for sub in m.sublayers ?? [] {
                        checkMaskSubtree(sub)
                    }
                }
                checkMaskSubtree(mask)
            }
            for sub in layer.sublayers ?? [] {
                verifyMaskScales(in: sub)
            }
        }

        verifyMaskScales(in: host.view.layer)
        #expect(maskedLayerCount >= 3)
    }
}
