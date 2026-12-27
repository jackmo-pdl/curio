import CryptoKit
@testable import CurioCore
import Darwin
import Foundation
import Security
import Testing

// MARK: - Wave 1 Security & Privacy Audit Regression Suite (`SEC-21`, `SEC-14`, `SEC-01`)

private final class MockSpoolKeychainBackend: SpoolKeychainBackendProtocol, @unchecked Sendable {
    private let lock = NSLock()
    var readResult: SpoolKeychainReadResult
    var addResult: SpoolKeychainAddResult
    private(set) var storedKeyData: Data?

    init(
        readResult: SpoolKeychainReadResult = .notEntitled,
        addResult: SpoolKeychainAddResult = .notEntitled
    ) {
        self.readResult = readResult
        self.addResult = addResult
    }

    func setMode(read: SpoolKeychainReadResult, add: SpoolKeychainAddResult = .added) {
        lock.lock()
        defer { lock.unlock() }
        self.readResult = read
        self.addResult = add
    }

    func readSharedSpoolKey(service: String, account: String, accessGroup: String) -> SpoolKeychainReadResult {
        lock.lock()
        defer { lock.unlock() }
        if case .keyData = readResult {
            return readResult
        }
        if let storedKeyData, case .itemNotFound = readResult {
            return .keyData(storedKeyData)
        }
        return readResult
    }

    func addSharedSpoolKey(_ keyData: Data, service: String, account: String, accessGroup: String) -> SpoolKeychainAddResult {
        lock.lock()
        defer { lock.unlock() }
        if addResult == .added {
            storedKeyData = keyData
        }
        return addResult
    }
}

@MainActor
private final class MockWave1HostDelegate: CurioPlatformHostDelegate {
    var biometricPromptCount = 0
    var biometricsResult = false

    func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool {
        biometricPromptCount += 1
        return biometricsResult
    }
}

@Suite("Security & Privacy Audit Wave 1 Regression Suite (SEC-21, SEC-14, SEC-01)", .serialized)
struct SecurityPrivacyAuditWave1Tests {

    private static func makeIsolatedSyncSettings() throws -> (CurioSyncSettings, () -> Void) {
        let suiteName = "com.curiodb.tests.sec.wave1.sync.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = CurioSyncSettings(defaults: defaults)
        return (settings, { defaults.removePersistentDomain(forName: suiteName) })
    }

    private static func sendRawLocalPeerFrame(
        _ frame: LocalPeerWireFrame,
        port: UInt16
    ) async throws -> LocalPeerWireFrame {
        let body = try JSONEncoder().encode(frame)
        var packet = Data(capacity: 4 + body.count)
        let lenBE = UInt32(body.count).bigEndian
        withUnsafeBytes(of: lenBE) { packet.append(contentsOf: $0) }
        packet.append(body)
        let wirePacket = packet

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
            let fd = Darwin.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
            guard fd >= 0 else {
                continuation.resume(throwing: URLError(.cannotConnectToHost))
                return
            }
            defer { Darwin.close(fd) }
            var tv = timeval(tv_sec: 5, tv_usec: 0)
            _ = withUnsafePointer(to: &tv) {
                Darwin.setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, $0, socklen_t(MemoryLayout<timeval>.size))
            }
            _ = withUnsafePointer(to: &tv) {
                Darwin.setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, $0, socklen_t(MemoryLayout<timeval>.size))
            }

            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = port.bigEndian
            _ = "127.0.0.1".withCString { inet_pton(AF_INET, $0, &addr.sin_addr) }

            let connectRes = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            guard connectRes == 0 else {
                continuation.resume(throwing: URLError(.cannotConnectToHost))
                return
            }

            let sent = wirePacket.withUnsafeBytes { ptr -> Int in
                guard let base = ptr.baseAddress else { return -1 }
                return Darwin.send(fd, base, wirePacket.count, 0)
            }
            guard sent == wirePacket.count else {
                continuation.resume(throwing: URLError(.networkConnectionLost))
                return
            }

            var headerBuf = [UInt8](repeating: 0, count: 4)
            var headerRead = 0
            while headerRead < 4 {
                let n = headerBuf.withUnsafeMutableBytes { ptr -> Int in
                    guard let base = ptr.baseAddress else { return -1 }
                    return Darwin.recv(fd, base.advanced(by: headerRead), 4 - headerRead, 0)
                }
                if n <= 0 {
                    continuation.resume(throwing: URLError(.networkConnectionLost))
                    return
                }
                headerRead += n
            }

            let replyLen = Int(
                (UInt32(headerBuf[0]) << 24)
                    | (UInt32(headerBuf[1]) << 16)
                    | (UInt32(headerBuf[2]) << 8)
                    | UInt32(headerBuf[3])
            )
            var replyBuf = [UInt8](repeating: 0, count: replyLen)
            var bodyRead = 0
            while bodyRead < replyLen {
                let n = replyBuf.withUnsafeMutableBytes { ptr -> Int in
                    guard let base = ptr.baseAddress else { return -1 }
                    return Darwin.recv(fd, base.advanced(by: bodyRead), replyLen - bodyRead, 0)
                }
                if n <= 0 {
                    continuation.resume(throwing: URLError(.networkConnectionLost))
                    return
                }
                bodyRead += n
            }

            do {
                let decoded = try JSONDecoder().decode(LocalPeerWireFrame.self, from: Data(replyBuf))
                continuation.resume(returning: decoded)
            } catch {
                continuation.resume(throwing: error)
            }
            }
        }
    }

    // MARK: - SEC-21: Keychain Split-Brain Prevention, Dual-Key Recovery & Non-Destructive Quarantine

    @Test("SEC-21: Transient Keychain failure never mints split-brain file key or zero-wipes spool, and dual-key fallback recovers legacy fallback-encrypted drafts across all 4 spool types")
    func sec21_transientKeychainFailureAndDualKeySplitBrainRecovery() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec21-spool-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // 1. Unentitled extension process enqueues all 4 draft types under `<baseDir>/.keys/spool_key_v1.bin`
        let extensionBackend = MockSpoolKeychainBackend(readResult: .notEntitled, addResult: .notEntitled)
        let extensionSpool = WebClipSpoolQueue(overrideDirectoryURL: tempDir, keychainBackend: extensionBackend)
        extensionSpool.syncOfflineModeFlag(isOffline: false)

        let clipDraft = WebClipDraftPayload(title: "SEC-21 WebClip", urlString: "https://example.com/sec21")
        let noteDraft = ShareNoteDraftPayload(destination: .newNote(containerID: nil), bodyMarkdown: "SEC-21 Note Body")
        let docDraft = ShareDocumentDraftPayload(
            destination: .newCollection(
                name: "SEC-21 Inbox",
                iconName: "tray.fill",
                accentHex: "#007AFF",
                fields: [ShareNewFieldBlueprint(slot: .title, fieldName: "Title", kind: .text, isPrimaryTitle: true, isEnabled: true)]
            ),
            inputs: ShareIncomingInputBundle(title: "SEC-21 Shared Doc")
        )
        let csvDraft = ShareCSVImportDraftPayload(
            suggestedName: "SEC-21 Table",
            csvData: Data("Name,Score\nAda,100\n".utf8)
        )

        try extensionSpool.enqueue(clipDraft)
        try extensionSpool.enqueueNoteDraft(noteDraft)
        try extensionSpool.enqueueDocumentDraft(docDraft)
        try extensionSpool.enqueueCSVImportDraft(csvDraft)

        let fallbackKeyURL = tempDir.appendingPathComponent(".keys/spool_key_v1.bin")
        let originalFallbackKeyBytes = try Data(contentsOf: fallbackKeyURL)
        #expect(originalFallbackKeyBytes.count == 32)

        // 2. Entitled host process hits transient Keychain denial (`errSecInteractionNotAllowed`):
        //    Must throw `WebClipSpoolKeychainError.transientOrDenied`, NEVER overwrite `.keys/spool_key_v1.bin`,
        //    and NEVER delete or quarantine any spooled draft!
        let transientBackend = MockSpoolKeychainBackend(
            readResult: .failure(errSecInteractionNotAllowed),
            addResult: .failure(errSecInteractionNotAllowed)
        )
        let transientSpool = WebClipSpoolQueue(overrideDirectoryURL: tempDir, keychainBackend: transientBackend)

        #expect(throws: WebClipSpoolKeychainError.transientOrDenied(errSecInteractionNotAllowed)) {
            _ = try transientSpool.peekWebClipDrafts(enforceOfflineCheck: false)
        }
        #expect(throws: WebClipSpoolKeychainError.transientOrDenied(errSecInteractionNotAllowed)) {
            _ = try transientSpool.peekNoteDrafts()
        }
        #expect(throws: WebClipSpoolKeychainError.transientOrDenied(errSecInteractionNotAllowed)) {
            _ = try transientSpool.peekDocumentDrafts()
        }
        #expect(throws: WebClipSpoolKeychainError.transientOrDenied(errSecInteractionNotAllowed)) {
            _ = try transientSpool.peekCSVImportDrafts()
        }
        #expect(try Data(contentsOf: fallbackKeyURL) == originalFallbackKeyBytes)
        #expect(transientSpool.quarantinedSpoolFileURLs().isEmpty)

        // 3. Even if the main app holds a DIFFERENT primary Keychain key (split-brain scenario),
        //    `candidateDecryptionKeys` transparently falls back to `.keys/spool_key_v1.bin` and recovers all 4 drafts!
        var mismatchedPrimaryKeyBytes = Data(count: 32)
        for i in 0..<32 { mismatchedPrimaryKeyBytes[i] = UInt8((i * 17 + 3) & 0xFF) }
        let splitBrainBackend = MockSpoolKeychainBackend(
            readResult: .keyData(mismatchedPrimaryKeyBytes),
            addResult: .duplicateItem
        )
        let splitBrainSpool = WebClipSpoolQueue(overrideDirectoryURL: tempDir, keychainBackend: splitBrainBackend)

        let recoveredClips = try splitBrainSpool.peekWebClipDrafts(enforceOfflineCheck: false)
        let recoveredNotes = try splitBrainSpool.peekNoteDrafts()
        let recoveredDocs = try splitBrainSpool.peekDocumentDrafts()
        let recoveredCSVs = try splitBrainSpool.peekCSVImportDrafts()

        #expect(recoveredClips.map(\.payload.title) == ["SEC-21 WebClip"])
        #expect(recoveredNotes.map(\.payload.bodyMarkdown) == ["SEC-21 Note Body"])
        #expect(recoveredDocs.map(\.payload.inputs.title) == ["SEC-21 Shared Doc"])
        #expect(recoveredCSVs.map(\.payload.suggestedName) == ["SEC-21 Table"])
        #expect(splitBrainSpool.quarantinedSpoolFileURLs().isEmpty)
    }

    @Test("SEC-21: Corrupted or undecryptable spool envelopes are moved non-destructively to 0700/0600 .quarantine instead of securelyRemoveFile zero-wiping")
    func sec21_corruptedEnvelopesAreQuarantinedWithRestrictedPermissionsInsteadOfZeroWiped() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec21-quarantine-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let spool = WebClipSpoolQueue(
            overrideDirectoryURL: tempDir,
            keychainBackend: MockSpoolKeychainBackend(readResult: .notEntitled, addResult: .notEntitled)
        )
        spool.syncOfflineModeFlag(isOffline: false)

        let subdirsAndExtensions: [(String, String)] = [
            ("PendingWebClips", "curiocliptask"),
            ("PendingShareNotes", "curionotetask"),
            ("PendingShareDocuments", "curiodoctask"),
            ("PendingShareSpreadsheets", "curiocsvtask")
        ]
        let corruptBytes = Data("{\"corrupted_sec21_payload\":true}".utf8)
        for (sub, ext) in subdirsAndExtensions {
            let dir = tempDir.appendingPathComponent(sub, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try corruptBytes.write(to: dir.appendingPathComponent("corrupt-\(sub).\(ext)"), options: .atomic)
        }

        #expect(try spool.peekWebClipDrafts(enforceOfflineCheck: false).isEmpty)
        #expect(try spool.peekNoteDrafts().isEmpty)
        #expect(try spool.peekDocumentDrafts().isEmpty)
        #expect(try spool.peekCSVImportDrafts().isEmpty)

        let quarantined = spool.quarantinedSpoolFileURLs()
        #expect(quarantined.count == 4)

        let quarantineDir = tempDir.appendingPathComponent(".quarantine", isDirectory: true)
        let dirPerm = (try FileManager.default.attributesOfItem(atPath: quarantineDir.path)[.posixPermissions] as? NSNumber)?.int16Value ?? 0
        #expect((dirPerm & 0o777) == 0o700)

        for fileURL in quarantined {
            // Verify original bytes were preserved non-destructively (NEVER zero-overwritten!)
            let preservedBytes = try Data(contentsOf: fileURL)
            #expect(preservedBytes == corruptBytes)
            let filePerm = (try FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? NSNumber)?.int16Value ?? 0
            #expect((filePerm & 0o777) == 0o600)
        }
    }

    // MARK: - SEC-14: Authenticated LAN Sync Pulls, Replay Cache & Signed Delivery Receipts

    @Test("SEC-14: Unauthenticated, forged, and replayed LAN .syncAck frames cannot advance ratchets, leak pending state, or drop epoch rotations")
    @MainActor
    func sec14_unauthenticatedForgedAndReplayedSyncAckBlockedAndDeliveryRequiresSignedReceipt() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec14-lan-auth-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let (settingsA, cleanA) = try Self.makeIsolatedSyncSettings()
        let (settingsB, cleanB) = try Self.makeIsolatedSyncSettings()
        defer { cleanA(); cleanB() }

        let macA = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("macA"), secretStore: InMemorySecretStore())
        let macB = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("macB"), secretStore: InMemorySecretStore())
        let ipadC = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("ipadC"), secretStore: InMemorySecretStore())
        let rogueKeyring = try CurioSyncKeyring(secretStore: InMemorySecretStore(), defaultDeviceName: "RogueLAN", platform: "macOS")
        defer { macA.close(); macB.close(); ipadC.close() }

        let col = CollectionSchema(name: "Classified R&D")
        let titleF = FieldDefinition(collectionID: col.id, name: "Codename", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try macA.updateCollection(col)
        try macA.saveField(titleF)

        let serviceA = LocalPeerSyncService(coordinator: macA.syncCoordinator, settings: settingsA)
        let serviceB = LocalPeerSyncService(coordinator: macB.syncCoordinator, settings: settingsB)
        let serviceC = LocalPeerSyncService(coordinator: ipadC.syncCoordinator, settings: settingsB)
        defer { serviceA.stopListening(); serviceB.stopListening(); serviceC.stopListening() }

        let portA = try #require(await serviceA.prepareListenerForPairingSession(isCloudRelayActive: false))

        // Pair Mac B and iPad C with Mac A, then unlink iPad C so Mac A queues an EpochRotationEnvelope for Mac B!
        let (descB, _) = try macA.syncKeyring.createPairingSession(localHost: "127.0.0.1", localPort: portA)
        try await serviceB.pairOverLocalNetwork(qrURI: descB.qrURIString)

        let (descC, _) = try macA.syncKeyring.createPairingSession(localHost: "127.0.0.1", localPort: portA)
        try await serviceC.pairOverLocalNetwork(qrURI: descC.qrURIString)
        serviceC.stopListening()

        let rotations = try macA.syncKeyring.unlinkPeerDevice(ipadC.syncKeyring.localDeviceDescriptor.deviceID)
        #expect(rotations.count == 1)
        let doc = try #require(try macA.createDocument(in: col.id, initialValues: [titleF.id: .text("Project Helios")]))

        let macAID = macA.syncKeyring.localDeviceDescriptor.deviceID
        let macBID = macB.syncKeyring.localDeviceDescriptor.deviceID
        let transportForB = "lan:\(macBID.uuidString)"

        // 1. Unauthenticated `.syncAck` (no `pullAuth`) is rejected with empty `.syncAck`, zero staged state, zero ratchet step
        for _ in 0..<5 {
            let unauthReply = try await Self.sendRawLocalPeerFrame(
                LocalPeerWireFrame(kind: .syncAck, senderDeviceID: macBID),
                port: portA
            )
            #expect(unauthReply.kind == .syncAck)
            #expect(unauthReply.syncEnvelope == nil)
            #expect((unauthReply.epochRotations ?? []).isEmpty)
        }
        #expect(macA.syncCoordinator.hasStagedOutboundEnvelope(forTransport: transportForB) == false)
        #expect(macA.syncKeyring.pendingEpochRotations(forTransport: transportForB).count == 1)

        // 2. Forged signature claiming `macBID` (signed by `rogueKeyring`) is rejected with empty `.syncAck`
        let roguePull = try rogueKeyring.makeSignedLANPullAuth(targetDeviceID: macAID)
        let forgedPullClaimingB = SignedLANPullAuth(
            senderDeviceID: macBID,
            targetDeviceID: macAID,
            nonce: roguePull.nonce,
            issuedAtUnixMillis: roguePull.issuedAtUnixMillis,
            ed25519Signature: roguePull.ed25519Signature
        )
        let forgedReply = try await Self.sendRawLocalPeerFrame(
            LocalPeerWireFrame(kind: .syncAck, senderDeviceID: macBID, pullAuth: forgedPullClaimingB),
            port: portA
        )
        #expect(forgedReply.syncEnvelope == nil)
        #expect((forgedReply.epochRotations ?? []).isEmpty)
        #expect(macA.syncCoordinator.hasStagedOutboundEnvelope(forTransport: transportForB) == false)

        // 3. Valid signed pull from Mac B WITHOUT `.deliveryReceipt` stages the envelope idempotently:
        //    Repeated pulls without receipt return the EXACT SAME staged `sealedCiphertext` & `ratchetStep` (zero ratchet exhaustion!)
        //    and do NOT prematurely delete Mac A's pending `EpochRotationEnvelope`!
        let validPull1 = try macB.syncKeyring.makeSignedLANPullAuth(targetDeviceID: macAID)
        let firstReply = try await Self.sendRawLocalPeerFrame(
            LocalPeerWireFrame(kind: .syncAck, senderDeviceID: macBID, pullAuth: validPull1),
            port: portA
        )
        let firstEnv = try #require(firstReply.syncEnvelope)
        let firstRotations = firstReply.epochRotations ?? []
        #expect(firstRotations.count == 1)
        #expect(macA.syncCoordinator.hasStagedOutboundEnvelope(forTransport: transportForB) == true)
        #expect(macA.syncKeyring.pendingEpochRotations(forTransport: transportForB).count == 1)

        // 4. Replaying the exact same captured `validPull1` is blocked by the nonce replay cache!
        let replayedReply = try await Self.sendRawLocalPeerFrame(
            LocalPeerWireFrame(kind: .syncAck, senderDeviceID: macBID, pullAuth: validPull1),
            port: portA
        )
        #expect(replayedReply.syncEnvelope == nil)
        #expect((replayedReply.epochRotations ?? []).isEmpty)

        // 5. Fresh signed pull from Mac B before receipt returns the exact same staged `ratchetStep` & `sealedCiphertext` (ratchet did NOT step again)
        let validPull2 = try macB.syncKeyring.makeSignedLANPullAuth(targetDeviceID: macAID)
        let secondReply = try await Self.sendRawLocalPeerFrame(
            LocalPeerWireFrame(kind: .syncAck, senderDeviceID: macBID, pullAuth: validPull2),
            port: portA
        )
        let secondEnv = try #require(secondReply.syncEnvelope)
        let secondRotations = secondReply.epochRotations ?? []
        #expect(secondEnv.epochNumber == firstEnv.epochNumber)
        #expect(secondEnv.ratchetStep == firstEnv.ratchetStep)
        #expect(secondEnv.sealedCiphertext == firstEnv.sealedCiphertext)

        // 6. Forged `.deliveryReceipt` from rogue attacker does NOT clear Mac A's staged envelope or epoch rotations
        let forgedReceipt = try rogueKeyring.makeSignedLANDeliveryReceipt(
            forPeerID: macAID,
            acknowledgedEnvelope: secondEnv,
            acknowledgedRotations: secondRotations
        )
        _ = try await Self.sendRawLocalPeerFrame(
            LocalPeerWireFrame(kind: .deliveryReceipt, senderDeviceID: macBID, deliveryReceipt: forgedReceipt),
            port: portA
        )
        #expect(macA.syncCoordinator.hasStagedOutboundEnvelope(forTransport: transportForB) == true)
        #expect(macA.syncKeyring.pendingEpochRotations(forTransport: transportForB).count == 1)

        // 7. Mac B applies epoch rotation + envelope and sends a genuine Ed25519-signed `.deliveryReceipt` -> Mac A confirms both!
        for rot in secondRotations {
            try macB.syncKeyring.applyEpochRotationNotice(rot)
        }
        try macB.syncCoordinator.applyInboundEnvelope(secondEnv, channel: .mesh)
        try macB.reloadFromDatabase()
        #expect(macB.documentsByID[doc.id] != nil)

        let genuineReceipt = try macB.syncKeyring.makeSignedLANDeliveryReceipt(
            forPeerID: macAID,
            acknowledgedEnvelope: secondEnv,
            acknowledgedRotations: secondRotations
        )
        _ = try await Self.sendRawLocalPeerFrame(
            LocalPeerWireFrame(kind: .deliveryReceipt, senderDeviceID: macBID, deliveryReceipt: genuineReceipt),
            port: portA
        )
        #expect(macA.syncCoordinator.hasStagedOutboundEnvelope(forTransport: transportForB) == false)
        #expect(macA.syncKeyring.pendingEpochRotations(forTransport: transportForB).isEmpty)
    }

    // MARK: - SEC-01: Full-App Biometric Lock Across Widgets (At Rest), Share Catalog & Cold-Start Headless Store

    @Test("SEC-01: Full-App Biometric Lock redacts Widget snapshots & Share catalogs even while unlocked in foreground and locks cold-start headless stores")
    @MainActor
    func sec01_fullAppLockRedactsWidgetsAndShareCatalogAtRestAndLocksColdStartHeadlessStore() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec01-core-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        // Verify cross-process App Group privacy mirror (`curio_privacy_state_v1.json`) reflects `isAppLockEnabled == true`
        // across two distinct `UserDefaults` domains (host app vs out-of-process Widget / Share Extension) without mutating global `.shared`
        let appSuite = "com.curiodb.tests.sec01.host.\(UUID().uuidString)"
        let extSuite = "com.curiodb.tests.sec01.ext.\(UUID().uuidString)"
        let appDefaults = try #require(UserDefaults(suiteName: appSuite))
        let extDefaults = try #require(UserDefaults(suiteName: extSuite))
        defer {
            appDefaults.removePersistentDomain(forName: appSuite)
            extDefaults.removePersistentDomain(forName: extSuite)
        }
        let sharedGroupSpool = WebClipSpoolQueue(
            overrideDirectoryURL: tempRoot.appendingPathComponent("appgroup-mirror", isDirectory: true),
            keychainBackend: MockSpoolKeychainBackend(readResult: .notEntitled, addResult: .notEntitled)
        )
        let hostPolicy = CurioPrivacyPolicy(defaults: appDefaults, customSpoolMirror: sharedGroupSpool)
        let extensionPolicy = CurioPrivacyPolicy(defaults: extDefaults, customSpoolMirror: sharedGroupSpool)
        hostPolicy.isAppLockEnabled = true
        #expect(sharedGroupSpool.isAppLockEnabledInSharedContainer() == true)
        #expect(extensionPolicy.isAppLockEnabled == false)
        #expect(extensionPolicy.effectiveIsAppLockEnabled == true)
        #expect(hostPolicy.effectiveIsAppLockEnabled == true)

        let store = try CurioVaultSessionStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore(),
            privacyPolicy: hostPolicy
        )
        defer { store.close() }

        // Simulate user having unlocked the foreground UI (`store.isAppLocked == false`) while `isAppLockEnabled == true`
        store.isAppLocked = false
        let col = CollectionSchema(name: "Top Secret M&A Targets")
        let titleF = FieldDefinition(collectionID: col.id, name: "Target", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try store.updateCollection(col)
        try store.saveField(titleF)
        let doc = try #require(try store.createDocument(in: col.id, initialValues: [titleF.id: .text("Acme Aerospace")], isFavorite: true))
        _ = doc

        // 1. Widget snapshot generated while unlocked in foreground MUST still redact all plaintext on disk (`appLockRedactsAll`)
        let snap = store.buildWidgetSnapshot(useBlindAliases: false)
        #expect(snap.isAppLockEnabled == true)
        #expect(snap.unlockedCollections.isEmpty)
        #expect(snap.pinnedItems.isEmpty)
        #expect(snap.galleryItems.isEmpty)
        #expect(snap.rediscoverItems.isEmpty)
        #expect(snap.workspaceHealth == nil)
        #expect(snap.webClipsItems.isEmpty)
        #expect(snap.collections.allSatisfy { $0.isPrivacyRedacted })
        #expect(!snap.collections.map(\.displayTitle).contains("Top Secret M&A Targets"))

        try snap.save(fallbackDirectoryURL: tempRoot, preferFallbackInTests: true)
        let loadedSnap = try #require(CurioWidgetSnapshot.load(appGroupIdentifier: "com.curiodb.invalid.test.group", fallbackDirectoryURL: tempRoot, policy: hostPolicy))
        #expect(loadedSnap.collections.allSatisfy { $0.isPrivacyRedacted })
        #expect(loadedSnap.pinnedItems.isEmpty)

        // 2. Share Target Catalog built & loaded while `isAppLockEnabled == true` MUST be empty (`SEC-01`)
        let builtCatalog = store.buildShareTargetCatalog()
        #expect(builtCatalog.collections.isEmpty)
        let isolatedSpool = WebClipSpoolQueue(
            overrideDirectoryURL: tempRoot.appendingPathComponent("spool", isDirectory: true),
            keychainBackend: MockSpoolKeychainBackend(readResult: .notEntitled, addResult: .notEntitled)
        )
        isolatedSpool.syncAppLockFlag(isAppLockEnabled: true)
        isolatedSpool.syncShareTargetCatalog(
            ShareTargetCatalog(
                collections: [
                    ShareTargetCollectionDescriptor(
                        id: col.id,
                        name: "Top Secret M&A Targets",
                        iconName: "folder.fill",
                        accentHex: "#007AFF",
                        fields: []
                    )
                ]
            )
        )
        let loadedCatalog = try #require(isolatedSpool.loadShareTargetCatalog())
        #expect(loadedCatalog.collections.isEmpty)

        // 3. Cold-start headless `CurioVaultSessionStore` (`enforcePersistedAppLockOnInit: true`) starts locked and blocks Shortcuts until biometrics pass
        let headlessDelegate = MockWave1HostDelegate()
        let headlessStore = try CurioVaultSessionStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore(),
            privacyPolicy: hostPolicy,
            enforcePersistedAppLockOnInit: true,
            hostDelegate: headlessDelegate
        )
        defer { headlessStore.close() }
        #expect(headlessStore.isAppLocked == true)
        #expect(headlessStore.shortcutsIsAppLocked == true)

        headlessDelegate.biometricsResult = false
        await #expect(throws: CurioSecurityError.authenticationCancelled) {
            try await headlessStore.authorizeShortcutsAccess(to: col, actionName: "Find Documents")
        }
        #expect(headlessDelegate.biometricPromptCount == 1)

        headlessDelegate.biometricsResult = true
        try await headlessStore.authorizeShortcutsAccess(to: col, actionName: "Find Documents")
        #expect(headlessDelegate.biometricPromptCount == 2)

        // 4. SEC-22: Free-tier blocked Share Extension spool items are retained safely, counted via `blockedFreeTierShareSpoolCount`,
        //    and securely wiped on explicit user `discardBlockedFreeTierShareSpoolEntries`
        @MainActor
        final class EnforcingFreeCapDelegate: CurioPlatformHostDelegate {
            var freeTierNotifiedCount = 0
            var enforceCap = false
            func vaultSessionCanInsertDocuments(currentCountInCollection: Int, adding: Int) -> Bool {
                guard enforceCap else { return true }
                return (currentCountInCollection + adding) <= 100
            }
            func vaultSessionDidHitFreeTierLimit() {
                freeTierNotifiedCount += 1
            }
            func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool { true }
        }
        let enforcingDelegate = EnforcingFreeCapDelegate()
        let cappedStore = try CurioVaultSessionStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore(),
            hostDelegate: enforcingDelegate
        )
        defer { cappedStore.close() }

        let existingCount = cappedStore.documentsByID.values.filter { $0.collectionID == col.id }.count
        for idx in existingCount..<100 {
            _ = try cappedStore.createDocument(in: col.id, defaultTitle: "Item \(idx)", scheduleSync: false)
        }
        enforcingDelegate.enforceCap = true

        let blockedDraft = ShareDocumentDraftPayload(
            destination: .existingCollection(collectionID: col.id, slotToFieldID: [:]),
            inputs: ShareIncomingInputBundle(title: "Paused 101st Shared Document")
        )
        try isolatedSpool.enqueueDocumentDraft(blockedDraft)

        _ = try? cappedStore.drainPendingShareDocumentSpool(queue: isolatedSpool)
        #expect(enforcingDelegate.freeTierNotifiedCount == 1)
        #expect(cappedStore.blockedFreeTierShareSpoolCount == 1)
        #expect((try isolatedSpool.peekDocumentDrafts()).count == 1)

        // Re-draining while still on Free tier does NOT re-spam paywall notifications AND retains the spooled file
        _ = try? cappedStore.drainPendingShareDocumentSpool(queue: isolatedSpool)
        #expect(enforcingDelegate.freeTierNotifiedCount == 1)
        #expect((try isolatedSpool.peekDocumentDrafts()).count == 1)

        // Explicit user "Clear" zero-wipes and removes the paused spool entry
        cappedStore.discardBlockedFreeTierShareSpoolEntries(spoolQueue: isolatedSpool)
        #expect(cappedStore.blockedFreeTierShareSpoolCount == 0)
        #expect((try isolatedSpool.peekDocumentDrafts()).isEmpty)
    }

    // MARK: - Wave 2 & 3 Core Security Regressions (`SEC-02`, `SEC-04`, `SEC-05`, `SEC-06`, `SEC-15`, `SEC-20`)

    @Test("SEC-02/04/05/06/15/20: Non-destructive recovery key check, locked archive wipe defense, locked pairing gate, redacted protected note token, and compaction watermark retention")
    @MainActor
    func sec02_04_05_06_15_20_vaultIntegrityPairingGateAndCompactionWatermark() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec-wave2-core-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let lockedCol = try store.createBlankCollection(name: "Classified Vault", isLocked: true, scheduleSync: false)
        let titleF = try #require(store.fields(for: lockedCol.id).first(where: { $0.isPrimaryTitle }))
        let barcodeF = FieldDefinition(collectionID: lockedCol.id, name: "TOTP Seed", kind: .barcode, sortOrder: 1)
        try store.saveField(barcodeF, scheduleSync: false)

        let protectedDoc = try #require(
            try store.createDocument(
                in: lockedCol.id,
                initialValues: [
                    titleF.id: .text("classified-prod-root"),
                    barcodeF.id: .text("otpauth://totp/Acme:root?secret=JBSWY3DPEHPK3PXP")
                ],
                scheduleSync: false
            )
        )

        // SEC-02: Barcodes inside locked collections must NEVER be mirrored into plaintext `saved_barcodes_v1.json`
        let savedBarcodesURL = tempRoot.appendingPathComponent("saved_barcodes_v1.json")
        if let rawBarcodes = try? String(contentsOf: savedBarcodesURL, encoding: .utf8) {
            #expect(!rawBarcodes.contains("JBSWY3DPEHPK3PXP"))
            #expect(!rawBarcodes.contains("classified-prod-root"))
        }

        // SEC-06: Redacted protected document wiki-link token omits plaintext title
        let redactedToken = CurioNoteMarkdownEngine.makeRedactedProtectedDocumentToken(shortID: String(protectedDoc.id.uuidString.prefix(8)))
        #expect(!redactedToken.contains("classified-prod-root"))
        #expect(redactedToken.hasPrefix("[[doc:"))

        // SEC-04: Non-destructive `importRecoveryKey` rejects a mismatched key while a vault already exists
        let originalRecoveryKey = try #require(try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        let otherStore = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("other-vault", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { otherStore.close() }
        let mismatchedKey = try #require(try otherStore.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        #expect(originalRecoveryKey != mismatchedKey)
        #expect(throws: CurioSecurityError.vaultKeyMismatchRequiresDestructiveReset) {
            _ = try store.vaultKeyManager.importRecoveryKey(mismatchedKey, allowDestructiveReset: false)
        }

        // Lock all protected collections (`isVaultKeyAvailable == false`)
        store.lockAllProtectedCollections()
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)

        // SEC-05: Unauthenticated plaintext `.json` archive targeting `protectedDoc` with `values: [:]` while vault is locked
        // MUST throw `.vaultLocked` BEFORE deleting any encrypted `document_values` rows!
        var emptyWipeDoc = protectedDoc
        emptyWipeDoc.values = [:]
        let maliciousPlainArchive = CurioWorkspaceArchive(
            collections: [lockedCol],
            picklists: [],
            fields: [titleF, barcodeF],
            savedViews: [],
            documents: [emptyWipeDoc]
        )
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try store.bulkImportArchive(maliciousPlainArchive, scheduleSync: false)
        }
        #expect(throws: CurioSecurityError.vaultLocked) {
            try store.database.upsertDocument(emptyWipeDoc, collectionFields: [titleF, barcodeF], collectionIsLocked: true)
        }

        // Re-unlock and prove `protectedDoc`'s encrypted values were NOT wiped!
        _ = try store.vaultKeyManager.resolveOrCreateActiveKey()
        store.unlockedCollectionIDs.insert(lockedCol.id)
        try store.reloadFromDatabase()
        let intactDoc = try #require(store.documentsByID[protectedDoc.id])
        #expect(intactDoc.values[titleF.id] == .text("classified-prod-root"))

        // SEC-15: `approveJoinRequest` MUST reject device pairing while host vault is locked (when a vault verifier exists)
        store.lockAllProtectedCollections()
        let (offer, _) = try store.syncKeyring.createPairingSession(localHost: "127.0.0.1", localPort: 51820)
        let joinReq = try otherStore.syncKeyring.buildJoinRequest(from: offer)
        #expect(throws: CurioSyncError.vaultLockedCannotExportSecrets) {
            _ = try store.syncKeyring.approveJoinRequest(joinReq, vaultKeyManager: store.vaultKeyManager)
        }

        // Once unlocked, pairing succeeds AND `SEC-20` `pruneChangeLog` never resets `maxChangeLogSequence()` to `0`!
        _ = try store.vaultKeyManager.resolveOrCreateActiveKey()
        let maxBeforePrune = try store.database.maxChangeLogSequence()
        #expect(maxBeforePrune > 0)
        try store.database.pruneChangeLog(throughSeq: maxBeforePrune + 100)
        #expect(try store.database.maxChangeLogSequence() == maxBeforePrune)
    }

    @Test("SEC-01/14/21 Critical Gate Hardening: App Lock catalog disk scrub & mirror override, audit spool quarantine, >16MB streaming zero-wipe, and LAN replay-cache/rotation gating")
    @MainActor
    func sec01_14_21_criticalGateHardeningCatalogScrubAuditQuarantineAndUnauthRotationGating() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec-critical-gate-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        // 1. SEC-01: Enabling App Lock immediately scrubs existing `curio_share_catalog_v1.sealed` on disk,
        //    and `CurioPrivacyPolicy.effectiveIsAppLockEnabled` honors the shared App Group mirror even when local defaults had `false`.
        let spoolDir = tempRoot.appendingPathComponent("spool", isDirectory: true)
        let spool = WebClipSpoolQueue(
            overrideDirectoryURL: spoolDir,
            keychainBackend: MockSpoolKeychainBackend(readResult: .notEntitled, addResult: .notEntitled)
        )
        spool.syncAppLockFlag(isAppLockEnabled: false)
        let sampleCatalog = ShareTargetCatalog(
            collections: [
                ShareTargetCollectionDescriptor(
                    id: UUID(),
                    name: "Confidential Deal Room",
                    iconName: "lock.doc.fill",
                    accentHex: "#FF3B30",
                    fields: []
                )
            ]
        )
        spool.syncShareTargetCatalog(sampleCatalog)
        let catalogFileURL = spoolDir.appendingPathComponent("curio_share_catalog_v1.sealed")
        #expect(FileManager.default.fileExists(atPath: catalogFileURL.path) == true)
        #expect(spool.loadShareTargetCatalog()?.collections.count == 1)

        let suiteName = "com.curiodb.tests.sec01.mirror.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }
        let extensionLikePolicy = CurioPrivacyPolicy(defaults: isolatedDefaults, customSpoolMirror: spool)
        extensionLikePolicy.isAppLockEnabled = false
        #expect(extensionLikePolicy.effectiveIsAppLockEnabled == false)

        // Host app toggles App Lock ON in the shared container: catalog file on disk is scrubbed immediately,
        // and `extensionLikePolicy.effectiveIsAppLockEnabled` immediately observes `true`.
        spool.syncAppLockFlag(isAppLockEnabled: true)
        #expect(FileManager.default.fileExists(atPath: catalogFileURL.path) == false)
        #expect(spool.loadShareTargetCatalog()?.collections.isEmpty == true)
        #expect(extensionLikePolicy.effectiveIsAppLockEnabled == true)

        // 2. SEC-21: Corrupted `curio_share_outbound_audit_v1.sealed` is non-destructively moved to `.quarantine/`
        //    rather than silently zero-wiped before decryption succeeds.
        let auditFileURL = spoolDir.appendingPathComponent("curio_share_outbound_audit_v1.sealed")
        try Data("corrupted-audit-envelope-bytes".utf8).write(to: auditFileURL, options: .atomic)
        spool.drainShareExtensionAuditEntries(into: extensionLikePolicy)
        #expect(FileManager.default.fileExists(atPath: auditFileURL.path) == false)
        let quarantinedAuditFiles = spool.quarantinedSpoolFileURLs().filter {
            $0.lastPathComponent.contains("curio_share_outbound_audit_v1.sealed")
        }
        #expect(quarantinedAuditFiles.count == 1)

        // 3. SEC-21: Streaming `securelyRemoveFile` overwrites in-place and unlinks >16 MB files (e.g. 18 MB spooled PDFs).
        let largeFileURL = tempRoot.appendingPathComponent("large-18mb-spool.bin")
        let megabyteChunk = Data(repeating: 0xA5, count: 1024 * 1024)
        FileManager.default.createFile(atPath: largeFileURL.path, contents: nil)
        let writeHandle = try FileHandle(forWritingTo: largeFileURL)
        for _ in 0..<18 {
            try writeHandle.write(contentsOf: megabyteChunk)
        }
        try writeHandle.close()
        let hardLinkProbeURL = tempRoot.appendingPathComponent("large-18mb-spool-hardlink.bin")
        try FileManager.default.linkItem(at: largeFileURL, to: hardLinkProbeURL)
        spool.securelyRemoveFile(at: largeFileURL)
        #expect(FileManager.default.fileExists(atPath: largeFileURL.path) == false)
        let wipedBytes = try Data(contentsOf: hardLinkProbeURL)
        #expect(wipedBytes.count == 18 * 1024 * 1024)
        #expect(wipedBytes.prefix(4096).allSatisfy { $0 == 0 })
        #expect(wipedBytes.suffix(4096).allSatisfy { $0 == 0 })
        try? FileManager.default.removeItem(at: hardLinkProbeURL)

        // 4. SEC-14: Forged `SignedLANPullAuth` claiming a real peer's `(senderDeviceID, nonce)` MUST NOT burn that nonce
        //    in the replay cache, AND an unauthenticated `.syncAck` carrying an `EpochRotationEnvelope` MUST NOT apply rotations!
        let (settingsA, cleanA) = try Self.makeIsolatedSyncSettings()
        let (settingsB, cleanB) = try Self.makeIsolatedSyncSettings()
        defer { cleanA(); cleanB() }

        let peerA = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("peerA"), secretStore: InMemorySecretStore())
        let peerB = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("peerB"), secretStore: InMemorySecretStore())
        let peerC = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("peerC"), secretStore: InMemorySecretStore())
        let rogue = try CurioSyncKeyring(secretStore: InMemorySecretStore(), defaultDeviceName: "Rogue", platform: "macOS")
        defer { peerA.close(); peerB.close(); peerC.close() }

        let col = try peerA.createBlankCollection(name: "Sync Test")
        _ = try peerA.createDocument(in: col.id, defaultTitle: "Alpha")

        let svcA = LocalPeerSyncService(coordinator: peerA.syncCoordinator, settings: settingsA)
        let svcB = LocalPeerSyncService(coordinator: peerB.syncCoordinator, settings: settingsB)
        let svcC = LocalPeerSyncService(coordinator: peerC.syncCoordinator, settings: settingsB)
        defer { svcA.stopListening(); svcB.stopListening(); svcC.stopListening() }

        let portA = try #require(await svcA.prepareListenerForPairingSession(isCloudRelayActive: false))
        let (offerB, _) = try peerA.syncKeyring.createPairingSession(localHost: "127.0.0.1", localPort: portA)
        try await svcB.pairOverLocalNetwork(qrURI: offerB.qrURIString)
        let (offerC, _) = try peerA.syncKeyring.createPairingSession(localHost: "127.0.0.1", localPort: portA)
        try await svcC.pairOverLocalNetwork(qrURI: offerC.qrURIString)
        svcC.stopListening()

        // Peer B unlinks Peer C, producing a signed EpochRotationEnvelope intended for Peer A
        let rotationsForA = try peerB.syncKeyring.unlinkPeerDevice(peerC.syncKeyring.localDeviceDescriptor.deviceID)
        #expect(rotationsForA.count == 1)
        let epochBeforeOnA = peerA.syncKeyring.currentEpochNumber

        // Unauthenticated `.syncAck` carrying `rotationsForA` without `pullAuth` MUST NOT advance Peer A's epoch!
        _ = try await Self.sendRawLocalPeerFrame(
            LocalPeerWireFrame(
                kind: .syncAck,
                senderDeviceID: peerB.syncKeyring.localDeviceDescriptor.deviceID,
                epochRotations: rotationsForA
            ),
            port: portA
        )
        #expect(peerA.syncKeyring.currentEpochNumber == epochBeforeOnA)

        // Forged pull claiming Peer B's exact `nonce` MUST NOT burn Peer B's `nonce` in Peer A's replay cache!
        let sharedNonce = UUID()
        let realPullFromB = try peerB.syncKeyring.makeSignedLANPullAuth(
            targetDeviceID: peerA.syncKeyring.localDeviceDescriptor.deviceID,
            nonce: sharedNonce
        )
        let rogueSigPull = try rogue.makeSignedLANPullAuth(
            targetDeviceID: peerA.syncKeyring.localDeviceDescriptor.deviceID,
            nonce: sharedNonce
        )
        let forgedPullWithSameNonce = SignedLANPullAuth(
            senderDeviceID: realPullFromB.senderDeviceID,
            targetDeviceID: realPullFromB.targetDeviceID,
            nonce: sharedNonce,
            issuedAtUnixMillis: realPullFromB.issuedAtUnixMillis,
            ed25519Signature: rogueSigPull.ed25519Signature
        )
        let forgedResp = try await Self.sendRawLocalPeerFrame(
            LocalPeerWireFrame(
                kind: .syncAck,
                senderDeviceID: realPullFromB.senderDeviceID,
                epochRotations: rotationsForA,
                pullAuth: forgedPullWithSameNonce
            ),
            port: portA
        )
        #expect(forgedResp.syncEnvelope == nil)
        #expect(peerA.syncKeyring.currentEpochNumber == epochBeforeOnA)

        // Now Peer B sends the genuine `realPullFromB` with that exact `sharedNonce` + `rotationsForA`:
        // Because the forged attempt did NOT pollute the replay cache, Peer A accepts it and applies the epoch rotation!
        let genuineResp = try await Self.sendRawLocalPeerFrame(
            LocalPeerWireFrame(
                kind: .syncAck,
                senderDeviceID: realPullFromB.senderDeviceID,
                epochRotations: rotationsForA,
                pullAuth: realPullFromB
            ),
            port: portA
        )
        #expect(peerA.syncKeyring.currentEpochNumber == epochBeforeOnA + 1)
        #expect(genuineResp.deliveryReceipt?.acknowledgedRotationDigests.count == 1)
    }
}
