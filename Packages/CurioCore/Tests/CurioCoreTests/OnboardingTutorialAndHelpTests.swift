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
}
