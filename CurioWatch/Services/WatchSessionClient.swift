import CurioCore
import Foundation
#if canImport(WatchConnectivity)
import WatchConnectivity
#endif

/// Zero-plaintext `WatchConnectivity` client for `CurioWatch`.
/// Strictly transmits binary `WatchWireFrame` data (`sendMessageData` / `transferUserInfo` single-blob frame)
/// so `WCSession` never inspects plaintext collection names, schemas, or field values.
public final class WatchSessionClient: NSObject, @unchecked Sendable {
    public static let shared = WatchSessionClient()

    private let lock = NSLock()
    private weak var boundStore: WatchWorkspaceStore?
    private var isActivated = false

    private override init() {
        super.init()
    }

    @MainActor
    public func bind(to store: WatchWorkspaceStore) {
        lock.lock()
        self.boundStore = store
        lock.unlock()
        activateIfNeeded()
    }

    public func activateIfNeeded() {
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported() else { return }
        lock.lock()
        let already = isActivated
        isActivated = true
        lock.unlock()
        if !already {
            let session = WCSession.default
            session.delegate = self
            session.activate()
        }
        #endif
    }

    /// Requests an ephemeral pairing offer from the paired iPhone so both devices display the canonical 6-digit SAS code.
    @MainActor
    public func requestPairingOfferFromPairedPhone() {
        guard let store = currentStore() else { return }
        activateIfNeeded()
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported() else {
            store.showToast("WatchConnectivity unavailable")
            return
        }
        let session = WCSession.default
        guard session.isReachable else {
            store.showToast("Open Curio on your paired iPhone first")
            return
        }
        do {
            let req = WatchWireFrame(
                kind: .requestPairingOffer,
                requesterDevice: store.syncKeyring.localDeviceDescriptor
            )
            let data = try req.encodeData()
            session.sendMessageData(data) { replyData in
                Task { @MainActor in
                    self.handlePairingOfferReply(replyData)
                }
            } errorHandler: { err in
                Task { @MainActor in
                    store.showToast(err.localizedDescription)
                }
            }
        } catch {
            store.showToast(error.localizedDescription)
        }
        #else
        store.showToast("WatchConnectivity unavailable on this platform")
        #endif
    }

    /// Completes pairing with the paired iPhone after the user verifies the 6-digit Safety Code on their wrist.
    @MainActor
    public func confirmPairingOfferAndJoin() {
        guard let store = currentStore(),
              let offer = store.pendingPairingOffer else { return }
        #if canImport(WatchConnectivity)
        let session = WCSession.default
        guard session.isReachable else {
            store.showToast("Keep Curio open on iPhone to complete pairing")
            return
        }
        do {
            let joinReq = try store.syncKeyring.buildJoinRequest(from: offer.descriptor)
            let frame = WatchWireFrame(kind: .joinRequest, joinRequest: joinReq)
            let data = try frame.encodeData()
            session.sendMessageData(data) { replyData in
                Task { @MainActor in
                    self.handleJoinGrantReply(replyData, offer: offer)
                }
            } errorHandler: { err in
                Task { @MainActor in
                    store.showToast(err.localizedDescription)
                }
            }
        } catch {
            store.showToast(error.localizedDescription)
        }
        #endif
    }

    /// Pushes any unsynced local Watch edits as a `PaddedSealedEnvelope` over `WCSession` (`sendMessageData` or background FIFO queue).
    @MainActor
    public func pushPendingChanges() {
        guard let store = currentStore(),
              !store.syncKeyring.trustedPeers.isEmpty else { return }
        activateIfNeeded()
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        guard let frame = try? store.watchSyncProcessor.makeOutboundSyncFrame(),
              frame.syncEnvelope != nil,
              let rawData = try? frame.encodeData() else {
            return
        }

        if session.isReachable {
            session.sendMessageData(rawData) { replyData in
                _ = store.watchSyncProcessor.handleInboundFrameData(replyData)
            } errorHandler: { _ in
                session.transferUserInfo([WatchWireFrame.userInfoEnvelopeKey: rawData])
            }
        } else {
            session.transferUserInfo([WatchWireFrame.userInfoEnvelopeKey: rawData])
        }
        #endif
    }

    // MARK: - Private Reply Handlers

    @MainActor
    private func handlePairingOfferReply(_ data: Data) {
        guard let store = currentStore(),
              let frame = try? WatchWireFrame.decodeData(data) else { return }
        if frame.kind == .errorText {
            store.showToast(frame.message ?? "Pairing failed")
            return
        }
        guard let offer = frame.pairingOffer else { return }
        store.pendingPairingOffer = offer
        store.pendingSafetyCode = ShortSafetyCodeGenerator.sixDigitCode(
            between: store.syncKeyring.localDeviceDescriptor,
            and: offer.hostDevice
        )
    }

    @MainActor
    private func handleJoinGrantReply(_ data: Data, offer: OfflinePairingOfferToken) {
        guard let store = currentStore(),
              let frame = try? WatchWireFrame.decodeData(data) else { return }
        if frame.kind == .errorText {
            store.showToast(frame.message ?? "Pairing rejected")
            return
        }
        guard let grant = frame.joinGrant else { return }
        do {
            try store.syncKeyring.acceptEpochGrant(
                grant,
                from: offer.descriptor,
                vaultKeyManager: store.vaultKeyManager
            )
            if let initialEnv = frame.syncEnvelope {
                try? store.syncCoordinator.applyInboundEnvelope(initialEnv, allowOriginalMediaWrite: false)
            }
            if let cfgEnv = frame.companionConfigEnvelope,
               let cfg = try? WatchCompanionConfigPayload.open(cfgEnv, using: store.syncKeyring) {
                store.applyCompanionConfig(cfg)
            }
            store.pendingPairingOffer = nil
            store.pendingSafetyCode = nil
            try? store.reloadFromDatabase()
            store.updateSyncSummaryLabel()
            store.syncStatusSummary = "Linked & Synced"
            store.refreshComplicationSnapshot()
            store.showToast("Linked to \(offer.hostDevice.deviceName)")
        } catch {
            store.showToast(error.localizedDescription)
        }
    }

    private func currentStore() -> WatchWorkspaceStore? {
        lock.lock()
        defer { lock.unlock() }
        return boundStore
    }
}

#if canImport(WatchConnectivity)
extension WatchSessionClient: WCSessionDelegate {
    public func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        if activationState == .activated {
            Task { @MainActor in
                self.pushPendingChanges()
            }
        }
    }

    public func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        guard let store = currentStore() else { return }
        _ = store.watchSyncProcessor.handleInboundFrameData(messageData)
    }

    public func session(
        _ session: WCSession,
        didReceiveMessageData messageData: Data,
        replyHandler: @escaping (Data) -> Void
    ) {
        guard let store = currentStore() else {
            replyHandler(Data())
            return
        }
        let reply = store.watchSyncProcessor.handleInboundFrameData(messageData) ?? Data()
        replyHandler(reply)
    }

    public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let rawData = userInfo[WatchWireFrame.userInfoEnvelopeKey] as? Data,
              let store = currentStore() else { return }
        _ = store.watchSyncProcessor.handleInboundFrameData(rawData)
    }
}
#endif
