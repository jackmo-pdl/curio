import CoreGraphics
import CryptoKit
@testable import CurioCore
import Foundation
import ImageIO
import SQLite3
import Testing
import UniformTypeIdentifiers

@Suite("Audit Importing Critical & High Bug Regressions", .serialized)
struct AuditImportingBugTests {

    // MARK: - Test Fixtures & Image Builders

    private static func makeTempDirectory(prefix: String = "curio-audit-importing") throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func makeIsolatedDefaults() -> (defaults: UserDefaults, suiteName: String) {
        let suiteName = "com.curiodb.audit.importing.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }

    private static func makeSolidPNGData(
        width: Int,
        height: Int,
        rgba: (UInt8, UInt8, UInt8, UInt8) = (24, 140, 255, 255)
    ) throws -> Data {
        let pixelCount = width * height
        var pixels = [UInt8](repeating: 0, count: pixelCount * 4)
        for idx in 0..<pixelCount {
            let base = idx * 4
            pixels[base] = rgba.0
            pixels[base + 1] = rgba.1
            pixels[base + 2] = rgba.2
            pixels[base + 3] = rgba.3
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let ctx = try #require(
            CGContext(
                data: &pixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            )
        )
        let cgImage = try #require(ctx.makeImage())
        let out = NSMutableData()
        let dest = try #require(
            CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(dest, cgImage, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    private static func makeTwoPageTIFFWithOversizedSecondPage() throws -> Data {
        let smallPNG = try makeSolidPNGData(width: 8, height: 8, rgba: (30, 180, 90, 255))
        let widePNG = try makeSolidPNGData(
            width: MediaVault.maxDimensionPixels + 500,
            height: 16,
            rgba: (220, 60, 40, 255)
        )
        let smallSrc = try #require(CGImageSourceCreateWithData(smallPNG as CFData, nil))
        let wideSrc = try #require(CGImageSourceCreateWithData(widePNG as CFData, nil))
        let page0 = try #require(CGImageSourceCreateImageAtIndex(smallSrc, 0, nil))
        let page1 = try #require(CGImageSourceCreateImageAtIndex(wideSrc, 0, nil))

        let out = NSMutableData()
        let dest = try #require(
            CGImageDestinationCreateWithData(out, UTType.tiff.identifier as CFString, 2, nil)
        )
        CGImageDestinationAddImage(dest, page0, nil)
        CGImageDestinationAddImage(dest, page1, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    private static func makeTwoFrameGIFWithTimingMetadata() throws -> Data {
        let pngA = try makeSolidPNGData(width: 8, height: 8, rgba: (40, 100, 220, 255))
        let pngB = try makeSolidPNGData(width: 8, height: 8, rgba: (220, 100, 40, 255))
        let srcA = try #require(CGImageSourceCreateWithData(pngA as CFData, nil))
        let srcB = try #require(CGImageSourceCreateWithData(pngB as CFData, nil))
        let imgA = try #require(CGImageSourceCreateImageAtIndex(srcA, 0, nil))
        let imgB = try #require(CGImageSourceCreateImageAtIndex(srcB, 0, nil))

        let out = NSMutableData()
        let dest = try #require(
            CGImageDestinationCreateWithData(out, UTType.gif.identifier as CFString, 2, nil)
        )
        let containerProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFLoopCount: 3
            ]
        ]
        CGImageDestinationSetProperties(dest, containerProps as CFDictionary)
        let frameProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: 0.42,
                kCGImagePropertyGIFUnclampedDelayTime: 0.42
            ]
        ]
        CGImageDestinationAddImage(dest, imgA, frameProps as CFDictionary)
        CGImageDestinationAddImage(dest, imgB, frameProps as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    private static func repoRootURL() -> URL {
        // Packages/CurioCore/Tests/CurioCoreTests/AuditImportingBugTests.swift -> repo root (5 components up)
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    // MARK: - CURIO-004: Cross-Device .curioarchive Restore Split-Key Corruption (.secret & .cenc Media)

    @Test("CURIO-004: Cross-device .curioarchive restore onto an already-provisioned vault DEK re-wraps .secret fields and encrypts .cenc media under local DEK")
    @MainActor
    func curio004CrossDeviceArchiveRestoreRewrapsSecretsAndLockedMediaToLocalDEK() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-004")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // Device A: provisioned with Vault DEK K1, holding both a .secret field and a locked collection image
        let storeA = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("DeviceA", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeA.close() }

        let loginsColA = try storeA.createBlankCollection(name: "Credentials A", isLocked: false, scheduleSync: false)
        let secretFieldA = try storeA.shortcutsUpsertField(in: loginsColA.id, name: "API Secret", kind: .secret)
        let secretDocA = try storeA.createDocumentWithNamedFields(
            in: loginsColA.id,
            primaryTitle: "Production Gateway",
            namedFields: ["API Secret": "ultra-confidential-passcode-7788"],
            allowSecretFields: true
        )

        let vaultPhotosColA = try storeA.createBlankCollection(name: "Private Scans A", isLocked: true, scheduleSync: false)
        let photoFieldA = try storeA.shortcutsUpsertField(in: vaultPhotosColA.id, name: "Scan", kind: .image)
        let photoDocA = try #require(try storeA.createDocument(in: vaultPhotosColA.id, defaultTitle: "Passport Scan", scheduleSync: false))
        let pngBytes = try Self.makeSolidPNGData(width: 12, height: 12, rgba: (99, 45, 210, 255))
        try storeA.attachImageData(pngBytes, filename: "passport.png", to: photoDocA.id, fieldID: photoFieldA.id, scheduleSync: false)

        let archiveFromA = try storeA.makeEncryptedArchiveSnapshot()
        #expect(archiveFromA.vaultKeyMaterialBase64 != nil)
        #expect(archiveFromA.mediaAssets?.isEmpty == false)

        // 1. Device B unlocked with distinct local DEK K2: bulkImportArchive succeeds without rewrapping .secret envelopes from K1 -> K2
        let storeBUnlocked = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("DeviceBUnlocked", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeBUnlocked.close() }

        let keyB1 = try #require(try storeBUnlocked.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        let keyA = try #require(try storeA.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        #expect(keyA != keyB1)

        _ = try storeBUnlocked.bulkImportArchive(archiveFromA, scheduleSync: false)
        let restoredSecretDoc = try #require(storeBUnlocked.documentsByID[secretDocA.id])
        guard case .secret(let restoredEnv) = restoredSecretDoc.values[secretFieldA.id] else {
            Issue.record("Expected restored .secret envelope on Device B")
            return
        }

        do {
            let decrypted = try storeBUnlocked.cipher.decrypt(
                envelope: restoredEnv,
                collectionID: loginsColA.id,
                fieldID: secretFieldA.id,
                docID: secretDocA.id
            )
            #expect(decrypted == "ultra-confidential-passcode-7788")
        }

        // 2. Device B provisioned with local DEK K2 and currently locked (cold launch): restoring archive with locked collection + .cenc media
        let storeBLocked = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("DeviceBLocked", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeBLocked.close() }

        let keyB2 = try #require(try storeBLocked.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        #expect(keyA != keyB2)
        storeBLocked.lockAllProtectedCollections()
        #expect(storeBLocked.vaultKeyManager.unlockedSymmetricKey == nil)

        do {
            _ = try storeBLocked.bulkImportArchive(archiveFromA, scheduleSync: false)
            let activeLocalKeyB = try storeBLocked.vaultKeyManager.resolveOrCreateActiveKey()
            storeBLocked.unlockedCollectionIDs.insert(vaultPhotosColA.id)
            try storeBLocked.reloadFromDatabase()

            let restoredPhotoDoc = try #require(storeBLocked.documentsByID[photoDocA.id])
            guard case .media(let restoredMediaRef) = restoredPhotoDoc.values[photoFieldA.id] else {
                Issue.record("Expected restored .media reference on Device B")
                return
            }
            let loadedBytes = try storeBLocked.mediaVault.loadImageData(
                for: restoredMediaRef,
                preferOriginal: true,
                isLockedDomain: true,
                decryptionKey: activeLocalKeyB
            )
            #expect(!loadedBytes.isEmpty)
        }
    }

    // MARK: - CURIO-005: bulkImportArchive Plaintext Media Leak Under Free Tier Cap

    @Test("CURIO-005: bulkImportArchive with freeTierCapPerCollection never writes truncated locked-collection media as plaintext on disk")
    @MainActor
    func curio005BulkImportArchiveFreeTierCapDoesNotLeakTruncatedLockedMediaInPlaintext() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-005")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let storePro = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("ProSource", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storePro.close() }

        let lockedCol = try storePro.createBlankCollection(name: "Locked Medical Photos", isLocked: true, scheduleSync: false)
        let imgField = try storePro.shortcutsUpsertField(in: lockedCol.id, name: "Photo", kind: .image)

        let doc1 = try #require(try storePro.createDocument(in: lockedCol.id, defaultTitle: "Scan 1", scheduleSync: false))
        let doc2 = try #require(try storePro.createDocument(in: lockedCol.id, defaultTitle: "Scan 2 (Truncated)", scheduleSync: false))

        let img1 = try Self.makeSolidPNGData(width: 10, height: 10, rgba: (10, 200, 100, 255))
        let img2 = try Self.makeSolidPNGData(width: 10, height: 10, rgba: (240, 20, 80, 255))
        try storePro.attachImageData(img1, filename: "scan1.png", to: doc1.id, fieldID: imgField.id, scheduleSync: false)
        try storePro.attachImageData(img2, filename: "scan2.png", to: doc2.id, fieldID: imgField.id, scheduleSync: false)

        let hydratedDoc1 = try #require(storePro.documentsByID[doc1.id])
        let hydratedDoc2 = try #require(storePro.documentsByID[doc2.id])
        guard case .media(let ref1) = hydratedDoc1.values[imgField.id],
              case .media(let ref2) = hydratedDoc2.values[imgField.id] else {
            Issue.record("Expected media references on source documents")
            return
        }
        #expect(ref1.sha256 != ref2.sha256)

        let archive = try storePro.makeEncryptedArchiveSnapshot()
        #expect(archive.mediaAssets?.count == 2)

        // Restore onto a Free-Tier workspace capped at 1 document per collection
        let storeFree = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("FreeDest", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeFree.close() }

        let didCap = try storeFree.bulkImportArchive(archive, freeTierCapPerCollection: 1, scheduleSync: false)
        #expect(didCap == true)

        // Check both hashes: whichever document was truncated by the cap, neither locked image may exist in the plaintext domain!
        let plainOrig1 = try storeFree.mediaVault.originalURL(for: ref1)
        let plainOrig2 = try storeFree.mediaVault.originalURL(for: ref2)
        let leakedPlaintextFiles = [plainOrig1, plainOrig2].filter { FileManager.default.fileExists(atPath: $0.path) }

        do {
            #expect(leakedPlaintextFiles.isEmpty)
        }
    }

    // MARK: - CURIO-006: Locked-Collection Downgrade via Plaintext JSON Archive Import

    @Test("CURIO-006: Importing a plaintext archive with isLocked=false cannot downgrade an existing locked collection while sibling vault session is active")
    @MainActor
    func curio006PlaintextArchiveCannotDowngradeLockedCollectionOrIndexCleartextFTS() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-006")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let lockedColA = try store.createBlankCollection(name: "Vault Alpha", isLocked: true, scheduleSync: false)
        let lockedColB = try store.createBlankCollection(name: "Vault Beta", isLocked: true, scheduleSync: false)
        let titleFieldA = try #require(store.fields(for: lockedColA.id).first(where: { $0.isPrimaryTitle }))
        let existingProtectedDoc = try #require(
            try store.createDocument(
                in: lockedColA.id,
                initialValues: [titleFieldA.id: .text("PreExistingClassifiedRecord")],
                scheduleSync: false
            )
        )

        // Lock all collections, then unlock ONLY Collection B so vaultKeyManager.isVaultKeyAvailable == true while Collection A remains locked
        store.lockAllProtectedCollections()
        _ = try store.vaultKeyManager.resolveOrCreateActiveKey()
        store.unlockedCollectionIDs = [lockedColB.id]
        try store.reloadFromDatabase()
        #expect(store.vaultKeyManager.isVaultKeyAvailable == true)
        #expect(store.isCollectionUnlocked(lockedColA) == false)

        // Craft an untrusted plaintext archive containing Collection A's UUID with isLocked = false
        var downgradedColA = lockedColA
        downgradedColA.isLocked = false
        let injectedDoc = DocumentRecord(
            collectionID: lockedColA.id,
            values: [titleFieldA.id: .text("DowngradeInjectedCleartextToken")]
        )
        let untrustedPlainArchive = CurioWorkspaceArchive(
            collections: [downgradedColA],
            picklists: [],
            fields: [titleFieldA],
            savedViews: [],
            documents: [injectedDoc]
        )

        _ = try? store.bulkImportArchive(untrustedPlainArchive, scheduleSync: false)

        // Simulate cold launch (volatile key cleared)
        store.lockAllProtectedCollections()
        let reloadedColA = try #require(store.collections.first(where: { $0.id == lockedColA.id }))
        let ftsHits = try store.database.searchDocumentIDsFTS(query: "DowngradeInjectedCleartextToken")

        do {
            #expect(reloadedColA.isLocked == true)
            #expect(ftsHits.isEmpty)
        }

        _ = existingProtectedDoc
    }

    // MARK: - CURIO-007: Destructive Pre-Commit App Group Spool Wiping & Policy Bypass

    @Test("CURIO-007: Draining spooled web clips while RAM-only vault is locked preserves spooled task files until SQLite commit succeeds")
    @MainActor
    func curio007SpoolDrainPreservesPendingFilesOnVaultLockedFailureAndEnforcesShortcutsPolicy() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-007")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let (defaults, suiteName) = Self.makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let onlinePolicy = CurioPrivacyPolicy(defaults: defaults)
        onlinePolicy.isOfflineModeEnabled = false

        let spoolDir = tmpDir.appendingPathComponent("AppGroupSpool", isDirectory: true)
        let queue = WebClipSpoolQueue(
            overrideDirectoryURL: spoolDir,
            overrideSymmetricKey: SymmetricKey(size: .bits256)
        )
        queue.syncOfflineModeFlag(isOffline: false)

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("Vault", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        // Enable RAM-Only Passphrase Mode and lock the Web Clips collection
        try store.vaultKeyManager.enableRAMOnlyPassphrase("ram-passphrase-2026", iterations: 10_000)
        var webClipsCol = try store.ensureWebClipsCollection()
        webClipsCol.isLocked = true
        try store.updateCollection(webClipsCol, scheduleSync: false)

        // Cold-launch locked state before user enters RAM-only passphrase
        store.lockAllProtectedCollections()
        #expect(store.vaultKeyManager.isRAMOnlyPassphraseMode == true)
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)

        try queue.enqueue(
            WebClipDraftPayload(
                title: "Critical Research Clip 1",
                urlString: "https://example.org/research-1",
                selectedText: "Must survive cold launch before passphrase entry"
            ),
            enforceSharedOfflineFlag: true
        )
        try queue.enqueue(
            WebClipDraftPayload(
                title: "Critical Research Clip 2",
                urlString: "https://example.org/research-2",
                selectedText: "Second queued clip"
            ),
            enforceSharedOfflineFlag: true
        )

        // Host app attempts cold-launch spool drain (swallowing error via try? as UI callers do)
        _ = try? store.drainPendingWebClipSpool(queue: queue, policy: onlinePolicy)

        // User now unlocks RAM-Only vault and drains pending clips
        try store.unlockVaultWithPassphraseOrKey("ram-passphrase-2026")
        _ = try store.drainPendingWebClipSpool(queue: queue, policy: onlinePolicy)

        do {
            #expect(store.documents(in: webClipsCol.id).count == 2)
        }

        // Also check ingestShareDocumentDraft against a collection whose external automation policy was set to .disabled
        let restrictedCol = try store.createBlankCollection(
            name: "Restricted HR",
            shortcutsPolicy: .disabled,
            scheduleSync: false
        )
        let restrictedTitleID = try #require(store.fields(for: restrictedCol.id).first(where: { $0.isPrimaryTitle })?.id)
        let bypassDraft = ShareDocumentDraftPayload(
            destination: .existingCollection(
                collectionID: restrictedCol.id,
                slotToFieldID: [.title: restrictedTitleID]
            ),
            inputs: ShareIncomingInputBundle(title: "Injected Into Disabled Collection")
        )
        let outcome = try store.ingestShareDocumentDraft(bypassDraft, scheduleSync: false)

        do {
            #expect(outcome.collection.id != restrictedCol.id)
        }
    }

    // MARK: - CURIO-008: Share Extension Pixel-Bomb Guard & CSV Spool Double-Base64 Amplification

    @Test("CURIO-008: WebClipMetadataParser.downsampleAndSanitizeImage rejects >12,000px pixel bombs and CSV spool avoids double-Base64 amplification")
    func curio008ShareExtensionDownsampleDimensionGuardAndCSVSpoolAmplification() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-008")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // 1. Image exceeding MediaVault.maxDimensionPixels (12,500 x 16) is rejected by MediaVault,
        //    and must likewise be rejected by WebClipMetadataParser.downsampleAndSanitizeImage before rasterization.
        let oversizedHeaderPNG = try Self.makeSolidPNGData(
            width: MediaVault.maxDimensionPixels + 500,
            height: 16
        )
        let mediaVault = try MediaVault(rootDirectory: tmpDir.appendingPathComponent("VaultMedia", isDirectory: true))
        #expect(throws: CurioSecurityError.imageDimensionsExceeded(MediaVault.maxDimensionPixels + 500, 16)) {
            _ = try mediaVault.ingestImageData(oversizedHeaderPNG, originalFilename: "wide-bomb.png")
        }

        do {
            let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(oversizedHeaderPNG)
            #expect(sanitized == nil)
        }

        // 2. CSV spool envelope amplification check: double-Base64-in-JSON inflates binary CSV bytes to ~1.78x on disk
        let spoolDir = tmpDir.appendingPathComponent("CSVSpool", isDirectory: true)
        let queue = WebClipSpoolQueue(
            overrideDirectoryURL: spoolDir,
            overrideSymmetricKey: SymmetricKey(size: .bits256)
        )
        var csvLines = ["Title,Category,Notes"]
        for idx in 0..<600 {
            csvLines.append("RowItem_\(idx),Hardware,PayloadSegment_\(idx)_0123456789ABCDEF")
        }
        let rawCSV = Data(csvLines.joined(separator: "\n").utf8)
        let draft = ShareCSVImportDraftPayload(suggestedName: "LargeShare", csvData: rawCSV)
        try queue.enqueueCSVImportDraft(draft)

        let csvSpoolSubdir = spoolDir.appendingPathComponent("PendingShareSpreadsheets", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: csvSpoolSubdir, includingPropertiesForKeys: [.fileSizeKey])
        let spooledFile = try #require(files.first(where: { $0.pathExtension == "curiocsvtask" }))
        let spooledBytes = try Data(contentsOf: spooledFile).count

        // Single AES-GCM binary or single-Base64 envelope stays <= 1.42x rawCSV.count; nested Base64-JSON inside Base64-JSON exceeds 1.75x.
        let maxSingleEncodeBytes = Int(Double(rawCSV.count) * 1.45)
        do {
            #expect(spooledBytes <= maxSingleEncodeBytes)
        }
    }

    // MARK: - CURIO-016: Share Extension loadSanitizedImagePayload URL Fallback SSRF & Security Scope

    @Test("CURIO-016: Share Extension image provider fallback enforces file-URL boundary, security-scoped access, and byte size cap")
    func curio016ShareExtensionImageFallbackEnforcesFileURLAndSecurityScope() throws {
        // Confirm CurioCore's NetworkBoundaryGuard rejects plaintext HTTP loopback image URLs
        let loopbackImageURL = try #require(URL(string: "http://127.0.0.1:8080/internal-probe.jpg"))
        #expect(throws: (any Error).self) {
            try NetworkBoundaryGuard.validateOutgoingHTTPSURL(loopbackImageURL, resolveDNS: false)
        }

        // Inspect CurioShareExtension's shared WebClipShareSheetUI.swift loadSanitizedImagePayload fallback
        let shareUIFile = Self.repoRootURL()
            .appendingPathComponent("Curio/ShareExtensionShared/WebClipShareSheetUI.swift")
        let source = try String(contentsOf: shareUIFile, encoding: .utf8)
        let startMarker = "private static func loadSanitizedImagePayload"
        let endMarker = "// MARK: - 2. Adaptive Share Sheet View"
        let startRange = try #require(source.range(of: startMarker))
        let endRange = try #require(source.range(of: endMarker, range: startRange.lowerBound..<source.endIndex))
        let methodBody = String(source[startRange.lowerBound..<endRange.lowerBound])

        do {
            #expect(methodBody.contains("isFileURL"))
            #expect(methodBody.contains("startAccessingSecurityScopedResource"))
            #expect(methodBody.contains("maxLoadedShareFileBytes"))
        }
    }

    // MARK: - CURIO-017: Fail-Open try? Vault Key Resolution Writes Unencrypted Media for Locked Collections

    @Test("CURIO-017: Image import paths fail closed when a locked collection's vault key is unavailable instead of degrading encryptionKey to nil")
    @MainActor
    func curio017LockedCollectionImageImportFailsClosedWithoutWritingPlaintextMedia() async throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-017")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        try store.vaultKeyManager.enableRAMOnlyPassphrase("strict-vault-pass-99", iterations: 10_000)
        let lockedCol = try store.createBlankCollection(name: "Classified Evidence", isLocked: true, scheduleSync: false)
        let imgField = try store.shortcutsUpsertField(in: lockedCol.id, name: "Evidence Photo", kind: .image)
        let doc = try #require(
            try store.createDocument(
                in: lockedCol.id,
                initialValues: [imgField.id: .text("https://images.example.org/classified.png")],
                scheduleSync: false
            )
        )

        // 1. Direct attachImageData after RAM-only vault auto-locks: shell doc remains in documentsByID,
        //    and `try? vaultKeyManager.resolveOrCreateActiveKey()` degrades encKey to `nil`, writing plaintext to Originals/!
        store.lockAllProtectedCollections()
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)

        let secretPNG = try Self.makeSolidPNGData(width: 12, height: 12, rgba: (200, 15, 45, 255))
        _ = try? store.attachImageData(secretPNG, filename: "classified-direct.png", to: doc.id, fieldID: imgField.id, scheduleSync: false)

        let originalsFiles = (try? FileManager.default.contentsOfDirectory(
            at: store.mediaVault.originalsDirectory,
            includingPropertiesForKeys: nil
        ))?.filter { !$0.lastPathComponent.hasPrefix(".") } ?? []
        let unencryptedOriginals = originalsFiles.filter { $0.pathExtension != "cenc" }

        do {
            #expect(unencryptedOriginals.isEmpty)
        }

        // 2. Mid-flight lock transition during hydratePendingRemoteImages must cancel activeRemoteImageHydrationTasks and avoid writing unattached blobs
        let (defaults, suiteName) = Self.makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let onlinePolicy = CurioPrivacyPolicy(defaults: defaults)
        onlinePolicy.isOfflineModeEnabled = false

        try store.unlockVaultWithPassphraseOrKey("strict-vault-pass-99")
        let remotePNG = try Self.makeSolidPNGData(width: 14, height: 14, rgba: (12, 222, 111, 255))

        let fetchStarted = AsyncStream<Void>.makeStream()
        let allowFetchReturn = AsyncStream<Void>.makeStream()
        store.customRemoteImageFetcher = { _ in
            fetchStarted.continuation.yield(())
            fetchStarted.continuation.finish()
            for await _ in allowFetchReturn.stream { break }
            return remotePNG
        }

        let hydrationDriver = Task { @MainActor in
            await store.hydratePendingRemoteImages(in: lockedCol.id, forceRetryFailed: true, policy: onlinePolicy)
        }
        for await _ in fetchStarted.stream { break }

        // Lock all protected collections while the remote image fetch is in flight
        store.lockAllProtectedCollections()
        let activeTaskStillRunningAfterLock = store.activeRemoteImageHydrationTasks[lockedCol.id] != nil
            && !(store.activeRemoteImageHydrationTasks[lockedCol.id]?.isCancelled ?? true)

        allowFetchReturn.continuation.yield(())
        allowFetchReturn.continuation.finish()
        _ = await hydrationDriver.value

        do {
            #expect(activeTaskStillRunningAfterLock == false)
        }
    }

    // MARK: - CURIO-018: MediaVault.writeIncomingSyncedMedia SHA-256, Extension & Image Bomb Bypass

    @Test("CURIO-018: MediaVault.writeIncomingSyncedMedia rejects forged SHA-256 digests, non-image extensions, and non-image payloads")
    func curio018WriteIncomingSyncedMediaValidatesDigestExtensionAndImagePayload() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-018")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let vault = try MediaVault(rootDirectory: tmpDir)
        let realPNG = try Self.makeSolidPNGData(width: 8, height: 8)
        let realSHA = SHA256.hash(data: realPNG).map { String(format: "%02x", $0) }.joined()

        // Forged asset claiming realSHA + ".html" extension while carrying arbitrary HTML/script bytes
        let forgedHTMLBytes = Data("<html><body>forged payload</body></html>".utf8)
        let forgedHTMLRef = MediaReference(
            sha256: realSHA,
            fileExtension: "html",
            originalFilename: "evil.html",
            width: 8,
            height: 8,
            byteSize: forgedHTMLBytes.count
        )

        do {
            #expect(throws: (any Error).self) {
                try vault.writeIncomingSyncedMedia(
                    reference: forgedHTMLRef,
                    thumbnailPlaintextBytes: nil,
                    originalPlaintextBytes: forgedHTMLBytes,
                    isLockedCollection: false,
                    encryptionKey: nil,
                    writeOriginals: true
                )
            }
        }

        // Forged asset poisoning realSHA.png with non-matching corrupt bytes before legitimate ingestion
        let poisonedPNGRef = MediaReference(
            sha256: realSHA,
            fileExtension: "png",
            originalFilename: "poison.png",
            width: 8,
            height: 8,
            byteSize: forgedHTMLBytes.count
        )
        do {
            #expect(throws: (any Error).self) {
                try vault.writeIncomingSyncedMedia(
                    reference: poisonedPNGRef,
                    thumbnailPlaintextBytes: nil,
                    originalPlaintextBytes: forgedHTMLBytes,
                    isLockedCollection: false,
                    encryptionKey: nil,
                    writeOriginals: true
                )
            }
        }
    }

    // MARK: - CURIO-019: Multi-Frame Decompression Bomb, Fail-Open EXIF/GPS, and GIF Timing Loss

    @Test("CURIO-019: MediaVault.ingestImageData validates dimensions across non-zero frames, preserves GIF frame delay metadata, and never fails open on metadata stripping")
    func curio019MultiFrameDimensionValidationAndMetadataStrippingFailClosed() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-019")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let vault = try MediaVault(rootDirectory: tmpDir)

        // 1. Multi-page TIFF with 8x8 page 0 and 12,500x16 page 1 (> maxDimensionPixels = 12,000)
        let multiPageBombTIFF = try Self.makeTwoPageTIFFWithOversizedSecondPage()
        do {
            #expect(throws: (any Error).self) {
                _ = try vault.ingestImageData(
                    multiPageBombTIFF,
                    originalFilename: "multipage-bomb.tiff",
                    stripMetadata: true
                )
            }
        }

        // 2. Valid 2-frame animated GIF with 0.42s frame delay: stripSensitiveMetadata drops kCGImagePropertyGIFDictionary timing
        let timedGIF = try Self.makeTwoFrameGIFWithTimingMetadata()
        let ref = try vault.ingestImageData(timedGIF, originalFilename: "anim.gif", stripMetadata: true)
        let storedGIF = try vault.loadImageData(for: ref, preferOriginal: true, decryptionKey: nil)
        let storedSrc = try #require(CGImageSourceCreateWithData(storedGIF as CFData, nil))
        let frame0Props = (CGImageSourceCopyPropertiesAtIndex(storedSrc, 0, nil) as? [CFString: Any]) ?? [:]
        let gifDict = frame0Props[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let preservedDelay = (gifDict?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gifDict?[kCGImagePropertyGIFDelayTime] as? Double)

        do {
            let delay = try #require(preservedDelay)
            #expect(abs(delay - 0.42) < 0.05)
        }

        // 3. Fail-open GPS persistence when a 2-image TIFF has GPS EXIF on frame 0 and corrupt pixel data on frame 1
        let framePNG = try Self.makeSolidPNGData(width: 8, height: 8, rgba: (60, 120, 180, 255))
        let src = try #require(CGImageSourceCreateWithData(framePNG as CFData, nil))
        let cg = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
        let tiffOut = NSMutableData()
        let tiffDest = try #require(
            CGImageDestinationCreateWithData(tiffOut, UTType.tiff.identifier as CFString, 2, nil)
        )
        let gpsProps: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 37.3349,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 122.0090,
                kCGImagePropertyGPSLongitudeRef: "W"
            ]
        ]
        CGImageDestinationAddImage(tiffDest, cg, gpsProps as CFDictionary)
        let bigPNG = try Self.makeSolidPNGData(width: 64, height: 64, rgba: (180, 60, 120, 255))
        let bigSrc = try #require(CGImageSourceCreateWithData(bigPNG as CFData, nil))
        let bigCG = try #require(CGImageSourceCreateImageAtIndex(bigSrc, 0, nil))
        CGImageDestinationAddImage(tiffDest, bigCG, nil)
        #expect(CGImageDestinationFinalize(tiffDest))

        // Corrupt/truncate trailing bytes of frame 1 while keeping IFD0 header and GPS tags readable
        let validTIFF = tiffOut as Data
        let truncatedTIFF = validTIFF.prefix(max(1, validTIFF.count - 512))
        if let probeSrc = CGImageSourceCreateWithData(truncatedTIFF as CFData, nil),
           CGImageSourceGetCount(probeSrc) >= 2,
           MediaVault.stripSensitiveMetadata(from: probeSrc, fallbackData: Data(truncatedTIFF)) == nil {
            do {
                if let savedRef = try? vault.ingestImageData(Data(truncatedTIFF), originalFilename: "gps-leak.tiff", stripMetadata: true) {
                    let diskBytes = try vault.loadImageData(for: savedRef, preferOriginal: true, decryptionKey: nil)
                    let diskSrc = try #require(CGImageSourceCreateWithData(diskBytes as CFData, nil))
                    let diskProps = (CGImageSourceCopyPropertiesAtIndex(diskSrc, 0, nil) as? [CFString: Any]) ?? [:]
                    #expect(diskProps[kCGImagePropertyGPSDictionary] == nil)
                }
            }
        }
    }

    // MARK: - CURIO-020: Premature Deletion of Shared Media Blobs & Missing Orphan Cleanup

    @Test("CURIO-020: Rejecting a tiny remote image on Document B does not wipe Document A's shared SHA-256 blob, and deleting documents cleans up orphaned plaintext media")
    @MainActor
    func curio020SharedContentAddressedMediaPreservedAndOrphanedPlaintextCleanedUp() async throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-020")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let (defaults, suiteName) = Self.makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let onlinePolicy = CurioPrivacyPolicy(defaults: defaults)
        onlinePolicy.isOfflineModeEnabled = false

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Design Swatches", isLocked: false, scheduleSync: false)
        let imgField = try store.shortcutsUpsertField(in: col.id, name: "Swatch", kind: .image)

        // 1. Document A attaches a 1x1 PNG swatch directly
        let swatch1x1 = try Self.makeSolidPNGData(width: 1, height: 1, rgba: (255, 149, 0, 255))
        let docA = try #require(try store.createDocument(in: col.id, defaultTitle: "Orange Swatch", scheduleSync: false))
        try store.attachImageData(swatch1x1, filename: "swatch.png", to: docA.id, fieldID: imgField.id, scheduleSync: false)

        let hydratedA = try #require(store.documentsByID[docA.id])
        guard case .media(let sharedRef) = hydratedA.values[imgField.id] else {
            Issue.record("Expected 1x1 swatch MediaReference on Document A")
            return
        }
        #expect((try? store.mediaVault.loadImageData(for: sharedRef, preferOriginal: true, decryptionKey: nil)) != nil)

        // Document B hydrates a remote image returning the exact same 1x1 PNG bytes:
        // downloadAndIngestSingleRemoteImage rejects <2x2 AFTER ingestImageData and calls deleteUnreferencedMedia(ref), wiping Document A's file!
        let docB = try #require(
            try store.createDocument(
                in: col.id,
                initialValues: [imgField.id: .text("https://cdn.example.org/pixel.png")],
                defaultTitle: "Remote Pixel",
                scheduleSync: false
            )
        )
        _ = docB
        store.customRemoteImageFetcher = { _ in swatch1x1 }
        _ = await store.hydratePendingRemoteImages(in: col.id, forceRetryFailed: true, policy: onlinePolicy)

        do {
            let loadedDocABytes = try store.mediaVault.loadImageData(
                for: sharedRef,
                preferOriginal: true,
                decryptionKey: nil
            )
            #expect(!loadedDocABytes.isEmpty)
        }

        // 2. Replace/delete an 8x8 photo and lock collection: orphaned plaintext file remains in Originals/
        let photoOld = try Self.makeSolidPNGData(width: 8, height: 8, rgba: (50, 60, 200, 255))
        let docC = try #require(try store.createDocument(in: col.id, defaultTitle: "Replaced Photo", scheduleSync: false))
        try store.attachImageData(photoOld, filename: "old.png", to: docC.id, fieldID: imgField.id, scheduleSync: false)
        guard case .media(let orphanRef) = store.documentsByID[docC.id]?.values[imgField.id] else {
            Issue.record("Expected old photo MediaReference")
            return
        }
        let orphanPlainURL = try store.mediaVault.originalURL(for: orphanRef)
        #expect(FileManager.default.fileExists(atPath: orphanPlainURL.path))

        try store.deleteDocuments(ids: [docC.id], recordUndo: false, scheduleSync: false)
        var lockedCopy = try #require(store.collections.first(where: { $0.id == col.id }))
        lockedCopy.isLocked = true
        try store.updateCollection(lockedCopy, scheduleSync: false)
        try store.database.compactAndWipeFreeSpace()

        do {
            #expect(!FileManager.default.fileExists(atPath: orphanPlainURL.path))
        }
    }

    // MARK: - CURIO-021: Self-Referential Foreign Key Ordering Violation on Sub-Collection Archive Restore

    @Test("CURIO-021: Restoring an archive with 0-based sub-collection sortOrder or omitted locked parent succeeds without FOREIGN KEY constraint failure")
    @MainActor
    func curio021ArchiveRestoreHandlesSubCollectionSortOrderingAndOmittedLockedParent() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-021")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let storeSource = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("Source", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeSource.close() }

        // 1. Root "Personal" (sortOrder = 0), Root "Work" (sortOrder = 1), Child "Clients" (sortOrder = 0, parentID = Work.id)
        var personal = try storeSource.createBlankCollection(name: "Personal", scheduleSync: false)
        personal.sortOrder = 0
        try storeSource.updateCollection(personal, scheduleSync: false)

        var work = try storeSource.createBlankCollection(name: "Work", scheduleSync: false)
        work.sortOrder = 1
        try storeSource.updateCollection(work, scheduleSync: false)

        var clients = try storeSource.createBlankCollection(name: "Clients", parentID: work.id, scheduleSync: false)
        clients.sortOrder = 0
        try storeSource.updateCollection(clients, scheduleSync: false)

        // Reload so fetchAllCollections() sorts globally by `sort_order ASC` -> [Personal(0), Clients(0, parent=Work), Work(1)]
        try storeSource.reloadFromDatabase()
        let fullArchive = try storeSource.makeEncryptedArchiveSnapshot()
        let clientsIdx = try #require(fullArchive.collections.firstIndex(where: { $0.id == clients.id }))
        let workIdx = try #require(fullArchive.collections.firstIndex(where: { $0.id == work.id }))
        #expect(clientsIdx < workIdx)

        let storeCleanA = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("RestoreFull", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeCleanA.close() }

        do {
            _ = try storeCleanA.bulkImportArchive(fullArchive, scheduleSync: false)
            #expect(storeCleanA.collections.count == 3)
        }

        // 2. Partial plaintext export where parent collection is locked (omitted) while child collection is unlocked
        var lockedParent = try storeSource.createBlankCollection(name: "Locked Parent", isLocked: true, scheduleSync: false)
        lockedParent.sortOrder = 2
        try storeSource.updateCollection(lockedParent, scheduleSync: false)

        _ = try storeSource.createBlankCollection(
            name: "Unlocked Child Of Locked Parent",
            parentID: lockedParent.id,
            isLocked: false,
            scheduleSync: false
        )
        try storeSource.reloadFromDatabase()

        let plainArchiveData = try storeSource.exportPlaintextArchiveData()
        let decodedPlain = try CSVAndJSONCodec.decodeWorkspaceArchive(plainArchiveData)

        let storeCleanB = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("RestorePlain", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeCleanB.close() }

        do {
            _ = try storeCleanB.bulkImportArchive(decodedPlain, scheduleSync: false)
            #expect(storeCleanB.collections.contains(where: { $0.name == "Unlocked Child Of Locked Parent" }))
        }
    }

    // MARK: - CURIO-025: Sandboxed macOS Blind Mailbox Security-Scoped Bookmark Persistence

    @Test("CURIO-025: macOS Blind Mailbox folder chooser and WorkspaceStore sync persist and resolve security-scoped bookmarks")
    func curio025MacOSBlindMailboxPersistsAndResolvesSecurityScopedBookmark() throws {
        let modalsFile = Self.repoRootURL()
            .appendingPathComponent("Curio/Views/Modals/ProSecurityAndSyncModals.swift")
        let workspaceStoreFile = Self.repoRootURL()
            .appendingPathComponent("Curio/ViewModels/WorkspaceStore.swift")

        let modalsSource = try String(contentsOf: modalsFile, encoding: .utf8)
        let storeSource = try String(contentsOf: workspaceStoreFile, encoding: .utf8)

        let chooserStart = try #require(modalsSource.range(of: "private func chooseBlindMailboxFolder()"))
        let chooserEnd = try #require(
            modalsSource.range(of: "public struct LocalDiagnosticsReportSheet", range: chooserStart.lowerBound..<modalsSource.endIndex)
        )
        let chooserBody = String(modalsSource[chooserStart.lowerBound..<chooserEnd.lowerBound])

        let syncStart = try #require(storeSource.range(of: "public func synchronizeLinkedDevicesNow"))
        let syncEnd = try #require(
            storeSource.range(of: "public func unlinkPeerDevice", range: syncStart.lowerBound..<storeSource.endIndex)
        )
        let syncBody = String(storeSource[syncStart.lowerBound..<syncEnd.lowerBound])

        do {
            #expect(chooserBody.contains("blindMailboxBookmarkData"))
            #expect(chooserBody.contains("withSecurityScope"))
            #expect(syncBody.contains("blindMailboxBookmarkData"))
            #expect(syncBody.contains("startAccessingSecurityScopedResource"))
        }
    }

    // MARK: - CURIO-042: Intra-Batch Duplicate Collision in planSpreadsheetUpsert

    @Test("CURIO-042: Intra-batch duplicate rows in planSpreadsheetUpsert and upsertSpreadsheetData retain final row values without duplicate UUID clobbering")
    @MainActor
    func curio042IntraBatchDuplicateRowDoesNotEmitDuplicateUUIDOrClobberWithStaleRow1() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-042")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Vendor Contracts", scheduleSync: false)
        let stageField = try store.shortcutsUpsertField(in: col.id, name: "Stage", kind: .text)
        let amountField = try store.shortcutsUpsertField(in: col.id, name: "Amount", kind: .integer)

        let csv = """
        Title,Stage,Amount
        Acme Hosting,Initial,10
        Acme Hosting,Final,25
        """
        let plan = try store.upsertSpreadsheetData(Data(csv.utf8), into: col.id, addNewColumns: false, scheduleSync: false)

        let insertedIDs = Set(plan.insertedDocuments.map(\.id))
        let updatedIDs = Set(plan.updatedDocuments.map(\.id))
        let docs = store.documents(in: col.id)
        let acmeDoc = try #require(docs.first)

        do {
            #expect(insertedIDs.isDisjoint(with: updatedIDs))
            #expect(acmeDoc.values[stageField.id] == .text("Final"))
            #expect(acmeDoc.values[amountField.id] == .integer(25))
        }
    }

    // MARK: - CURIO-043: upsertSpreadsheetData Schema Atomicity, Forward Intra-Batch Links & HLC Over-Stamping

    @Test("CURIO-043: upsertSpreadsheetData rolls back created schema fields on document failure, preserves forward intra-batch links, and only bumps HLCs on changed fields")
    @MainActor
    func curio043UpsertSpreadsheetAtomicityForwardLinksAndDiffedHLCStamps() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-043")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        // 1. Over-stamping sync HLCs on untouched columns
        let col = try store.createBlankCollection(name: "Infrastructure", scheduleSync: false)
        let ownerField = try store.shortcutsUpsertField(in: col.id, name: "Owner", kind: .text)
        let costField = try store.shortcutsUpsertField(in: col.id, name: "Cost", kind: .integer)
        let nextLinkField = try store.shortcutsUpsertField(
            in: col.id,
            name: "Next Step",
            kind: .documentReference,
            targetCollectionID: col.id
        )

        let serverDoc = try store.createDocumentWithNamedFields(
            in: col.id,
            primaryTitle: "Edge Router",
            namedFields: ["Owner": "Alice", "Cost": "50"]
        )
        let hlcBefore = try store.database.fetchFieldHLCMap(for: serverDoc.id)
        let ownerHLCBefore = try #require(hlcBefore[ownerField.id])
        let costHLCBefore = try #require(hlcBefore[costField.id])

        // Sync a 2-column CSV updating ONLY Cost (Owner is untouched)
        let partialUpdateCSV = """
        Title,Cost
        Edge Router,75
        """
        _ = try store.upsertSpreadsheetData(Data(partialUpdateCSV.utf8), into: col.id, addNewColumns: false, scheduleSync: false)
        let hlcAfter = try store.database.fetchFieldHLCMap(for: serverDoc.id)
        let ownerHLCAfter = try #require(hlcAfter[ownerField.id])
        let costHLCAfter = try #require(hlcAfter[costField.id])
        #expect(costHLCAfter != costHLCBefore)

        do {
            #expect(ownerHLCAfter == ownerHLCBefore)
        }

        // 2. Forward intra-batch .documentReference link (Row 1 links to newly inserted Row 2 in the same CSV batch)
        let forwardLinkCSV = """
        Short ID,Title,Next Step
        PHAS01,Phase Alpha,PHAS02
        PHAS02,Phase Beta,
        """
        _ = try store.upsertSpreadsheetData(Data(forwardLinkCSV.utf8), into: col.id, addNewColumns: false, scheduleSync: false)
        let phaseAlpha = try #require(store.documents(in: col.id).first(where: { $0.shortID == "PHAS01" }))
        let phaseBeta = try #require(store.documents(in: col.id).first(where: { $0.shortID == "PHAS02" }))

        do {
            #expect(phaseAlpha.values[nextLinkField.id] == .documentRef(phaseBeta.id))
        }

        // 3. Schema field leak when bulkUpsertDocuments fails mid-import
        var auxDB: OpaquePointer?
        #expect(sqlite3_open(store.database.databaseURL.path, &auxDB) == SQLITE_OK)
        defer {
            if let auxDB {
                _ = sqlite3_exec(auxDB, "DROP TRIGGER IF EXISTS audit_abort_doc_insert;", nil, nil, nil)
                sqlite3_close(auxDB)
            }
        }
        #expect(
            sqlite3_exec(
                auxDB,
                "CREATE TRIGGER audit_abort_doc_insert BEFORE INSERT ON documents BEGIN SELECT RAISE(ABORT, 'simulated failure'); END;",
                nil,
                nil,
                nil
            ) == SQLITE_OK
        )

        let failingNewColCSV = """
        Title,LeakedNewColumn
        BrandNewRecord,ShouldRollback
        """
        #expect(throws: (any Error).self) {
            _ = try store.upsertSpreadsheetData(Data(failingNewColCSV.utf8), into: col.id, addNewColumns: true, scheduleSync: false)
        }
        _ = sqlite3_exec(auxDB, "DROP TRIGGER IF EXISTS audit_abort_doc_insert;", nil, nil, nil)

        let inMemoryHasLeakedField = store.fields(for: col.id).contains(where: { $0.name == "LeakedNewColumn" })
        let sqliteHasLeakedField = try store.database.fetchAllFields().contains(where: { $0.name == "LeakedNewColumn" })

        do {
            #expect(!inMemoryHasLeakedField)
            #expect(!sqliteHasLeakedField)
        }
    }

    // MARK: - CURIO-044: Cross-Collection Short ID Collision Desynchronizes Memory From SQLite

    @Test("CURIO-044: Cross-collection Short ID collision in upsertSpreadsheetData maintains workspace-global unique 6-char Short IDs in sync between memory and SQLite")
    @MainActor
    func curio044CrossCollectionShortIDCollisionKeepsInMemoryAndSQLiteSynchronized() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-044")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let colA = try store.createBlankCollection(name: "Collection A", scheduleSync: false)
        let colB = try store.createBlankCollection(name: "Collection B", scheduleSync: false)

        let docA = try #require(try store.createDocument(in: colA.id, defaultTitle: "Original Owner", scheduleSync: false))
        let collidingShortID = docA.shortID
        #expect(collidingShortID.count == 6)

        let csvForColB = """
        Short ID,Title
        \(collidingShortID),Imported Into Collection B
        """
        _ = try store.upsertSpreadsheetData(Data(csvForColB.utf8), into: colB.id, addNewColumns: false, scheduleSync: false)

        let inMemoryDocB = try #require(store.documents(in: colB.id).first)
        let (sqliteDocs, _) = try store.database.fetchAllDocuments()
        let sqliteDocB = try #require(sqliteDocs.first(where: { $0.id == inMemoryDocB.id }))

        do {
            #expect(inMemoryDocB.shortID != collidingShortID)
            #expect(inMemoryDocB.shortID == sqliteDocB.shortID)
            #expect(sqliteDocB.shortID.count == 6)
        }
    }

    // MARK: - Cross-Boundary Importing Tests (CURIO-002, CURIO-003, CURIO-011, CURIO-014, CURIO-015, CURIO-026..036, CURIO-041, CURIO-045..052)

    @Test("CURIO-002 (Importing): Restoring an encrypted .curioarchive >25 MB decompressed JSON succeeds and bulkImportArchive stamps field_hlc for sync")
    @MainActor
    func curio002EncryptedArchiveRestoreAbove25MBDecompressedAndPostRestoreHLCStamps() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-002")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // 1. Build a compressible ~26 MB workspace archive (compressed .curioarchive is <100 KB, decompressed JSON >25 MB)
        let col = CollectionSchema(name: "Large Notes Backup")
        let titleField = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let bodyField = FieldDefinition(collectionID: col.id, name: "Body", kind: .multilineText, sortOrder: 1)
        let largeText = String(repeating: "A", count: 26 * 1024 * 1024)
        let largeDoc = DocumentRecord(
            collectionID: col.id,
            values: [
                titleField.id: .text("26MB Archive Note"),
                bodyField.id: .text(largeText)
            ]
        )
        let largeArchive = CurioWorkspaceArchive(
            collections: [col],
            picklists: [],
            fields: [titleField, bodyField],
            savedViews: [],
            documents: [largeDoc]
        )

        let encryptedBytes = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(
            largeArchive,
            secret: "archive-secret-2026",
            iterations: 10_000
        )
        #expect(encryptedBytes.count < CSVAndJSONCodec.maxImportBytes)

        do {
            let decoded = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(encryptedBytes, secret: "archive-secret-2026")
            #expect(decoded.documents.count == 1)
        }

        // 2. Post-restore field_hlc stamps on bulkImportArchive(scheduleSync: true)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let smallDoc = DocumentRecord(
            collectionID: col.id,
            values: [titleField.id: .text("Restored Record"), bodyField.id: .text("Must survive peer sync")]
        )
        let smallArchive = CurioWorkspaceArchive(
            collections: [col],
            picklists: [],
            fields: [titleField, bodyField],
            savedViews: [],
            documents: [smallDoc]
        )
        _ = try store.bulkImportArchive(smallArchive, scheduleSync: true)
        let hlcAfterRestore = try store.database.fetchFieldHLCMap(for: smallDoc.id)

        do {
            #expect(!hlcAfterRestore.isEmpty)
        }
    }

    @Test("CURIO-003 (Importing): Snapshot created while RAM-only vault is locked must fail closed rather than wiping protected collection values on restore")
    @MainActor
    func curio003RAMOnlyLockedBackupRestoreDoesNotWipeProtectedCollectionFields() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-003")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        try store.vaultKeyManager.enableRAMOnlyPassphrase("ram-backup-pass", iterations: 10_000)
        let lockedCol = try store.createBlankCollection(name: "Tax Records", isLocked: true, scheduleSync: false)
        let titleField = try #require(store.fields(for: lockedCol.id).first(where: { $0.isPrimaryTitle }))
        let doc = try #require(
            try store.createDocument(
                in: lockedCol.id,
                initialValues: [titleField.id: .text("2026 W-2 Statement")],
                scheduleSync: false
            )
        )

        // Lock RAM-Only vault, export snapshot, unlock, and restore snapshot
        store.lockAllProtectedCollections()

        do {
            #expect(throws: CurioSecurityError.vaultLocked) {
                _ = try store.makeEncryptedArchiveSnapshot()
            }
            try store.unlockVaultWithPassphraseOrKey("ram-backup-pass")
            let snapshot = try store.makeEncryptedArchiveSnapshot()
            _ = try store.bulkImportArchive(snapshot, scheduleSync: false)
            let restored = try #require(store.documentsByID[doc.id])
            #expect(restored.values[titleField.id] == .text("2026 W-2 Statement"))
        }
    }

    @Test("CURIO-011 (Importing): Importing TSV/CSV spreadsheet rows with unquoted mid-cell inch marks preserves subsequent rows")
    @MainActor
    func curio011ImportSpreadsheetWithMidCellUnquotedQuotePreservesSubsequentRows() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-011")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let tsv = "Title\tSpec\nStudio Display\t27\" 5K Retina\nMacBook Pro\t16-inch M4"
        let imported = try store.importCSVDataAsCollection(Data(tsv.utf8), suggestedName: "Displays", scheduleSync: false)
        let importedDocs = store.documents(in: imported.collection.id)

        do {
            #expect(importedDocs.count == 2)
        }
    }

    @Test("CURIO-014 & CURIO-015 (Importing): Remote image import SSRF blocklists cover 198.18.0.0/15, IPv4-compatible IPv6, local NAT64, and cross-port/query redirect sanitization")
    func curio014And015NetworkBoundaryBlocklistAndRedirectSanitizationForImports() async throws {
        do {
            #expect(NetworkBoundaryGuard.isBlockedIPv4("198.18.0.1") == true)
            #expect(NetworkBoundaryGuard.isBlockedIPv6("::127.0.0.1") == true)
            #expect(NetworkBoundaryGuard.isBlockedIPv6("64:ff9b:1:ff::8.8.8.8") == true)
        }

        let (defaults, suiteName) = Self.makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let onlinePolicy = CurioPrivacyPolicy(defaults: defaults)
        onlinePolicy.isOfflineModeEnabled = false

        let delegate = RedirectValidatingDelegate(policy: onlinePolicy)
        let originURL = try #require(URL(string: "https://93.184.216.34:8443/fetch?api_key=TEST_KEY_123"))
        let crossPortURL = try #require(URL(string: "https://93.184.216.34:9443/fetch?api_key=TEST_KEY_123"))
        let http302 = try #require(
            HTTPURLResponse(url: originURL, statusCode: 302, httpVersion: "HTTP/1.1", headerFields: ["Location": crossPortURL.absoluteString])
        )
        var nextReq = URLRequest(url: crossPortURL)
        nextReq.setValue("Bearer TEST_HEADER_CRED", forHTTPHeaderField: "Authorization")

        let dummySession = URLSession(configuration: .ephemeral)
        defer { dummySession.finishTasksAndInvalidate() }
        let dummyTask = dummySession.dataTask(with: originURL)
        defer { dummyTask.cancel() }

        final class BoxedRedirectRequest: @unchecked Sendable {
            var value: URLRequest?
        }
        let redirectBox = BoxedRedirectRequest()
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            delegate.urlSession(dummySession, task: dummyTask, willPerformHTTPRedirection: http302, newRequest: nextReq) { sanitized in
                redirectBox.value = sanitized
                cont.resume()
            }
        }

        do {
            let sanitized = try #require(redirectBox.value)
            #expect(sanitized.value(forHTTPHeaderField: "Authorization") == nil)
            #expect(sanitized.url?.query?.contains("api_key=") != true)
        }
    }

    @Test("CURIO-026, CURIO-027 & CURIO-028 (Importing): Web image & logo discovery attaches bearer token, isolates custom proxy queries, and respects disabled Brandfetch provider")
    func curio026To028WebImageImportAuthIsolationAndProviderGating() async throws {
        // CURIO-026: makeBraveImageSearchRequest drops workerBearerToken
        let proxyURL = try #require(URL(string: "https://proxy.example.org"))
        let req = try WebImageDiscoveryService.makeBraveImageSearchRequest(
            query: "lunar lander",
            apiKey: nil,
            workerProxyBaseURL: proxyURL,
            workerBearerToken: "TEST_PRO_JWS_BEARER"
        )
        do {
            #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer TEST_PRO_JWS_BEARER")
        }

        // CURIO-027: Custom self-hosted proxy or BYOK Brave key must restrict attempts exclusively to user endpoint without appending default Curio workers
        let (defaults, suiteName) = Self.makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let secrets = InMemorySecretStore()
        let cipher = SecretFieldCipher(store: secrets)
        try cipher.saveAPIKey("https://my-private-proxy.example.org", for: .catalogProxyBaseURL)

        let discoverySourceFile = Self.repoRootURL()
            .appendingPathComponent("Packages/CurioCore/Sources/CurioCore/Catalog/WebImageDiscoveryService.swift")
        let discoverySource = try String(contentsOf: discoverySourceFile, encoding: .utf8)
        let fnStart = try #require(discoverySource.range(of: "private func searchGeneralWebImages"))
        let fnEnd = try #require(
            discoverySource.range(of: "public static func makeBraveImageSearchRequest", range: fnStart.lowerBound..<discoverySource.endIndex)
        )
        let fnBody = String(discoverySource[fnStart.lowerBound..<fnEnd.lowerBound])
        let unconditionalDefaultAppendPattern = #"if directBraveKey != nil \|\| customWorkerProxy != nil \{[\s\S]*?\}\s*for defaultProxy in"#
        let appendsDefaultsUnconditionally = fnBody.range(of: unconditionalDefaultAppendPattern, options: .regularExpression) != nil

        do {
            #expect(appendsDefaultsUnconditionally == false)
        }

        // CURIO-028: Cancelled Task calling downloadAndIngest swallows cancellation and cascades across all fallback URLs (0 network packets via blocked IPv4 literals)
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-028")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let vault = try MediaVault(rootDirectory: tmpDir)

        let onlinePolicy = CurioPrivacyPolicy(defaults: defaults)
        onlinePolicy.isOfflineModeEnabled = false
        onlinePolicy.clearOutboundRequestLog()
        let onlineDiscovery = WebImageDiscoveryService(cipher: cipher, policy: onlinePolicy)
        let candidate = WebImageCandidate(
            id: "cancel-cascade",
            title: "Cover",
            subtitle: "Test",
            sourceName: "Test",
            previewURL: try #require(URL(string: "https://127.0.0.2/preview.png")),
            downloadURL: try #require(URL(string: "https://127.0.0.1/full.png")),
            fallbackURLs: [try #require(URL(string: "https://127.0.0.3/fallback.png"))],
            aspectStyle: .square
        )

        let cancelledTask = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await onlineDiscovery.downloadAndIngest(candidate, into: vault, encryptionKey: nil)
        }
        _ = try? await cancelledTask.value

        do {
            #expect(onlinePolicy.recentOutboundRequests.count <= 1)
        }
    }

    @Test("CURIO-032, CURIO-033 & CURIO-036 (Importing): Plaintext archive media integrity, pending remote image preservation on move/dictionary import, and reciprocal inverse policy guard")
    @MainActor
    func curio032And033And036ArchiveMediaPendingRemoteURLMoveAndReciprocalPolicy() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-032-036")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let storeA = try CurioVaultSessionStore(
            storageRootURL: tmpDir.appendingPathComponent("StoreA", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeA.close() }

        // CURIO-032: Export plaintext JSON archive for an unlocked collection with Custom REST token + local MediaVault image, then restore onto StoreB
        var booksCol = try storeA.createBlankCollection(
            name: "Books",
            autoFillEnabled: true,
            catalogCategory: .customREST,
            scheduleSync: false
        )
        booksCol.customCatalogConfig = CustomRESTCatalogConfig(
            endpointTemplate: "https://catalog.example.org/search?token=TEST_ENDPOINT_CRED_99&q={{query}}",
            resultsArrayPath: "items",
            titlePath: "title"
        )
        try storeA.updateCollection(booksCol, scheduleSync: false)
        let coverField = try storeA.shortcutsUpsertField(in: booksCol.id, name: "Cover", kind: .image)
        let bookDoc = try #require(try storeA.createDocument(in: booksCol.id, defaultTitle: "Clean Architecture", scheduleSync: false))
        let coverPNG = try Self.makeSolidPNGData(width: 10, height: 10, rgba: (30, 90, 200, 255))
        try storeA.attachImageData(coverPNG, filename: "cover.png", to: bookDoc.id, fieldID: coverField.id, scheduleSync: false)

        let plainJSON = try storeA.exportPlaintextArchiveData()
        let plainText = String(decoding: plainJSON, as: UTF8.self)
        do {
            #expect(!plainText.contains("TEST_ENDPOINT_CRED_99"))
            let decoded = try CSVAndJSONCodec.decodeWorkspaceArchive(plainJSON)
            #expect(decoded.mediaAssets?.isEmpty == false)
        }

        // CURIO-033: Moving an offline-imported document with a pending remote image URL to a collection with differently named .image field
        let sourcePendingCol = try storeA.createBlankCollection(name: "Wishlist", scheduleSync: false)
        let srcImgField = try storeA.shortcutsUpsertField(in: sourcePendingCol.id, name: "Artwork", kind: .image)
        let destPendingCol = try storeA.createBlankCollection(name: "Purchased", scheduleSync: false)
        let dstImgField = try storeA.shortcutsUpsertField(in: destPendingCol.id, name: "Photo", kind: .image)

        let pendingDoc = try #require(
            try storeA.createDocument(
                in: sourcePendingCol.id,
                initialValues: [srcImgField.id: .text("https://cdn.example.org/camera.jpg")],
                defaultTitle: "Mirrorless Camera",
                scheduleSync: false
            )
        )
        let movedDoc = try #require(try storeA.moveDocument(pendingDoc.id, toCollectionID: destPendingCol.id, scheduleSync: false))
        do {
            #expect(movedDoc.values[dstImgField.id] == .text("https://cdn.example.org/camera.jpg"))
        }

        // CURIO-033 (inline data URI via shortcutsUpdateDocumentWithDictionaryJSON):
        let inlineBase64 = coverPNG.base64EncodedString()
        let dictUpdate = try JSONSerialization.data(withJSONObject: ["Photo": "data:image/png;base64,\(inlineBase64)"])
        let afterDictDoc = try storeA.shortcutsUpdateDocumentWithDictionaryJSON(docID: movedDoc.id, jsonData: dictUpdate)
        do {
            if case .media = afterDictDoc.values[dstImgField.id] {
                #expect(Bool(true))
            } else {
                Issue.record("Expected inline data:image URI to be ingested as .media(MediaReference)")
            }
        }

        // CURIO-036: shortcutsUpsertField injects reciprocal .inverseRelationship into a target collection with shortcutsPolicy == .disabled
        let disabledTargetCol = try storeA.createBlankCollection(
            name: "Compensation Vault",
            shortcutsPolicy: .disabled,
            scheduleSync: false
        )
        _ = try storeA.shortcutsUpsertField(
            in: sourcePendingCol.id,
            name: "Comp Ref",
            kind: .documentReference,
            targetCollectionID: disabledTargetCol.id,
            createReciprocalInverse: true
        )
        let injectedInverse = storeA.fields(for: disabledTargetCol.id).contains(where: { $0.kind == .inverseRelationship })
        do {
            #expect(!injectedInverse)
        }
    }

    @Test("CURIO-041 & CURIO-051 (Importing): Date import handles localized Shortcuts date+time tokens without erasing existing dates and parses 2-digit CSV years in the 2000s")
    @MainActor
    func curio041And051DateImportLocalizedDateTimeAndTwoDigitYearParsing() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-041-051")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Smart Home Sensors", scheduleSync: false)
        let dateField = try store.shortcutsUpsertField(in: col.id, name: "Last Battery Swap", kind: .date)

        let doc = try store.createDocumentWithNamedFields(
            in: col.id,
            primaryTitle: "Hallway Motion Sensor",
            namedFields: ["Last Battery Swap": "2026-10-15"]
        )
        #expect(doc.values[dateField.id] != nil)

        // CURIO-041: Unformatted Shortcuts `CurrentDate` string ("Dec 13, 2026 at 9:41 AM") currently parses as .empty and erases existing date
        let updated = try store.shortcutsUpdateDocument(
            id: doc.id,
            namedFields: ["Last Battery Swap": "Dec 13, 2026 at 9:41 AM"],
            isPinned: nil
        )
        do {
            guard case .date(let dt) = updated.values[dateField.id] else {
                Issue.record("Expected .date value to be parsed rather than erased")
                return
            }
            #expect(Calendar(identifier: .gregorian).component(.year, from: dt) == 2026)
        }

        // CURIO-051: Two-digit year slash date "5/1/26" imported via CSV parses as year 0026 CE instead of 2026 CE
        let twoDigitCSV = "Title,Last Battery Swap\nGarage Contact Sensor,5/1/26"
        _ = try store.upsertSpreadsheetData(Data(twoDigitCSV.utf8), into: col.id, addNewColumns: false, scheduleSync: false)
        let garageDoc = try #require(
            store.documents(in: col.id).first(where: { $0.primaryTitle(fields: store.fields(for: col.id)) == "Garage Contact Sensor" })
        )
        guard case .date(let parsed2Digit) = garageDoc.values[dateField.id] else {
            Issue.record("Expected parsed date on Garage Contact Sensor")
            return
        }
        let parsedYear = Calendar(identifier: .gregorian).component(.year, from: parsed2Digit)
        do {
            #expect(parsedYear == 2026)
        }
    }

    @Test("CURIO-045, CURIO-046, CURIO-047, CURIO-048, CURIO-049, CURIO-050 & CURIO-052 (Importing): Spreadsheet & key-value import fidelity regressions")
    @MainActor
    func curio045To052SpreadsheetAndKeyValueImportRegressions() throws {
        let tmpDir = try Self.makeTempDirectory(prefix: "curio-045-052")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        // CURIO-045: Unchanged .address cell round-trip via upsertSpreadsheetData wipes coordinates, label, and mapDisplayOverride
        let placesCol = try store.createBlankCollection(name: "Places", scheduleSync: false)
        let addrField = try store.shortcutsUpsertField(in: placesCol.id, name: "Location", kind: .address)
        let richAddress = AddressFieldValue(
            address: "1 Infinite Loop, Cupertino, CA 95014, USA",
            label: "Campus HQ",
            latitude: 37.3318,
            longitude: -122.0312,
            mapDisplayOverride: .large
        )
        let placeTitleField = try #require(store.fields(for: placesCol.id).first(where: { $0.isPrimaryTitle }))
        let placeDoc = try #require(
            try store.createDocument(
                in: placesCol.id,
                initialValues: [
                    placeTitleField.id: .text("Infinite Loop"),
                    addrField.id: .address(richAddress)
                ],
                scheduleSync: false
            )
        )
        let exportedPlacesCSV = try #require(store.exportCollectionTable(collectionID: placesCol.id, format: .csvUTF8)).content
        _ = try store.upsertSpreadsheetData(Data(exportedPlacesCSV.utf8), into: placesCol.id, addNewColumns: false, scheduleSync: false)
        let roundTrippedAddr = AddressFieldValue.from(store.documentsByID[placeDoc.id]?.values[addrField.id])

        do {
            #expect(roundTrippedAddr.latitude == 37.3318)
            #expect(roundTrippedAddr.longitude == -122.0312)
            #expect(roundTrippedAddr.label == "Campus HQ")
            #expect(roundTrippedAddr.mapDisplayOverride == .large)
        }

        // CURIO-046 & CURIO-049: Formula-escaped '= cells, '@ headers, '@ link tokens, and comma-containing multi-doc titles on round-trip import
        let authorsCol = try store.createBlankCollection(name: "Authors", scheduleSync: false)
        let authorTitleID = try #require(store.fields(for: authorsCol.id).first(where: { $0.isPrimaryTitle })?.id)
        let aliceDoc = try #require(
            try store.createDocument(in: authorsCol.id, initialValues: [authorTitleID: .text("@alice")], scheduleSync: false)
        )
        let parisAuthorDoc = try #require(
            try store.createDocument(in: authorsCol.id, initialValues: [authorTitleID: .text("Paris, France Bureau")], scheduleSync: false)
        )

        let articlesCol = try store.createBlankCollection(name: "Articles", scheduleSync: false)
        let articleTitleID = try #require(store.fields(for: articlesCol.id).first(where: { $0.isPrimaryTitle })?.id)
        let formulaTextCol = try store.shortcutsUpsertField(in: articlesCol.id, name: "Snippet", kind: .text)
        let atAuthorField = try store.shortcutsUpsertField(
            in: articlesCol.id,
            name: "@Author",
            kind: .documentReference,
            targetCollectionID: authorsCol.id
        )
        let contributorsField = try store.shortcutsUpsertField(
            in: articlesCol.id,
            name: "Contributors",
            kind: .documents,
            targetCollectionID: authorsCol.id
        )
        let articleDoc = try #require(
            try store.createDocument(
                in: articlesCol.id,
                initialValues: [
                    articleTitleID: .text("Q4 Report"),
                    formulaTextCol.id: .text("=SUM(A1:A5)"),
                    atAuthorField.id: .documentRef(aliceDoc.id),
                    contributorsField.id: .documentRefs([parisAuthorDoc.id])
                ],
                scheduleSync: false
            )
        )

        let exportedArticlesCSV = try #require(store.exportCollectionTable(collectionID: articlesCol.id, format: .csvUTF8)).content
        _ = try store.upsertSpreadsheetData(Data(exportedArticlesCSV.utf8), into: articlesCol.id, addNewColumns: true, scheduleSync: false)
        let updatedArticle = try #require(store.documentsByID[articleDoc.id])

        do {
            #expect(!store.fields(for: articlesCol.id).contains(where: { $0.name == "'@Author" }))
            #expect(updatedArticle.values[formulaTextCol.id] == .text("=SUM(A1:A5)"))
            #expect(updatedArticle.values[atAuthorField.id] == .documentRef(aliceDoc.id))
        }

        do {
            #expect(updatedArticle.values[contributorsField.id] == .documentRefs([parisAuthorDoc.id]))
        }

        // CURIO-047 & CURIO-048: Comma-decimal 1,000x inflation, negative currency sign flip ("USD -45.00"), date-as-currency corruption, and NaN admission
        do {
            #expect(FieldValue.parseCSVCell("1,255", as: .decimal) == .decimal(1.255))
        }

        let malformedNumbersCSV = """
        Title,Amount,Default Value,Score
        Refund,"USD -45.00",2026-01-15,NaN
        """
        let numImport = try store.importCSVDataAsCollection(Data(malformedNumbersCSV.utf8), suggestedName: "Ledger", scheduleSync: false)
        let numFields = store.fields(for: numImport.collection.id)
        let amountCol = try #require(numFields.first(where: { $0.name == "Amount" }))
        let defaultValCol = try #require(numFields.first(where: { $0.name == "Default Value" }))
        let scoreCol = try #require(numFields.first(where: { $0.name == "Score" }))
        let refundDoc = try #require(store.documents(in: numImport.collection.id).first)

        do {
            #expect(refundDoc.values[amountCol.id] == .currency(Decimal(string: "-45.00")!))
            #expect(defaultValCol.kind != .currency)
            if case .decimal(let d) = refundDoc.values[scoreCol.id] {
                #expect(d.isFinite)
            }
        }

        // CURIO-050: UTF-16 LE BOM CSV and European semicolon CSV via importCSVDataAsCollection
        var utf16Bytes = Data([UInt8(255), UInt8(254)])
        utf16Bytes.append(try #require("Title\tPrice\nEspresso\t3.50".data(using: .utf16LittleEndian)))
        let utf16Imported = try store.importCSVDataAsCollection(utf16Bytes, suggestedName: "UTF16Menu", scheduleSync: false)

        let semicolonCSV = Data("Title;Origin\nMatcha;Uji".utf8)
        let semiImported = try store.importCSVDataAsCollection(semicolonCSV, suggestedName: "TeaMenu", scheduleSync: false)

        do {
            #expect(store.fields(for: utf16Imported.collection.id).map(\.name) == ["Title", "Price"])
            #expect(store.fields(for: semiImported.collection.id).map(\.name) == ["Title", "Origin"])
        }

        // CURIO-052: parseKeyValueAssignments with URL query '=' after ':', single-document JSON array envelope, and nested JSON object stringify
        let kvParsed = SpreadsheetBridgeCodec.parseKeyValueAssignments("Website: https://example.org/watch?v=abc123")
        do {
            #expect(kvParsed["Website"] == "https://example.org/watch?v=abc123")
        }

        let singleDocJSONArray = SpreadsheetBridgeCodec.encodeJSONRecordsData(
            collection: placesCol,
            fields: store.fields(for: placesCol.id),
            documents: [placeDoc],
            context: store.formulaContext
        )
        do {
            _ = try store.shortcutsUpdateDocumentWithDictionaryJSON(docID: placeDoc.id, jsonData: singleDocJSONArray)
        }
    }

    @Test("CURIO-001 & CURIO-039 (Importing): Remote image fetch enforces streaming byte bounds and cold-launch Pro entitlement caches prevent Share Extension CSV spool truncation")
    @MainActor
    func curio001And039StreamingImportBoundsAndColdLaunchCSVSpoolEntitlementRace() throws {
        // CURIO-001: NetworkBoundaryGuard.secureFetch buffers complete HTTP body via session.data(for:) prior to checking 15 MB maxPayloadBytes
        let networkGuardFile = Self.repoRootURL()
            .appendingPathComponent("Packages/CurioCore/Sources/CurioCore/Security/NetworkBoundaryGuard.swift")
        let securityVaultFile = Self.repoRootURL()
            .appendingPathComponent("Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift")
        let securitySource = FileManager.default.fileExists(atPath: networkGuardFile.path)
            ? try String(contentsOf: networkGuardFile, encoding: .utf8)
            : try String(contentsOf: securityVaultFile, encoding: .utf8)
        let fetchStart = try #require(securitySource.range(of: "public static func secureFetch("))
        let fetchEnd = try #require(
            securitySource.range(of: "final class RedirectValidatingDelegate", range: fetchStart.lowerBound..<securitySource.endIndex)
        )
        let fetchBody = String(securitySource[fetchStart.lowerBound..<fetchEnd.lowerBound])

        do {
            #expect(fetchBody.contains("bytes(for:") || fetchBody.contains("session.bytes("))
            #expect(fetchBody.contains("expectedContentLength"))
        }

        // CURIO-039: Cold-launch CurioProStore lacks Keychain-cached verified Pro entitlement before synchronous Share Extension CSV spool drain
        let proStoreFile = Self.repoRootURL()
            .appendingPathComponent("Curio/Store/CurioProStore.swift")
        let proStoreSource = try String(contentsOf: proStoreFile, encoding: .utf8)

        do {
            #expect(proStoreSource.contains("ensureEntitlementsLoaded"))
        }
    }
}
