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
public final class ZeroKnowledgeiCloudRelay: @unchecked Sendable {
    public static let shared = ZeroKnowledgeiCloudRelay()

    public static let containerIdentifier = "iCloud.com.curiodb.app"
    public static let relaySubfolderName = "CurioEncryptedRelay"
    public static let subscriptionID = "curio-zk-sync-v1"

    private static let envelopeRecordType = "CurioSealedEnvelope"
    private static let rotationRecordType = "CurioEpochRotation"
    private static let pairingRecordType = "CurioPairingHandshake"
    private static let subscriptionRegisteredKey = "curio.sync.ckSubscriptionRegistered.v1"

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
    private let mailboxRelay = BlindMailboxSyncRelay()

    public init(
        syncSettings: CurioSyncSettings = .shared,
        privacyPolicy: CurioPrivacyPolicy = .shared,
        customRelayDirectoryURL: URL? = nil
    ) {
        self.syncSettings = syncSettings
        self.privacyPolicy = privacyPolicy
        self.customRelayDirectoryURL = customRelayDirectoryURL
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
        guard let provisionPath = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
              let rawBytes = try? Data(contentsOf: URL(fileURLWithPath: provisionPath)),
              let plistDict = extractEmbeddedProvisionPlist(from: rawBytes),
              let entitlements = plistDict["Entitlements"] as? [String: Any],
              let containers = entitlements[entitlementKey] as? [String] else {
            return false
        }
        return containers.contains(expectedContainer)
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

        guard !coordinator.keyring.trustedPeers.isEmpty || !pendingRotations.isEmpty else {
            return (0, 0)
        }

        if customRelayDirectoryURL == nil && Self.isCloudKitContainerEntitled {
            return try await synchronizeViaCloudKit(
                using: coordinator,
                pendingRotations: pendingRotations
            )
        } else {
            return try synchronizeViaUbiquityOrDirectory(
                using: coordinator,
                pendingRotations: pendingRotations
            )
        }
    }

    // MARK: Mode A — Entitled CloudKit Private Database (`iCloud.com.curiodb.app`)

    private func synchronizeViaCloudKit(
        using coordinator: CurioSyncCoordinator,
        pendingRotations: [EpochRotationEnvelope]
    ) async throws -> (pushed: Int, pulled: Int) {
        let container = CKContainer(identifier: Self.containerIdentifier)
        let privateDB = container.privateCloudDatabase

        await ensureSilentPushSubscriptionIfNeeded(in: privateDB)

        var pushed = 0
        var pulled = 0
        let localID = coordinator.keyring.localDeviceDescriptor.deviceID

        // 1. Push any outbound EpochRotationEnvelope records
        if !pendingRotations.isEmpty {
            let rotRecords: [CKRecord] = try pendingRotations.map { rot in
                let recID = CKRecord.ID(recordName: "rot_\(rot.newEpochNumber)_\(rot.recipientDeviceID.uuidString.prefix(8))")
                let rec = CKRecord(recordType: Self.rotationRecordType, recordID: recID)
                rec["epochNumber"] = Int64(rot.newEpochNumber) as CKRecordValue
                rec["rotationBytes"] = try JSONEncoder().encode(rot) as CKRecordValue
                return rec
            }
            _ = try await privateDB.modifyRecords(saving: rotRecords, deleting: [], savePolicy: .allKeys)
        }

        // 2. Pull & apply any EpochRotationEnvelope addressed to this device
        do {
            let rotQuery = CKQuery(recordType: Self.rotationRecordType, predicate: NSPredicate(value: true))
            let (rotMatches, _) = try await privateDB.records(matching: rotQuery, desiredKeys: nil, resultsLimit: 50)
            var consumedRotIDs: [CKRecord.ID] = []
            for (recID, res) in rotMatches {
                guard case .success(let rec) = res,
                      let bytes = rec["rotationBytes"] as? Data,
                      let rot = try? JSONDecoder().decode(EpochRotationEnvelope.self, from: bytes),
                      rot.recipientDeviceID == localID else {
                    continue
                }
                if (try? coordinator.keyring.applyEpochRotationNotice(rot)) != nil {
                    consumedRotIDs.append(recID)
                }
            }
            if !consumedRotIDs.isEmpty {
                _ = try? await privateDB.modifyRecords(saving: [], deleting: consumedRotIDs, savePolicy: .ifServerRecordUnchanged)
            }
        } catch {
            // Tolerate schema-not-yet-created on a brand-new empty CloudKit container before first push!
        }

        // 3. Pull & apply unseen PaddedSealedEnvelope records sorted by `(epochNumber, ratchetStep)`
        do {
            let envQuery = CKQuery(recordType: Self.envelopeRecordType, predicate: NSPredicate(value: true))
            let (envMatches, _) = try await privateDB.records(matching: envQuery, desiredKeys: nil, resultsLimit: 100)
            var candidates: [(recID: CKRecord.ID, env: PaddedSealedEnvelope)] = []

            for (recID, res) in envMatches {
                guard case .success(let rec) = res,
                      let rawBytes = extractEnvelopeData(from: rec),
                      let env = try? JSONDecoder().decode(PaddedSealedEnvelope.self, from: rawBytes),
                      env.senderDeviceID != localID else {
                    continue
                }
                candidates.append((recID, env))
            }
            candidates.sort {
                if $0.env.epochNumber != $1.env.epochNumber {
                    return $0.env.epochNumber < $1.env.epochNumber
                }
                return $0.env.ratchetStep < $1.env.ratchetStep
            }

            var consumedEnvelopeIDs: [CKRecord.ID] = []
            let totalPeers = coordinator.keyring.trustedPeers.count

            for candidate in candidates {
                do {
                    try coordinator.applyInboundEnvelope(candidate.env)
                    pulled += 1
                    if totalPeers <= 1 {
                        consumedEnvelopeIDs.append(candidate.recID)
                    }
                } catch CurioSyncError.replayOrDuplicateStep {
                    if totalPeers <= 1 {
                        consumedEnvelopeIDs.append(candidate.recID)
                    }
                } catch {
                    ZeroTelemetryDiagnostics.shared.record(
                        severity: .warning,
                        subsystem: "iCloudRelay",
                        code: "CK_ENV_SKIP",
                        summary: error.localizedDescription
                    )
                }
            }

            if !consumedEnvelopeIDs.isEmpty {
                _ = try? await privateDB.modifyRecords(saving: [], deleting: consumedEnvelopeIDs, savePolicy: .ifServerRecordUnchanged)
            }
        } catch {
            // Empty private DB before first `CurioSealedEnvelope` record type creation is benign.
        }

        // 4. Seal & upload our outbound fixed-bucket `PaddedSealedEnvelope` if local changes exist
        if let outbound = try coordinator.produceOutboundEnvelopeIfNeeded(
            includeFullOriginals: syncSettings.downloadOriginalsAutomatically
        ) {
            let encodedBytes = try JSONEncoder().encode(outbound)
            let recID = CKRecord.ID(recordName: outbound.blindedEnvelopeID)
            let rec = CKRecord(recordType: Self.envelopeRecordType, recordID: recID)
            rec["epochNumber"] = Int64(outbound.epochNumber) as CKRecordValue
            rec["paddedBucketSize"] = Int64(outbound.paddedBucketSize) as CKRecordValue

            var tempAssetFile: URL?
            defer {
                if let tempAssetFile {
                    try? FileManager.default.removeItem(at: tempAssetFile)
                }
            }

            if encodedBytes.count > 262_144 {
                let tmp = FileManager.default.temporaryDirectory
                    .appendingPathComponent("\(outbound.blindedEnvelopeID).curioenv")
                try encodedBytes.write(to: tmp, options: .atomic)
                tempAssetFile = tmp
                rec["envelopeAsset"] = CKAsset(fileURL: tmp)
            } else {
                rec["envelopeBytes"] = encodedBytes as CKRecordValue
            }

            _ = try await privateDB.modifyRecords(saving: [rec], deleting: [], savePolicy: .allKeys)
            pushed += 1
        }

        privacyPolicy.recordSyncRelayActivity(
            host: "icloud.apple.com",
            method: "CLOUDKIT",
            statusSummary: "Zero-Knowledge Relay ↑\(pushed) ↓\(pulled)",
            wasBlocked: false
        )
        return (pushed, pulled)
    }

    private func extractEnvelopeData(from record: CKRecord) -> Data? {
        if let inline = record["envelopeBytes"] as? Data {
            return inline
        }
        if let asset = record["envelopeAsset"] as? CKAsset,
           let fileURL = asset.fileURL {
            return try? Data(contentsOf: fileURL)
        }
        return nil
    }

    private func ensureSilentPushSubscriptionIfNeeded(in database: CKDatabase) async {
        if UserDefaults.standard.bool(forKey: Self.subscriptionRegisteredKey) {
            return
        }
        let sub = CKDatabaseSubscription(subscriptionID: Self.subscriptionID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        sub.notificationInfo = info
        do {
            _ = try await database.modifySubscriptions(saving: [sub], deleting: [])
            UserDefaults.standard.set(true, forKey: Self.subscriptionRegisteredKey)
        } catch {
            // Subscription already exists or push environment unavailable; non-fatal.
        }
    }

    // MARK: Mode B — Ubiquity / iCloud Drive Directory Relay (Direct `.dmg`, Simulator & Test Runner)

    private func synchronizeViaUbiquityOrDirectory(
        using coordinator: CurioSyncCoordinator,
        pendingRotations: [EpochRotationEnvelope]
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
            pendingRotations: pendingRotations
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
        if customRelayDirectoryURL == nil && Self.isCloudKitContainerEntitled {
            let db = CKContainer(identifier: Self.containerIdentifier).privateCloudDatabase
            let rec = CKRecord(recordType: Self.pairingRecordType, recordID: CKRecord.ID(recordName: recordName))
            rec["payloadBytes"] = sealed as CKRecordValue
            _ = try await db.modifyRecords(saving: [rec], deleting: [], savePolicy: .allKeys)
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

        if customRelayDirectoryURL == nil && Self.isCloudKitContainerEntitled {
            let db = CKContainer(identifier: Self.containerIdentifier).privateCloudDatabase
            let reqID = CKRecord.ID(recordName: reqName)
            guard let reqRecord = try? await db.record(for: reqID),
                  let sealedReq = reqRecord["payloadBytes"] as? Data else {
                return false
            }
            let openJSON = try AES.GCM.open(try AES.GCM.SealedBox(combined: sealedReq), using: transportKey, authenticating: reqAAD)
            let joinReq = try JSONDecoder().decode(DevicePairingJoinRequest.self, from: openJSON)
            let grant = try coordinator.keyring.approveJoinRequest(joinReq, vaultKeyManager: coordinator.vaultKeyManager)
            let grantBytes = try JSONEncoder().encode(grant)
            guard let sealedGrant = try AES.GCM.seal(grantBytes, using: transportKey, authenticating: grantAAD).combined else {
                throw CurioSyncError.kemFailure
            }
            let grantRec = CKRecord(recordType: Self.pairingRecordType, recordID: CKRecord.ID(recordName: grantName))
            grantRec["payloadBytes"] = sealedGrant as CKRecordValue
            _ = try await db.modifyRecords(saving: [grantRec], deleting: [reqID], savePolicy: .allKeys)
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

        if customRelayDirectoryURL == nil && Self.isCloudKitContainerEntitled {
            let db = CKContainer(identifier: Self.containerIdentifier).privateCloudDatabase
            let grantID = CKRecord.ID(recordName: grantName)
            guard let grantRecord = try? await db.record(for: grantID),
                  let sealedGrant = grantRecord["payloadBytes"] as? Data else {
                return false
            }
            let plainGrant = try AES.GCM.open(try AES.GCM.SealedBox(combined: sealedGrant), using: transportKey, authenticating: grantAAD)
            let grantEnv = try JSONDecoder().decode(SyncEpochGrantEnvelope.self, from: plainGrant)
            try coordinator.keyring.acceptEpochGrant(grantEnv, from: descriptor, vaultKeyManager: coordinator.vaultKeyManager)
            _ = try? await db.modifyRecords(saving: [], deleting: [grantID], savePolicy: .ifServerRecordUnchanged)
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
