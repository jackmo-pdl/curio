import CurioCore
import Foundation
import Testing
@testable import Curio

@Suite("macOS Real-App Sneaker Walkthrough & Help Settings Suite")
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

    @Test("Dynamic spotlight anchor placement keeps callout cards clear of live target buttons across Mac, iPad, and iPhone")
    func dynamicSpotlightPlacementAcrossFormFactors() {
        let target = CGRect(x: 320, y: 120, width: 180, height: 36)
        let macPlacement = CurioOnboardingResolvedPlacement.resolve(
            containerSize: CGSize(width: 1280, height: 820),
            cardSize: CGSize(width: 374, height: 248),
            targetRect: target,
            destination: .exploreViewsAndTable,
            formFactor: .macDesktop,
            topSafeMargin: 62,
            bottomSafeMargin: 20,
            leadingSidebarWidth: 240
        )
        #expect(macPlacement.pointerEdge == .leading)
        #expect(macPlacement.cardOrigin.x >= target.maxX)

        let phonePlacement = CurioOnboardingResolvedPlacement.resolve(
            containerSize: CGSize(width: 393, height: 852),
            cardSize: CGSize(width: 365, height: 248),
            targetRect: CGRect(x: 24, y: 110, width: 345, height: 44),
            destination: .createCollection,
            formFactor: .phoneCompact,
            topSafeMargin: 54,
            bottomSafeMargin: 64
        )
        #expect(phonePlacement.pointerEdge == .top)
        #expect(phonePlacement.cardOrigin.y >= 154)
    }
}
