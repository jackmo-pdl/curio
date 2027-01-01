import CloudKit
import CryptoKit
import Foundation
import Security

/// Zero-Knowledge Encrypted iCloud Relay (`Curio 2.8`).
///
/// Preserves 100% of Curio's Signal-inspired post-quantum security model:
/// - **Offline Mode Air-Gap**: Immediately throws `CurioSecurityError.offlineModeActive` before any CloudKit or iCloud Drive call.
/// - **Zero Cloud Key Custody**: Sync keys come strictly from the optical QR + `XWingMLKEM768X25519` device handshake in `ThisDeviceOnly` Keychain.
/// - **Fixed-Bucket Padded Envelopes (`4 KB` / `64 KB` / `1 MB`)**: Apple's servers never see collection names, document titles, schemas, or record counts.
/// - **Dual Runtime Backing**:
///   - *Mode A (App Store / Entitled Builds)*: `CKContainer(identifier: "iCloud.com.curiodb.app").privateCloudDatabase` + silent push subscription (`curio-zk-sync-v1`).
///   - *Mode B (Direct `.dmg` / Simulator / Unprovisioned Builds)*: Automatic fallback to Ubiquity / iCloud Drive `CurioEncryptedRelay` directory without ever triggering an unentitled `CKContainer` Objective-C `CKException`.
/// Transport-level abstraction over a custom CloudKit record zone (`CurioZeroKnowledgeZone`),
/// enabling cursor-paginated `CKFetchRecordZoneChangesOperation` fetches in production and deterministic
/// multi-page (>150 envelope) stress tests without live iCloud network dependencies.
public struct CloudKitZoneStoredRecord: Sendable, Equatable {
    public var recordName: String
    public var recordType: String
    public var payloadBytes: Data
    public var epochNumber: UInt64?
    public var paddedBucketSize: Int?

    public init(
        recordName: String,
        recordType: String,
        payloadBytes: Data,
        epochNumber: UInt64? = nil,
        paddedBucketSize: Int? = nil
    ) {
        self.recordName = recordName
        self.recordType = recordType
        self.payloadBytes = payloadBytes
        self.epochNumber = epochNumber
        self.paddedBucketSize = paddedBucketSize
    }
}

public enum CloudKitZoneDriverError: Error, Sendable, Equatable {
    case changeTokenExpired
    case zoneNotFound
}

public protocol CloudKitZoneRelayBackend: Sendable {
    func ensureCustomZoneAndSubscription(settings: CurioSyncSettings) async throws
    func fetchZoneChangesPage(
        since changeTokenData: Data?
    ) async throws -> (
        changedRecords: [CloudKitZoneStoredRecord],
        deletedRecordNames: [String],
        nextChangeTokenData: Data?,
        moreComing: Bool
    )
    func fetchSingleRecord(recordName: String) async throws -> CloudKitZoneStoredRecord?
    func modifyZoneRecords(
        saving: [CloudKitZoneStoredRecord],
        deletingRecordNames: [String]
    ) async throws
}

public final class ZeroKnowledgeiCloudRelay: @unchecked Sendable {
    public static let shared = ZeroKnowledgeiCloudRelay()

    public static let containerIdentifier = "iCloud.com.curiodb.app"
    public static let customZoneName = "CurioZeroKnowledgeZone"
    public static let relaySubfolderName = "CurioEncryptedRelay"
    public static let subscriptionID = "curio-zk-zone-sync-v2"

    public static let envelopeRecordType = "CurioSealedEnvelope"
    public static let rotationRecordType = "CurioEpochRotation"
    public static let pairingRecordType = "CurioPairingHandshake"
    public static let peerAnnouncementRecordType = "CurioPeerAnnouncement"
    private static let subscriptionRegisteredKey = "curio.sync.ckZoneSubscriptionRegistered.v2"
    fileprivate static var customZoneID: CKRecordZone.ID {
        CKRecordZone.ID(zoneName: customZoneName, ownerName: CKCurrentUserDefaultName)
    }

    public enum TransportBacking: String, Sendable, Equatable {
        case cloudKitPrivateDatabase
        case iCloudDriveDirectory
        case requiresFolderSelection

        public var displayLabel: String {
            switch self {
            case .cloudKitPrivateDatabase:
                return "CloudKit Private Database (Zero-Knowledge)"
            case .iCloudDriveDirectory:
                return "iCloud Drive Encrypted Relay"
            case .requiresFolderSelection:
                return "Select iCloud Drive Folder"
            }
        }
    }

    private let syncSettings: CurioSyncSettings
    private let privacyPolicy: CurioPrivacyPolicy
    private let customRelayDirectoryURL: URL?
    private let customCloudKitBackend: CloudKitZoneRelayBackend?
    private let synchronizableKeychainBackend: SynchronizableKeychainBackendProtocol?
    private let mailboxRelay = BlindMailboxSyncRelay()
    private let activeEnvelopeCacheLock = NSLock()
    private var cachedZoneEnvelopesByName: [String: PaddedSealedEnvelope] = [:]
    private var cachedPeerAnnouncementsByName: [String: Data] = [:]
    private var lastPublishedPeerCardDigest: String?
    private var lastLocalRevokedState: Bool = false

    public var isLocalDeviceRevokedFromSameAppleIDCluster: Bool {
        activeEnvelopeCacheLock.withLock { lastLocalRevokedState }
    }

    public init(
        syncSettings: CurioSyncSettings = .shared,
        privacyPolicy: CurioPrivacyPolicy = .shared,
        customRelayDirectoryURL: URL? = nil,
        cloudKitBackend: CloudKitZoneRelayBackend? = nil,
        synchronizableKeychainBackend: SynchronizableKeychainBackendProtocol? = nil
    ) {
        self.syncSettings = syncSettings
        self.privacyPolicy = privacyPolicy
        self.customRelayDirectoryURL = customRelayDirectoryURL
        self.customCloudKitBackend = cloudKitBackend
        if let synchronizableKeychainBackend {
            self.synchronizableKeychainBackend = synchronizableKeychainBackend
        } else if cloudKitBackend == nil,
                  customRelayDirectoryURL == nil,
                  ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            self.synchronizableKeychainBackend = SystemSynchronizableKeychainBackend()
        } else {
            self.synchronizableKeychainBackend = nil
        }
    }

    /// Reconciles or publishes the Same-Apple-ID zero-knowledge sync cluster seed in iCloud Keychain (`kSecAttrSynchronizable`)
    /// whenever Encrypted iCloud Relay + Same-Apple-ID Auto-Sync are enabled and Offline Mode is OFF.
    @discardableResult
    public func reconcileSameAppleIDBootstrapIfEnabled(
        using coordinator: CurioSyncCoordinator
    ) -> SameAppleIDBootstrapReconcileResult? {
        guard !privacyPolicy.isOfflineModeEnabled,
              syncSettings.isSameAppleIDAutoSyncEnabled,
              let synchronizableKeychainBackend else {
            activeEnvelopeCacheLock.withLock { lastLocalRevokedState = false }
            return nil
        }
        guard let outcome = try? SameAppleIDKeychainBootstrap.reconcile(
            keyring: coordinator.keyring,
            vaultKeyManager: coordinator.vaultKeyManager,
            backend: synchronizableKeychainBackend
        ) else {
            return nil
        }
        activeEnvelopeCacheLock.withLock {
            lastLocalRevokedState = outcome.isLocalDeviceRevoked
            if outcome.didAdoptNewClusterKey {
                cachedZoneEnvelopesByName.removeAll()
                cachedPeerAnnouncementsByName.removeAll()
                lastPublishedPeerCardDigest = nil
                syncSettings.cloudKitZoneChangeTokenData = nil
            }
        }
        return outcome
    }

    /// Immediately propagates an unlinked/revoked peer device and the rotated post-quantum epoch key into Synchronizable Keychain.
    public func notifyPeerUnlinked(
        _ revokedDeviceID: UUID,
        using coordinator: CurioSyncCoordinator
    ) {
        guard !privacyPolicy.isOfflineModeEnabled,
              syncSettings.isSameAppleIDAutoSyncEnabled,
              let synchronizableKeychainBackend else {
            return
        }
        SameAppleIDKeychainBootstrap.recordPeerRevocation(
            revokedDeviceID: revokedDeviceID,
            keyring: coordinator.keyring,
            vaultKeyManager: coordinator.vaultKeyManager,
            backend: synchronizableKeychainBackend
        )
        activeEnvelopeCacheLock.withLock {
            lastPublishedPeerCardDigest = nil
        }
    }

    // MARK: - 1. Crash-Safe Runtime Entitlement Inspection (Zero `CKException` Risk)

    /// Safely inspects embedded code-signing entitlements at runtime BEFORE ever calling `CKContainer(identifier:)`.
    /// Returns `false` in `swift test`, Direct `.dmg` `Developer ID` builds without a provisioning profile, and iOS Simulator builds.
    public static var isCloudKitContainerEntitled: Bool {
        hasEmbeddedContainerEntitlement(
            entitlementKey: "com.apple.developer.icloud-container-identifiers",
            expectedContainer: containerIdentifier
        )
    }

    /// Safely checks whether the current binary holds the ubiquity (`CloudDocuments`) container entitlement.
    public static var isUbiquityContainerEntitled: Bool {
        hasEmbeddedContainerEntitlement(
            entitlementKey: "com.apple.developer.ubiquity-container-identifiers",
            expectedContainer: containerIdentifier
        )
    }

    private static func hasEmbeddedContainerEntitlement(
        entitlementKey: String,
        expectedContainer: String
    ) -> Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else {
            return false
        }
        guard let rawValue = SecTaskCopyValueForEntitlement(task, entitlementKey as CFString, nil) else {
            return false
        }
        if let strings = rawValue as? [String] {
            return strings.contains(expectedContainer)
        }
        if let nsArray = rawValue as? NSArray {
            return nsArray.compactMap { $0 as? String }.contains(expectedContainer)
        }
        return false
        #else
        #if targetEnvironment(simulator)
        return false
        #else
        if let provisionPath = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
           let rawBytes = try? Data(contentsOf: URL(fileURLWithPath: provisionPath)),
           let plistDict = extractEmbeddedProvisionPlist(from: rawBytes),
           let entitlements = plistDict["Entitlements"] as? [String: Any],
           let containers = entitlements[entitlementKey] as? [String] {
            return containers.contains(expectedContainer)
        }
        // App Store distribution builds strip `embedded.mobileprovision`; `CurioiOSAppStore.entitlements`
        // declares `iCloud.com.curiodb.app` for `com.curiodb.app`.
        if expectedContainer == containerIdentifier,
           let bundleID = Bundle.main.bundleIdentifier,
           bundleID == "com.curiodb.app" {
            return true
        }
        return false
        #endif
        #endif
    }

    #if !os(macOS) && !targetEnvironment(simulator)
    private static func extractEmbeddedProvisionPlist(from cmsData: Data) -> [String: Any]? {
        let startMarker = Data("<plist".utf8)
        let endMarker = Data("</plist>".utf8)
        guard let startRange = cmsData.range(of: startMarker),
              let endRange = cmsData.range(of: endMarker, in: startRange.lowerBound..<cmsData.endIndex) else {
            return nil
        }
        let xmlSlice = cmsData.subdata(in: startRange.lowerBound..<endRange.upperBound)
        return (try? PropertyListSerialization.propertyList(from: xmlSlice, options: [], format: nil)) as? [String: Any]
    }
    #endif

    // MARK: - 2. Mode B Directory & Security-Scoped Bookmark Helpers (Direct `.dmg` & Simulator)

    /// Default local `~/Library/Mobile Documents/com~apple~CloudDocs` path on macOS for pre-pointing `NSOpenPanel`.
    public static var defaultLocaliCloudDriveRootURL: URL? {
        #if os(macOS)
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        #else
        return nil
        #endif
    }

    public var activeTransportBacking: TransportBacking {
        if customCloudKitBackend != nil {
            return .cloudKitPrivateDatabase
        }
        if customRelayDirectoryURL != nil {
            return .iCloudDriveDirectory
        }
        if Self.isCloudKitContainerEntitled {
            return .cloudKitPrivateDatabase
        }
        if resolveFallbackRelayDirectoryURL() != nil {
            return .iCloudDriveDirectory
        }
        return .requiresFolderSelection
    }

    /// True when the relay can run immediately without asking the user to pick an iCloud Drive folder.
    public var isReadyWithoutFolderPrompt: Bool {
        activeTransportBacking != .requiresFolderSelection
    }

    /// Saves a security-scoped (macOS) or standard (iOS) bookmark for a user-selected iCloud Drive folder,
    /// automatically creating/targeting the `CurioEncryptedRelay` subdirectory when the root iCloud Drive folder is chosen.
    @discardableResult
    public static func configureRelayDirectoryBookmark(
        from selectedURL: URL,
        settings: CurioSyncSettings = .shared
    ) throws -> URL {
        let didAccess = selectedURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess { selectedURL.stopAccessingSecurityScopedResource() }
        }

        let targetURL: URL
        if selectedURL.lastPathComponent == relaySubfolderName {
            targetURL = selectedURL
        } else {
            targetURL = selectedURL.appendingPathComponent(relaySubfolderName, isDirectory: true)
        }
        try FileManager.default.createDirectory(at: targetURL, withIntermediateDirectories: true)

        let bookmarkData: Data? = {
            #if os(macOS)
            if let scoped = try? selectedURL.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) {
                return scoped
            }
            #endif
            return try? selectedURL.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }()

        if let bookmarkData {
            settings.iCloudRelayBookmarkData = bookmarkData
        }
        settings.iCloudRelayFolderDisplayPath = targetURL.path
        return targetURL
    }

    /// Resolves the Mode B Ubiquity / iCloud Drive relay directory (along with the parent security-scoped URL if bookmarked).
    public func resolveFallbackRelayDirectoryURL() -> URL? {
        resolveFallbackRelayScope()?.relayDirectoryURL
    }

    private func resolveFallbackRelayScope() -> (securityScopeURL: URL, relayDirectoryURL: URL)? {
        if let customRelayDirectoryURL {
            return (customRelayDirectoryURL, customRelayDirectoryURL)
        }

        if Self.isUbiquityContainerEntitled,
           let ubiquityBase = FileManager.default.url(forUbiquityContainerIdentifier: Self.containerIdentifier) {
            let dir = ubiquityBase.appendingPathComponent("Documents/\(Self.relaySubfolderName)", isDirectory: true)
            return (dir, dir)
        }

        if let bookmark = syncSettings.iCloudRelayBookmarkData {
            var isStale = false
            #if os(macOS)
            let resolved = (try? URL(
                resolvingBookmarkData: bookmark,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )) ?? (try? URL(
                resolvingBookmarkData: bookmark,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ))
            #else
            let resolved = try? URL(
                resolvingBookmarkData: bookmark,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            #endif
            if let resolved {
                let relayDir = resolved.lastPathComponent == Self.relaySubfolderName
                    ? resolved
                    : resolved.appendingPathComponent(Self.relaySubfolderName, isDirectory: true)
                return (resolved, relayDir)
            }
        }

        if let path = syncSettings.iCloudRelayFolderDisplayPath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !path.isEmpty {
            let url = URL(fileURLWithPath: path, isDirectory: true)
            return (url, url)
        }

        return nil
    }

    // MARK: - 3. Synchronize Sealed Envelopes & Epoch Rotations

    @discardableResult
    public func synchronize(
        using coordinator: CurioSyncCoordinator,
        pendingRotations: [EpochRotationEnvelope] = []
    ) async throws -> (pushed: Int, pulled: Int) {
        // Hard Air-Gap Gate BEFORE any CloudKit or iCloud Drive I/O!
        if privacyPolicy.isOfflineModeEnabled {
            privacyPolicy.recordSyncRelayActivity(
                host: "icloud.apple.com",
                method: "SYNC",
                statusSummary: "Blocked (Offline Mode)",
                wasBlocked: true
            )
            throw CurioSecurityError.offlineModeActive
        }

        let bootstrapOutcome = reconcileSameAppleIDBootstrapIfEnabled(using: coordinator)
        if bootstrapOutcome?.isLocalDeviceRevoked == true {
            return (0, 0)
        }
        let activeSameAppleIDSeed = bootstrapOutcome?.activeSeed

        let persistedRotations = coordinator.keyring.pendingEpochRotations
        if activeSameAppleIDSeed == nil {
            guard !coordinator.keyring.trustedPeers.isEmpty || !pendingRotations.isEmpty || !persistedRotations.isEmpty else {
                return (0, 0)
            }
        }

        if customCloudKitBackend != nil || (customRelayDirectoryURL == nil && Self.isCloudKitContainerEntitled) {
            return try await synchronizeViaCloudKit(
                using: coordinator,
                pendingRotations: pendingRotations,
                activeSameAppleIDSeed: activeSameAppleIDSeed
            )
        } else {
            return try synchronizeViaUbiquityOrDirectory(
                using: coordinator,
                pendingRotations: pendingRotations,
                activeSameAppleIDSeed: activeSameAppleIDSeed
            )
        }
    }

    // MARK: Mode A — Entitled CloudKit Private Database (`CurioZeroKnowledgeZone` + `CKServerChangeToken`)

    private func resolvedCloudKitBackend() -> CloudKitZoneRelayBackend {
        if let customCloudKitBackend {
            return customCloudKitBackend
        }
        return LiveCloudKitZoneRelayBackend(containerIdentifier: Self.containerIdentifier)
    }

    private func synchronizeViaCloudKit(
        using coordinator: CurioSyncCoordinator,
        pendingRotations: [EpochRotationEnvelope],
        activeSameAppleIDSeed: SameAppleIDCloudSyncSeed?
    ) async throws -> (pushed: Int, pulled: Int) {
        let backend = resolvedCloudKitBackend()
        try await backend.ensureCustomZoneAndSubscription(settings: syncSettings)

        var pushed = 0
        var pulled = 0
        let localID = coordinator.keyring.localDeviceDescriptor.deviceID

        // 0. Publish our signed Same-Apple-ID peer announcement card (and prune any revoked peer cards)
        if let activeSeed = activeSameAppleIDSeed,
           let card = try? coordinator.keyring.makeSignedSameAppleIDPeerCard(for: activeSeed),
           let cardBytes = try? JSONEncoder().encode(card) {
            let fpB64 = card.peer.publicKeyFingerprint.base64EncodedString()
            let cardDigest = "\(activeSeed.clusterID.uuidString):\(activeSeed.epochNumber):\(card.peer.deviceName):\(fpB64)"
            let shouldPublishCard: Bool = activeEnvelopeCacheLock.withLock {
                lastPublishedPeerCardDigest != cardDigest || syncSettings.cloudKitZoneChangeTokenData == nil
            }
            let revokedCardDeletes = activeSeed.revokedDeviceIDs.map { "peer_card_\($0.uuidString.uppercased())" }
            if shouldPublishCard {
                let cardRec = CloudKitZoneStoredRecord(
                    recordName: "peer_card_\(localID.uuidString.uppercased())",
                    recordType: Self.peerAnnouncementRecordType,
                    payloadBytes: cardBytes,
                    epochNumber: activeSeed.epochNumber
                )
                try await modifyZoneRecordsWithZoneRecovery(
                    backend: backend,
                    saving: [cardRec],
                    deleting: revokedCardDeletes
                )
                activeEnvelopeCacheLock.withLock {
                    lastPublishedPeerCardDigest = cardDigest
                }
            } else if !revokedCardDeletes.isEmpty {
                try? await modifyZoneRecordsWithZoneRecovery(
                    backend: backend,
                    saving: [],
                    deleting: revokedCardDeletes
                )
            }
        }

        // 1. Push any outbound EpochRotationEnvelope records into `CurioZeroKnowledgeZone`
        let effectiveRotations = coordinator.keyring.pendingEpochRotations(
            forTransport: "cloudkit",
            merging: pendingRotations
        )
        if !effectiveRotations.isEmpty {
            let rotRecords: [CloudKitZoneStoredRecord] = try effectiveRotations.map { rot in
                CloudKitZoneStoredRecord(
                    recordName: "rot_\(rot.newEpochNumber)_\(rot.recipientDeviceID.uuidString.prefix(8))",
                    recordType: Self.rotationRecordType,
                    payloadBytes: try JSONEncoder().encode(rot),
                    epochNumber: rot.newEpochNumber
                )
            }
            try await modifyZoneRecordsWithZoneRecovery(backend: backend, saving: rotRecords, deleting: [])
            coordinator.keyring.confirmEpochRotationsDelivered(effectiveRotations, forTransport: "cloudkit")
        }

        // 2. Paginate ALL changed records in `CurioZeroKnowledgeZone` using persisted `CKServerChangeToken`
        //    (never truncating at 100 records, automatically recovering from `changeTokenExpired` or `zoneNotFound`).
        let (fetchedRecords, deletedNames, candidateNextToken) = try await fetchAllZoneChangesPaginated(backend: backend)

        if !deletedNames.isEmpty {
            activeEnvelopeCacheLock.withLock {
                for delName in deletedNames {
                    cachedZoneEnvelopesByName.removeValue(forKey: delName)
                    cachedPeerAnnouncementsByName.removeValue(forKey: delName)
                }
            }
        }

        // 2b. Verify & ingest any Same-Apple-ID `CurioPeerAnnouncement` records BEFORE decrypting envelopes
        var unverifiedPeerCardNames = Set<String>()
        if let activeSeed = activeSameAppleIDSeed {
            var candidatePeerPayloads: [String: Data] = activeEnvelopeCacheLock.withLock {
                cachedPeerAnnouncementsByName
            }
            for rec in fetchedRecords where rec.recordType == Self.peerAnnouncementRecordType {
                candidatePeerPayloads[rec.recordName] = rec.payloadBytes
            }
            for (recName, payload) in candidatePeerPayloads {
                guard let card = try? JSONDecoder().decode(SignedSameAppleIDPeerCard.self, from: payload) else {
                    continue
                }
                if card.peer.deviceID == localID || activeSeed.revokedDeviceIDs.contains(card.peer.deviceID) {
                    continue
                }
                if card.verify(against: activeSeed) {
                    _ = try? coordinator.keyring.ingestVerifiedSameAppleIDPeer(card, activeSeed: activeSeed)
                } else {
                    unverifiedPeerCardNames.insert(recName)
                }
            }
            activeEnvelopeCacheLock.withLock {
                cachedPeerAnnouncementsByName = candidatePeerPayloads.filter { unverifiedPeerCardNames.contains($0.key) }
            }
        }

        // 3. Apply any EpochRotationEnvelope addressed specifically to this device
        var recordNamesToDelete: [String] = []
        var failedRotationApply = false
        for rec in fetchedRecords where rec.recordType == Self.rotationRecordType {
            guard let rot = try? JSONDecoder().decode(EpochRotationEnvelope.self, from: rec.payloadBytes),
                  rot.recipientDeviceID == localID else {
                continue
            }
            if (try? coordinator.keyring.applyEpochRotationNotice(rot)) != nil {
                recordNamesToDelete.append(rec.recordName)
            } else {
                failedRotationApply = true
            }
        }

        // 4. Merge newly fetched `CurioSealedEnvelope` records into our local zone view & apply in 2 passes
        //    sorted by `(epochNumber, ratchetStep)` so hub `SignedClusterRoster` envelopes introduce sibling spokes!
        var candidatesByName: [String: PaddedSealedEnvelope] = activeEnvelopeCacheLock.withLock {
            cachedZoneEnvelopesByName
        }

        for rec in fetchedRecords where rec.recordType == Self.envelopeRecordType {
            guard let env = try? JSONDecoder().decode(PaddedSealedEnvelope.self, from: rec.payloadBytes) else {
                continue
            }
            candidatesByName[rec.recordName] = env
        }

        let sortedCandidates: [(recordName: String, env: PaddedSealedEnvelope)] = candidatesByName
            .map { ($0.key, $0.value) }
            .sorted {
                if $0.env.epochNumber != $1.env.epochNumber {
                    return $0.env.epochNumber < $1.env.epochNumber
                }
                return $0.env.ratchetStep < $1.env.ratchetStep
            }

        let activeEpoch = coordinator.keyring.currentEpochNumber
        var processedNames = Set<String>()
        var deferredOrFailedNames = Set<String>()

        for pass in 0..<2 {
            var learnedOrAppliedInPass = false
            for candidate in sortedCandidates where candidate.env.senderDeviceID != localID && !processedNames.contains(candidate.recordName) {
                if candidate.env.epochNumber < activeEpoch {
                    recordNamesToDelete.append(candidate.recordName)
                    processedNames.insert(candidate.recordName)
                    deferredOrFailedNames.remove(candidate.recordName)
                    continue
                }
                do {
                    try coordinator.applyInboundEnvelope(candidate.env, channel: .mesh)
                    pulled += 1
                    processedNames.insert(candidate.recordName)
                    deferredOrFailedNames.remove(candidate.recordName)
                    learnedOrAppliedInPass = true
                } catch CurioSyncError.replayOrDuplicateStep {
                    processedNames.insert(candidate.recordName)
                    deferredOrFailedNames.remove(candidate.recordName)
                } catch CurioSyncError.untrustedOrRevokedSender {
                    deferredOrFailedNames.insert(candidate.recordName)
                    if pass == 0 {
                        continue
                    }
                } catch {
                    deferredOrFailedNames.insert(candidate.recordName)
                    ZeroTelemetryDiagnostics.shared.record(
                        severity: .warning,
                        subsystem: "iCloudRelay",
                        code: "CK_ENV_SKIP",
                        summary: error.localizedDescription
                    )
                }
            }
            if !learnedOrAppliedInPass {
                break
            }
        }

        // Safe multi-peer retention: NEVER delete active-epoch envelopes when `trustedPeers.count <= 1`,
        // because spoke peers in a 3+ device hub-and-spoke mesh (or newly paired devices) still need them!
        // Only prune obsolete epochs (`< activeEpoch`) or cap excess historical envelopes (`> 512` per sender).
        let activeBySender = Dictionary(
            grouping: sortedCandidates.filter { $0.env.epochNumber == activeEpoch },
            by: { $0.env.senderDeviceID }
        )
        for (_, senderItems) in activeBySender where senderItems.count > 512 {
            let ordered = senderItems.sorted { $0.env.ratchetStep < $1.env.ratchetStep }
            for stale in ordered.prefix(senderItems.count - 512) {
                recordNamesToDelete.append(stale.recordName)
            }
        }

        let deletedSet = Set(recordNamesToDelete)
        activeEnvelopeCacheLock.withLock {
            if deferredOrFailedNames.isEmpty && !failedRotationApply && unverifiedPeerCardNames.isEmpty {
                cachedZoneEnvelopesByName.removeAll()
                syncSettings.cloudKitZoneChangeTokenData = candidateNextToken
            } else {
                // Hold `cloudKitZoneChangeTokenData` back whenever any inbound envelope or rotation failed
                // (e.g., locked RAM-only vault or missing hub `SignedClusterRoster`) so no inbound record is ever lost!
                cachedZoneEnvelopesByName = candidatesByName.filter { key, env in
                    !deletedSet.contains(key) && env.epochNumber >= activeEpoch && deferredOrFailedNames.contains(key)
                }
            }
        }

        if !recordNamesToDelete.isEmpty {
            try? await Self.executeWithCloudKitRetry {
                try await backend.modifyZoneRecords(saving: [], deletingRecordNames: Array(deletedSet))
            }
        }

        // 5. Seal & upload our outbound fixed-bucket `PaddedSealedEnvelope`(s), confirming `"cloudkit"` cursor ONLY after upload succeeds (`SEC-17`)!
        for _ in 0..<64 {
            guard let outbound = try coordinator.produceOutboundEnvelopeIfNeeded(
                includeFullOriginals: syncSettings.downloadOriginalsAutomatically,
                transportID: "cloudkit",
                channel: .mesh,
                deferCursorCommit: true,
                allowSolitaryClusterSeed: activeSameAppleIDSeed != nil
            ) else {
                break
            }
            let encodedBytes = try JSONEncoder().encode(outbound)
            let outRecord = CloudKitZoneStoredRecord(
                recordName: outbound.blindedEnvelopeID,
                recordType: Self.envelopeRecordType,
                payloadBytes: encodedBytes,
                epochNumber: outbound.epochNumber,
                paddedBucketSize: outbound.paddedBucketSize
            )
            try await modifyZoneRecordsWithZoneRecovery(backend: backend, saving: [outRecord], deleting: [])
            try coordinator.confirmOutboundDelivery(forTransport: "cloudkit")
            pushed += 1
            if !coordinator.hasMorePendingOutboundPages(forTransport: "cloudkit") {
                break
            }
        }

        privacyPolicy.recordSyncRelayActivity(
            host: "icloud.apple.com",
            method: "CLOUDKIT",
            statusSummary: "Zero-Knowledge Zone Relay ↑\(pushed) ↓\(pulled)",
            wasBlocked: false
        )
        return (pushed, pulled)
    }

    private func fetchAllZoneChangesPaginated(
        backend: CloudKitZoneRelayBackend
    ) async throws -> (records: [CloudKitZoneStoredRecord], deletedNames: [String], finalToken: Data?) {
        var currentToken = syncSettings.cloudKitZoneChangeTokenData
        var allRecordsByName: [String: CloudKitZoneStoredRecord] = [:]
        var allDeletedNames: Set<String> = []
        var didResetExpiredToken = false

        while true {
            do {
                let page = try await Self.executeWithCloudKitRetry {
                    try await backend.fetchZoneChangesPage(since: currentToken)
                }
                for rec in page.changedRecords {
                    allRecordsByName[rec.recordName] = rec
                    allDeletedNames.remove(rec.recordName)
                }
                for delName in page.deletedRecordNames {
                    allRecordsByName.removeValue(forKey: delName)
                    allDeletedNames.insert(delName)
                }
                currentToken = page.nextChangeTokenData
                if !page.moreComing {
                    break
                }
            } catch CloudKitZoneDriverError.changeTokenExpired {
                guard !didResetExpiredToken else { throw CurioSyncError.transportError("CloudKit zone change token repeatedly expired.") }
                didResetExpiredToken = true
                currentToken = nil
                syncSettings.cloudKitZoneChangeTokenData = nil
                allRecordsByName.removeAll()
                allDeletedNames.removeAll()
            } catch CloudKitZoneDriverError.zoneNotFound {
                guard !didResetExpiredToken else { break }
                didResetExpiredToken = true
                currentToken = nil
                syncSettings.cloudKitZoneChangeTokenData = nil
                syncSettings.isCloudKitZoneCreated = false
                try await backend.ensureCustomZoneAndSubscription(settings: syncSettings)
                allRecordsByName.removeAll()
                allDeletedNames.removeAll()
            }
        }

        return (Array(allRecordsByName.values), Array(allDeletedNames), currentToken)
    }

    private func modifyZoneRecordsWithZoneRecovery(
        backend: CloudKitZoneRelayBackend,
        saving: [CloudKitZoneStoredRecord],
        deleting: [String]
    ) async throws {
        do {
            try await Self.executeWithCloudKitRetry {
                try await backend.modifyZoneRecords(saving: saving, deletingRecordNames: deleting)
            }
        } catch CloudKitZoneDriverError.zoneNotFound {
            syncSettings.isCloudKitZoneCreated = false
            syncSettings.cloudKitZoneChangeTokenData = nil
            try await backend.ensureCustomZoneAndSubscription(settings: syncSettings)
            try await Self.executeWithCloudKitRetry {
                try await backend.modifyZoneRecords(saving: saving, deletingRecordNames: deleting)
            }
        }
    }

    fileprivate static func normalizeCloudKitDriverError(_ error: Error) -> Error {
        if let driverErr = error as? CloudKitZoneDriverError {
            return driverErr
        }
        let nsErr = error as NSError
        guard nsErr.domain == CKErrorDomain else { return error }
        let ckErr = CKError(_nsError: nsErr)
        switch ckErr.code {
        case .changeTokenExpired:
            return CloudKitZoneDriverError.changeTokenExpired
        case .zoneNotFound, .userDeletedZone:
            return CloudKitZoneDriverError.zoneNotFound
        case .partialFailure:
            if let partials = ckErr.partialErrorsByItemID?.values {
                for sub in partials {
                    let subNS = sub as NSError
                    if subNS.domain == CKErrorDomain {
                        let subCK = CKError(_nsError: subNS)
                        if subCK.code == .zoneNotFound || subCK.code == .userDeletedZone {
                            return CloudKitZoneDriverError.zoneNotFound
                        }
                        if subCK.code == .changeTokenExpired {
                            return CloudKitZoneDriverError.changeTokenExpired
                        }
                    }
                }
            }
            return ckErr
        default:
            return ckErr
        }
    }

    fileprivate static func transientCloudKitRetryDelay(for error: Error, attempt: Int) -> TimeInterval? {
        let nsErr = error as NSError
        guard nsErr.domain == CKErrorDomain else { return nil }
        let ckErr = CKError(_nsError: nsErr)
        let retryable: Set<CKError.Code> = [
            .requestRateLimited,
            .serviceUnavailable,
            .zoneBusy,
            .networkUnavailable,
            .networkFailure
        ]
        if retryable.contains(ckErr.code) {
            if let explicit = ckErr.retryAfterSeconds, explicit > 0 {
                return min(max(explicit, 0.01), 30.0)
            }
            return min(0.25 * Double(1 << attempt), 15.0)
        }
        if ckErr.code == .partialFailure, let partials = ckErr.partialErrorsByItemID?.values {
            var maxDelay: TimeInterval?
            for sub in partials {
                guard let subDelay = transientCloudKitRetryDelay(for: sub, attempt: attempt) else {
                    return nil
                }
                maxDelay = max(maxDelay ?? 0, subDelay)
            }
            return maxDelay
        }
        return nil
    }

    fileprivate static func executeWithCloudKitRetry<T>(
        maxAttempts: Int = 3,
        _ operation: () async throws -> T
    ) async throws -> T {
        var attempt = 0
        while true {
            do {
                return try await operation()
            } catch {
                let normalized = normalizeCloudKitDriverError(error)
                if let driverErr = normalized as? CloudKitZoneDriverError {
                    throw driverErr
                }
                attempt += 1
                if attempt < maxAttempts,
                   let delay = transientCloudKitRetryDelay(for: normalized, attempt: attempt) {
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    continue
                }
                throw normalized
            }
        }
    }

    // MARK: Mode B — Ubiquity / iCloud Drive Directory Relay (Direct `.dmg`, Simulator & Test Runner)

    private func synchronizeViaUbiquityOrDirectory(
        using coordinator: CurioSyncCoordinator,
        pendingRotations: [EpochRotationEnvelope],
        activeSameAppleIDSeed: SameAppleIDCloudSyncSeed? = nil
    ) throws -> (pushed: Int, pulled: Int) {
        guard let scope = resolveFallbackRelayScope() else {
            throw CurioSyncError.transportError("Select your iCloud Drive folder to enable Encrypted iCloud Relay.")
        }

        let accessed = scope.securityScopeURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { scope.securityScopeURL.stopAccessingSecurityScopedResource() }
        }

        let fm = FileManager.default
        try fm.createDirectory(at: scope.relayDirectoryURL, withIntermediateDirectories: true)

        // Hydrate any evicted `.icloud` placeholder files so remote envelopes download on demand!
        triggerDownloadForEvictedUbiquitousStubs(in: scope.relayDirectoryURL)

        let res = try mailboxRelay.synchronize(
            using: coordinator,
            directoryURL: scope.relayDirectoryURL,
            pendingRotations: pendingRotations,
            activeSameAppleIDSeed: activeSameAppleIDSeed
        )

        privacyPolicy.recordSyncRelayActivity(
            host: "icloud.apple.com",
            method: "ICLOUD_DRIVE",
            statusSummary: "Zero-Knowledge Relay ↑\(res.pushed) ↓\(res.pulled)",
            wasBlocked: false
        )
        return res
    }

    private func triggerDownloadForEvictedUbiquitousStubs(in directoryURL: URL) {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.ubiquitousItemDownloadingStatusKey],
            options: []
        )) ?? []

        for item in items {
            if item.pathExtension == "icloud" {
                try? fm.startDownloadingUbiquitousItem(at: item)
                continue
            }
            if let vals = try? item.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]),
               vals.ubiquitousItemDownloadingStatus == .notDownloaded {
                try? fm.startDownloadingUbiquitousItem(at: item)
            }
        }
    }

    // MARK: - 4. Remote Optical QR + Post-Quantum (`XWingMLKEM768X25519`) Pairing Relay

    /// Used by the joining device (e.g. iPhone on cellular) after scanning the host's QR code when not on the same Wi-Fi LAN.
    /// Encrypts the join request using an AEAD key derived from the QR code's one-time optical secret.
    public func depositPairingRequest(
        descriptor: QRPairingSessionDescriptor,
        using coordinator: CurioSyncCoordinator
    ) async throws {
        if privacyPolicy.isOfflineModeEnabled {
            privacyPolicy.recordSyncRelayActivity(
                host: "icloud.apple.com",
                method: "PAIR_REQ",
                statusSummary: "Blocked (Offline Mode)",
                wasBlocked: true
            )
            throw CurioSecurityError.offlineModeActive
        }

        let (transportKey, blindTag) = try Self.derivePairingRelayMaterial(from: descriptor)
        let joinRequest = try coordinator.keyring.buildJoinRequest(from: descriptor)
        let plainJSON = try JSONEncoder().encode(joinRequest)
        let aad = Data("CURIO-ICLOUD-PAIR-REQ:\(blindTag)".utf8)
        guard let sealed = try AES.GCM.seal(plainJSON, using: transportKey, authenticating: aad).combined else {
            throw CurioSyncError.kemFailure
        }

        let recordName = "pair_req_\(blindTag)"
        if customCloudKitBackend != nil || (customRelayDirectoryURL == nil && Self.isCloudKitContainerEntitled) {
            let backend = resolvedCloudKitBackend()
            try await backend.ensureCustomZoneAndSubscription(settings: syncSettings)
            let rec = CloudKitZoneStoredRecord(
                recordName: recordName,
                recordType: Self.pairingRecordType,
                payloadBytes: sealed
            )
            try await modifyZoneRecordsWithZoneRecovery(backend: backend, saving: [rec], deleting: [])
        } else if let scope = resolveFallbackRelayScope() {
            let accessed = scope.securityScopeURL.startAccessingSecurityScopedResource()
            defer { if accessed { scope.securityScopeURL.stopAccessingSecurityScopedResource() } }
            try FileManager.default.createDirectory(at: scope.relayDirectoryURL, withIntermediateDirectories: true)
            let fileURL = scope.relayDirectoryURL.appendingPathComponent("\(recordName).curiopair")
            try sealed.write(to: fileURL, options: .atomic)
        } else {
            throw CurioSyncError.transportError("iCloud Relay folder is not configured.")
        }

        privacyPolicy.recordSyncRelayActivity(
            host: "icloud.apple.com",
            method: "PAIR_REQ",
            statusSummary: "Deposited QR-Encrypted Join Request"
        )
    }

    /// Polled by the host device while displaying an active QR pairing sheet to approve remote iCloud pairing requests
    /// and upload the `XWingMLKEM768X25519`-encapsulated `SyncEpochGrantEnvelope`.
    @discardableResult
    public func approvePendingPairingRequestIfPresent(
        descriptor: QRPairingSessionDescriptor,
        using coordinator: CurioSyncCoordinator
    ) async throws -> Bool {
        if privacyPolicy.isOfflineModeEnabled {
            throw CurioSecurityError.offlineModeActive
        }

        let (transportKey, blindTag) = try Self.derivePairingRelayMaterial(from: descriptor)
        let reqName = "pair_req_\(blindTag)"
        let grantName = "pair_grant_\(blindTag)"
        let reqAAD = Data("CURIO-ICLOUD-PAIR-REQ:\(blindTag)".utf8)
        let grantAAD = Data("CURIO-ICLOUD-PAIR-GRANT:\(blindTag)".utf8)

        if customCloudKitBackend != nil || (customRelayDirectoryURL == nil && Self.isCloudKitContainerEntitled) {
            let backend = resolvedCloudKitBackend()
            try await backend.ensureCustomZoneAndSubscription(settings: syncSettings)
            guard let reqRecord = try? await backend.fetchSingleRecord(recordName: reqName) else {
                return false
            }
            let sealedReq = reqRecord.payloadBytes
            let openJSON = try AES.GCM.open(try AES.GCM.SealedBox(combined: sealedReq), using: transportKey, authenticating: reqAAD)
            let joinReq = try JSONDecoder().decode(DevicePairingJoinRequest.self, from: openJSON)
            let grant = try coordinator.keyring.approveJoinRequest(joinReq, vaultKeyManager: coordinator.vaultKeyManager)
            let grantBytes = try JSONEncoder().encode(grant)
            guard let sealedGrant = try AES.GCM.seal(grantBytes, using: transportKey, authenticating: grantAAD).combined else {
                throw CurioSyncError.kemFailure
            }
            let grantRec = CloudKitZoneStoredRecord(
                recordName: grantName,
                recordType: Self.pairingRecordType,
                payloadBytes: sealedGrant
            )
            try await modifyZoneRecordsWithZoneRecovery(backend: backend, saving: [grantRec], deleting: [reqName])
            _ = try? await synchronize(using: coordinator)
            return true
        } else if let scope = resolveFallbackRelayScope() {
            let accessed = scope.securityScopeURL.startAccessingSecurityScopedResource()
            defer { if accessed { scope.securityScopeURL.stopAccessingSecurityScopedResource() } }
            triggerDownloadForEvictedUbiquitousStubs(in: scope.relayDirectoryURL)
            let reqURL = scope.relayDirectoryURL.appendingPathComponent("\(reqName).curiopair")
            guard FileManager.default.fileExists(atPath: reqURL.path),
                  let sealedReq = try? Data(contentsOf: reqURL) else {
                return false
            }
            let openJSON = try AES.GCM.open(try AES.GCM.SealedBox(combined: sealedReq), using: transportKey, authenticating: reqAAD)
            let joinReq = try JSONDecoder().decode(DevicePairingJoinRequest.self, from: openJSON)
            let grant = try coordinator.keyring.approveJoinRequest(joinReq, vaultKeyManager: coordinator.vaultKeyManager)
            let grantBytes = try JSONEncoder().encode(grant)
            guard let sealedGrant = try AES.GCM.seal(grantBytes, using: transportKey, authenticating: grantAAD).combined else {
                throw CurioSyncError.kemFailure
            }
            let grantURL = scope.relayDirectoryURL.appendingPathComponent("\(grantName).curiopair")
            try sealedGrant.write(to: grantURL, options: .atomic)
            try? FileManager.default.removeItem(at: reqURL)
            _ = try? synchronizeViaUbiquityOrDirectory(using: coordinator, pendingRotations: [])
            return true
        }
        return false
    }

    /// Polled by the joining device after `depositPairingRequest` to verify & decapsulate the `SyncEpochGrantEnvelope`.
    public func pollPairingGrant(
        descriptor: QRPairingSessionDescriptor,
        using coordinator: CurioSyncCoordinator
    ) async throws -> Bool {
        if privacyPolicy.isOfflineModeEnabled {
            throw CurioSecurityError.offlineModeActive
        }

        let (transportKey, blindTag) = try Self.derivePairingRelayMaterial(from: descriptor)
        let grantName = "pair_grant_\(blindTag)"
        let grantAAD = Data("CURIO-ICLOUD-PAIR-GRANT:\(blindTag)".utf8)

        if customCloudKitBackend != nil || (customRelayDirectoryURL == nil && Self.isCloudKitContainerEntitled) {
            let backend = resolvedCloudKitBackend()
            try await backend.ensureCustomZoneAndSubscription(settings: syncSettings)
            guard let grantRecord = try? await backend.fetchSingleRecord(recordName: grantName) else {
                return false
            }
            let sealedGrant = grantRecord.payloadBytes
            let plainGrant = try AES.GCM.open(try AES.GCM.SealedBox(combined: sealedGrant), using: transportKey, authenticating: grantAAD)
            let grantEnv = try JSONDecoder().decode(SyncEpochGrantEnvelope.self, from: plainGrant)
            try coordinator.keyring.acceptEpochGrant(grantEnv, from: descriptor, vaultKeyManager: coordinator.vaultKeyManager)
            try? await backend.modifyZoneRecords(saving: [], deletingRecordNames: [grantName])
            _ = try? await synchronize(using: coordinator)
            privacyPolicy.recordSyncRelayActivity(
                host: "icloud.apple.com",
                method: "PAIR_GRANT",
                statusSummary: "Completed Post-Quantum iCloud Pairing"
            )
            return true
        } else if let scope = resolveFallbackRelayScope() {
            let accessed = scope.securityScopeURL.startAccessingSecurityScopedResource()
            defer { if accessed { scope.securityScopeURL.stopAccessingSecurityScopedResource() } }
            triggerDownloadForEvictedUbiquitousStubs(in: scope.relayDirectoryURL)
            let grantURL = scope.relayDirectoryURL.appendingPathComponent("\(grantName).curiopair")
            guard FileManager.default.fileExists(atPath: grantURL.path),
                  let sealedGrant = try? Data(contentsOf: grantURL) else {
                return false
            }
            let plainGrant = try AES.GCM.open(try AES.GCM.SealedBox(combined: sealedGrant), using: transportKey, authenticating: grantAAD)
            let grantEnv = try JSONDecoder().decode(SyncEpochGrantEnvelope.self, from: plainGrant)
            try coordinator.keyring.acceptEpochGrant(grantEnv, from: descriptor, vaultKeyManager: coordinator.vaultKeyManager)
            try? FileManager.default.removeItem(at: grantURL)
            _ = try? synchronizeViaUbiquityOrDirectory(using: coordinator, pendingRotations: [])
            privacyPolicy.recordSyncRelayActivity(
                host: "icloud.apple.com",
                method: "PAIR_GRANT",
                statusSummary: "Completed Post-Quantum iCloud Pairing"
            )
            return true
        }
        return false
    }

    private static func derivePairingRelayMaterial(
        from descriptor: QRPairingSessionDescriptor
    ) throws -> (key: SymmetricKey, blindTag: String) {
        guard let opticalSecret = SyncBase64URL.decode(descriptor.opticalSecretBase64URL),
              opticalSecret.count == 32 else {
            throw CurioSyncError.invalidPairingURI
        }
        let sessionData = Data(descriptor.sessionID.uuidString.uppercased().utf8)
        let key = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: opticalSecret),
            salt: Data("curio.icloud.pair.salt.v1".utf8),
            info: sessionData,
            outputByteCount: 32
        )
        let tag = HMAC<SHA256>.authenticationCode(for: sessionData, using: key)
        let hex = Data(tag).prefix(16).map { String(format: "%02x", $0) }.joined()
        return (key, hex)
    }
}

// MARK: - 5. Production CloudKit Custom Zone Driver (`CurioZeroKnowledgeZone` + `CKServerChangeToken`)

private final class LiveCloudKitZoneRelayBackend: CloudKitZoneRelayBackend {
    private let containerIdentifier: String
    private static let subscriptionRegisteredKey = "curio.sync.ckZoneSubscriptionRegistered.v2"

    init(containerIdentifier: String) {
        self.containerIdentifier = containerIdentifier
    }

    private var privateDB: CKDatabase {
        CKContainer(identifier: containerIdentifier).privateCloudDatabase
    }

    private var zoneID: CKRecordZone.ID {
        ZeroKnowledgeiCloudRelay.customZoneID
    }

    func ensureCustomZoneAndSubscription(settings: CurioSyncSettings) async throws {
        let container = CKContainer(identifier: containerIdentifier)
        if let status = try? await container.accountStatus() {
            switch status {
            case .noAccount:
                throw CurioSyncError.transportError("Sign in to iCloud in System Settings to use Encrypted iCloud Relay.")
            case .restricted:
                throw CurioSyncError.transportError("iCloud access is restricted on this device.")
            default:
                break
            }
        }
        let db = container.privateCloudDatabase
        if !settings.isCloudKitZoneCreated {
            let zone = CKRecordZone(zoneID: zoneID)
            _ = try await db.modifyRecordZones(saving: [zone], deleting: [])
            settings.isCloudKitZoneCreated = true
        }
        if !UserDefaults.standard.bool(forKey: Self.subscriptionRegisteredKey) {
            let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: ZeroKnowledgeiCloudRelay.subscriptionID)
            let info = CKSubscription.NotificationInfo()
            info.shouldSendContentAvailable = true
            sub.notificationInfo = info
            do {
                _ = try await db.modifySubscriptions(saving: [sub], deleting: [])
                UserDefaults.standard.set(true, forKey: Self.subscriptionRegisteredKey)
            } catch {
                // Subscription already exists or push environment unavailable; non-fatal.
            }
        }
    }

    func fetchZoneChangesPage(
        since changeTokenData: Data?
    ) async throws -> (
        changedRecords: [CloudKitZoneStoredRecord],
        deletedRecordNames: [String],
        nextChangeTokenData: Data?,
        moreComing: Bool
    ) {
        let prevToken: CKServerChangeToken?
        if let changeTokenData {
            prevToken = try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: changeTokenData)
        } else {
            prevToken = nil
        }

        do {
            let (modResults, deletions, newToken, moreComing) = try await ZeroKnowledgeiCloudRelay.executeWithCloudKitRetry {
                try await privateDB.recordZoneChanges(
                    inZoneWith: zoneID,
                    since: prevToken
                )
            }

            var changed: [CloudKitZoneStoredRecord] = []
            for (_, modResult) in modResults {
                switch modResult {
                case .success(let mod):
                    if let stored = Self.decodeStoredRecord(from: mod.record) {
                        changed.append(stored)
                    }
                case .failure(let itemError):
                    throw ZeroKnowledgeiCloudRelay.normalizeCloudKitDriverError(itemError)
                }
            }
            let deletedNames = deletions.map(\.recordID.recordName)
            let encodedToken = try? NSKeyedArchiver.archivedData(withRootObject: newToken, requiringSecureCoding: true)
            return (changed, deletedNames, encodedToken, moreComing)
        } catch {
            throw ZeroKnowledgeiCloudRelay.normalizeCloudKitDriverError(error)
        }
    }

    func fetchSingleRecord(recordName: String) async throws -> CloudKitZoneStoredRecord? {
        let recID = CKRecord.ID(recordName: recordName, zoneID: zoneID)
        do {
            let rec = try await privateDB.record(for: recID)
            return Self.decodeStoredRecord(from: rec)
        } catch let ckError as CKError where ckError.code == .unknownItem {
            return nil
        } catch let ckError as CKError where ckError.code == .zoneNotFound || ckError.code == .userDeletedZone {
            throw CloudKitZoneDriverError.zoneNotFound
        }
    }

    func modifyZoneRecords(
        saving: [CloudKitZoneStoredRecord],
        deletingRecordNames: [String]
    ) async throws {
        var tempAssetFiles: [URL] = []
        defer {
            for tmp in tempAssetFiles {
                try? FileManager.default.removeItem(at: tmp)
            }
        }

        var ckSaves: [CKRecord] = []
        for item in saving {
            let recID = CKRecord.ID(recordName: item.recordName, zoneID: zoneID)
            let rec = CKRecord(recordType: item.recordType, recordID: recID)
            if let ep = item.epochNumber {
                rec["epochNumber"] = Int64(bitPattern: ep) as CKRecordValue
            }
            if let bucket = item.paddedBucketSize {
                rec["paddedBucketSize"] = Int64(bucket) as CKRecordValue
            }
            switch item.recordType {
            case ZeroKnowledgeiCloudRelay.rotationRecordType:
                rec["rotationBytes"] = item.payloadBytes as CKRecordValue
            case ZeroKnowledgeiCloudRelay.pairingRecordType,
                 ZeroKnowledgeiCloudRelay.peerAnnouncementRecordType:
                rec["payloadBytes"] = item.payloadBytes as CKRecordValue
            default:
                if item.payloadBytes.count > 262_144 {
                    let tmp = FileManager.default.temporaryDirectory
                        .appendingPathComponent("\(item.recordName)_\(UUID().uuidString.prefix(8)).curioenv")
                    try item.payloadBytes.write(to: tmp, options: .atomic)
                    tempAssetFiles.append(tmp)
                    rec["envelopeAsset"] = CKAsset(fileURL: tmp)
                } else {
                    rec["envelopeBytes"] = item.payloadBytes as CKRecordValue
                }
            }
            ckSaves.append(rec)
        }

        let ckDeletes = deletingRecordNames.map { CKRecord.ID(recordName: $0, zoneID: zoneID) }
        guard !ckSaves.isEmpty || !ckDeletes.isEmpty else { return }

        // Chunk CloudKit batch saves/deletes into <= 350 items per operation to stay safely below CloudKit's 400-item limit!
        let maxOpsPerBatch = 350
        var saveIdx = 0
        var delIdx = 0
        while saveIdx < ckSaves.count || delIdx < ckDeletes.count {
            let saveBudget = min(maxOpsPerBatch, ckSaves.count - saveIdx)
            let saveChunk = Array(ckSaves[saveIdx..<(saveIdx + saveBudget)])
            saveIdx += saveBudget

            let remainingBudget = maxOpsPerBatch - saveChunk.count
            let delBudget = min(remainingBudget, ckDeletes.count - delIdx)
            let delChunk = delBudget > 0 ? Array(ckDeletes[delIdx..<(delIdx + delBudget)]) : []
            delIdx += delBudget

            try await ZeroKnowledgeiCloudRelay.executeWithCloudKitRetry {
                let (saveResults, deleteResults) = try await privateDB.modifyRecords(
                    saving: saveChunk,
                    deleting: delChunk,
                    savePolicy: .allKeys
                )
                for (_, result) in saveResults {
                    if case .failure(let itemErr) = result {
                        throw ZeroKnowledgeiCloudRelay.normalizeCloudKitDriverError(itemErr)
                    }
                }
                for (_, result) in deleteResults {
                    if case .failure(let itemErr) = result {
                        let ns = itemErr as NSError
                        if ns.domain == CKErrorDomain && CKError(_nsError: ns).code == .unknownItem {
                            continue
                        }
                        throw ZeroKnowledgeiCloudRelay.normalizeCloudKitDriverError(itemErr)
                    }
                }
            }
        }
    }

    private static func decodeStoredRecord(from record: CKRecord) -> CloudKitZoneStoredRecord? {
        let payload: Data? = {
            if let inline = record["envelopeBytes"] as? Data { return inline }
            if let rot = record["rotationBytes"] as? Data { return rot }
            if let pair = record["payloadBytes"] as? Data { return pair }
            if let asset = record["envelopeAsset"] as? CKAsset, let url = asset.fileURL {
                return try? Data(contentsOf: url)
            }
            return nil
        }()
        guard let payload else { return nil }
        let epochNum = (record["epochNumber"] as? Int64).map { UInt64(bitPattern: $0) }
        let bucket = (record["paddedBucketSize"] as? Int64).map { Int($0) }
        return CloudKitZoneStoredRecord(
            recordName: record.recordID.recordName,
            recordType: record.recordType,
            payloadBytes: payload,
            epochNumber: epochNum,
            paddedBucketSize: bucket
        )
    }
}
