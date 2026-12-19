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
}
