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

        let rediscoverIntent = CurioSelectRediscoverWidgetIntent(collection: firstCol)
        #expect(rediscoverIntent.collection?.id == firstCol?.id)
        #expect(firstCol?.iconName.hasSuffix(".fill") == false)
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

    @Test("MobileWorkspaceStore opens pre-populated interest demo collection immediately without empty-spreadsheet setup and cleans up on handoff")
    func mobilePersonalizedInterestOnboardingWalkthrough() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-interest-tour-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let prevInterest = CurioOnboardingState.selectedInterest()
        let prevCompleted = CurioOnboardingState.hasCompletedTutorial()
        defer {
            CurioOnboardingState.saveSelectedInterest(prevInterest)
            if prevCompleted {
                CurioOnboardingState.markTutorialCompleted()
            } else {
                CurioOnboardingState.resetTutorialCompletion()
            }
        }

        let store = try MobileWorkspaceStore(
            storageRootURL: rootURL,
            secretStore: InMemorySecretStore()
        )
        defer { store.coreStore.close() }
        store.updateHorizontalSizeClass(isCompact: true)

        store.tourCoordinator.presentWelcome()
        store.tourCoordinator.selectInterest(.placeSaving)
        store.startInteractiveTourFromWelcome()

        #expect(store.isOnboardingTutorialActive)
        #expect(store.tourCoordinator.tourMode == .prepopulatedInterestDemo)
        #expect(store.tourCoordinator.displayTotalSteps == 5)
        #expect(store.tourCoordinator.activeStep == .cycleViews)

        let demoColID = try #require(store.selectedCollectionID)
        let demoCol = try #require(store.collections.first(where: { $0.id == demoColID }))
        #expect(demoCol.name == "Saved Places & Cafes")
        #expect(store.documents(in: demoColID).count == 3)
        #expect(store.collectionsNavPath == [.collection(demoColID)])

        store.setInlineMode(.table, for: demoColID)
        #expect(store.tourCoordinator.canManuallyAdvance)
        store.advanceOrFinishOnboardingTutorialFromCard()
        #expect(store.tourCoordinator.activeStep == .addThirdDocument)

        var draft = try #require(store.makeTutorialNewDocumentDraftIfApplicable(in: demoColID))
        let costField = try #require(store.fields(for: demoColID).first(where: { $0.kind == .currency }))
        draft.values[costField.id] = .currency(Decimal(25))
        #expect(store.saveDocument(draft, isNew: true))
        #expect(store.documents(in: demoColID).count == 4)
        #expect(store.tourCoordinator.summaryPulseRevision == 1)
        #expect(store.tourCoordinator.activeStep == .viewCharts)

        store.notifyTutorialChartsSheetVisibilityChanged(isOpen: true)
        store.notifyTutorialChartsSheetVisibilityChanged(isOpen: false)
        #expect(store.tourCoordinator.activeStep == .addLinkedNote)

        let focusDoc = try #require(store.resolvedTutorialFocusDocument(in: demoColID))
        store.createAndOpenLinkedNote(for: focusDoc, isSplitView: false)
        store.notifyTutorialNavigatedToDocument(focusDoc.id)
        #expect(store.tourCoordinator.activeStep == .generateBarcode)

        let barcodeField = try #require(store.fields(for: demoColID).first(where: { $0.kind == .barcode }))
        store.openBarcodeGeneratorForDocumentField(doc: focusDoc, field: barcodeField)
        store.barcodeStudioRequest?.onApplyPayload?("PLC-SONO-025", .qr)
        #expect(store.tourCoordinator.canManuallyAdvance)

        store.advanceOrFinishOnboardingTutorialFromCard()
        #expect(!store.isOnboardingTutorialActive)
        #expect(store.tourCoordinator.isCompletionHandoffPresented)

        store.removeDemoCollectionFromOnboardingHandoff()
        #expect(!store.tourCoordinator.isCompletionHandoffPresented)
        #expect(!store.collections.contains(where: { $0.id == demoColID }))
        #expect(CurioCollectionLayoutsTip.isPostOnboardingReady)

        // Verify HIG Welcome Sheet -> Skip vs Open Getting Started & sample cleanup
        store.replayOnboardingFromHelp()
        #expect(store.isOnboardingWelcomePresented)
        #expect(!CurioCollectionLayoutsTip.isPostOnboardingReady)

        store.skipWelcomeOnboarding()
        #expect(!store.isOnboardingWelcomePresented)
        #expect(CurioHomeGettingStartedTip.isEligible)
        #expect(CurioCollectionLayoutsTip.isPostOnboardingReady)

        store.selectedTab = 3
        store.openGettingStartedGuide()
        #expect(store.selectedTab == 0)
        #expect(!CurioHomeGettingStartedTip.isEligible)
        #expect(store.collectionsNavPath == [.collection(CurioTutorialGuideSpec.guidesCollectionID)])

        store.tourCoordinator.selectInterest(.businessInventory)
        store.completeWelcomeOnboardingWithInterestDemo()
        #expect(!store.isOnboardingWelcomePresented)
        #expect(!store.isOnboardingTutorialActive)
        let invDemoID = try #require(store.selectedCollectionID)
        #expect(store.collections.first(where: { $0.id == invDemoID })?.name == "Studio Gear & Inventory")
        store.removeActiveOnboardingSampleCollection()
        #expect(!store.collections.contains(where: { $0.id == invDemoID }))

        // Verify unlimited pinning (> 6 items) and Recent Items horizontal shelf query
        let unlockedCandidates = store.recentDocuments(limit: 12)
        #expect(!unlockedCandidates.isEmpty)
        for doc in unlockedCandidates where !doc.isFavorite {
            store.toggleFavorite(doc.id)
        }
        #expect(store.pinnedDocuments.count >= min(7, unlockedCandidates.count))
        for doc in unlockedCandidates {
            #expect(store.documentsByID[doc.id]?.isFavorite == true)
        }
    }

    @Test("CurioWelcomeOnboardingView renders cleanly across 375pt small iPhone and 440pt Pro Max viewports in Light, Dark, and Accessibility Dynamic Type")
    func welcomeOnboardingMultiSizeLightDarkAndDynamicTypeLayout() throws {
        let specs: [(size: CGSize, scheme: ColorScheme, dynamicType: DynamicTypeSize)] = [
            (CGSize(width: 375, height: 667), .light, .large),
            (CGSize(width: 375, height: 667), .dark, .accessibility2),
            (CGSize(width: 440, height: 956), .light, .large),
            (CGSize(width: 440, height: 956), .dark, .xxxLarge)
        ]

        #expect(CurioWelcomeHighlightSpec.highlights.count == 3)
        for config in specs {
            let window = UIWindow(frame: CGRect(origin: .zero, size: config.size))
            let host = UIHostingController(
                rootView: CurioWelcomeOnboardingView(
                    onGetStarted: {},
                    onSkip: {}
                )
                .environment(\.colorScheme, config.scheme)
                .environment(\.dynamicTypeSize, config.dynamicType)
            )
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            #expect(host.view.bounds.width == config.size.width)
            #expect(host.view.bounds.height == config.size.height)
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    @Test("iOS Getting Started Guide, Native TipKit TipViews in live UIWindow, linked QR deep-link resolution, and Settings Tip reset")
    func mobileGettingStartedGuideAndNativeTipKitLiveWindow() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-hig-onboarding-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try MobileWorkspaceStore(
            storageRootURL: rootURL,
            secretStore: InMemorySecretStore()
        )
        defer { store.coreStore.close() }
        store.updateHorizontalSizeClass(isCompact: true)

        // 1. Skipping Welcome enables the quiet Getting Started TipView on Home without seeding unwanted collections
        store.replayOnboardingFromHelp()
        store.skipWelcomeOnboarding()
        #expect(!store.isOnboardingWelcomePresented)
        #expect(CurioHomeGettingStartedTip.isEligible)
        #expect(CurioCollectionLayoutsTip.isPostOnboardingReady)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        let host = UIHostingController(
            rootView: CurioiOSRootView(store: store)
                .environment(\.horizontalSizeClass, .compact)
        )
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        try await Task.sleep(for: .milliseconds(250))

        // 2. Opening Getting Started pushes the single "Getting Started" collection (5 items, 1 pinned Start Here)
        store.openGettingStartedGuide()
        try await Task.sleep(for: .milliseconds(250))
        #expect(!CurioHomeGettingStartedTip.isEligible)
        #expect(store.collectionsNavPath == [.collection(CurioTutorialGuideSpec.guidesCollectionID)])

        let guidesCol = try #require(store.collections.first(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID }))
        #expect(guidesCol.name == "Getting Started")
        #expect(store.documents(in: guidesCol.id).count == 5)
        let guidePinnedIDs = Set(store.pinnedDocuments.filter { $0.collectionID == guidesCol.id }.map(\.id))
        #expect(guidePinnedIDs == Set(CurioTutorialGuideSpec.pinnedDocumentIDs))
        #expect(guidePinnedIDs.count == 1)

        // 3. Linked Quick Note + QR deep-link example resolves cleanly to the Note
        let linkedNote = try #require(store.documentsByID[CurioTutorialGuideSpec.welcomeLinkedNoteID])
        let barcodeDoc = try #require(store.documentsByID[CurioTutorialGuideSpec.barcodesDocID])
        let bField = try #require(store.fields(for: barcodeDoc.collectionID).first(where: { $0.kind == .barcode }))
        let qrPayload = try #require(barcodeDoc.values[bField.id]?.stringValue)
        #expect(store.coreStore.resolveBarcodeOrDeepLinkMatchingDocuments(qrPayload).first?.id == linkedNote.id)
        #expect(store.coreStore.loadSavedBarcodes().contains(where: { $0.id == CurioTutorialGuideSpec.sampleQRBarcodeItemID }))

        // 4. Organic feature discovery & Settings -> Help Reset Contextual Tips
        CurioTipKitCoordinator.markViewSwitcherUsed()
        #expect(CurioBarcodeQuickScanTip.hasInteractedWithCollection)
        store.resetContextualTipsFromSettings()
        #expect(!CurioBarcodeQuickScanTip.hasInteractedWithCollection)

        // 5. Distinct semantic Home & built-in container icon accents + 5-step Native TipKit Guided Tour in live UIWindow
        let canonicalPalette = Set(CurioCollectionIcons.swatches.map { $0.hex.uppercased() })
        let distinctAccents = [
            CurioSemanticAccentHex.home,
            CurioSemanticAccentHex.pinned,
            CurioSemanticAccentHex.quickNotes,
            CurioSemanticAccentHex.webClips,
            CurioSemanticAccentHex.barcodeStudio,
            CurioSemanticAccentHex.createBarcode,
            CurioSemanticAccentHex.maps,
            CurioSemanticAccentHex.gallery,
            CurioSemanticAccentHex.recent,
            CurioSemanticAccentHex.rediscover
        ].map { $0.uppercased() }
        #expect(Set(distinctAccents).count == distinctAccents.count)
        for hex in distinctAccents {
            #expect(canonicalPalette.contains(hex))
        }

        store.startInteractiveGuidedTour()
        try await Task.sleep(for: .milliseconds(120))
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .switchLayouts)
        #expect(store.selectedCollectionID == guidesCol.id)

        store.guidedTourTrySwitchLayout(for: guidesCol.id)
        CurioTipKitCoordinator.advanceGuidedTour(from: .switchLayouts)
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .checkOffAndSummary)

        store.guidedTourTryCheckOffStarterItem(in: guidesCol.id)
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .linkedNotes)

        CurioTipKitCoordinator.advanceGuidedTour(from: .linkedNotes)
        store.guidedTourOpenLinkedWelcomeNote()
        try await Task.sleep(for: .milliseconds(120))
        #expect(store.selectedDocumentID == CurioTutorialGuideSpec.welcomeLinkedNoteID)
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .noteCanvas)

        store.guidedTourOpenBarcodeStudio()
        #expect(store.barcodeStudioRequest?.initialTab == .generate)
        #expect(store.barcodeStudioRequest?.initialPayload == CurioTutorialGuideSpec.sampleQRDeepLinkPayload)
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .barcodeStudio)

        CurioTipKitCoordinator.endGuidedTour(completed: true)
        store.barcodeStudioRequest = nil
        #expect(!CurioTipKitCoordinator.isGuidedTourActive)
    }

    @MainActor
    private final class MockMobileBiometricHostDelegate: CurioPlatformHostDelegate {
        var biometricsResult: Bool
        private(set) var biometricPromptCount: Int = 0

        init(biometricsResult: Bool = true) {
            self.biometricsResult = biometricsResult
        }

        func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool {
            biometricPromptCount += 1
            return biometricsResult
        }

        func vaultSessionCanInsertDocuments(currentCountInCollection: Int, adding: Int) -> Bool {
            true
        }
    }

    @Test("iOS Full-App Biometric Lock enforces redaction and turn-scoped biometric auth across Shortcuts, EntityQueries, Widgets, and curio:// routes")
    func mobileAppLockShortcutsWidgetsAndDeepLinkEnforcement() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        let prevBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        let prevAppLock = CurioPrivacyPolicy.shared.isAppLockEnabled
        let prevActiveStore = CurioShortcutsRuntimeRegistry.shared.activeStore
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioPrivacyPolicy.shared.useBlindShortcutAliases = prevBlind
            CurioPrivacyPolicy.shared.isAppLockEnabled = prevAppLock
            CurioShortcutsRuntimeRegistry.shared.activeStore = prevActiveStore
        }
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true
        CurioPrivacyPolicy.shared.useBlindShortcutAliases = false
        CurioPrivacyPolicy.shared.isAppLockEnabled = true

        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-applock-shortcuts-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let secrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: secrets, testingOverrideUnlocked: true)
        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: secrets, proStore: proStore)
        defer { store.coreStore.close() }

        let delegate = MockMobileBiometricHostDelegate(biometricsResult: true)
        store.coreStore.hostDelegate = delegate
        CurioShortcutsRuntimeRegistry.shared.activeStore = store

        let col = try store.coreStore.createBlankCollection(
            name: "Private Medical Records",
            shortcutsPolicy: .allowed
        )
        _ = try store.coreStore.shortcutsUpsertField(in: col.id, name: "Provider", kind: .text)
        let doc = try store.coreStore.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Annual Lab Panel",
            namedFields: ["Provider": "Stanford Clinic"],
            isPinned: true
        )
        let otherCol = try store.coreStore.createBlankCollection(
            name: "Other Collection",
            shortcutsPolicy: .allowed
        )

        store.selectedCollectionID = otherCol.id
        store.showGlobalBarcodeScannerSheet = true
        store.isAppLocked = true

        #expect(store.isAppLocked == true)
        #expect(store.shortcutsIsAppLocked == true)
        #expect(store.showGlobalBarcodeScannerSheet == false)

        // 1. EntityQueries leak zero collection or document titles while App-Locked
        #expect(try await CurioCollectionEntityQuery().suggestedEntities().isEmpty)
        #expect(try await CurioDocumentEntityQuery().entities(matching: "Annual").isEmpty)
        let lockedDocPlaceholder = try #require(try await CurioDocumentEntityQuery().entities(for: [doc.id]).first)
        #expect(lockedDocPlaceholder.title == "Locked Document")
        #expect(lockedDocPlaceholder.collectionName == "Locked Collection")
        #expect(delegate.biometricPromptCount == 0)

        // 2. Rejected biometrics blocks headless AppIntents and preserves App Lock
        delegate.biometricsResult = false
        await #expect(throws: CurioSecurityError.authenticationCancelled) {
            _ = try await CurioGetDocumentValueIntent(document: lockedDocPlaceholder, fieldName: "Provider").perform()
        }
        #expect(delegate.biometricPromptCount == 1)
        #expect(store.isAppLocked == true)

        // 3. Verified headless AppIntent returns hydrated value and immediately revokes ephemeral unlock
        delegate.biometricsResult = true
        let provider = try await CurioGetDocumentValueIntent(document: lockedDocPlaceholder, fieldName: "Provider").perform().value ?? ""
        #expect(provider == "Stanford Clinic")
        #expect(delegate.biometricPromptCount == 2)
        #expect(store.isAppLocked == true)
        #expect(store.shortcutsIsAppLocked == true)

        // 4. Widget snapshot redacts all collections & pinned previews while App-Locked
        let lockedSnapshot = store.coreStore.buildWidgetSnapshot()
        #expect(lockedSnapshot.unlockedCollections.isEmpty)
        #expect(lockedSnapshot.pinnedItems.isEmpty)
        #expect(lockedSnapshot.collections.allSatisfy { $0.isPrivacyRedacted })

        // 5. `curio://` deep link does not navigate immediately while App-Locked
        store.handleIncomingURL(URL(string: "curio://collection/\(col.id.uuidString)")!)
        #expect(store.selectedCollectionID == otherCol.id)

        // 6. Foreground navigation AppIntent (`openAppWhenRun = true`) unlocks foreground app after biometrics
        let lockedColPlaceholder = try #require(try await CurioCollectionEntityQuery().entities(for: [col.id]).first)
        _ = try await CurioOpenCollectionIntent(collection: lockedColPlaceholder).perform()
        #expect(store.isAppLocked == false)
        #expect(store.shortcutsIsAppLocked == false)
        #expect(store.selectedCollectionID == col.id)
    }

    @Test("SEC-01: MobileWorkspaceStore defers curio:// and /Documents/Inbox/ file URLs while App-Locked without deleting Inbox file prematurely")
    func sec01_mobileWorkspaceStoreDefersIncomingURLsAndPreservesDocumentsInboxUntilUnlock() throws {
        let prevAppLock = CurioPrivacyPolicy.shared.isAppLockEnabled
        let prevExternal = CurioPrivacyPolicy.shared.allowExternalURLScheme
        defer {
            CurioPrivacyPolicy.shared.isAppLockEnabled = prevAppLock
            CurioPrivacyPolicy.shared.allowExternalURLScheme = prevExternal
        }
        CurioPrivacyPolicy.shared.isAppLockEnabled = true
        CurioPrivacyPolicy.shared.allowExternalURLScheme = true

        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-sec01-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let secrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: secrets, testingOverrideUnlocked: true)
        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: secrets, proStore: proStore)
        defer { store.coreStore.close() }

        let recoveryKey = try #require(try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        let colA = try store.coreStore.createBlankCollection(name: "Collection A")
        let colB = try store.coreStore.createBlankCollection(name: "Collection B")
        store.selectedCollectionID = colA.id

        // 1. Incoming `curio://` deep link is deferred while locked and replayed upon unlock
        store.isAppLocked = true
        let deepLink = try #require(URL(string: "curio://collection/\(colB.id.uuidString)"))
        store.handleIncomingURL(deepLink)
        #expect(store.selectedCollectionID == colA.id)
        #expect(store.pendingDeferredIncomingURL == deepLink)

        #expect(store.unlockAppWithFallbackSecret(recoveryKey) == true)
        #expect(store.isAppLocked == false)
        #expect(store.pendingDeferredIncomingURL == nil)
        #expect(store.selectedCollectionID == colB.id)

        // 2. Incoming `/Documents/Inbox/*.curioarchive` file URL while App-Locked MUST NOT delete Inbox file before unlock
        let archiveData = try store.coreStore.exportEncryptedArchiveData(secret: "InboxBackupPass123!")
        let inboxDir = rootURL.appendingPathComponent("Documents/Inbox", isDirectory: true)
        try FileManager.default.createDirectory(at: inboxDir, withIntermediateDirectories: true)
        let inboxFileURL = inboxDir.appendingPathComponent("airdrop-backup.curioarchive")
        try archiveData.write(to: inboxFileURL, options: .atomic)

        store.isAppLocked = true
        store.handleIncomingURL(inboxFileURL)
        #expect(FileManager.default.fileExists(atPath: inboxFileURL.path) == true)
        #expect(store.showExternalRestoreDecryptAlert == false)
        #expect(store.pendingExternalRestoreData == nil)

        // Unlocking replays the deferred Inbox file URL, stages the decrypt alert, and THEN cleans up `/Documents/Inbox/`
        #expect(store.unlockAppWithFallbackSecret(recoveryKey) == true)
        #expect(store.showExternalRestoreDecryptAlert == true)
        #expect(store.pendingExternalRestoreData != nil)
        #expect(FileManager.default.fileExists(atPath: inboxFileURL.path) == false)

        // 3. Multiple incoming `curio://` URLs while App-Locked preserve FIFO order rather than dropping earlier URLs,
        //    and `lockAppNow()` scrubs `pendingFirstTimeDecryptionKey`.
        store.showExternalRestoreDecryptAlert = false
        store.pendingExternalRestoreData = nil
        store.pendingFirstTimeDecryptionKey = recoveryKey
        store.lockAppNow()
        #expect(store.pendingFirstTimeDecryptionKey == nil)

        let linkToA = try #require(URL(string: "curio://collection/\(colA.id.uuidString)"))
        let linkToB = try #require(URL(string: "curio://collection/\(colB.id.uuidString)"))
        store.handleIncomingURL(linkToA)
        store.handleIncomingURL(linkToB)
        #expect(store.pendingDeferredIncomingURLs == [linkToA, linkToB])

        #expect(store.unlockAppWithFallbackSecret(recoveryKey) == true)
        #expect(store.pendingDeferredIncomingURLs.isEmpty)
        #expect(store.selectedCollectionID == colB.id)
    }

    @Test("SEC-03 & SEC-07: MobileWorkspaceStore.lockAppNow scrubs active transient modals/edit sessions and copySensitiveSecret copies locally with expiration")
    @MainActor
    func sec03_07_mobileAppLockModalScrubbingAndLocalOnlySensitiveClipboard() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioiOSAppLockModalScrub-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try MobileWorkspaceStore(
            storageRootURL: rootURL,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let col = try store.coreStore.createBlankCollection(name: "Test")
        let doc = try #require(try store.coreStore.createDocument(in: col.id))

        store.inlineEditingDocumentID = doc.id
        store.showGlobalBarcodeScannerSheet = true
        store.isGlobalSearchPresented = true
        store.showPassphraseUnlockSheet = true
        store.pendingUnlockCollectionID = col.id
        store.showExternalRestoreDecryptAlert = true
        store.pendingExternalRestoreData = Data([0x01, 0x02])
        store.showOfflineAutoFillConsentSheet = true
        store.showProPaywallSheet = true
        store.showSyncHubSheet = true
        store.showSettingsSheet = true
        store.pendingOpenChartsCollectionID = col.id
        store.pendingOpenMapCollectionID = col.id

        store.lockAppNow()

        #expect(store.isAppLocked == true)
        #expect(store.inlineEditingDocumentID == nil)
        #expect(store.showGlobalBarcodeScannerSheet == false)
        #expect(store.isGlobalSearchPresented == false)
        #expect(store.showPassphraseUnlockSheet == false)
        #expect(store.pendingUnlockCollectionID == nil)
        #expect(store.showExternalRestoreDecryptAlert == false)
        #expect(store.pendingExternalRestoreData == nil)
        #expect(store.showOfflineAutoFillConsentSheet == false)
        #expect(store.showProPaywallSheet == false)
        #expect(store.showSyncHubSheet == false)
        #expect(store.showSettingsSheet == false)
        #expect(store.pendingOpenChartsCollectionID == nil)
        #expect(store.pendingOpenMapCollectionID == nil)

        store.copySensitiveSecret("WIFI:T:WPA;S:CorpVault;P:top-secret-psk;;", expireAfterSeconds: 45)
        #expect(UIPasteboard.general.string == "WIFI:T:WPA;S:CorpVault;P:top-secret-psk;;")
    }

    @Test("iPadOS & iPhone widget deep links route curio://home, clear showingPadWorkspaceHome on collection/document open, and activate inline Dashboard on iPad")
    func mobileWidgetWorkspaceHomeAndInlineDashboardRouting() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-widget-home-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let prevExternal = CurioPrivacyPolicy.shared.allowExternalURLScheme
        defer { CurioPrivacyPolicy.shared.allowExternalURLScheme = prevExternal }
        CurioPrivacyPolicy.shared.allowExternalURLScheme = true

        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.coreStore.close() }

        let col = try store.coreStore.createBlankCollection(name: "Studio Archive", scheduleSync: false)
        let titleField = try #require(store.fields(for: col.id).first(where: { $0.isPrimaryTitle }))
        let doc = try #require(
            try store.coreStore.createDocument(
                in: col.id,
                initialValues: [titleField.id: .text("OP-1 Field")],
                scheduleSync: false
            )
        )

        let snap = store.coreStore.buildWidgetSnapshot()
        let colSummary = try #require(snap.unlockedCollections.first(where: { $0.id == col.id }))
        let itemPreview = try #require(colSummary.recentItems.first(where: { $0.id == doc.id }))

        // iPad regular horizontal layout
        store.updateHorizontalSizeClass(isCompact: false)
        store.handleIncomingURL(snap.homeDeepLinkURL())
        #expect(store.showingPadWorkspaceHome == true)

        // Opening collection charts from widget clears showingPadWorkspaceHome and switches iPad to inline .dashboard
        store.handleIncomingURL(colSummary.chartsDeepLinkURL())
        #expect(store.showingPadWorkspaceHome == false)
        #expect(store.selectedCollectionID == col.id)
        #expect(store.inlineMode(for: col.id) == .dashboard)
        #expect(store.pendingOpenChartsCollectionID == nil)

        // Return to iPad Home, then open a document from widget -> clears showingPadWorkspaceHome and selects document
        store.handleIncomingURL(snap.homeDeepLinkURL())
        #expect(store.showingPadWorkspaceHome == true)
        store.handleIncomingURL(itemPreview.deepLinkURL())
        #expect(store.showingPadWorkspaceHome == false)
        #expect(store.selectedDocumentID == doc.id)

        // Compact iPhone layout -> charts=true presents charts sheet via pendingOpenChartsCollectionID
        store.updateHorizontalSizeClass(isCompact: true)
        store.selectedTab = 2
        store.handleIncomingURL(snap.homeDeepLinkURL())
        #expect(store.selectedTab == 0)
        store.handleIncomingURL(colSummary.chartsDeepLinkURL())
        #expect(store.pendingOpenChartsCollectionID == col.id)
    }

    @Test("Home header live Sync status pill & Settings modal actions reflect 2 sync modes across Free and Pro without eager Keychain identity creation")
    @MainActor
    func mobileHomeHeaderSyncStatusPillAndTwoModeParity() throws {
        let rootA = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-sync-pill-a-\(UUID().uuidString)", isDirectory: true)
        let rootB = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-sync-pill-b-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: rootA)
            try? FileManager.default.removeItem(at: rootB)
        }

        let prevLocal = CurioSyncSettings.shared.isLocalPeerSyncEnabled
        let previCloud = CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
        defer {
            CurioSyncSettings.shared.isLocalPeerSyncEnabled = prevLocal
            CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = previCloud
        }

        let freeSecrets = InMemorySecretStore()
        let freeProStore = CurioProStore(
            channel: .appStore,
            secretStore: freeSecrets,
            testingOverrideUnlocked: false
        )
        #expect(freeProStore.isProUnlocked == false)

        let store = try MobileWorkspaceStore(
            storageRootURL: rootA,
            secretStore: freeSecrets,
            proStore: freeProStore
        )
        defer { store.close() }

        // 1. Fresh launch reads compactSyncStatusPillLabel without generating a Keychain device identity
        #expect(store.syncKeyring.hasPersistedIdentityOrPeers == false)
        #expect(store.linkedSyncPeerCount == 0)
        #expect(store.hasLinkedSyncPeers == false)
        #expect(store.compactSyncStatusPillLabel == "Sync")
        #expect(store.homeSyncVisualState == .inactive)
        #expect(store.syncKeyring.hasPersistedIdentityOrPeers == false)

        // 2. Both primary sync modes (Local Wi-Fi & Encrypted iCloud Relay) toggle freely on Free Tier
        CurioSyncSettings.shared.isLocalPeerSyncEnabled = true
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = false
        #expect(store.hasEnabledSyncMode == true)
        #expect(store.activeSyncModesSummary == "Local Wi-Fi")

        CurioSyncSettings.shared.isLocalPeerSyncEnabled = false
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = true
        #expect(store.hasEnabledSyncMode == true)
        #expect(store.activeSyncModesSummary == "iCloud Relay")

        CurioSyncSettings.shared.isLocalPeerSyncEnabled = true
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = true
        #expect(store.activeSyncModesSummary == "Local Wi-Fi + iCloud Relay")

        // 3. Pair a second device on Free Tier -> pill transitions from "Sync" to "1 Linked", and "Paused" when both modes off
        let peerB = try CurioVaultSessionStore(storageRootURL: rootB, secretStore: InMemorySecretStore())
        defer { peerB.close() }
        let (desc, _) = try store.syncKeyring.createPairingSession()
        let grant = try store.syncKeyring.approveJoinRequest(
            try peerB.syncKeyring.buildJoinRequest(from: desc),
            vaultKeyManager: store.vaultKeyManager
        )
        try peerB.syncKeyring.acceptEpochGrant(grant, from: desc, vaultKeyManager: peerB.vaultKeyManager)

        #expect(store.linkedSyncPeerCount == 1)
        #expect(store.compactSyncStatusPillLabel == "1 Linked")
        #expect(store.homeSyncVisualState == .active)
        #expect(store.homeSyncStatusSummaryTitle.contains("Sync Active"))

        store.lastSyncErrorMessage = "Simulated mobile sync error"
        #expect(store.homeSyncVisualState == .error)
        #expect(store.homeSyncStatusDetailText == "Simulated mobile sync error")
        store.lastSyncErrorMessage = nil

        CurioSyncSettings.shared.isLocalPeerSyncEnabled = false
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = false
        #expect(store.hasEnabledSyncMode == false)
        #expect(store.activeSyncModesSummary == "Off")
        #expect(store.compactSyncStatusPillLabel == "Paused")
        #expect(store.homeSyncVisualState == .inactive)

        CurioTipKitCoordinator.configureIfNeeded(resetForTesting: true)
        #expect(CurioHomeSyncStatusTip.hasUsedSyncService == false)
        store.setLocalPeerSyncEnabled(true)
        #expect(CurioHomeSyncStatusTip.hasUsedSyncService == true)
        CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(true)
        #expect(CurioHomeSyncStatusTip.isHomeReadyForSyncTip == true)

        // 4. Home header modal presentation actions work cleanly when unlocked
        store.openSyncHubModal()
        #expect(store.showSyncHubSheet == true)
        store.showSyncHubSheet = false

        store.openSettingsModal()
        #expect(store.showSettingsSheet == true)
        store.showSettingsSheet = false
    }

    @Test("5-slot iPhone primary navigation: independent Home/Collections/Notes stacks, deep links, and multi-stack vault lock scrubbing")
    func fiveSlotNavigationIndependentStacksAndVaultScrubbing() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-five-slot-nav-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try MobileWorkspaceStore(storageRootURL: tempRoot, secretStore: InMemorySecretStore())
        defer { store.close() }
        store.updateHorizontalSizeClass(isCompact: true)

        let regularCol = try #require(store.rootCollections.first)
        let vaultCol = try store.coreStore.createBlankCollection(
            name: "Secret Research",
            isLocked: true,
            scheduleSync: false
        )
        let vaultDoc = try #require(
            try store.coreStore.createDocument(in: vaultCol.id, scheduleSync: false)
        )
        let vaultNotebook = try store.coreStore.createNotebook(
            name: "Private Journal",
            iconName: "book.closed",
            accentHex: "#AF52DE",
            isLocked: true
        )
        let vaultNote = try store.coreStore.createNote(
            in: vaultNotebook.id,
            title: "Confidential Entry",
            bodyMarkdown: "Top secret body"
        )

        // 1. Active `collectionsNavPath` proxies cleanly to each compact tab's independent stack
        store.selectedTab = CurioMobileTab.home
        store.collectionsNavPath = [.collection(vaultCol.id), .document(vaultDoc.id)]
        #expect(store.homeNavPath == [.collection(vaultCol.id), .document(vaultDoc.id)])
        #expect(store.collectionsTabNavPath.isEmpty)
        #expect(store.notesTabNavPath.isEmpty)

        store.selectedTab = CurioMobileTab.collections
        store.collectionsNavPath = [.collection(regularCol.id), .collection(vaultCol.id)]
        #expect(store.collectionsTabNavPath == [.collection(regularCol.id), .collection(vaultCol.id)])
        #expect(store.homeNavPath == [.collection(vaultCol.id), .document(vaultDoc.id)])

        store.selectedTab = CurioMobileTab.notes
        store.collectionsNavPath = [.collection(vaultNotebook.id), .document(vaultNote.id)]
        #expect(store.notesTabNavPath == [.collection(vaultNotebook.id), .document(vaultNote.id)])

        // 2. SEC-02: Locking protected vaults scrubs EVERY navigation stack (`Home`, `Collections`, and `Notes`), not just the currently visible tab
        store.selectedTab = CurioMobileTab.barcodes
        store.lockAllProtectedCollections()
        #expect(store.homeNavPath.isEmpty)
        #expect(store.collectionsTabNavPath == [.collection(regularCol.id)])
        #expect(store.notesTabNavPath.isEmpty)

        // 3. Creating a quick note on iPhone routes directly into the dedicated Notes tab
        let createdNote = try #require(store.createAndOpenNewNote(isSplitView: false, title: "Field Observation"))
        #expect(store.selectedTab == CurioMobileTab.notes)
        #expect(store.notesTabNavPath.last == .document(createdNote.id))

        // 4. Deep links (`curio://collections`, `curio://notes`, `curio://barcodes`, `curio://sync`, `curio://settings`)
        store.handleIncomingURL(try #require(URL(string: "curio://collections")))
        #expect(store.selectedTab == CurioMobileTab.collections)
        #expect(store.collectionsTabNavPath.isEmpty)

        store.handleIncomingURL(try #require(URL(string: "curio://notes")))
        #expect(store.selectedTab == CurioMobileTab.notes)
        #expect(store.notesTabNavPath.isEmpty)

        store.handleIncomingURL(try #require(URL(string: "curio://barcodes")))
        #expect(store.selectedTab == CurioMobileTab.barcodes)

        store.handleIncomingURL(try #require(URL(string: "curio://sync")))
        #expect(store.selectedTab == CurioMobileTab.home)
        #expect(store.showSyncHubSheet == true)
        store.showSyncHubSheet = false

        store.handleIncomingURL(try #require(URL(string: "curio://settings")))
        #expect(store.selectedTab == CurioMobileTab.home)
        #expect(store.showSettingsSheet == true)
        store.showSettingsSheet = false

        // 5. Multitasking transition from compact primary tab (`Notes`) to regular iPad SplitView reconciles cleanly
        store.openNotesTabOnPhone()
        store.updateHorizontalSizeClass(isCompact: false)
        #expect(store.selectedTab == CurioMobileTab.home)
        #expect(store.showingPadWorkspaceHome == false)
        #expect(store.selectedCollectionID == store.quickNotesCollection?.id)
    }

    @Test("Batch 1 Typography Unification: CurioTypography tokens and shared DesignSystem views lay out cleanly across Dynamic Type sizes")
    func curioTypographyTokensAndDesignSystemViewsScaleCleanly() {
        let tokens: [Font] = [
            CurioTypography.brandDisplay,
            CurioTypography.sheetTitle,
            CurioTypography.sectionTitle,
            CurioTypography.cardTitle,
            CurioTypography.sectionHeader,
            CurioTypography.rowTitle,
            CurioTypography.rowTitleSelected,
            CurioTypography.rowTitleSemibold,
            CurioTypography.toolbarIcon,
            CurioTypography.fieldValue,
            CurioTypography.fieldValueMedium,
            CurioTypography.secondaryMeta,
            CurioTypography.secondaryMetaMedium,
            CurioTypography.captionMeta,
            CurioTypography.captionMetaMedium,
            CurioTypography.badge,
            CurioTypography.badgeRounded,
            CurioTypography.codeValue,
            CurioTypography.codeSecondary,
            CurioTypography.codeCaption,
            CurioTypography.inlineActionIcon,
            CurioTypography.featureIcon,
            CurioTypography.heroIcon,
            CurioTypography.focusedMapPinIcon,
            CurioTypography.spotlightHeroIcon,
            CurioTypography.sectionTitleRounded,
            CurioTypography.titleHeading,
            CurioTypography.codeFieldValue,
            CurioTypography.emptyStateIcon,
            CurioTypography.icon(size: 9.5, weight: .semibold),
            CurioTypography.icon(size: 14, weight: .medium),
            CurioTypography.icon(size: 24, weight: .bold),
            CurioTypography.text(size: 12.5, weight: .semibold)
        ]
        #expect(tokens.count == 33)

        let probeView = VStack(spacing: 8) {
            ForEach(Array(tokens.enumerated()), id: \.offset) { idx, font in
                Text("Token \(idx)")
                    .font(font)
            }
            CurioDonutCenterAnnotationView(
                plotRect: CGRect(x: 0, y: 0, width: 140, height: 140),
                caption: "Total Items",
                valueText: "1,248",
                valueColor: .primary
            )
            .frame(width: 96, height: 96)

            CurioTableBarcodeCellBadgeView(payload: "9780131103627", symbology: .ean13)
        }
        .frame(width: 320)

        for dynamicSize in [DynamicTypeSize.medium, DynamicTypeSize.xxxLarge, DynamicTypeSize.accessibility3] {
            let host = UIHostingController(rootView: probeView.dynamicTypeSize(dynamicSize))
            host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 900)
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            let fitting = host.sizeThatFits(in: CGSize(width: 320, height: 4000))
            #expect(fitting.width > 0 && fitting.height > 0)
        }
    }
}
