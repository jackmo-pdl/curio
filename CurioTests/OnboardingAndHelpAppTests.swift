import CurioCore
import Foundation
import Testing
@testable import Curio

@Suite("macOS Real-App Sneaker Walkthrough & Help Settings Suite", .serialized)
@MainActor
struct OnboardingAndHelpAppTests {

    @Test("WorkspaceStore drives the real-app 8-step Sneaker Collection tutorial end to end without fake mock stage overlays")
    func workspaceStoreRealSneakerTutorialFlow() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mac-onboarding-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let prevOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        defer { CurioPrivacyPolicy.shared.isOfflineModeEnabled = prevOffline }
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true

        let store = try WorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.close() }

        #expect(!store.isDefaultAppStorageRoot)
        store.presentInitialOnboardingTutorialIfNeeded()
        #expect(!store.isOnboardingTutorialActive)

        // Step 1: Create Sneaker Collection via real sheet action
        store.openOnboardingTutorial()
        #expect(store.isOnboardingTutorialActive)
        #expect(store.tourCoordinator.activeStep == .makeCollection)

        let sneakerCol = try #require(
            store.createTutorialSneakerCollectionFromSheet(
                name: SneakerTutorialSpec.defaultCollectionName,
                iconName: SneakerTutorialSpec.defaultIconName,
                showsIcon: true,
                accentHex: SneakerTutorialSpec.defaultAccentHex,
                parentID: nil
            )
        )
        #expect(sneakerCol.name == "Sneaker Collection")
        #expect(store.tourCoordinator.activeStep == .configureFieldsAndSummary)
        #expect(store.fieldsByCollection[sneakerCol.id]?.map(\.name) == ["Model Name", "Designer", "Cost"])

        // Step 2: Add Condition dropdown, Photo image field, and Total Value summary -> auto-seeds 2 filled sneakers ($630)
        let conditionField = try #require(
            store.coreStore.makeTutorialPrefilledFieldDraft(
                kind: .select,
                in: sneakerCol.id,
                activeStep: store.tourCoordinator.activeStep
            )
        )
        store.saveField(conditionField)
        #expect(store.tourCoordinator.schemaProgress.hasConditionDropdown)

        let photoField = try #require(
            store.coreStore.makeTutorialPrefilledFieldDraft(
                kind: .image,
                in: sneakerCol.id,
                activeStep: store.tourCoordinator.activeStep
            )
        )
        store.saveField(photoField)
        #expect(store.tourCoordinator.schemaProgress.hasPhotoField)

        let costField = try #require(store.fieldsByCollection[sneakerCol.id]?.first(where: { $0.kind == .currency }))
        var colWithSummary = try #require(store.collections.first(where: { $0.id == sneakerCol.id }))
        let summaryEntry = CollectionSummaryEntry(title: "Total Value", fieldID: costField.id, function: .sum)
        colWithSummary.summaryEntries = [summaryEntry]
        colWithSummary.showSummaryRibbon = true
        store.updateCollection(colWithSummary)

        #expect(store.tourCoordinator.activeStep == .addThirdDocument)
        #expect(store.documents(in: sneakerCol.id).count == 2)
        #expect(store.evaluateSummaryEntry(summaryEntry, in: colWithSummary).contains("630"))

        // Step 3: Open real New Document sheet (pre-filled except Cost), enter $300, and commit -> Total Value becomes $930
        store.beginNewDocumentSheet(in: sneakerCol.id)
        var session = try #require(store.documentEditorSession)
        #expect(session.draftDocument.values[costField.id] == nil)
        session.draftDocument.values[costField.id] = .currency(Decimal(300))
        #expect(store.commitDocumentEditorSession(session))
        #expect(store.tourCoordinator.activeStep == .cycleViews)
        #expect(store.documents(in: sneakerCol.id).count == 3)
        #expect(store.evaluateSummaryEntry(summaryEntry, in: colWithSummary).contains("930"))

        // Step 4: Switch to Table view (grouped by Condition)
        store.setInlineWorkspaceMode(.gallery, for: sneakerCol.id)
        store.setInlineWorkspaceMode(.table, for: sneakerCol.id)
        #expect(store.tourCoordinator.canManuallyAdvance)
        let groupedSections = CurioTableGroupingResolver.buildSections(
            documents: store.documents(in: sneakerCol.id),
            groupField: conditionField,
            options: store.resolvedOptions(for: conditionField)
        )
        #expect(groupedSections.count == 2)
        #expect(groupedSections.first?.title == "Deadstock")
        #expect(groupedSections.first?.documents.count == 2)

        // Step 5: Open & close live Charts sheet
        store.notifyTutorialChartsSheetVisibilityChanged(isOpen: true)
        #expect(store.tourCoordinator.activeStep == .viewCharts)
        store.notifyTutorialChartsSheetVisibilityChanged(isOpen: false)
        #expect(store.tourCoordinator.activeStep == .addLinkedNote)

        // Step 6: Create Linked Note on sneaker & follow backlink
        let thirdDoc = try #require(store.resolvedTutorialFocusDocument(in: sneakerCol.id))
        store.createLinkedNote(for: thirdDoc)
        #expect(store.tourCoordinator.canManuallyAdvance)
        store.navigateToDocument(id: thirdDoc.id)
        #expect(store.tourCoordinator.activeStep == .addBarcodeField)

        // Step 7: Add Barcode field via real saveField
        let barcodeField = try #require(
            store.coreStore.makeTutorialPrefilledFieldDraft(
                kind: .barcode,
                in: sneakerCol.id,
                activeStep: store.tourCoordinator.activeStep
            )
        )
        store.saveField(barcodeField)
        #expect(store.tourCoordinator.activeStep == .generateBarcode)

        // Step 8: Generate printable inventory barcode via real Barcode Studio callback
        store.openBarcodeGeneratorForDocumentField(doc: thirdDoc, field: barcodeField)
        let studioReq = try #require(store.barcodeStudioRequest)
        #expect(studioReq.initialTab == .generate)
        #expect(studioReq.initialPayload == SneakerTutorialSpec.thirdSneakerBarcodeSKU)
        studioReq.onApplyPayload?(SneakerTutorialSpec.thirdSneakerBarcodeSKU, .code128)
        #expect(store.tourCoordinator.canManuallyAdvance)

        store.finishOnboardingTutorial()
        #expect(!store.isOnboardingTutorialActive)
        #expect(store.selectedCollectionID == sneakerCol.id)

        store.openSettingsModal(subpage: "help")
        #expect(store.showAppSettingsSheet)
        #expect(store.settingsInitialSubpage == "help")
    }

    @Test("WorkspaceStore personalizes onboarding by chosen interest, opens a filled database immediately, gates TipKit, and sweeps demo artifacts on request")
    func workspaceStorePersonalizedInterestWalkthroughAndTipKit() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mac-interest-tour-\(UUID().uuidString)", isDirectory: true)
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

        let store = try WorkspaceStore(
            storageRootURL: rootURL,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        store.replayOnboardingFromHelp()
        store.tourCoordinator.selectInterest(.businessInventory)
        #expect(store.tourCoordinator.selectedInterest == .businessInventory)
        #expect(!CurioCollectionLayoutsTip.isPostOnboardingReady)

        store.startInteractiveTourFromWelcome()
        #expect(store.isOnboardingTutorialActive)
        #expect(store.tourCoordinator.tourMode == .prepopulatedInterestDemo)
        #expect(store.tourCoordinator.displayTotalSteps == 5)
        #expect(store.tourCoordinator.activeStep == .cycleViews)

        let demoColID = try #require(store.selectedCollectionID)
        let demoCol = try #require(store.collections.first(where: { $0.id == demoColID }))
        #expect(demoCol.name == "Studio Gear & Inventory")
        #expect(store.documents(in: demoColID).count == 3)
        #expect(demoCol.showSummaryRibbon)

        // Step 1 of 5 -> Step 2 of 5 -> Add item -> Summary pulse -> Step 3 -> Step 4 -> Step 5 -> Handoff cleanup
        store.setInlineWorkspaceMode(.table, for: demoColID)
        #expect(store.tourCoordinator.canManuallyAdvance)
        store.advanceOrFinishOnboardingTutorialFromCard()
        #expect(store.tourCoordinator.activeStep == .addThirdDocument)

        store.beginNewDocumentSheet(in: demoColID)
        var session = try #require(store.documentEditorSession)
        let costField = try #require(store.fieldsByCollection[demoColID]?.first(where: { $0.kind == .currency }))
        session.draftDocument.values[costField.id] = .currency(Decimal(300))
        #expect(store.commitDocumentEditorSession(session))
        #expect(store.tourCoordinator.summaryPulseRevision == 1)
        #expect(store.documents(in: demoColID).count == 4)
        #expect(store.tourCoordinator.activeStep == .viewCharts)

        store.notifyTutorialChartsSheetVisibilityChanged(isOpen: true)
        store.notifyTutorialChartsSheetVisibilityChanged(isOpen: false)
        #expect(store.tourCoordinator.activeStep == .addLinkedNote)

        let focusDoc = try #require(store.resolvedTutorialFocusDocument(in: demoColID))
        store.createLinkedNote(for: focusDoc)
        store.navigateToDocument(id: focusDoc.id)
        #expect(store.tourCoordinator.activeStep == .generateBarcode)

        let barcodeField = try #require(store.fieldsByCollection[demoColID]?.first(where: { $0.kind == .barcode }))
        store.openBarcodeGeneratorForDocumentField(doc: focusDoc, field: barcodeField)
        store.barcodeStudioRequest?.onApplyPayload?("INV-AKR-0300", .code128)
        #expect(store.tourCoordinator.canManuallyAdvance)

        store.advanceOrFinishOnboardingTutorialFromCard()
        #expect(!store.isOnboardingTutorialActive)
        #expect(store.tourCoordinator.isCompletionHandoffPresented)

        store.removeDemoCollectionFromOnboardingHandoff()
        #expect(!store.tourCoordinator.isCompletionHandoffPresented)
        #expect(!store.collections.contains(where: { $0.id == demoColID }))
        #expect(CurioCollectionLayoutsTip.isPostOnboardingReady)

        // Verify replay Welcome -> Skip vs Open Getting Started & interest demo cleanup
        store.replayOnboardingFromHelp()
        #expect(store.isOnboardingWelcomePresented)
        #expect(!CurioCollectionLayoutsTip.isPostOnboardingReady)

        store.skipWelcomeOnboarding()
        #expect(!store.isOnboardingWelcomePresented)
        #expect(CurioHomeGettingStartedTip.isEligible)
        #expect(CurioCollectionLayoutsTip.isPostOnboardingReady)

        store.openGettingStartedGuide()
        #expect(!CurioHomeGettingStartedTip.isEligible)
        #expect(store.selectedCollectionID == CurioTutorialGuideSpec.guidesCollectionID)
        #expect(store.selectedDocumentIDs.contains(CurioTutorialGuideSpec.startHereDocID))

        // Verify optional sample interest collection creation & clean removal
        store.tourCoordinator.selectInterest(.organizingNotes)
        store.completeWelcomeOnboardingWithInterestDemo()
        let notesDemoID = try #require(store.selectedCollectionID)
        #expect(store.collections.first(where: { $0.id == notesDemoID })?.name == "Research & Reading Hub")
        store.removeActiveOnboardingSampleCollection()
        #expect(!store.collections.contains(where: { $0.id == notesDemoID }))
    }

    @Test("HIG Single-Screen Welcome, Single Progressive 'Getting Started' Collection (5 interactive items, 1 pinned Start Here, linked Quick Note, QR deep-link), and Native TipKit invalidation/reset")
    func singleScreenWelcomeProgressiveGettingStartedAndNativeTipKit() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mac-hig-onboarding-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try WorkspaceStore(
            storageRootURL: rootURL,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        // 1. Single-screen HIG Welcome highlights (3 scannable value propositions)
        #expect(CurioWelcomeHighlightSpec.highlights.count == 3)
        for highlight in CurioWelcomeHighlightSpec.highlights {
            #expect(!highlight.title.isEmpty)
            #expect(!highlight.detail.isEmpty)
            #expect(!highlight.systemImage.isEmpty)
        }

        // 2. Primary CTA ("Open Getting Started") completes Welcome and opens the single "Getting Started" collection
        store.replayOnboardingFromHelp()
        #expect(store.isOnboardingWelcomePresented)
        store.completeWelcomeAndOpenGettingStarted()
        #expect(!store.isOnboardingWelcomePresented)
        #expect(!CurioHomeGettingStartedTip.isEligible)
        #expect(CurioCollectionLayoutsTip.isPostOnboardingReady)
        #expect(!CurioBarcodeQuickScanTip.hasInteractedWithCollection)

        // 3. Single progressive "Getting Started" collection (replaces dual "Curio Guides" containers)
        let guidesCol = try #require(store.collections.first(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID }))
        #expect(guidesCol.name == "Getting Started")
        #expect(guidesCol.containerKind == .collection)
        #expect(!store.collections.contains(where: { $0.containerKind == .notebook && $0.name == "Curio Guides" }))

        let guideDocs = store.documents(in: guidesCol.id)
        #expect(guideDocs.count == 5)
        #expect(Set(guideDocs.map(\.id)) == Set(CurioTutorialGuideSpec.allGuideDocumentIDs))

        // Only "Start Here" in Getting Started is pinned by default, leaving 4 of 5 pin slots free for the user's own items
        let pinnedIDs = Set(store.allPinnedDocuments.filter { $0.collectionID == guidesCol.id }.map(\.id))
        #expect(pinnedIDs == Set(CurioTutorialGuideSpec.pinnedDocumentIDs))
        #expect(pinnedIDs.count == 1)

        // Interactive progress summary & checkbox schema
        #expect(guidesCol.showSummaryRibbon)
        #expect(guidesCol.showItemCountInSummary)
        #expect(guidesCol.summaryEntries.count == 1)
        let fields = try #require(store.fieldsByCollection[guidesCol.id])
        let triedField = try #require(fields.first(where: { $0.kind == .checkbox }))
        let startHereDoc = try #require(store.documentsByID[CurioTutorialGuideSpec.startHereDocID])
        #expect(startHereDoc.values[triedField.id] == .boolean(false))

        // 4. Linked Quick Note backlink + saved QR deep-link resolving directly to the Note
        let linkedNote = try #require(store.documentsByID[CurioTutorialGuideSpec.welcomeLinkedNoteID])
        let barcodeDoc = try #require(store.documentsByID[CurioTutorialGuideSpec.barcodesDocID])
        let barcodeField = try #require(fields.first(where: { $0.kind == .barcode }))
        let qrPayload = try #require(barcodeDoc.values[barcodeField.id]?.stringValue)
        #expect(qrPayload == CurioTutorialGuideSpec.sampleQRDeepLinkPayload)
        #expect(store.coreStore.resolveBarcodeOrDeepLinkMatchingDocuments(qrPayload).first?.id == linkedNote.id)

        let savedBarcodes = store.coreStore.loadSavedBarcodes()
        #expect(savedBarcodes.contains(where: { $0.id == CurioTutorialGuideSpec.sampleQRBarcodeItemID }))

        // 5. Organic feature discovery unlocks secondary TipKit rule and invalidates cleanly without custom banners
        CurioTipKitCoordinator.markViewSwitcherUsed()
        #expect(CurioBarcodeQuickScanTip.hasInteractedWithCollection)
        CurioTipKitCoordinator.markBarcodeStudioUsed()

        // 6. Restore Getting Started Guides & Reset Contextual Tips from Settings -> Help
        store.restorePreSavedTutorialGuidesAndPins()
        #expect(store.selectedCollectionID == guidesCol.id)
        #expect(store.documents(in: guidesCol.id).count == 5)
        store.resetContextualTipsFromSettings()
        #expect(!CurioBarcodeQuickScanTip.hasInteractedWithCollection)
        #expect(CurioCollectionLayoutsTip.isPostOnboardingReady)

        // 7. Distinct semantic Home & built-in container icon palette + 5-step Native TipKit Guided Tour
        let canonicalPalette = Set(CurioCollectionIcons.swatches.map { $0.hex.uppercased() })
        let distinctHomeAndSystemAccents = [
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
        #expect(Set(distinctHomeAndSystemAccents).count == distinctHomeAndSystemAccents.count)
        for hex in distinctHomeAndSystemAccents {
            #expect(canonicalPalette.contains(hex))
        }

        store.startInteractiveGuidedTour()
        #expect(!store.isOnboardingWelcomePresented)
        #expect(store.selectedCollectionID == guidesCol.id)
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .switchLayouts)
        #expect(CurioGuidedTourLayoutsTip.isActiveStep)
        #expect(!CurioCollectionLayoutsTip.isPostOnboardingReady)

        // Step 1 -> Step 2 (layout flip + organic or action progression)
        store.guidedTourTrySwitchLayout(for: guidesCol.id)
        CurioTipKitCoordinator.advanceGuidedTour(from: .switchLayouts)
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .checkOffAndSummary)
        #expect(CurioGuidedTourCheckOffTip.isActiveStep)

        // Step 2 -> Step 3 (toggling starter checkbox auto-advances via updateDocumentValue -> markAddItemUsed)
        store.guidedTourTryCheckOffStarterItem(in: guidesCol.id)
        #expect(store.documentsByID[CurioTutorialGuideSpec.startHereDocID]?.values[triedField.id] == .boolean(true))
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .linkedNotes)
        #expect(CurioGuidedTourLinkedNotesTip.isActiveStep)

        // Step 3 -> Step 4 (opening linked Welcome Quick Note in Note Canvas)
        CurioTipKitCoordinator.advanceGuidedTour(from: .linkedNotes)
        store.guidedTourOpenLinkedWelcomeNote()
        #expect(store.selectedDocumentIDs.contains(CurioTutorialGuideSpec.welcomeLinkedNoteID))
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .noteCanvas)
        #expect(CurioGuidedTourNoteCanvasTip.isActiveStep)

        // Step 4 -> Step 5 (opening Barcode Studio pre-filled with live QR deep link)
        store.guidedTourOpenBarcodeStudio()
        #expect(store.barcodeStudioRequest?.initialTab == .generate)
        #expect(store.barcodeStudioRequest?.initialPayload == CurioTutorialGuideSpec.sampleQRDeepLinkPayload)
        #expect(CurioTipKitCoordinator.activeGuidedTourStep == .barcodeStudio)
        #expect(CurioGuidedTourBarcodeStudioTip.isActiveStep)

        // Step 5 -> Finish Guided Tour cleanly
        CurioTipKitCoordinator.endGuidedTour(completed: true)
        #expect(!CurioTipKitCoordinator.isGuidedTourActive)
        #expect(CurioCollectionLayoutsTip.isPostOnboardingReady)
    }
}
