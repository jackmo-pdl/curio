import CryptoKit
import CurioCore
import Foundation
import Testing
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
}
