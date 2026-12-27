import Foundation
import Testing
@testable import CurioCore

@Suite("Onboarding Tutorial, Real Sneaker Workflow, First-Launch Gate & Help Resources Suite")
struct OnboardingTutorialAndHelpTests {

    @Test("Onboarding tutorial walks through all 8 real-app Sneaker Collection steps with clear problem-first copy")
    func tutorialStepsCoverAllEightRealSneakerWorkflowStages() {
        let steps = CurioTutorialStep.allSteps
        #expect(steps.count == 8)
        #expect(steps.map(\.destination) == [
            .createCollection,
            .configureFieldsAndSummary,
            .addSneakerDocument,
            .exploreViewsAndTable,
            .exploreCharts,
            .linkNote,
            .addBarcodeField,
            .generateInventoryBarcode
        ])

        var seenIDs = Set<String>()
        for (idx, step) in steps.enumerated() {
            #expect(step.stepNumber == idx + 1)
            #expect(seenIDs.insert(step.id).inserted)
            #expect(!step.title.isEmpty)
            #expect(!step.problemSolvedWhy.isEmpty)
            #expect(!step.summary.isEmpty)
            #expect(!step.macHowTo.isEmpty)
            #expect(!step.mobileHowTo.isEmpty)
            #expect(step.interactionMode == .handsOnRequired)
        }
    }

    @Test("Help resources expose official Learn, Documentation, and ryanmmcmillen@icloud.com contact links")
    func helpResourcesMatchOfficialWebsiteAndSupportEmail() {
        #expect(CurioHelpResources.supportEmail == "ryanmmcmillen@icloud.com")
        #expect(CurioHelpResources.learnURL.absoluteString == "https://curiodb.app/learn/")
        #expect(CurioHelpResources.documentationURL.absoluteString == "https://curiodb.app/docs/")

        let mailto = CurioHelpResources.supportMailtoURL()
        #expect(mailto.scheme == "mailto")
        #expect(mailto.absoluteString.contains("ryanmmcmillen@icloud.com"))
        #expect(mailto.absoluteString.contains("subject=Curio%20Support"))

        let items = CurioHelpFAQItem.allItems
        #expect(items.count >= 5)
        var seenFAQIDs = Set<String>()
        for item in items {
            #expect(seenFAQIDs.insert(item.id).inserted)
            #expect(!item.question.isEmpty)
            #expect(!item.answer.isEmpty)
        }
    }

    @Test("First-launch tutorial gate presents once for new users and skips automated test/snapshot runs")
    func onboardingAutoPresentationGateAndPersistence() throws {
        let suiteName = "com.curiodb.tests.onboarding.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(!CurioOnboardingState.hasCompletedTutorial(defaults: defaults))

        #expect(
            CurioOnboardingState.shouldAutoPresentOnLaunch(
                isDefaultStorageRoot: true,
                defaults: defaults,
                environment: [:],
                arguments: ["Curio"]
            )
        )
        #expect(
            !CurioOnboardingState.shouldAutoPresentOnLaunch(
                isDefaultStorageRoot: false,
                defaults: defaults,
                environment: [:],
                arguments: ["Curio"]
            )
        )
        #expect(
            !CurioOnboardingState.shouldAutoPresentOnLaunch(
                isDefaultStorageRoot: true,
                defaults: defaults,
                environment: ["XCTestConfigurationFilePath": "/tmp/test.xctestconfiguration"],
                arguments: ["Curio"]
            )
        )
        #expect(
            !CurioOnboardingState.shouldAutoPresentOnLaunch(
                isDefaultStorageRoot: true,
                defaults: defaults,
                environment: [:],
                arguments: ["Curio", "-FASTLANE_SNAPSHOT", "YES"]
            )
        )
        #expect(
            !CurioOnboardingState.shouldAutoPresentOnLaunch(
                isDefaultStorageRoot: true,
                defaults: defaults,
                environment: [:],
                arguments: ["Curio", "-ui_testing"]
            )
        )

        CurioOnboardingState.markTutorialCompleted(defaults: defaults)
        #expect(CurioOnboardingState.hasCompletedTutorial(defaults: defaults))
        #expect(
            !CurioOnboardingState.shouldAutoPresentOnLaunch(
                isDefaultStorageRoot: true,
                defaults: defaults,
                environment: [:],
                arguments: ["Curio"]
            )
        )
        #expect(
            CurioOnboardingState.shouldAutoPresentOnLaunch(
                isDefaultStorageRoot: true,
                defaults: defaults,
                environment: [:],
                arguments: ["Curio", "-forceOnboardingTutorial"]
            )
        )

        CurioOnboardingState.resetTutorialCompletion(defaults: defaults)
        #expect(!CurioOnboardingState.hasCompletedTutorial(defaults: defaults))
    }

    @Test("SneakerTutorialWorkspaceSeeder builds Sneaker Collection, renders PNG artwork, seeds 2 pairs ($630), and updates live summary to $930 on $300 entry")
    @MainActor
    func sneakerTutorialEndToEndDatabaseAndSummaryFlow() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-sneaker-seeder-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        for colorway in SneakerTutorialArtworkRenderer.Colorway.allCases {
            let png = try #require(SneakerTutorialArtworkRenderer.renderPNGData(for: colorway))
            #expect(png.count > 1_000)
        }

        let store = try CurioVaultSessionStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.close() }

        // 1. Create Sneaker Collection with preset Model Name, Designer, and Cost
        let col = try store.createTutorialSneakerCollection(scheduleSync: false)
        #expect(col.name == "Sneaker Collection")
        let initialFields = store.fields(for: col.id)
        #expect(initialFields.map(\.name) == ["Model Name", "Designer", "Cost"])

        // 2. Add Condition dropdown, Photo image field, and Total Value summary
        let conditionDraft = try #require(
            store.makeTutorialPrefilledFieldDraft(kind: .select, in: col.id, activeStep: .configureFieldsAndSummary)
        )
        #expect(conditionDraft.name == "Condition")
        #expect(conditionDraft.configuration.inlineOptions.count == 3)
        try store.saveField(conditionDraft, scheduleSync: false)

        let photoDraft = try #require(
            store.makeTutorialPrefilledFieldDraft(kind: .image, in: col.id, activeStep: .configureFieldsAndSummary)
        )
        #expect(photoDraft.name == "Photo")
        #expect(photoDraft.showInTable)
        try store.saveField(photoDraft, scheduleSync: false)

        let costField = try #require(store.fields(for: col.id).first(where: { $0.kind == .currency }))
        var updatedCol = try #require(store.collections.first(where: { $0.id == col.id }))
        let totalEntry = CollectionSummaryEntry(title: "Total Value", fieldID: costField.id, function: .sum)
        updatedCol.summaryEntries = [totalEntry]
        updatedCol.showSummaryRibbon = true
        try store.updateCollection(updatedCol, scheduleSync: false)

        let progress = store.evaluateTutorialSneakerSchemaProgress(in: col.id)
        #expect(progress.isAllComplete)

        // 3. Seed 2 completely filled sneakers ($420 + $210 = $630)
        let seeded = store.seedInitialTwoTutorialSneakersIfNeeded(in: col.id, scheduleSync: false)
        #expect(seeded.count == 2)
        let beforeTotal = store.evaluateSummaryEntry(totalEntry, in: updatedCol, documents: store.documents(in: col.id))
        #expect(beforeTotal.contains("630"))

        // 4. Create 3rd sneaker draft (all fields filled except Cost) -> enter 300 -> Total Value auto-updates to $930
        var thirdDraft = store.makeTutorialThirdSneakerDraft(in: col.id)
        #expect(thirdDraft.values[costField.id] == nil)
        thirdDraft.values[costField.id] = .currency(Decimal(300))
        let thirdSaved = try store.upsertDocument(thirdDraft, scheduleSync: false)

        let afterTotal = store.evaluateSummaryEntry(totalEntry, in: updatedCol, documents: store.documents(in: col.id))
        #expect(afterTotal.contains("930"))

        // 5. Add Barcode field & generate printable SKU barcodes across all 3 sneakers
        let barcodeField = try #require(
            store.makeTutorialPrefilledFieldDraft(kind: .barcode, in: col.id, activeStep: .addBarcodeField)
        )
        #expect(barcodeField.name == "Barcode")
        #expect(barcodeField.showInTable)
        try store.saveField(barcodeField, scheduleSync: false)

        try store.updateDocumentValue(
            docID: thirdSaved.id,
            fieldID: barcodeField.id,
            value: .text(SneakerTutorialSpec.thirdSneakerBarcodeSKU),
            scheduleSync: false
        )
        store.backfillCompanionTutorialSneakerBarcodesIfNeeded(
            in: col.id,
            barcodeFieldID: barcodeField.id,
            excludingDocID: thirdSaved.id,
            scheduleSync: false
        )

        let finalDocs = store.documents(in: col.id)
        #expect(finalDocs.count == 3)
        let savedStudioBarcodes = store.loadSavedBarcodes()
        #expect(savedStudioBarcodes.count == 3)
        let titleField = try #require(store.fields(for: col.id).first(where: { $0.isPrimaryTitle }))
        for doc in finalDocs {
            let sku = doc.values[barcodeField.id]?.stringValue ?? ""
            #expect(sku.hasPrefix("SNK-"))
            let docTitle = doc.values[titleField.id]?.stringValue ?? ""
            let studioEntry = try #require(savedStudioBarcodes.first(where: { $0.payload == sku }))
            #expect(studioEntry.title == docTitle)
            #expect(studioEntry.linkedDocumentID == doc.id)
        }
    }

    @Test("OnboardingTourCoordinator drives Welcome, real Sneaker 8-step progression, mid-tour persistence, and Help replay")
    @MainActor
    func coordinatorStateMachineLifecycleAndSneakerEvents() throws {
        let suiteName = "com.curiodb.tests.coordinator.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let coordinator = OnboardingTourCoordinator(defaults: defaults)
        #expect(coordinator.phase == .inactive)

        #expect(
            coordinator.presentOnFirstLaunchIfNeeded(
                isDefaultStorageRoot: true,
                environment: [:],
                arguments: ["Curio"]
            )
        )
        #expect(coordinator.isWelcomePresented)

        // Step 1: Create Sneaker Collection
        coordinator.startTour()
        #expect(coordinator.activeStep == .makeCollection)
        #expect(!coordinator.canManuallyAdvance)

        let sneakerColID = UUID()
        #expect(coordinator.handleWorkspaceEvent(.collectionCreated(collectionID: sneakerColID, name: "Sneaker Collection")))
        #expect(coordinator.activeStep == .configureFieldsAndSummary)
        #expect(coordinator.tutorialCollectionID == sneakerColID)
        #expect(coordinator.expectedFieldKindToAdd == .select)

        // Mid-tour resumption restores active step and tutorialCollectionID
        let resumed = OnboardingTourCoordinator(defaults: defaults)
        #expect(
            resumed.presentOnFirstLaunchIfNeeded(
                isDefaultStorageRoot: true,
                environment: [:],
                arguments: ["Curio"]
            )
        )
        #expect(resumed.activeStep == .configureFieldsAndSummary)
        #expect(resumed.tutorialCollectionID == sneakerColID)

        // Step 2: Condition -> Photo -> Total Value Summary
        #expect(coordinator.handleWorkspaceEvent(.schemaProgressUpdated(.init(hasConditionDropdown: true))))
        #expect(coordinator.expectedFieldKindToAdd == .image)
        #expect(coordinator.handleWorkspaceEvent(.schemaProgressUpdated(.init(hasConditionDropdown: true, hasPhotoField: true))))
        #expect(coordinator.needsSummarySetupInStep2)
        #expect(coordinator.handleWorkspaceEvent(.schemaProgressUpdated(.init(hasConditionDropdown: true, hasPhotoField: true, hasCostSummary: true))))
        #expect(coordinator.activeStep == .addThirdDocument)

        // Step 3: Add 3rd sneaker with $300 cost
        let thirdDocID = UUID()
        #expect(coordinator.handleWorkspaceEvent(.thirdDocumentSaved(documentID: thirdDocID, enteredCost: Decimal(300))))
        #expect(coordinator.activeStep == .cycleViews)
        #expect(coordinator.tutorialFocusDocumentID == thirdDocID)

        // Step 4: Cycle views -> visiting Table (organized by Condition) satisfies step so user can inspect Table before clicking Next
        #expect(coordinator.handleWorkspaceEvent(.inlineViewSwitched(viewName: "Gallery")))
        #expect(!coordinator.canManuallyAdvance)
        #expect(coordinator.handleWorkspaceEvent(.inlineViewSwitched(viewName: "Table")))
        #expect(coordinator.canManuallyAdvance)
        #expect(coordinator.advanceIfAllowed())
        #expect(coordinator.activeStep == .viewCharts)

        // Step 5: Open & close Charts
        #expect(coordinator.handleWorkspaceEvent(.chartsOpened))
        #expect(coordinator.canManuallyAdvance)
        #expect(coordinator.handleWorkspaceEvent(.chartsClosed))
        #expect(coordinator.activeStep == .addLinkedNote)

        // Step 6: Create Linked Note & follow two-way backlink
        #expect(coordinator.handleWorkspaceEvent(.linkedNoteCreated(noteID: UUID(), targetDocumentID: thirdDocID)))
        #expect(coordinator.canManuallyAdvance)
        #expect(coordinator.handleWorkspaceEvent(.noteBacklinkFollowed(targetDocumentID: thirdDocID)))
        #expect(coordinator.activeStep == .addBarcodeField)
        #expect(coordinator.expectedFieldKindToAdd == .barcode)

        // Step 7: Add Barcode field
        #expect(coordinator.handleWorkspaceEvent(.barcodeFieldAdded(fieldID: UUID(), fieldName: "Barcode")))
        #expect(coordinator.activeStep == .generateBarcode)

        // Step 8: Generate printable inventory barcode -> Finish
        #expect(coordinator.handleWorkspaceEvent(.barcodeGeneratedForDocument(documentID: thirdDocID, payload: "SNK-WB-0300")))
        #expect(coordinator.canManuallyAdvance)
        #expect(coordinator.advanceIfAllowed())
        #expect(coordinator.phase == .inactive)
        #expect(coordinator.hasCompletedTutorial)

        // Replay from Settings -> Help restarts cleanly at Step 1
        coordinator.replayFromHelp()
        #expect(coordinator.activeStep == .makeCollection)
        #expect(coordinator.satisfiedSteps.isEmpty)
    }

    @Test("Pre-populated interest demo tracks (Business & Inventory, Place Saving, Collecting, Organizing Notes) materialize filled databases immediately and update live totals")
    @MainActor
    func prepopulatedInterestDemoTracksAndFiveStepCoordinatorFlow() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-interest-demos-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try CurioVaultSessionStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.close() }

        for interest in CurioOnboardingInterest.allCases {
            let bp = interest.blueprint
            let result = try store.createPrepopulatedInterestDemoCollection(for: interest, scheduleSync: false)
            #expect(result.collection.name == bp.collectionName)
            #expect(result.collection.showSummaryRibbon)
            #expect(result.seededDocuments.count == 3)
            #expect(result.starterNoteID != nil)

            let colFields = store.fields(for: result.collection.id)
            let imageField = try #require(colFields.first(where: { $0.kind == .image }))
            let amountField = try #require(colFields.first(where: { $0.kind == .currency }))
            let categoryField = try #require(colFields.first(where: { $0.kind == .select }))

            for doc in result.seededDocuments {
                #expect(doc.values[imageField.id] != nil)
                #expect(doc.values[categoryField.id] != nil)
                #expect((doc.values[amountField.id]?.numericValue ?? 0) > 0)
            }

            let summaryEntry = try #require(result.collection.summaryEntries.first)
            let initialTotalStr = store.evaluateSummaryEntry(
                summaryEntry,
                in: result.collection,
                documents: store.documents(in: result.collection.id)
            )
            #expect(!initialTotalStr.isEmpty)

            // Interactive 4th item draft leaves currency blank -> filling suggested amount updates live total
            var draft = store.makeInterestTutorialInteractiveDraft(in: result.collection.id, for: interest)
            #expect(draft.values[amountField.id] == nil)
            draft.values[amountField.id] = .currency(bp.interactiveDraftItem.amount)
            _ = try store.upsertDocument(draft, scheduleSync: false)
            #expect(store.documents(in: result.collection.id).count == 4)

            let updatedTotalStr = store.evaluateSummaryEntry(
                summaryEntry,
                in: result.collection,
                documents: store.documents(in: result.collection.id)
            )
            #expect(updatedTotalStr != initialTotalStr)

            // Cleanup sweeps away both the demo collection and its starter linked Quick Note
            var notesToClean = Set<UUID>()
            if let nid = result.starterNoteID { notesToClean.insert(nid) }
            store.removeOnboardingDemoArtifacts(
                collectionID: result.collection.id,
                noteIDs: notesToClean,
                scheduleSync: false
            )
            #expect(!store.collections.contains(where: { $0.id == result.collection.id }))
            if let nid = result.starterNoteID {
                #expect(store.documentsByID[nid] == nil)
            }
        }

        // Verify 5-step pre-populated coordinator progression + completion handoff
        let suiteName = "com.curiodb.tests.interest-coord.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let coord = OnboardingTourCoordinator(defaults: defaults)
        coord.selectInterest(.businessInventory)
        #expect(coord.selectedInterest == .businessInventory)
        #expect(CurioOnboardingState.selectedInterest(defaults: defaults) == .businessInventory)

        let demoColID = UUID()
        let focusID = UUID()
        let noteID = UUID()
        coord.startPrepopulatedInterestDemo(
            interest: .businessInventory,
            collectionID: demoColID,
            focusDocumentID: focusID,
            starterNoteID: noteID
        )
        #expect(coord.tourMode == .prepopulatedInterestDemo)
        #expect(coord.displayTotalSteps == 5)
        #expect(coord.displayStepNumber == 1)
        #expect(coord.activeStep == .cycleViews)

        // Step 1 of 5: Switch to grouped Table
        #expect(coord.handleWorkspaceEvent(.inlineViewSwitched(viewName: "Table")))
        #expect(coord.canManuallyAdvance)
        #expect(coord.advanceIfAllowed())

        // Step 2 of 5: Save interactive item -> increments summaryPulseRevision & advances to Charts
        #expect(coord.activeStep == .addThirdDocument)
        #expect(coord.displayStepNumber == 2)
        let addedDocID = UUID()
        #expect(coord.handleWorkspaceEvent(.thirdDocumentSaved(documentID: addedDocID, enteredCost: Decimal(300))))
        #expect(coord.summaryPulseRevision == 1)

        // Step 3 of 5: Charts
        #expect(coord.activeStep == .viewCharts)
        #expect(coord.displayStepNumber == 3)
        #expect(coord.handleWorkspaceEvent(.chartsOpened))
        #expect(coord.handleWorkspaceEvent(.chartsClosed))

        // Step 4 of 5: Linked Note
        #expect(coord.activeStep == .addLinkedNote)
        #expect(coord.displayStepNumber == 4)
        let createdNoteID = UUID()
        #expect(coord.handleWorkspaceEvent(.linkedNoteCreated(noteID: createdNoteID, targetDocumentID: addedDocID)))
        #expect(coord.handleWorkspaceEvent(.noteBacklinkFollowed(targetDocumentID: addedDocID)))

        // Step 5 of 5: Generate Barcode -> Finish with Handoff
        #expect(coord.activeStep == .generateBarcode)
        #expect(coord.displayStepNumber == 5)
        #expect(coord.isOnFinalTrackStep)
        #expect(coord.handleWorkspaceEvent(.barcodeGeneratedForDocument(documentID: addedDocID, payload: "INV-AKR-0300")))
        coord.presentCompletionHandoffAndFinish()
        #expect(coord.phase == .inactive)
        #expect(coord.hasCompletedTutorial)
        #expect(coord.isCompletionHandoffPresented)
        #expect(coord.completedDemoCollectionID == demoColID)
        #expect(coord.completedDemoNoteIDs.contains(noteID))
        #expect(coord.completedDemoNoteIDs.contains(createdNoteID))

        coord.dismissCompletionHandoff()
        #expect(!coord.isCompletionHandoffPresented)
    }
}
