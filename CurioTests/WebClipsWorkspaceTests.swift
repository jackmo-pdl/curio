import AppKit
import CurioCore
import Foundation
import SwiftUI
import Testing
@testable import Curio

@Suite("Web Clips Sidebar, Gallery & Offline Mode Workspace Tests")
@MainActor
struct WebClipsWorkspaceTests {

    @Test("Web Clips stays out of user rootCollections, dims & shows reminder in Offline Mode, opens Gallery in Online Mode, and hides when Offline Mode turns back on")
    func webClipsOfflineAndOnlineLifecycle() throws {
        let previousOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        defer { CurioPrivacyPolicy.shared.isOfflineModeEnabled = previousOffline }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-webclips-app-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true
        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let initialSelectedID = store.selectedCollectionID
        #expect(store.rootCollections.allSatisfy { $0.containerKind == .collection })

        // 1. Clicking Web Clips in Offline Mode does NOT open it and surfaces the Offline Mode reminder notification
        store.alertBannerMessage = nil
        store.openWebClipsSection()
        #expect(store.selectedCollectionID == initialSelectedID)
        #expect(store.alertBannerMessage == WebClipCollectionSpec.offlineModeReminderMessage)

        // 2. Switch to Online Mode, open Web Clips, and verify Gallery mode + clip ingestion
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
        store.alertBannerMessage = nil
        store.openWebClipsSection()

        let wc = try #require(store.webClipsCollection)
        #expect(store.selectedCollectionID == wc.id)
        #expect(store.activeInlineMode == .list)
        store.setInlineWorkspaceMode(.gallery, for: wc.id)
        #expect(store.activeInlineMode == .gallery)
        #expect(!store.rootCollections.contains(where: { $0.id == wc.id }))

        let savedClip = try store.coreStore.ingestWebClipDraft(
            WebClipDraftPayload(
                title: "Swift Concurrency Guide",
                urlString: "https://swift.org/documentation/concurrency/",
                selectedText: "Actors protect mutable state across concurrent tasks.",
                note: "Reference in architecture doc"
            ),
            scheduleSync: false
        )
        #expect(store.visibleDocuments.map(\.id) == [savedClip.id])

        // 3. Switching back to Offline Mode immediately hides Web Clips and blocks navigating to the clip
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true
        store.handleOfflineModeDidChange()
        #expect(store.selectedCollectionID != wc.id)

        store.alertBannerMessage = nil
        store.navigateToDocument(id: savedClip.id)
        #expect(store.selectedCollectionID != wc.id)
        #expect(store.alertBannerMessage == WebClipCollectionSpec.offlineModeReminderMessage)
    }

    @Test("Yellow-Tab Binder Widget resolves Pinned, custom Collection, Web Clips (Online vs Offline), and Top Bar Color gradients")
    func binderWidgetSourceWebClipsAndTopBarColorResolution() {
        let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()

        // 1. Default configuration -> Pinned with Yellow Notes top bar
        let defaultIntent = CurioBinderWidgetConfigurationIntent()
        let defaultPres = CurioResolvedBinderPresentation.resolve(
            snapshot: sample,
            configuration: defaultIntent,
            maxRows: 3
        )
        #expect(defaultPres.kind == .pinned)
        #expect(defaultPres.headerTitle == "Pinned")
        #expect(defaultPres.headerIconName == "folder.fill")
        #expect(defaultPres.items.count == 3)
        #expect(defaultIntent.topBarColor.gradientHexPair(collectionAccentHex: nil).top == "#FFC700")

        // 2. Specific user collection selected + Match Collection Color
        let readingList = sample.unlockedCollections[1]
        let colIntent = CurioBinderWidgetConfigurationIntent(
            target: CurioBinderSourceEntity(summary: readingList),
            showWebClips: false,
            topBarColor: .collectionAccent
        )
        let colPres = CurioResolvedBinderPresentation.resolve(
            snapshot: sample,
            configuration: colIntent,
            maxRows: 6
        )
        #expect(colPres.kind == .collection(readingList.id))
        #expect(colPres.headerTitle == "Reading List")
        #expect(colPres.totalCount == 18)
        #expect(colIntent.topBarColor.gradientHexPair(collectionAccentHex: colPres.collectionAccentHex).top == "#FF9500")

        // 3. Show Web Clips + custom Top Bar Color (Online vs Offline)
        let clipsIntent = CurioBinderWidgetConfigurationIntent(
            target: nil,
            showWebClips: true,
            topBarColor: .indigo
        )
        let onlineClipsPres = CurioResolvedBinderPresentation.resolve(
            snapshot: sample,
            configuration: clipsIntent,
            maxRows: 6
        )
        #expect(onlineClipsPres.kind == .webClips)
        #expect(onlineClipsPres.headerTitle == "Web Clips")
        #expect(onlineClipsPres.headerIconName == "globe")
        #expect(onlineClipsPres.items.count == 2)
        #expect(clipsIntent.topBarColor.gradientHexPair(collectionAccentHex: onlineClipsPres.collectionAccentHex).top == "#6361E8")

        var offlineSample = sample
        offlineSample.isOfflineModeEnabled = true
        let offlineClipsPres = CurioResolvedBinderPresentation.resolve(
            snapshot: offlineSample,
            configuration: clipsIntent,
            maxRows: 6
        )
        #expect(offlineClipsPres.kind == .webClips)
        #expect(offlineClipsPres.items.isEmpty)
        #expect(offlineClipsPres.quickAddDeepLinkURL == nil)
        #expect(offlineClipsPres.emptyTitle == "Web Clips Paused Offline")
    }
}
