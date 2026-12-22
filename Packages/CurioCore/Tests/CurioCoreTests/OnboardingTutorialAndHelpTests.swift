import Foundation
import Testing
@testable import CurioCore

@Suite("Onboarding Tutorial, First-Launch Gate & Help Resources Suite")
struct OnboardingTutorialAndHelpTests {

    @Test("Onboarding tutorial walks through all 8 connected live destinations with direct instructions")
    func tutorialStepsCoverAllEightConnectedDestinations() {
        let steps = CurioTutorialStep.allSteps
        #expect(steps.count == 8)
        #expect(steps.map(\.destination) == [
            .newCollectionPreview,
            .fieldsDesignerPreview,
            .documentAndFields,
            .viewsAndCharts,
            .barcodeStudioPreview,
            .notesPreview,
            .webClipsPreview,
            .settingsAndSync
        ])

        var seenIDs = Set<String>()
        for (idx, step) in steps.enumerated() {
            #expect(step.stepNumber == idx + 1)
            #expect(seenIDs.insert(step.id).inserted)
            #expect(!step.title.isEmpty)
            #expect(!step.summary.isEmpty)
            #expect(!step.macHowTo.isEmpty)
            #expect(!step.mobileHowTo.isEmpty)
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

    @Test("Tutorial callout zones move across slides and keep Slide 5 Barcode Studio top/side callout clear of bottom action buttons")
    func tutorialCalloutZonesMoveAcrossSlidesAndKeepBarcodeActionsClear() {
        let steps = CurioTutorialStep.allSteps
        let wideZones = Set(steps.map(\.destination.wideCalloutZone))
        let compactZones = Set(steps.map(\.destination.compactCalloutZone))

        #expect(wideZones.count >= 4)
        #expect(compactZones == [.top, .bottom])

        // On wide layouts (macOS / iPad), every adjacent pair of slides moves the callout card to a different zone.
        for idx in 1..<steps.count {
            #expect(steps[idx].destination.wideCalloutZone != steps[idx - 1].destination.wideCalloutZone)
            #expect(!steps[idx].destination.focusTargetLabel.isEmpty)
        }

        // Slide 4 (Views & Charts) places callout at bottom / bottomTrailing so top table headers & content remain unobstructed.
        let slide4 = steps[3]
        #expect(slide4.stepNumber == 4)
        #expect(slide4.destination == .viewsAndCharts)
        #expect(slide4.destination.compactCalloutZone == .bottom)
        #expect(slide4.destination.wideCalloutZone == .bottomTrailing)

        // Slide 5 (Barcode Studio) places compact callout at .top pointing .bottom and wide callout at .topLeading pointing .trailing
        // so Share & Send and Save Barcode at the bottom of Barcode Studio are never covered or stuck to the card.
        let slide5 = steps[4]
        #expect(slide5.stepNumber == 5)
        #expect(slide5.destination == .barcodeStudioPreview)
        #expect(slide5.destination.compactCalloutZone == .top)
        #expect(slide5.destination.compactPointerEdge == .bottom)
        #expect(slide5.destination.wideCalloutZone == .topLeading)
        #expect(slide5.destination.widePointerEdge == .trailing)
    }

    @Test("Welcome card and all 8 tutorial steps enforce 3-8 word bullet-only microcopy, Build 34 counts, and selective trigger modes")
    func microcopyWordCountAndCanonicalVocabularyInvariants() {
        func wordCount(_ line: String) -> Int {
            line
                .replacingOccurrences(of: "·", with: " ")
                .split(whereSeparator: \.isWhitespace)
                .count
        }

        for line in CurioOnboardingWelcomeCopy.allCopyLines {
            #expect(!line.contains("\n"))
            let count = wordCount(line)
            #expect((3...8).contains(count))
        }

        let steps = CurioTutorialStep.allSteps
        #expect(steps.map(\.interactionMode) == [
            .handsOnRequired,
            .handsOnRequired,
            .handsOnRequired,
            .handsOnRequired,
            .guidedOverview,
            .handsOnRequired,
            .guidedOverview,
            .guidedOverview
        ])
        #expect(steps[0].isConnectedCreationFlow)
        #expect(steps[1].isConnectedCreationFlow)

        var allJoinedLines: [String] = CurioOnboardingWelcomeCopy.allCopyLines
        for step in steps {
            let lines = [step.problemSolvedWhy, step.macActionPrompt, step.padActionPrompt, step.phoneActionPrompt] + step.bullets
            for line in lines {
                #expect(!line.contains("\n"))
                let count = wordCount(line)
                #expect((3...8).contains(count))
                allJoinedLines.append(line)
            }
        }

        let corpus = allJoinedLines.joined(separator: " ")
        #expect(corpus.contains("Mac, iPhone, and iPad"))
        #expect(corpus.contains("up to 100 items per collection"))
        #expect(corpus.contains("26 field types"))
        #expect(corpus.contains("62 built-in formula functions"))
        #expect(corpus.contains("6 inline views"))
        #expect(corpus.contains("53 Apple Shortcuts actions"))
        #expect(corpus.contains("[[Document]]"))
        #expect(!corpus.localizedCaseInsensitiveContains("Apple Watch"))
        #expect(!corpus.localizedCaseInsensitiveContains("watchOS"))
        #expect(!corpus.localizedCaseInsensitiveContains("Favorites"))
        #expect(!corpus.localizedCaseInsensitiveContains("seamless"))
        #expect(!corpus.localizedCaseInsensitiveContains("military-grade"))
    }

    @Test("OnboardingTourCoordinator drives Welcome, connected Collection -> Fields & Lists flow, selective triggers, persistence, and Help replay")
    @MainActor
    func coordinatorStateMachineLifecycleAndSelectiveEvents() throws {
        let suiteName = "com.curiodb.tests.coordinator.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let coordinator = OnboardingTourCoordinator(defaults: defaults)
        #expect(coordinator.phase == .inactive)

        // First launch presents Welcome Card
        #expect(
            coordinator.presentOnFirstLaunchIfNeeded(
                isDefaultStorageRoot: true,
                environment: [:],
                arguments: ["Curio"]
            )
        )
        #expect(coordinator.isWelcomePresented)

        // Start 8-step tour -> Step 1 (Make a Collection, hands-on required)
        coordinator.startTour()
        #expect(coordinator.activeStep == .makeCollection)
        #expect(!coordinator.canManuallyAdvance)
        #expect(!coordinator.advanceIfAllowed())

        // Connected Flow Part 1 -> Part 2: choosing a template carries template context to Modify Fields & Lists
        #expect(
            coordinator.handleWorkspaceEvent(
                .collectionTemplateSelected(templateID: "home-inventory", templateName: "Home & Gear")
            )
        )
        #expect(coordinator.activeStep == .modifyFieldsAndLists)
        #expect(coordinator.connectedTemplateID == "home-inventory")
        #expect(coordinator.connectedTemplateName == "Home & Gear")
        #expect(!coordinator.canManuallyAdvance)

        // Mid-tour resumption restores active step and connected template context
        let resumed = OnboardingTourCoordinator(defaults: defaults)
        #expect(
            resumed.presentOnFirstLaunchIfNeeded(
                isDefaultStorageRoot: true,
                environment: [:],
                arguments: ["Curio"]
            )
        )
        #expect(resumed.activeStep == .modifyFieldsAndLists)
        #expect(resumed.connectedTemplateName == "Home & Gear")

        // Connected Flow Part 2 -> Step 3: selecting a reusable Select List satisfies Step 2
        #expect(coordinator.handleWorkspaceEvent(.selectListInspectedOrMutated(listName: "Order Status")))
        #expect(coordinator.activeStep == .addAndLinkItems)
        #expect(!coordinator.canManuallyAdvance)

        // Step 3 -> Step 4: pinning an item satisfies Add & Link Items
        #expect(coordinator.handleWorkspaceEvent(.itemPinnedToggled(itemID: UUID(), isPinned: true)))
        #expect(coordinator.activeStep == .viewsAndCharts)
        #expect(!coordinator.canManuallyAdvance)

        // Step 4 -> Step 5: switching inline view satisfies Views & Charts
        #expect(coordinator.handleWorkspaceEvent(.inlineViewSwitched(viewName: "Charts")))
        #expect(coordinator.activeStep == .barcodeStudio)

        // Step 5 (Barcode Studio) is .guidedOverview -> Next is immediately unlocked
        #expect(coordinator.canManuallyAdvance)
        #expect(coordinator.advanceIfAllowed())
        #expect(coordinator.activeStep == .notesAndNotebooks)

        // Step 6 (Notes & Notebooks) requires two-way [[Document]] link interaction
        #expect(!coordinator.canManuallyAdvance)
        #expect(coordinator.handleWorkspaceEvent(.noteDocumentLinkInteracted(noteID: UUID())))
        #expect(coordinator.activeStep == .webClips)

        // Steps 7 & 8 (Web Clips & How It All Connects) are .guidedOverview -> unlocked immediately
        #expect(coordinator.canManuallyAdvance)
        #expect(coordinator.advanceIfAllowed())
        #expect(coordinator.activeStep == .howItAllConnects)
        #expect(coordinator.canManuallyAdvance)
        #expect(coordinator.advanceIfAllowed())

        #expect(coordinator.phase == .inactive)
        #expect(coordinator.hasCompletedTutorial)

        // Replay from Settings -> Help resets satisfied steps and restarts cleanly at Step 1
        coordinator.replayFromHelp()
        #expect(coordinator.activeStep == .makeCollection)
        #expect(coordinator.satisfiedSteps.isEmpty)

        coordinator.dismissTour()
        #expect(coordinator.phase == .inactive)
        #expect(coordinator.hasCompletedTutorial)
    }
}
