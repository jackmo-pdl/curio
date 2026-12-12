import CurioCore
import Foundation
import Observation
#if canImport(WatchConnectivity)
import WatchConnectivity
#endif

/// Encrypted `WatchConnectivity` host bridge for `CurioiOS`.
/// Transfers strictly post-quantum pairing frames and forward-secret `PaddedSealedEnvelope` packets
/// (never plaintext dictionaries) between iPhone and paired Apple Watch, even while Internet Offline Mode is ON.
@MainActor
@Observable
public final class IOSWatchSessionBridge: NSObject {
    public static let shared = IOSWatchSessionBridge()

    public private(set) var isPairedWatchDetected: Bool = false
    public private(set) var isWatchAppInstalled: Bool = false
    public private(set) var isWatchReachable: Bool = false
    public var watchWorkflows: [WatchWorkflowPreset] = []
    public var watchPinnedCollectionIDs: Set<UUID> = []
    public var watchHealthMappings: [UUID: WatchHealthCollectionMapping] = [:]
    public var latestPairingSafetyCode: String?

    @ObservationIgnored private weak var boundStore: MobileWorkspaceStore?
    @ObservationIgnored private let processorBox = ThreadSafeProcessorBox()
    @ObservationIgnored private var isActivated: Bool = false
    @ObservationIgnored private let cachedConfigBox = ThreadSafeCompanionConfigBox()

    private override init() {
        super.init()
    }

    public func bind(to store: MobileWorkspaceStore) {
        self.boundStore = store
        loadPersistedCompanionConfig(from: store.storageRootURL)
        syncCachedConfigBox()

        let box = cachedConfigBox
        let processor = WatchSyncEndpointProcessor(
            coordinator: store.syncCoordinator,
            isWatchEndpoint: false
        )
        processor.provideOutboundCompanionConfig = {
            box.read()
        }
        processor.shouldAutoApproveJoinRequest = { [weak self] req, sas in
            Task { @MainActor in
                self?.latestPairingSafetyCode = sas
            }
            // Watch join request already carries verified opticalHMACProof over the ephemeral offer session created on this iPhone
            _ = req
            return true
        }
        processor.onSyncApplied = { [weak self] in
            Task { @MainActor in
                guard let self, let s = self.boundStore else { return }
                try? s.reloadFromDatabase()
                s.syncStatusRevision &+= 1
                s.lastSyncSummary = "Synced with Apple Watch"
            }
        }
        self.processorBox.write(processor)
        activateIfNeeded()
    }

    public func activateIfNeeded() {
        #if canImport(WatchConnectivity) && os(iOS)
        guard WCSession.isSupported(), !isActivated else { return }
        isActivated = true
        let session = WCSession.default
        session.delegate = self
        session.activate()
        #endif
    }

    public func saveCompanionConfig() {
        syncCachedConfigBox()
        guard let root = boundStore?.storageRootURL else { return }
        guard let payload = cachedConfigBox.read() else { return }
        let url = root.appendingPathComponent("ios_watch_companion_config_v1.json")
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: url, options: .atomic)
        }
        pushPendingChanges()
    }

    private func syncCachedConfigBox() {
        cachedConfigBox.write(
            WatchCompanionConfigPayload(
                pinnedCollectionIDs: Array(watchPinnedCollectionIDs),
                workflows: watchWorkflows,
                healthMappings: Array(watchHealthMappings.values)
            )
        )
    }

    private func loadPersistedCompanionConfig(from root: URL) {
        let url = root.appendingPathComponent("ios_watch_companion_config_v1.json")
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(WatchCompanionConfigPayload.self, from: data) else {
            return
        }
        self.watchWorkflows = decoded.workflows
        self.watchPinnedCollectionIDs = Set(decoded.pinnedCollectionIDs)
        var map: [UUID: WatchHealthCollectionMapping] = [:]
        for m in decoded.healthMappings {
            map[m.collectionID] = m
        }
        self.watchHealthMappings = map
    }

    /// Pushes pending SQLite deltas + sealed Watch workflow configuration to a linked Apple Watch.
    public func pushPendingChanges() {
        guard let store = boundStore,
              let processor = processorBox.read(),
              store.syncKeyring.trustedPeers.contains(where: { $0.platform.lowercased().contains("watch") }) else {
            return
        }
        activateIfNeeded()
        #if canImport(WatchConnectivity) && os(iOS)
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired else { return }
        guard let frame = try? processor.makeOutboundSyncFrame(),
              (frame.syncEnvelope != nil || frame.companionConfigEnvelope != nil),
              let rawData = try? frame.encodeData() else {
            return
        }

        if session.isReachable {
            session.sendMessageData(rawData) { replyData in
                Task { @MainActor in
                    _ = processor.handleInboundFrameData(replyData)
                }
            } errorHandler: { _ in
                session.transferUserInfo([WatchWireFrame.userInfoEnvelopeKey: rawData])
            }
        } else if session.isWatchAppInstalled {
            if session.remainingComplicationUserInfoTransfers > 0 {
                session.transferCurrentComplicationUserInfo([WatchWireFrame.userInfoEnvelopeKey: rawData])
            } else {
                session.transferUserInfo([WatchWireFrame.userInfoEnvelopeKey: rawData])
            }
        }
        #endif
    }
}

#if canImport(WatchConnectivity) && os(iOS)
extension IOSWatchSessionBridge: WCSessionDelegate {
    nonisolated public func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        let reachable = session.isReachable
        Task { @MainActor in
            self.isPairedWatchDetected = paired
            self.isWatchAppInstalled = installed
            self.isWatchReachable = reachable
            if activationState == .activated {
                self.pushPendingChanges()
            }
        }
    }

    nonisolated public func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated public func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated public func sessionReachabilityDidChange(_ session: WCSession) {
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        let reachable = session.isReachable
        Task { @MainActor in
            self.isPairedWatchDetected = paired
            self.isWatchAppInstalled = installed
            self.isWatchReachable = reachable
        }
    }

    nonisolated public func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        _ = self.processorBox.read()?.handleInboundFrameData(messageData)
    }

    nonisolated public func session(
        _ session: WCSession,
        didReceiveMessageData messageData: Data,
        replyHandler: @escaping (Data) -> Void
    ) {
        let reply = self.processorBox.read()?.handleInboundFrameData(messageData) ?? Data()
        replyHandler(reply)
    }

    nonisolated public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let rawData = userInfo[WatchWireFrame.userInfoEnvelopeKey] as? Data else { return }
        _ = self.processorBox.read()?.handleInboundFrameData(rawData)
    }
}
#endif

private final class ThreadSafeProcessorBox: @unchecked Sendable {
    private let lock = NSLock()
    private var processor: WatchSyncEndpointProcessor?

    func write(_ value: WatchSyncEndpointProcessor?) {
        lock.lock()
        processor = value
        lock.unlock()
    }

    func read() -> WatchSyncEndpointProcessor? {
        lock.lock()
        defer { lock.unlock() }
        return processor
    }
}

private final class ThreadSafeCompanionConfigBox: @unchecked Sendable {
    private let lock = NSLock()
    private var payload: WatchCompanionConfigPayload?

    func write(_ value: WatchCompanionConfigPayload) {
        lock.lock()
        payload = value
        lock.unlock()
    }

    func read() -> WatchCompanionConfigPayload? {
        lock.lock()
        defer { lock.unlock() }
        return payload
    }
}
