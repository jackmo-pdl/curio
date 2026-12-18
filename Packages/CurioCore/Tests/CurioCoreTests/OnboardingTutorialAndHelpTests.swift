import Foundation
import Testing
@testable import CurioCore

@Suite("Onboarding Tutorial, First-Launch Gate & Help Resources Suite")
struct OnboardingTutorialAndHelpTests {

    @Test("Onboarding tutorial contains 6 sequential steps (within 5-7 range) with complete highlights and platform tips")
    func tutorialStepsAreCompleteAndWellFormed() {
        let steps = CurioTutorialStep.allSteps
        #expect((5...7).contains(steps.count))
        #expect(steps.count == 6)

        var seenIDs = Set<String>()
        for (idx, step) in steps.enumerated() {
            #expect(step.stepNumber == idx + 1)
            #expect(seenIDs.insert(step.id).inserted)
            #expect(!step.badgeLabel.isEmpty)
            #expect(!step.title.isEmpty)
            #expect(!step.subtitle.isEmpty)
            #expect(!step.symbolName.isEmpty)
            #expect(step.accentHex.hasPrefix("#"))
            #expect(step.secondaryAccentHex.hasPrefix("#"))
            #expect(step.highlights.count >= 3)
            #expect(!step.macTip.isEmpty)
            #expect(!step.mobileTip.isEmpty)

            var highlightIDs = Set<String>()
            for h in step.highlights {
                #expect(highlightIDs.insert(h.id).inserted)
                #expect(!h.symbolName.isEmpty)
                #expect(!h.heading.isEmpty)
                #expect(!h.detail.isEmpty)
            }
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
            #expect(!item.symbolName.isEmpty)
        }
    }

    @Test("First-launch tutorial gate presents once for new users and skips automated test/snapshot runs")
    func onboardingAutoPresentationGateAndPersistence() throws {
        let suiteName = "com.curiodb.tests.onboarding.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(!CurioOnboardingState.hasCompletedTutorial(defaults: defaults))

        // Brand-new user opening default app storage root sees the tutorial
        #expect(
            CurioOnboardingState.shouldAutoPresentOnLaunch(
                isDefaultStorageRoot: true,
                defaults: defaults,
                environment: [:],
                arguments: ["Curio"]
            )
        )

        // Non-default sandbox storage roots do not auto-present
        #expect(
            !CurioOnboardingState.shouldAutoPresentOnLaunch(
                isDefaultStorageRoot: false,
                defaults: defaults,
                environment: [:],
                arguments: ["Curio"]
            )
        )

        // XCTest, Fastlane snapshot, and UI test arguments suppress auto-presentation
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

        // Completing tutorial suppresses future auto-presentation until explicitly re-run or reset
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

        // Explicit -forceOnboardingTutorial overrides completion flag when requested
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
