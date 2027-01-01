import CloudKit
import CoreGraphics
import CryptoKit
@testable import CurioCore
import Darwin
import Foundation
import ImageIO
import JavaScriptCore
import Network
import ObjectiveC.runtime
import Testing
import UniformTypeIdentifiers

// MARK: - Scoped Ephemeral URLProtocol Harness for NetworkBoundaryGuard & Catalog/Discovery Tests

private final class AuditScopedURLProtocol: URLProtocol, @unchecked Sendable {
    struct MockResponse: Sendable {
        var statusCode: Int
        var headers: [String: String]
        var chunks: [Data]
        var redirectURL: URL?
        var perChunkYieldNanoseconds: UInt64

        init(
            statusCode: Int = 200,
            headers: [String: String] = [:],
            body: Data = Data(),
            redirectURL: URL? = nil
        ) {
            self.statusCode = statusCode
            self.headers = headers
            self.chunks = body.isEmpty ? [] : [body]
            self.redirectURL = redirectURL
            self.perChunkYieldNanoseconds = 0
        }

        init(
            statusCode: Int = 200,
            headers: [String: String] = [:],
            chunks: [Data],
            perChunkYieldNanoseconds: UInt64 = 0
        ) {
            self.statusCode = statusCode
            self.headers = headers
            self.chunks = chunks
            self.redirectURL = nil
            self.perChunkYieldNanoseconds = perChunkYieldNanoseconds
        }
    }

    typealias RequestHandler = @Sendable (URLRequest) throws -> MockResponse

    private static let lock = NSLock()
    private nonisolated(unsafe) static var hostHandlers: [String: RequestHandler] = [:]
    private nonisolated(unsafe) static var recordedRequests: [URLRequest] = []
    private nonisolated(unsafe) static var deliveredBodyBytesByHost: [String: Int] = [:]

    private let stopLock = NSLock()
    private var isStopped = false

    static func reset() {
        lock.lock()
        hostHandlers.removeAll()
        recordedRequests.removeAll()
        deliveredBodyBytesByHost.removeAll()
        lock.unlock()
    }

    static func register(host: String, handler: @escaping RequestHandler) {
        EphemeralSessionProtocolInjector.ensureInstalled()
        lock.lock()
        hostHandlers[host.lowercased()] = handler
        lock.unlock()
    }

    static func requestsSnapshot() -> [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests
    }

    static func deliveredBytes(forHost host: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return deliveredBodyBytesByHost[host.lowercased(), default: 0]
    }

    private static func handler(for request: URLRequest) -> RequestHandler? {
        guard let host = request.url?.host?.lowercased() else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let exact = hostHandlers[host] {
            return exact
        }
        if let port = request.url?.port, let withPort = hostHandlers["\(host):\(port)"] {
            return withPort
        }
        return nil
    }

    override class func canInit(with request: URLRequest) -> Bool {
        handler(for: request) != nil
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.handler(for: request),
              let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }

        let hostKey = url.host?.lowercased() ?? "unknown"
        Self.lock.lock()
        Self.recordedRequests.append(request)
        Self.lock.unlock()

        do {
            let mock = try handler(request)
            var allHeaders = mock.headers
            if let redirectURL = mock.redirectURL {
                allHeaders["Location"] = redirectURL.absoluteString
            }
            guard let response = HTTPURLResponse(
                url: url,
                statusCode: mock.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: allHeaders
            ) else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }

            if let redirectURL = mock.redirectURL {
                var redirectReq = URLRequest(url: redirectURL)
                redirectReq.httpMethod = "GET"
                if let existingHeaders = request.allHTTPHeaderFields {
                    for (k, v) in existingHeaders {
                        redirectReq.setValue(v, forHTTPHeaderField: k)
                    }
                }
                client?.urlProtocol(self, wasRedirectedTo: redirectReq, redirectResponse: response)
                return
            }

            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)

            let chunks = mock.chunks
            let delayNs = mock.perChunkYieldNanoseconds
            if delayNs > 0 {
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    guard let self else { return }
                    for chunk in chunks {
                        if self.checkStopped() { return }
                        self.client?.urlProtocol(self, didLoad: chunk)
                        Self.addDeliveredBytes(chunk.count, forHost: hostKey)
                        if delayNs > 0 {
                            var ts = timespec(
                                tv_sec: 0,
                                tv_nsec: Int(min(delayNs, 999_999_999))
                            )
                            nanosleep(&ts, nil)
                        }
                    }
                    if !self.checkStopped() {
                        self.client?.urlProtocolDidFinishLoading(self)
                    }
                }
            } else {
                for chunk in chunks {
                    if checkStopped() { return }
                    client?.urlProtocol(self, didLoad: chunk)
                    Self.addDeliveredBytes(chunk.count, forHost: hostKey)
                }
                if !checkStopped() {
                    client?.urlProtocolDidFinishLoading(self)
                }
            }
        } catch {
            if !checkStopped() {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }
    }

    override func stopLoading() {
        stopLock.lock()
        isStopped = true
        stopLock.unlock()
    }

    private func checkStopped() -> Bool {
        stopLock.lock()
        defer { stopLock.unlock() }
        return isStopped
    }

    private static func addDeliveredBytes(_ count: Int, forHost host: String) {
        lock.lock()
        deliveredBodyBytesByHost[host, default: 0] += count
        lock.unlock()
    }
}

private enum EphemeralSessionProtocolInjector {
    private static let installOnce: Void = {
        let cls: AnyClass = URLSessionConfiguration.self
        let sel = NSSelectorFromString("ephemeralSessionConfiguration")
        guard let method = class_getClassMethod(cls, sel) else { return }
        typealias OrigIMP = @convention(c) (AnyObject, Selector) -> URLSessionConfiguration
        let origIMP = unsafeBitCast(method_getImplementation(method), to: OrigIMP.self)
        let block: @convention(block) (AnyObject) -> URLSessionConfiguration = { receiver in
            let config = origIMP(receiver, sel)
            var classes = config.protocolClasses ?? []
            if !classes.contains(where: { $0 === AuditScopedURLProtocol.self }) {
                classes.insert(AuditScopedURLProtocol.self, at: 0)
            }
            config.protocolClasses = classes
            return config
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }()

    static func ensureInstalled() {
        _ = installOnce
    }
}

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count: Int = 0

    @discardableResult
    func increment() -> Int {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return count
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

@MainActor
private final class MockBiometricShortcutsHostDelegate: CurioPlatformHostDelegate {
    var biometricPromptCount = 0
    var shouldApproveBiometrics = true

    func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool {
        biometricPromptCount += 1
        return shouldApproveBiometrics
    }
}

// MARK: - Audit API Subsystem Critical & High Bug Regression Suite

@Suite("Audit API Critical & High Bug Regressions", .serialized)
struct AuditAPIBugTests {

    // MARK: Shared Test Fixture Builders

    private static func makeIsolatedPolicy(online: Bool = true) throws -> (policy: CurioPrivacyPolicy, cleanup: @Sendable () -> Void) {
        let suiteName = "com.curiodb.audit.api.policy.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let policy = CurioPrivacyPolicy(defaults: defaults)
        policy.isOfflineModeEnabled = !online
        return (policy, { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) })
    }

    private static func makeIsolatedSyncSettings() throws -> (settings: CurioSyncSettings, cleanup: @Sendable () -> Void) {
        let suiteName = "com.curiodb.audit.api.sync.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = CurioSyncSettings(defaults: defaults)
        return (settings, { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) })
    }

    private static func makePNGData(width: Int, height: Int, noisy: Bool = false) throws -> Data {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        if noisy {
            var state: UInt64 = 0x9E37_79B9_7F4A_7C15
            for idx in stride(from: 0, to: pixels.count, by: 4) {
                state ^= state << 13
                state ^= state >> 7
                state ^= state << 17
                pixels[idx] = UInt8(truncatingIfNeeded: state)
                pixels[idx + 1] = UInt8(truncatingIfNeeded: state >> 8)
                pixels[idx + 2] = UInt8(truncatingIfNeeded: state >> 16)
                pixels[idx + 3] = 255
            }
        } else {
            for idx in stride(from: 0, to: pixels.count, by: 4) {
                pixels[idx] = 24
                pixels[idx + 1] = 140
                pixels[idx + 2] = 250
                pixels[idx + 3] = 255
            }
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
        let dest = try #require(CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cgImage, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    private static func sendRawLocalPeerFrame(
        _ frame: LocalPeerWireFrame,
        port: UInt16,
        disconnectBeforeReadingReply: Bool = false
    ) async throws -> LocalPeerWireFrame? {
        let body = try JSONEncoder().encode(frame)
        var packet = Data(capacity: 4 + body.count)
        let lenBE = UInt32(body.count).bigEndian
        withUnsafeBytes(of: lenBE) { packet.append(contentsOf: $0) }
        packet.append(body)

        return try await withCheckedThrowingContinuation { continuation in
            let fd = Darwin.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
            guard fd >= 0 else {
                continuation.resume(throwing: URLError(.cannotConnectToHost))
                return
            }
            defer { Darwin.close(fd) }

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

            let sent = packet.withUnsafeBytes { ptr -> Int in
                guard let base = ptr.baseAddress else { return -1 }
                return Darwin.send(fd, base, packet.count, 0)
            }
            guard sent == packet.count else {
                continuation.resume(throwing: URLError(.networkConnectionLost))
                return
            }

            if disconnectBeforeReadingReply {
                var lingerOpt = linger(l_onoff: 1, l_linger: 0)
                _ = setsockopt(fd, SOL_SOCKET, SO_LINGER, &lingerOpt, socklen_t(MemoryLayout<linger>.size))
                continuation.resume(returning: nil)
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

    // MARK: - CURIO-001 (Critical): NetworkBoundaryGuard.secureFetch Unbounded Buffering Before 15 MB Check

    @Test("CURIO-001: secureFetch must fail fast on Content-Length > 15 MB before buffering body")
    func curio001_secureFetchFailsFastOnOversizedContentLengthHeader() async throws {
        defer { AuditScopedURLProtocol.reset() }
        let (policy, cleanup) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanup() }

        let mockHost = "93.184.216.34"
        AuditScopedURLProtocol.register(host: mockHost) { _ in
            AuditScopedURLProtocol.MockResponse(
                statusCode: 200,
                headers: [
                    "Content-Type": "application/octet-stream",
                    "Content-Length": "\(64 * 1024 * 1024)"
                ],
                body: Data(repeating: 0x41, count: 4_096)
            )
        }

        let url = try #require(URL(string: "https://\(mockHost)/curio001-oversized-header.bin"))
        let req = URLRequest(url: url)

        do {
            await #expect(throws: CurioSecurityError.responseTooLarge(NetworkBoundaryGuard.maxPayloadBytes)) {
                _ = try await NetworkBoundaryGuard.secureFetch(request: req, policy: policy, timeoutInterval: 5)
            }
        }
    }

    @Test("CURIO-001: secureFetch must abort chunked >15 MB responses incrementally instead of buffering entire stream")
    func curio001_secureFetchCancelsChunkedStreamAt15MBBoundary() async throws {
        defer { AuditScopedURLProtocol.reset() }
        let (policy, cleanup) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanup() }

        let mockHost = "93.184.216.34"
        let oneMBChunk = Data(repeating: 0x5A, count: 1_048_576)
        let twentyTwoMBChunks = Array(repeating: oneMBChunk, count: 22)

        AuditScopedURLProtocol.register(host: mockHost) { _ in
            AuditScopedURLProtocol.MockResponse(
                statusCode: 200,
                headers: ["Content-Type": "application/octet-stream"],
                chunks: twentyTwoMBChunks,
                perChunkYieldNanoseconds: 2_000_000
            )
        }

        let url = try #require(URL(string: "https://\(mockHost)/curio001-chunked-22mb.bin"))
        await #expect(throws: CurioSecurityError.responseTooLarge(NetworkBoundaryGuard.maxPayloadBytes)) {
            _ = try await NetworkBoundaryGuard.secureFetch(request: URLRequest(url: url), policy: policy, timeoutInterval: 8)
        }

        let deliveredBytes = AuditScopedURLProtocol.deliveredBytes(forHost: mockHost)
        do {
            #expect(deliveredBytes <= NetworkBoundaryGuard.maxPayloadBytes + 2 * 1_048_576)
        }
    }

    // MARK: - CURIO-012 (Critical): Point-to-Point LAN Deferred Cursor Commit on Failed Delivery

    @Test("CURIO-012: CurioSyncCoordinator holds point-to-point LAN cursor uncommitted until delivery confirmation so failed sends re-export thumbnails cleanly")
    func curio012_pointToPointLANDeferredCursorCommitAndRetrySafety() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio012-lan-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let macDir = tempRoot.appendingPathComponent("mac", isDirectory: true)
        let phoneDir = tempRoot.appendingPathComponent("phone", isDirectory: true)
        try FileManager.default.createDirectory(at: macDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: phoneDir, withIntermediateDirectories: true)

        let macSecrets = InMemorySecretStore()
        let macVault = CurioVaultKeyManager(store: macSecrets)
        let macDB = try CurioDatabase(databaseURL: macDir.appendingPathComponent("mac.sqlite"), vaultCipher: macVault)
        let macMedia = try MediaVault(rootDirectory: macDir.appendingPathComponent("Media", isDirectory: true))
        let macKeyring = try CurioSyncKeyring(secretStore: macSecrets, defaultDeviceName: "Mac Host", platform: "macOS")
        let macCoord = CurioSyncCoordinator(database: macDB, mediaVault: macMedia, vaultKeyManager: macVault, keyring: macKeyring)

        let phoneSecrets = InMemorySecretStore()
        let phoneVault = CurioVaultKeyManager(store: phoneSecrets)
        let phoneDB = try CurioDatabase(databaseURL: phoneDir.appendingPathComponent("phone.sqlite"), vaultCipher: phoneVault)
        let phoneMedia = try MediaVault(rootDirectory: phoneDir.appendingPathComponent("Media", isDirectory: true))
        let phoneKeyring = try CurioSyncKeyring(secretStore: phoneSecrets, defaultDeviceName: "iPhone Peer", platform: "iOS")
        let phoneCoord = CurioSyncCoordinator(database: phoneDB, mediaVault: phoneMedia, vaultKeyManager: phoneVault, keyring: phoneKeyring)
        defer {
            macDB.close()
            phoneDB.close()
        }

        let (offerDesc, _) = try macKeyring.createPairingSession(localHost: "192.168.1.12", localPort: 51820)
        let joinReq = try phoneKeyring.buildJoinRequest(from: offerDesc)
        let grant = try macKeyring.approveJoinRequest(joinReq, vaultKeyManager: macVault)
        try phoneKeyring.acceptEpochGrant(grant, from: offerDesc, vaultKeyManager: phoneVault)

        let lanTransport = "lan:\(phoneKeyring.localDeviceDescriptor.deviceID.uuidString)"
        let seqBeforeEdits = macKeyring.exportedChangeSeq(forTransport: lanTransport)

        let col = CollectionSchema(name: "Field Specimens")
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let coverF = FieldDefinition(collectionID: col.id, name: "Photo", kind: .image, sortOrder: 1, isCoverImage: true)
        try macDB.upsertCollection(col)
        try macDB.upsertField(titleF)
        try macDB.upsertField(coverF)

        for idx in 1...5 {
            let noisyPNG = try Self.makePNGData(width: 96, height: 96, noisy: true)
            let mediaRef = try macMedia.ingestImageData(noisyPNG, originalFilename: "specimen-\(idx).png")
            let doc = DocumentRecord(
                collectionID: col.id,
                values: [
                    titleF.id: .text("Specimen #\(idx)"),
                    coverF.id: .media(mediaRef)
                ]
            )
            try macDB.upsertDocument(doc, collectionFields: [titleF, coverF], collectionIsLocked: false)
            macCoord.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: [titleF.id, coverF.id])
        }

        let firstAttemptEnv = try #require(
            try macCoord.produceOutboundEnvelopeIfNeeded(
                includeFullOriginals: false,
                transportID: lanTransport,
                deferCursorCommit: true
            )
        )
        let encodedWireBytes = try JSONEncoder().encode(firstAttemptEnv)
        #expect(encodedWireBytes.count > 65_536)

        // Simulate a mid-transfer LAN socket drop BEFORE confirmOutboundDelivery(forTransport:) is called:
        let seqBeforeDeliveryConfirmation = macKeyring.exportedChangeSeq(forTransport: lanTransport)
        let retryEnvAfterSocketDrop = try #require(
            try macCoord.produceOutboundEnvelopeIfNeeded(
                includeFullOriginals: false,
                transportID: lanTransport,
                deferCursorCommit: true
            )
        )
        #expect(seqBeforeDeliveryConfirmation == seqBeforeEdits)

        try macCoord.confirmOutboundDelivery(forTransport: lanTransport)
        try phoneCoord.applyInboundEnvelope(retryEnvAfterSocketDrop)
        #expect(try phoneDB.fetchAllDocuments().documents.count == 5)
    }

    // MARK: - CURIO-013 (Critical): CloudKit Relay PartialFailure Zone Recovery, Retry-After Backoff, & Inbound Token Safety

    @Test("CURIO-013: ZeroKnowledgeiCloudRelay must unwrap CKError.partialFailure zoneNotFound, retry transient retryAfterSeconds errors, and hold change token on failed inbound apply")
    func curio013_cloudKitPartialFailureZoneRecoveryRetryBackoffAndTokenSafety() async throws {
        final class FaultInjectingCloudKitBackend: CloudKitZoneRelayBackend, @unchecked Sendable {
            enum FaultMode: Sendable {
                case none
                case partialFailureZoneNotFoundOnce
                case transientRateLimitedOnce
            }

            private let lock = NSLock()
            var mode: FaultMode = .none
            var zoneRecreationCount = 0
            var modifyAttempts = 0
            private var storedRecords: [CloudKitZoneStoredRecord] = []

            func seedInbound(_ record: CloudKitZoneStoredRecord) {
                lock.lock()
                storedRecords.append(record)
                lock.unlock()
            }

            func ensureCustomZoneAndSubscription(settings: CurioSyncSettings) async throws {
                lock.withLock {
                    zoneRecreationCount += 1
                }
                settings.isCloudKitZoneCreated = true
            }

            func fetchZoneChangesPage(
                since changeTokenData: Data?
            ) async throws -> (
                changedRecords: [CloudKitZoneStoredRecord],
                deletedRecordNames: [String],
                nextChangeTokenData: Data?,
                moreComing: Bool
            ) {
                lock.withLock {
                    if changeTokenData != nil {
                        return ([], [], changeTokenData, false)
                    }
                    return (storedRecords, [], Data("token-v1".utf8), false)
                }
            }

            func fetchSingleRecord(recordName: String) async throws -> CloudKitZoneStoredRecord? {
                lock.withLock {
                    storedRecords.first(where: { $0.recordName == recordName })
                }
            }

            func modifyZoneRecords(
                saving: [CloudKitZoneStoredRecord],
                deletingRecordNames: [String]
            ) async throws {
                let activeMode: FaultMode = lock.withLock {
                    modifyAttempts += 1
                    let current = mode
                    mode = .none
                    return current
                }

                switch activeMode {
                case .none:
                    lock.withLock {
                        for item in saving {
                            storedRecords.removeAll { $0.recordName == item.recordName }
                            storedRecords.append(item)
                        }
                        for del in deletingRecordNames {
                            storedRecords.removeAll { $0.recordName == del }
                        }
                    }

                case .partialFailureZoneNotFoundOnce:
                    let zoneID = CKRecordZone.ID(zoneName: ZeroKnowledgeiCloudRelay.customZoneName, ownerName: CKCurrentUserDefaultName)
                    let itemID = CKRecord.ID(recordName: saving.first?.recordName ?? "env_1", zoneID: zoneID)
                    let zoneErr = NSError(domain: CKErrorDomain, code: CKError.Code.zoneNotFound.rawValue)
                    let partialErr = NSError(
                        domain: CKErrorDomain,
                        code: CKError.Code.partialFailure.rawValue,
                        userInfo: [CKPartialErrorsByItemIDKey: [itemID: zoneErr]]
                    )
                    throw CKError(_nsError: partialErr)

                case .transientRateLimitedOnce:
                    let rateErr = NSError(
                        domain: CKErrorDomain,
                        code: CKError.Code.requestRateLimited.rawValue,
                        userInfo: [CKErrorRetryAfterKey: NSNumber(value: 0.02)]
                    )
                    throw CKError(_nsError: rateErr)
                }
            }
        }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio013-ck-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let dirA = tempRoot.appendingPathComponent("peerA", isDirectory: true)
        let dirB = tempRoot.appendingPathComponent("peerB", isDirectory: true)
        try FileManager.default.createDirectory(at: dirA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dirB, withIntermediateDirectories: true)

        let (policy, cleanupPolicy) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanupPolicy() }
        let (settingsA, cleanupSettingsA) = try Self.makeIsolatedSyncSettings()
        defer { cleanupSettingsA() }
        let (settingsB, cleanupSettingsB) = try Self.makeIsolatedSyncSettings()
        defer { cleanupSettingsB() }

        let secretsA = InMemorySecretStore()
        let vaultA = CurioVaultKeyManager(store: secretsA)
        let dbA = try CurioDatabase(databaseURL: dirA.appendingPathComponent("a.sqlite"), vaultCipher: vaultA)
        let mediaA = try MediaVault(rootDirectory: dirA.appendingPathComponent("Media", isDirectory: true))
        let keyringA = try CurioSyncKeyring(secretStore: secretsA, defaultDeviceName: "Mac A", platform: "macOS")
        let coordA = CurioSyncCoordinator(database: dbA, mediaVault: mediaA, vaultKeyManager: vaultA, keyring: keyringA)

        let secretsB = InMemorySecretStore()
        let vaultB = CurioVaultKeyManager(store: secretsB)
        let dbB = try CurioDatabase(databaseURL: dirB.appendingPathComponent("b.sqlite"), vaultCipher: vaultB)
        let mediaB = try MediaVault(rootDirectory: dirB.appendingPathComponent("Media", isDirectory: true))
        let keyringB = try CurioSyncKeyring(secretStore: secretsB, defaultDeviceName: "Mac B", platform: "macOS")
        let coordB = CurioSyncCoordinator(database: dbB, mediaVault: mediaB, vaultKeyManager: vaultB, keyring: keyringB)

        // Pair Mac A and Mac B
        let (desc, _) = try keyringA.createPairingSession(ttlSeconds: 300)
        let joinReq = try keyringB.buildJoinRequest(from: desc)
        let grant = try keyringA.approveJoinRequest(joinReq, vaultKeyManager: vaultA)
        try keyringB.acceptEpochGrant(grant, from: desc, vaultKeyManager: vaultB)

        let col = CollectionSchema(name: "CloudKit Sync Notes")
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try dbA.upsertCollection(col)
        try dbA.upsertField(titleF)
        let doc1 = DocumentRecord(collectionID: col.id, values: [titleF.id: .text("Note Alpha")])
        try dbA.upsertDocument(doc1, collectionFields: [titleF], collectionIsLocked: false)
        coordA.recordLocalFieldEdits(docID: doc1.id, editedFieldIDs: [titleF.id])

        let backend = FaultInjectingCloudKitBackend()
        let relayA = ZeroKnowledgeiCloudRelay(syncSettings: settingsA, privacyPolicy: policy, cloudKitBackend: backend)

        // 1. CKError.partialFailure wrapping .zoneNotFound must recreate zone and complete upload
        backend.mode = .partialFailureZoneNotFoundOnce
        do {
            let outcome = try await relayA.synchronize(using: coordA)
            #expect(outcome.pushed == 1)
        }

        // 2. Transient CKError.requestRateLimited with retryAfterSeconds must back off and succeed
        let doc1b = DocumentRecord(collectionID: col.id, values: [titleF.id: .text("Note Beta")])
        try dbA.upsertDocument(doc1b, collectionFields: [titleF], collectionIsLocked: false)
        coordA.recordLocalFieldEdits(docID: doc1b.id, editedFieldIDs: [titleF.id])
        backend.mode = .transientRateLimitedOnce
        do {
            let outcome = try await relayA.synchronize(using: coordA)
            #expect(outcome.pushed == 1)
        }

        // 3. Failed inbound envelope apply (e.g. locked RAM-only vault media asset) must NOT advance cloudKitZoneChangeTokenData
        var lockedCol = CollectionSchema(name: "Encrypted Research", isLocked: true)
        lockedCol.shortcutsPolicy = .requireBiometrics
        let lockedTitle = FieldDefinition(collectionID: lockedCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let lockedImg = FieldDefinition(collectionID: lockedCol.id, name: "Scan", kind: .image, sortOrder: 1)
        _ = try vaultA.resolveOrCreateActiveKey()
        try dbA.upsertCollection(lockedCol)
        try dbA.upsertField(lockedTitle)
        try dbA.upsertField(lockedImg)
        let png = try Self.makePNGData(width: 16, height: 16)
        let encRef = try mediaA.ingestImageData(png, originalFilename: "scan.png", encryptionKeyForLockedCollection: vaultA.unlockedSymmetricKey)
        let lockedDoc = DocumentRecord(
            collectionID: lockedCol.id,
            values: [lockedTitle.id: .text("Classified Scan"), lockedImg.id: .media(encRef)]
        )
        try dbA.upsertDocument(lockedDoc, collectionFields: [lockedTitle, lockedImg], collectionIsLocked: true)
        coordA.recordLocalFieldEdits(docID: lockedDoc.id, editedFieldIDs: [lockedTitle.id, lockedImg.id])

        // Upload locked envelope from Peer A
        backend.mode = .none
        let uploaded = try await relayA.synchronize(using: coordA)
        #expect(uploaded.pushed == 1)

        // Switch Peer B into locked RAM-Only Passphrase Mode so mediaVault.writeIncomingSyncedMedia throws .vaultLocked
        try vaultB.enableRAMOnlyPassphrase("CorrectHorseBattery99", iterations: 1_000)
        vaultB.lockVolatileSession()
        #expect(vaultB.isVaultKeyAvailable == false)

        let relayB = ZeroKnowledgeiCloudRelay(syncSettings: settingsB, privacyPolicy: policy, cloudKitBackend: backend)
        _ = try? await relayB.synchronize(using: coordB)

        // Unlock Peer B and synchronize again: the previously unapplied envelope must still be pulled!
        try vaultB.unlockWithPassphraseOrRecoveryKey("CorrectHorseBattery99")
        let postUnlockSync = try await relayB.synchronize(using: coordB)
        do {
            #expect(postUnlockSync.pulled >= 1)
        }
    }

    // MARK: - CURIO-014 (High): NetworkBoundaryGuard IPv4/IPv6 Blocklist Gaps & Fail-Open DNS Resolution

    @Test("CURIO-014: NetworkBoundaryGuard must block 198.18.0.0/15, IPv4-compatible IPv6 ::a.b.c.d, local-use NAT64 64:ff9b:1::/48, and fail closed on getaddrinfo errors")
    func curio014_ssrfBlocklistGapsAndFailClosedDNSResolution() throws {
        do {
            #expect(NetworkBoundaryGuard.isBlockedIPv4("198.18.0.1") == true)
            #expect(NetworkBoundaryGuard.isBlockedIPv4("198.19.255.254") == true)
            let url = try #require(URL(string: "https://198.19.249.3/internal"))
            #expect(throws: CurioSecurityError.self) {
                try NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)
            }
        }

        do {
            #expect(NetworkBoundaryGuard.isBlockedIPv6("::127.0.0.1") == true)
            #expect(NetworkBoundaryGuard.isBlockedIPv6("::169.254.169.254") == true)
            let url = try #require(URL(string: "https://[::127.0.0.1]/admin"))
            #expect(throws: CurioSecurityError.self) {
                try NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)
            }
        }

        do {
            #expect(NetworkBoundaryGuard.isBlockedIPv6("64:ff9b:1::0808:0808") == true)
            #expect(NetworkBoundaryGuard.isBlockedIPv6("64:ff9b:1:ff:7f00:1:101:101") == true)
        }

        do {
            let unresolvable = try #require(URL(string: "https://nonexistent-curio-dns-check.invalid/payload"))
            #expect(throws: CurioSecurityError.self) {
                try NetworkBoundaryGuard.validateOutgoingHTTPSURL(unresolvable, resolveDNS: true)
            }
        }
    }

    // MARK: - CURIO-015 (High): RedirectValidatingDelegate Silently Returns 3xx & Leaks Cross-Port/Query Credentials

    @Test("CURIO-015: RedirectValidatingDelegate must cancel task and log wasBlocked=true on HTTP downgrade or private-IP SSRF redirects instead of allowing 3xx completion")
    func curio015_blockedSSRFAndDowngradeRedirectsMustThrowInsteadOfReturning3xx() async throws {
        let (policy, cleanup) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanup() }

        let delegate = RedirectValidatingDelegate(policy: policy)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }

        let originURL = try #require(URL(string: "https://93.184.216.34/curio015-ssrf-redirect"))
        let dummyTask = session.dataTask(with: originURL)
        defer { dummyTask.cancel() }

        let redirectResp = try #require(
            HTTPURLResponse(
                url: originURL,
                statusCode: 302,
                httpVersion: "HTTP/1.1",
                headerFields: ["Location": "http://169.254.169.254/latest/meta-data/"]
            )
        )
        let metadataTargetReq = URLRequest(url: try #require(URL(string: "http://169.254.169.254/latest/meta-data/")))

        final class BoxedRequest: @unchecked Sendable {
            var forwarded: URLRequest?
        }
        let resultBox = BoxedRequest()
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            delegate.urlSession(
                session,
                task: dummyTask,
                willPerformHTTPRedirection: redirectResp,
                newRequest: metadataTargetReq
            ) { req in
                resultBox.forwarded = req
                cont.resume()
            }
        }
        #expect(resultBox.forwarded == nil)

        do {
            #expect(dummyTask.state == .canceling || dummyTask.state == .completed)
            #expect(policy.recentOutboundRequests.first?.wasBlocked == true)
        }
    }

    @Test("CURIO-015: RedirectValidatingDelegate must isolate cross-port auth headers and strip query-parameter credentials across origins")
    func curio015_redirectDelegateStripsCrossPortHeadersAndCrossOriginQuerySecrets() async throws {
        defer { AuditScopedURLProtocol.reset() }
        let (policy, cleanup) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanup() }

        // 1. Cross-port redirect on same hostname (`:8443` -> `:9443`)
        let hostA = "93.184.216.34"
        let hostB = "1.1.1.1"
        AuditScopedURLProtocol.register(host: hostA) { req in
            let port = req.url?.port
            if port == 8443 {
                return AuditScopedURLProtocol.MockResponse(
                    statusCode: 302,
                    redirectURL: URL(string: "https://\(hostA):9443/next")!
                )
            }
            if req.url?.path == "/cross-origin-query" {
                return AuditScopedURLProtocol.MockResponse(
                    statusCode: 302,
                    redirectURL: URL(string: "https://\(hostB)/dest?api_key=TEST_KEY_99&token=TEST_TOK_88&access_token=TEST_ACC_77&c=TEST_BF_66&q=dune")!
                )
            }
            return AuditScopedURLProtocol.MockResponse(statusCode: 200, body: Data("ok".utf8))
        }
        AuditScopedURLProtocol.register(host: hostB) { _ in
            AuditScopedURLProtocol.MockResponse(statusCode: 200, body: Data("ok".utf8))
        }

        var crossPortReq = URLRequest(url: try #require(URL(string: "https://\(hostA):8443/start")))
        crossPortReq.setValue("Bearer test-session-credential", forHTTPHeaderField: "Authorization")
        crossPortReq.setValue("test-brave-sub-token", forHTTPHeaderField: "X-Subscription-Token")
        _ = try await NetworkBoundaryGuard.secureFetch(request: crossPortReq, policy: policy, timeoutInterval: 5)

        let capturedPort9443 = try #require(
            AuditScopedURLProtocol.requestsSnapshot().first(where: { $0.url?.port == 9443 })
        )
        do {
            #expect(capturedPort9443.value(forHTTPHeaderField: "Authorization") == nil)
            #expect(capturedPort9443.value(forHTTPHeaderField: "X-Subscription-Token") == nil)
        }

        // 2. Cross-origin redirect carrying sensitive query parameters (`api_key`, `token`, `access_token`, `c`)
        let queryStartURL = try #require(
            URL(string: "https://\(hostA)/cross-origin-query?api_key=TEST_KEY_99&token=TEST_TOK_88&access_token=TEST_ACC_77&c=TEST_BF_66&q=dune")
        )
        _ = try await NetworkBoundaryGuard.secureFetch(request: URLRequest(url: queryStartURL), policy: policy, timeoutInterval: 5)

        let capturedHostB = try #require(
            AuditScopedURLProtocol.requestsSnapshot().first(where: { $0.url?.host == hostB })
        )
        let redirectedQueryItems = URLComponents(url: try #require(capturedHostB.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        let redirectedParamNames = Set(redirectedQueryItems.map(\.name))

        do {
            #expect(!redirectedParamNames.contains("api_key"))
            #expect(!redirectedParamNames.contains("token"))
            #expect(!redirectedParamNames.contains("access_token"))
            #expect(!redirectedParamNames.contains("c"))
            #expect(redirectedParamNames.contains("q"))
        }
    }

    // MARK: - CURIO-022 (High): LocalPeerSyncService.sendSingleEndpointRequest Hangs Without Bounded Deadline

    @Test("CURIO-022: LocalPeerSyncService.pairOverLocalNetwork must enforce a bounded ~4s timeout on stalled/unreachable LAN endpoints so QR pairing can fall back to iCloud Relay")
    @MainActor
    func curio022_localPeerSyncEnforcesBoundedConnectionAndReadTimeout() async throws {
        // Bind a local TCP socket that accepts and silently stalls (simulating an unreachable/blackholed LAN peer)
        let listenFD = Darwin.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        #expect(listenFD >= 0)
        var reuse: Int32 = 1
        _ = setsockopt(listenFD, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        _ = "127.0.0.1".withCString { inet_pton(AF_INET, $0, &addr.sin_addr) }

        let bindRes = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(listenFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        #expect(bindRes == 0)
        #expect(Darwin.listen(listenFD, 2) == 0)

        var boundAddr = sockaddr_in()
        var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &boundAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(listenFD, $0, &addrLen)
            }
        }
        let stalledPort = UInt16(bigEndian: boundAddr.sin_port)

        final class SocketBox: @unchecked Sendable {
            private let lock = NSLock()
            private var fds: [Int32] = []
            func add(_ fd: Int32) {
                guard fd >= 0 else { return }
                lock.lock()
                fds.append(fd)
                lock.unlock()
            }
            func closeAll() {
                lock.lock()
                let taken = fds
                fds.removeAll()
                lock.unlock()
                for fd in taken where fd >= 0 {
                    Darwin.close(fd)
                }
            }
        }

        let socketBox = SocketBox()
        socketBox.add(listenFD)
        defer { socketBox.closeAll() }

        DispatchQueue.global(qos: .utility).async {
            var clientAddr = sockaddr_in()
            var clientLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let accepted = withUnsafeMutablePointer(to: &clientAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.accept(listenFD, $0, &clientLen)
                }
            }
            if accepted >= 0 {
                socketBox.add(accepted)
            }
        }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio022-lan-timeout-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let (settings, cleanupSettings) = try Self.makeIsolatedSyncSettings()
        defer { cleanupSettings() }

        let hostKeyring = try CurioSyncKeyring(secretStore: InMemorySecretStore(), defaultDeviceName: "Host Mac", platform: "macOS")
        let (stalledDesc, _) = try hostKeyring.createPairingSession(localHost: "127.0.0.1", localPort: stalledPort)

        let joinStore = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("join", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { joinStore.close() }

        let joinPeerService = LocalPeerSyncService(coordinator: joinStore.syncCoordinator, settings: settings)
        defer { joinPeerService.stopListening() }

        final class FlagBox: @unchecked Sendable {
            private let lock = NSLock()
            private var done = false
            func markDone() { lock.withLock { done = true } }
            var isDone: Bool { lock.withLock { done } }
        }

        let completionFlag = FlagBox()
        let qrURI = stalledDesc.qrURIString
        let pairingTask = Task.detached {
            defer { completionFlag.markDone() }
            try await joinPeerService.pairOverLocalNetwork(qrURI: qrURI)
        }

        // Fixed code enforces a 4-second deadline; give 4.6 seconds before unblocking the stalled socket
        try await Task.sleep(nanoseconds: 4_600_000_000)
        let timedOutWithinBoundedWindow = completionFlag.isDone

        // Close stalled socket so current unfixed continuation unwinds cleanly with zero leaks
        socketBox.closeAll()
        _ = await pairingTask.result

        do {
            #expect(timedOutWithinBoundedWindow == true)
        }
    }

    // MARK: - CURIO-023 (High): Shared Global "lan" Transport Cursor Skips Offline Multi-Peer Deltas

    @Test("CURIO-023: LocalPeerSyncService must track per-peer LAN cursors and defer commit until TCP send succeeds so sleeping 3rd peers receive deltas")
    @MainActor
    func curio023_multiPeerLANSyncDoesNotSkipOfflineThirdPeerOrPrematurelyCommitCursor() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio023-lan-multipeer-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let (settingsA, cleanA) = try Self.makeIsolatedSyncSettings()
        let (settingsB, cleanB) = try Self.makeIsolatedSyncSettings()
        let (settingsC, cleanC) = try Self.makeIsolatedSyncSettings()
        defer { cleanA(); cleanB(); cleanC() }

        let macA = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("macA"), secretStore: InMemorySecretStore())
        let macB = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("macB"), secretStore: InMemorySecretStore())
        let ipadC = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("ipadC"), secretStore: InMemorySecretStore())
        defer { macA.close(); macB.close(); ipadC.close() }

        let col = CollectionSchema(name: "Architecture Studio")
        let titleF = FieldDefinition(collectionID: col.id, name: "Project", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try macA.updateCollection(col)
        try macA.saveField(titleF)
        _ = try macA.createDocument(in: col.id, initialValues: [titleF.id: .text("Baseline Blueprint")])

        let serviceA = LocalPeerSyncService(coordinator: macA.syncCoordinator, settings: settingsA)
        let serviceB = LocalPeerSyncService(coordinator: macB.syncCoordinator, settings: settingsB)
        let serviceC = LocalPeerSyncService(coordinator: ipadC.syncCoordinator, settings: settingsC)
        defer { serviceA.stopListening(); serviceB.stopListening(); serviceC.stopListening() }

        let portA = try #require(await serviceA.prepareListenerForPairingSession(isCloudRelayActive: false))

        // Pair Mac B and iPad C with Mac A so all 3 devices share epoch 1
        let (descB, _) = try macA.syncKeyring.createPairingSession(localHost: "127.0.0.1", localPort: portA)
        try await serviceB.pairOverLocalNetwork(qrURI: descB.qrURIString)

        let (descC, _) = try macA.syncKeyring.createPairingSession(localHost: "127.0.0.1", localPort: portA)
        try await serviceC.pairOverLocalNetwork(qrURI: descC.qrURIString)
        serviceC.stopListening() // iPad C goes to sleep

        // Edit 3 new documents on Mac A while iPad C is offline
        let doc1 = try #require(try macA.createDocument(in: col.id, initialValues: [titleF.id: .text("Pavilion North")]))
        let doc2 = try #require(try macA.createDocument(in: col.id, initialValues: [titleF.id: .text("Pavilion East")]))
        let doc3 = try #require(try macA.createDocument(in: col.id, initialValues: [titleF.id: .text("Pavilion West")]))

        // Mac B syncs with Mac A over LAN TCP using Ed25519-authenticated pull + delivery receipt
        let macAID = macA.syncKeyring.localDeviceDescriptor.deviceID
        let pullAuthB = try macB.syncKeyring.makeSignedLANPullAuth(targetDeviceID: macAID)
        let replyToB = try #require(
            try await Self.sendRawLocalPeerFrame(
                LocalPeerWireFrame(
                    kind: .syncAck,
                    senderDeviceID: macB.syncKeyring.localDeviceDescriptor.deviceID,
                    pullAuth: pullAuthB
                ),
                port: portA
            )
        )
        if let envForB = replyToB.syncEnvelope {
            try macB.syncCoordinator.applyInboundEnvelope(envForB, channel: .mesh)
            let receiptB = try macB.syncKeyring.makeSignedLANDeliveryReceipt(
                forPeerID: macAID,
                acknowledgedEnvelope: envForB
            )
            _ = try await Self.sendRawLocalPeerFrame(
                LocalPeerWireFrame(
                    kind: .deliveryReceipt,
                    senderDeviceID: macB.syncKeyring.localDeviceDescriptor.deviceID,
                    deliveryReceipt: receiptB
                ),
                port: portA
            )
            try macB.reloadFromDatabase()
        }
        #expect(macB.documentsByID[doc1.id] != nil)
        #expect(macB.documentsByID[doc2.id] != nil)
        #expect(macB.documentsByID[doc3.id] != nil)

        // Now iPad C wakes on LAN and requests Mac A's pending LAN updates
        let pullAuthC = try ipadC.syncKeyring.makeSignedLANPullAuth(targetDeviceID: macAID)
        let replyToC = try #require(
            try await Self.sendRawLocalPeerFrame(
                LocalPeerWireFrame(
                    kind: .syncAck,
                    senderDeviceID: ipadC.syncKeyring.localDeviceDescriptor.deviceID,
                    pullAuth: pullAuthC
                ),
                port: portA
            )
        )
        if let envForC = replyToC.syncEnvelope {
            try ipadC.syncCoordinator.applyInboundEnvelope(envForC, channel: .mesh)
            let receiptC = try ipadC.syncKeyring.makeSignedLANDeliveryReceipt(
                forPeerID: macAID,
                acknowledgedEnvelope: envForC
            )
            _ = try await Self.sendRawLocalPeerFrame(
                LocalPeerWireFrame(
                    kind: .deliveryReceipt,
                    senderDeviceID: ipadC.syncKeyring.localDeviceDescriptor.deviceID,
                    deliveryReceipt: receiptC
                ),
                port: portA
            )
            try ipadC.reloadFromDatabase()
        }

        do {
            #expect(replyToC.syncEnvelope != nil)
            #expect(ipadC.documentsByID[doc1.id] != nil)
            #expect(ipadC.documentsByID[doc2.id] != nil)
            #expect(ipadC.documentsByID[doc3.id] != nil)
        }
    }

    // MARK: - CURIO-024 (High): Ephemeral EpochRotationEnvelope Loss on Offline Unlink Desynchronizes Remaining Peers

    @Test("CURIO-024: CurioSyncKeyring.unlinkPeerDevice must durably persist outbound EpochRotationEnvelopes so post-offline sync rotates remaining peers")
    func curio024_offlineUnlinkDurablyPersistsEpochRotationsAcrossRelaunch() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio024-epoch-rot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let relayDir = tempRoot.appendingPathComponent("relay", isDirectory: true)

        let (policy, cleanupPolicy) = try Self.makeIsolatedPolicy(online: false) // Offline Mode ON during unlink!
        defer { cleanupPolicy() }
        let (settings, cleanupSettings) = try Self.makeIsolatedSyncSettings()
        defer { cleanupSettings() }

        func makeNode(_ name: String) throws -> (
            secrets: InMemorySecretStore,
            vault: CurioVaultKeyManager,
            db: CurioDatabase,
            media: MediaVault,
            keyring: CurioSyncKeyring,
            coord: CurioSyncCoordinator
        ) {
            let dir = tempRoot.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let secrets = InMemorySecretStore()
            let vault = CurioVaultKeyManager(store: secrets)
            let db = try CurioDatabase(databaseURL: dir.appendingPathComponent("\(name).sqlite"), vaultCipher: vault)
            let media = try MediaVault(rootDirectory: dir.appendingPathComponent("Media", isDirectory: true))
            let keyring = try CurioSyncKeyring(secretStore: secrets, defaultDeviceName: name, platform: "macOS")
            let coord = CurioSyncCoordinator(database: db, mediaVault: media, vaultKeyManager: vault, keyring: keyring)
            return (secrets, vault, db, media, keyring, coord)
        }

        let nodeA = try makeNode("MacA")
        let nodeB = try makeNode("iPhoneB")
        let nodeC = try makeNode("OldPadC")

        // Pair B and C with A
        let (descB, _) = try nodeA.keyring.createPairingSession()
        let grantB = try nodeA.keyring.approveJoinRequest(try nodeB.keyring.buildJoinRequest(from: descB), vaultKeyManager: nodeA.vault)
        try nodeB.keyring.acceptEpochGrant(grantB, from: descB, vaultKeyManager: nodeB.vault)

        let (descC, _) = try nodeA.keyring.createPairingSession()
        let grantC = try nodeA.keyring.approveJoinRequest(try nodeC.keyring.buildJoinRequest(from: descC), vaultKeyManager: nodeA.vault)
        try nodeC.keyring.acceptEpochGrant(grantC, from: descC, vaultKeyManager: nodeC.vault)

        let relay = ZeroKnowledgeiCloudRelay(
            syncSettings: settings,
            privacyPolicy: policy,
            customRelayDirectoryURL: relayDir
        )

        // Unlink OldPadC on MacA while Offline Mode is ON (or from Apple Watch where rotations are discarded)
        let volatileRotations = try nodeA.keyring.unlinkPeerDevice(nodeC.keyring.localDeviceDescriptor.deviceID)
        #expect(nodeA.keyring.currentEpochNumber == 2)
        #expect(volatileRotations.count == 1)

        // Immediate sync attempt fails because Offline Mode is ON (as happens in WorkspaceStore.unlinkPeerDevice)
        await #expect(throws: CurioSecurityError.offlineModeActive) {
            _ = try await relay.synchronize(using: nodeA.coord, pendingRotations: volatileRotations)
        }

        // Simulate app relaunch on MacA using persisted Keychain state (`nodeA.secrets`) and coming back online
        let relaunchedKeyringA = try CurioSyncKeyring(secretStore: nodeA.secrets, defaultDeviceName: "MacA", platform: "macOS")
        #expect(relaunchedKeyringA.currentEpochNumber == 2)
        let relaunchedCoordA = CurioSyncCoordinator(
            database: nodeA.db,
            mediaVault: nodeA.media,
            vaultKeyManager: nodeA.vault,
            keyring: relaunchedKeyringA
        )

        let col = CollectionSchema(name: "Post-Revocation Vault")
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try nodeA.db.upsertCollection(col)
        try nodeA.db.upsertField(titleF)
        let doc = DocumentRecord(collectionID: col.id, values: [titleF.id: .text("Epoch 2 Secret Entry")])
        try nodeA.db.upsertDocument(doc, collectionFields: [titleF], collectionIsLocked: false)
        relaunchedCoordA.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: [titleF.id])

        policy.isOfflineModeEnabled = false
        let pushRes = try await relay.synchronize(using: relaunchedCoordA)
        #expect(pushRes.pushed == 1)

        // Remaining peer iPhoneB syncs: it must receive the durably queued EpochRotationEnvelope, advance to epoch 2, and pull doc!
        let pullResB = try await relay.synchronize(using: nodeB.coord)

        do {
            #expect(nodeB.keyring.currentEpochNumber == 2)
            #expect(pullResB.pulled == 1)
        }
    }

    // MARK: - CURIO-026 (High): Unauthenticated Worker Proxy, Disconnected Client Bearer Auth, & Missing /tmdb/search

    @Test("CURIO-026: makeBraveImageSearchRequest and searchGeneralWebImages drop Pro worker Bearer auth, while web-image-worker.js lacks auth/rate-limits and 404s /tmdb/search")
    func curio026_workerProxyAuthRateLimitAndClientBearerAndTMDBRoute() async throws {
        defer { AuditScopedURLProtocol.reset() }
        let (policy, cleanupPolicy) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanupPolicy() }

        // 1. Client request builder ignores `workerBearerToken` parameter completely
        let proxyReq = try WebImageDiscoveryService.makeBraveImageSearchRequest(
            query: "apolloSoyuz",
            apiKey: nil,
            workerProxyBaseURL: WebImageDiscoveryService.defaultWorkerProxyBaseURL,
            workerBearerToken: "CURIO1.pro_entitlement_token_v1"
        )
        do {
            #expect(proxyReq.value(forHTTPHeaderField: "Authorization") == "Bearer CURIO1.pro_entitlement_token_v1")
        }

        // 2. Client live search ignores stored `SecretFieldCipher.workerProAuthAccount` token
        let secrets = InMemorySecretStore()
        try secrets.writeData(Data("CURIO1.pro_stored_jws_v1".utf8), account: SecretFieldCipher.workerProAuthAccount)
        let cipher = SecretFieldCipher(store: secrets)
        #expect(cipher.loadWorkerAuthBearerToken() == "CURIO1.pro_stored_jws_v1")

        let customProxyHost = "93.184.216.34"
        try cipher.saveAPIKey("https://\(customProxyHost)", for: .catalogProxyBaseURL)
        policy.setProviderEnabled(false, for: .wikipedia)

        AuditScopedURLProtocol.register(host: customProxyHost) { req in
            if req.url?.path.hasSuffix("/tmdb/search") == true {
                return AuditScopedURLProtocol.MockResponse(
                    statusCode: 404,
                    headers: ["Content-Type": "application/json"],
                    body: Data("{\"error\":\"Not found\"}".utf8)
                )
            }
            return AuditScopedURLProtocol.MockResponse(
                statusCode: 200,
                headers: ["Content-Type": "application/json"],
                body: Data("{\"results\":[{\"title\":\"Apollo\",\"properties\":{\"url\":\"https://\(customProxyHost)/a.jpg\"},\"thumbnail\":{\"src\":\"https://\(customProxyHost)/a.jpg\"}}]}".utf8)
            )
        }

        let discovery = WebImageDiscoveryService(cipher: cipher, policy: policy)
        _ = try await discovery.searchImagesDetailed(query: "apollo", scope: .web)
        let sentWorkerReq = try #require(AuditScopedURLProtocol.requestsSnapshot().first)

        do {
            #expect(sentWorkerReq.value(forHTTPHeaderField: "Authorization") == "Bearer CURIO1.pro_stored_jws_v1")
        }

        // 3. Execute actual Cloudflare Worker `website/workers/web-image-worker.js` via Node to verify unauthenticated no-Origin flood & `/tmdb/search` 404
        let packageRoot = URL(fileURLWithPath: #filePath)
            .resolvingSymlinksInPath()
            .deletingLastPathComponent() // CurioCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // CurioCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // Workspace root
        let workerJSURL = packageRoot.appendingPathComponent("website/workers/web-image-worker.js")
        #expect(FileManager.default.fileExists(atPath: workerJSURL.path))

        let nodeProbeScript = """
        import worker from \(String(reflecting: workerJSURL.path));
        let upstreamCount = 0;
        globalThis.fetch = async () => {
          upstreamCount += 1;
          return new Response(JSON.stringify({ results: [] }), { status: 200, headers: { "Content-Type": "application/json" } });
        };
        const env = { BRAVE_SEARCH_API_KEY: "test_worker_brave_secret" };
        let okStatuses = 0;
        for (let i = 0; i < 25; i++) {
          const req = new Request(`https://curio-web-images.curiodb.workers.dev/web/images?q=probe_${i}`);
          const res = await worker.fetch(req, env, {});
          if (res.status === 200) okStatuses += 1;
        }
        const tmdbRes = await worker.fetch(new Request("https://curio-web-images.curiodb.workers.dev/tmdb/search?query=Dune"), env, {});
        console.log(JSON.stringify({ okStatuses, upstreamCount, tmdbStatus: tmdbRes.status }));
        """

        let rawProbeOut: Data
        #if os(macOS)
        if let nodeURL = Self.resolveNodeExecutableURL() {
            let proc = Process()
            proc.executableURL = nodeURL
            proc.arguments = ["--input-type=module", "-e", nodeProbeScript]
            var env = ProcessInfo.processInfo.environment
            let existingPath = env["PATH"] ?? "/usr/bin:/bin"
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:\(existingPath)"
            proc.environment = env
            let outPipe = Pipe()
            proc.standardOutput = outPipe
            proc.standardError = Pipe()
            try proc.run()
            proc.waitUntilExit()
            #expect(proc.terminationStatus == 0)
            rawProbeOut = outPipe.fileHandleForReading.readDataToEndOfFile()
        } else {
            rawProbeOut = try await Self.evaluateWorkerProbeWithJavaScriptCore(workerJSURL: workerJSURL)
        }
        #else
        rawProbeOut = try await Self.evaluateWorkerProbeWithJavaScriptCore(workerJSURL: workerJSURL)
        #endif

        let parsedProbeJSON = try JSONSerialization.jsonObject(with: rawProbeOut)
        let probeDict = try #require(parsedProbeJSON as? [String: Any])
        let unauthOKStatuses = try #require(probeDict["okStatuses"] as? Int)
        let tmdbStatus = try #require(probeDict["tmdbStatus"] as? Int)

        do {
            #expect(unauthOKStatuses == 0)
            #expect(tmdbStatus != 404)
        }
    }

    #if os(macOS)
    private static func resolveNodeExecutableURL() -> URL? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var candidates: [String] = []
        if let rawPath = ProcessInfo.processInfo.environment["PATH"] {
            for dir in rawPath.split(separator: ":").map(String.init) where !dir.isEmpty {
                candidates.append((dir as NSString).appendingPathComponent("node"))
            }
        }
        candidates.append(contentsOf: [
            "/opt/homebrew/bin/node",
            "/usr/local/bin/node",
            "\(home)/.volta/bin/node",
            "\(home)/.asdf/shims/node",
            "\(home)/.fnm/current/bin/node"
        ])
        let nvmVersionsDir = "\(home)/.nvm/versions/node"
        if let versions = try? fm.contentsOfDirectory(atPath: nvmVersionsDir).sorted().reversed() {
            for version in versions {
                candidates.append("\(nvmVersionsDir)/\(version)/bin/node")
            }
        }
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
    #endif

    private static func evaluateWorkerProbeWithJavaScriptCore(workerJSURL: URL) async throws -> Data {
        let workerSource = try String(contentsOf: workerJSURL, encoding: .utf8)
            .replacingOccurrences(of: "export default {", with: "globalThis.__curioWorker = {")
        let ctx = try #require(JSContext())
        let shim = #"""
        class Headers {
          constructor(init = {}) {
            this._map = new Map();
            if (init && typeof init === "object") {
              for (const [k, v] of Object.entries(init)) this._map.set(String(k).toLowerCase(), String(v));
            }
          }
          get(name) { return this._map.has(String(name).toLowerCase()) ? this._map.get(String(name).toLowerCase()) : null; }
          set(name, value) { this._map.set(String(name).toLowerCase(), String(value)); }
        }
        class Request {
          constructor(url, init = {}) {
            this.url = String(url);
            this.method = (init.method || "GET").toUpperCase();
            this.headers = init.headers instanceof Headers ? init.headers : new Headers(init.headers || {});
          }
        }
        class Response {
          constructor(body = null, init = {}) {
            this.body = body;
            this.status = init.status || 200;
            this.ok = this.status >= 200 && this.status < 300;
            this.headers = init.headers instanceof Headers ? init.headers : new Headers(init.headers || {});
          }
          clone() { return new Response(this.body, { status: this.status, headers: this.headers }); }
          static json(obj, init = {}) {
            const headers = new Headers(init.headers || {});
            if (!headers.get("Content-Type")) headers.set("Content-Type", "application/json");
            return new Response(JSON.stringify(obj), { status: init.status || 200, headers });
          }
        }
        class URLSearchParams {
          constructor(query = "") {
            this._entries = new Map();
            const trimmed = query.startsWith("?") ? query.slice(1) : query;
            if (trimmed) {
              for (const part of trimmed.split("&")) {
                if (!part) continue;
                const eq = part.indexOf("=");
                const k = decodeURIComponent(eq >= 0 ? part.slice(0, eq) : part);
                const v = decodeURIComponent(eq >= 0 ? part.slice(eq + 1) : "");
                this._entries.set(k, v);
              }
            }
          }
          get(k) { return this._entries.has(k) ? this._entries.get(k) : null; }
          set(k, v) { this._entries.set(String(k), String(v)); }
          toString() {
            return Array.from(this._entries.entries()).map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(v)}`).join("&");
          }
        }
        class URL {
          constructor(raw) {
            const m = /^([a-z]+:)\/\/([^/?#]+)(\/[^?#]*)?(\?[^#]*)?/.exec(String(raw));
            this.protocol = m ? m[1] : "https:";
            this.host = m ? m[2] : "";
            this.pathname = (m && m[3]) ? m[3] : "/";
            this.searchParams = new URLSearchParams((m && m[4]) ? m[4] : "");
          }
          toString() {
            const q = this.searchParams.toString();
            return `${this.protocol}//${this.host}${this.pathname}${q ? "?" + q : ""}`;
          }
        }
        globalThis.Headers = Headers;
        globalThis.Request = Request;
        globalThis.Response = Response;
        globalThis.URLSearchParams = URLSearchParams;
        globalThis.URL = URL;
        """#
        ctx.evaluateScript(shim)
        ctx.evaluateScript(workerSource)

        return try await withCheckedThrowingContinuation { continuation in
            let onComplete: @convention(block) (String) -> Void = { jsonString in
                continuation.resume(returning: Data(jsonString.utf8))
            }
            let onError: @convention(block) (String) -> Void = { message in
                continuation.resume(throwing: NSError(domain: "CurioWorkerJSC", code: 1, userInfo: [NSLocalizedDescriptionKey: message]))
            }
            ctx.setObject(onComplete, forKeyedSubscript: "__onProbeComplete" as NSString)
            ctx.setObject(onError, forKeyedSubscript: "__onProbeError" as NSString)
            ctx.evaluateScript("""
            (async () => {
              try {
                let upstreamCount = 0;
                globalThis.fetch = async () => {
                  upstreamCount += 1;
                  return new Response(JSON.stringify({ results: [] }), { status: 200, headers: { "Content-Type": "application/json" } });
                };
                const env = { BRAVE_SEARCH_API_KEY: "test_worker_brave_secret" };
                let okStatuses = 0;
                for (let i = 0; i < 25; i++) {
                  const req = new Request(`https://curio-web-images.curiodb.workers.dev/web/images?q=probe_${i}`);
                  const res = await globalThis.__curioWorker.fetch(req, env, {});
                  if (res.status === 200) okStatuses += 1;
                }
                const tmdbRes = await globalThis.__curioWorker.fetch(new Request("https://curio-web-images.curiodb.workers.dev/tmdb/search?query=Dune"), env, {});
                __onProbeComplete(JSON.stringify({ okStatuses, upstreamCount, tmdbStatus: tmdbRes.status }));
              } catch (err) {
                __onProbeError(String(err && err.stack ? err.stack : err));
              }
            })();
            """)
        }
    }

    // MARK: - CURIO-027 (High): WebImageDiscoveryService Leaks BYOK / Custom-Proxy Queries to Default Curio Workers

    @Test("CURIO-027: searchGeneralWebImages must never leak BYOK or custom-proxy queries to default Curio workers on empty 200 OK or HTTP 429")
    func curio027_byokAndCustomProxyQueriesNeverLeakToDefaultWorkersOrCascadeOn429() async throws {
        defer { AuditScopedURLProtocol.reset() }
        let (policy, cleanup) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanup() }
        policy.setProviderEnabled(true, for: .braveSearch)
        policy.setProviderEnabled(true, for: .wikipedia)

        let customProxyHost = "93.184.216.34"
        for host in [
            "api.search.brave.com",
            customProxyHost,
            "curiodb.app",
            "curio-web-images.curiodb.workers.dev",
            "commons.wikimedia.org",
            "en.wikipedia.org",
            "www.loc.gov"
        ] {
            AuditScopedURLProtocol.register(host: host) { req in
                if req.url?.host == customProxyHost {
                    return AuditScopedURLProtocol.MockResponse(
                        statusCode: 429,
                        headers: ["Content-Type": "application/json"],
                        body: Data("{\"error\":\"rate limited\"}".utf8)
                    )
                }
                return AuditScopedURLProtocol.MockResponse(
                    statusCode: 200,
                    headers: ["Content-Type": "application/json"],
                    body: Data("{\"results\":[]}".utf8)
                )
            }
        }

        // Case A: Private BYOK Brave key returns valid 200 OK empty results with Wikipedia enabled
        let byokSecrets = InMemorySecretStore()
        let byokCipher = SecretFieldCipher(store: byokSecrets)
        try byokCipher.saveAPIKey("BSA_PrivateEnterpriseToken", for: .braveSearch)

        let byokService = WebImageDiscoveryService(cipher: byokCipher, policy: policy)
        _ = try await byokService.searchImagesDetailed(query: "ConfidentialCodenameOmega", scope: .web)

        let byokContactedHosts = AuditScopedURLProtocol.requestsSnapshot().compactMap { $0.url?.host?.lowercased() }
        do {
            #expect(!byokContactedHosts.contains("curiodb.app"))
            #expect(!byokContactedHosts.contains("curio-web-images.curiodb.workers.dev"))
        }

        // Case B: Self-hosted custom Worker proxy returns HTTP 429 Rate Limited
        AuditScopedURLProtocol.reset()
        for host in [customProxyHost, "curiodb.app", "curio-web-images.curiodb.workers.dev", "commons.wikimedia.org", "en.wikipedia.org", "www.loc.gov"] {
            AuditScopedURLProtocol.register(host: host) { req in
                if req.url?.host == customProxyHost {
                    return AuditScopedURLProtocol.MockResponse(statusCode: 429, body: Data("{}".utf8))
                }
                return AuditScopedURLProtocol.MockResponse(statusCode: 200, body: Data("{\"results\":[]}".utf8))
            }
        }

        let selfHostedSecrets = InMemorySecretStore()
        let selfHostedCipher = SecretFieldCipher(store: selfHostedSecrets)
        try selfHostedCipher.saveAPIKey("https://\(customProxyHost):8443", for: .catalogProxyBaseURL)

        let selfHostedService = WebImageDiscoveryService(cipher: selfHostedCipher, policy: policy)
        _ = try await selfHostedService.searchImagesDetailed(query: "InternalPrototypeQuery", scope: .web)

        let selfHostedContacted = AuditScopedURLProtocol.requestsSnapshot().compactMap { $0.url?.host?.lowercased() }
        do {
            #expect(!selfHostedContacted.contains("curiodb.app"))
            #expect(!selfHostedContacted.contains("curio-web-images.curiodb.workers.dev"))
        }
    }

    // MARK: - CURIO-028 (High): CatalogService & WebImageDiscoveryService Swallow CancellationError & Leak Undisclosed Logo Hosts

    @Test("CURIO-028: resolveAndIngestArtwork and downloadAndIngest must honor Task cancellation instead of swallowing CancellationError across fallback cascades")
    func curio028_artworkResolutionHonorsTaskCancellationWithoutCascadingFallbacks() async throws {
        defer { AuditScopedURLProtocol.reset() }
        let (policy, cleanup) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanup() }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio028-cancel-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let mediaVault = try MediaVault(rootDirectory: tempRoot.appendingPathComponent("Media", isDirectory: true))

        let mockHost = "93.184.216.34"
        let requestsWhileCancelled = LockedCounter()

        for host in [mockHost, "curiodb.app", "curio-web-images.curiodb.workers.dev", "commons.wikimedia.org", "en.wikipedia.org", "www.loc.gov"] {
            AuditScopedURLProtocol.register(host: host) { _ in
                requestsWhileCancelled.increment()
                return AuditScopedURLProtocol.MockResponse(statusCode: 404, body: Data("not found".utf8))
            }
        }

        let cipher = SecretFieldCipher(store: InMemorySecretStore())
        let discovery = WebImageDiscoveryService(cipher: cipher, policy: policy)
        let candidate = WebImageCandidate(
            id: "cancel-probe",
            title: "Probe",
            subtitle: "",
            sourceName: "Test",
            previewURL: try #require(URL(string: "https://\(mockHost)/preview.png")),
            downloadURL: try #require(URL(string: "https://\(mockHost)/primary.png")),
            fallbackURLs: [
                try #require(URL(string: "https://\(mockHost)/fallback1.png")),
                try #require(URL(string: "https://\(mockHost)/fallback2.png"))
            ],
            aspectStyle: .square,
            isLogo: false
        )

        // Execute inside an already-cancelled Task: fixed code checks Task.checkCancellation() before cascading 4 sequential HTTP fetches!
        let downloadTask = Task { () -> Int in
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try? await discovery.downloadAndIngest(candidate, into: mediaVault)
            return requestsWhileCancelled.value
        }
        let cascadedDownloadFetches = await downloadTask.value

        requestsWhileCancelled.increment() // separate marker reset via snapshot count
        let baselineCount = requestsWhileCancelled.value
        let catalog = CatalogService(cipher: cipher, policy: policy)
        let searchItem = CatalogSearchItem(
            providerName: "Custom",
            title: "Cancelled Lookup Item",
            artworkURL: URL(string: "https://\(mockHost)/missing-cover.png")
        )
        let resolveTask = Task { () -> Int in
            withUnsafeCurrentTask { $0?.cancel() }
            _ = await catalog.resolveAndIngestArtwork(
                for: searchItem,
                category: .customREST,
                into: mediaVault
            )
            return requestsWhileCancelled.value - baselineCount
        }
        let cascadedResolveFetches = await resolveTask.value

        do {
            #expect(cascadedDownloadFetches == 0)
            #expect(cascadedResolveFetches == 0)
        }
    }

    @Test("CURIO-028: Brand logo search contacts undisclosed Clearbit, Google gstatic, DuckDuckGo, and direct domain hosts outside CatalogProviderID toggles")
    func curio028_brandLogoSearchGatedByExplicitProviderPolicy() async throws {
        defer { AuditScopedURLProtocol.reset() }
        let (policy, cleanup) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanup() }

        // Enable ONLY .brandfetch; disable every other CatalogProviderID
        for provider in CatalogProviderID.allCases {
            policy.setProviderEnabled(provider == .brandfetch, for: provider)
        }

        for host in ["api.brandfetch.io", "autocomplete.clearbit.com", "example.com"] {
            AuditScopedURLProtocol.register(host: host) { req in
                if req.url?.host == "autocomplete.clearbit.com" {
                    return AuditScopedURLProtocol.MockResponse(
                        statusCode: 200,
                        headers: ["Content-Type": "application/json"],
                        body: Data("[{\"name\":\"Example\",\"domain\":\"example.com\"}]".utf8)
                    )
                }
                return AuditScopedURLProtocol.MockResponse(
                    statusCode: 200,
                    headers: ["Content-Type": "application/json"],
                    body: Data("[]".utf8)
                )
            }
        }

        let service = WebImageDiscoveryService(cipher: SecretFieldCipher(store: InMemorySecretStore()), policy: policy)
        let candidates = try await service.searchImages(query: "example", scope: .logos)

        let contactedHosts = Set(AuditScopedURLProtocol.requestsSnapshot().compactMap { $0.url?.host?.lowercased() })
        let candidateHosts = Set(
            candidates.flatMap { [$0.downloadURL.host?.lowercased(), $0.previewURL.host?.lowercased()] + $0.fallbackURLs.map { $0.host?.lowercased() } }
                .compactMap { $0 }
        )

        do {
            #expect(!contactedHosts.contains("autocomplete.clearbit.com"))
            #expect(!contactedHosts.contains("example.com"))
            #expect(!candidateHosts.contains("t2.gstatic.com"))
            #expect(!candidateHosts.contains("icons.duckduckgo.com"))
        }
    }

    // MARK: - Cross-Boundary API Caller & Integration Regressions

    @Test("CURIO-002 (API/Sync): bulkImportArchive omits FieldHLCStamp ticks causing peer sync merge to overwrite restored fields, and >25 MB encrypted archive fails restore")
    @MainActor
    func curio002_archiveRestoreSyncHLCMergeAndDecompressed25MBBarrier() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio002-api-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        // 1. Cross-boundary Sync API: restoring an archive onto a synced peer must stamp newer FieldHLCStamps so peer HLCs do not overwrite restored data
        let peerA = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("peerA"), secretStore: InMemorySecretStore())
        let peerB = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("peerB"), secretStore: InMemorySecretStore())
        let peerC = try CurioVaultSessionStore(storageRootURL: tempRoot.appendingPathComponent("peerC"), secretStore: InMemorySecretStore())
        defer { peerA.close(); peerB.close(); peerC.close() }

        let (descB, _) = try peerA.syncKeyring.createPairingSession()
        let grantB = try peerA.syncKeyring.approveJoinRequest(
            try peerB.syncKeyring.buildJoinRequest(from: descB),
            vaultKeyManager: peerA.vaultKeyManager
        )
        try peerB.syncKeyring.acceptEpochGrant(grantB, from: descB, vaultKeyManager: peerB.vaultKeyManager)

        let (descC, _) = try peerA.syncKeyring.createPairingSession()
        let grantC = try peerA.syncKeyring.approveJoinRequest(
            try peerC.syncKeyring.buildJoinRequest(from: descC),
            vaultKeyManager: peerA.vaultKeyManager
        )
        try peerC.syncKeyring.acceptEpochGrant(grantC, from: descC, vaultKeyManager: peerC.vaultKeyManager)

        let col = CollectionSchema(name: "Restored Inventory")
        let titleF = FieldDefinition(collectionID: col.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try peerA.updateCollection(col)
        try peerA.saveField(titleF)
        let originalDoc = try #require(try peerA.createDocument(in: col.id, initialValues: [titleF.id: .text("V1 Before Backup")]))

        // Capture backup archive at V1, sync V1 to Peer B, and have Peer B advance field HLC to V2
        let backupData = try peerA.exportPlaintextArchiveData()
        let v1Archive = try CSVAndJSONCodec.decodeWorkspaceArchive(backupData)

        let relayDir = tempRoot.appendingPathComponent("mailbox", isDirectory: true)
        let mailbox = BlindMailboxSyncRelay()
        _ = try mailbox.synchronize(using: peerA.syncCoordinator, directoryURL: relayDir)
        _ = try mailbox.synchronize(using: peerB.syncCoordinator, directoryURL: relayDir)
        try peerB.reloadFromDatabase()

        var v2OnB = try #require(peerB.documentsByID[originalDoc.id])
        v2OnB.values[titleF.id] = .text("V2 Stale Peer Edit")
        v2OnB.updatedAt = Date().addingTimeInterval(2)
        _ = try peerB.upsertDocument(v2OnB, editedFieldIDs: [titleF.id])
        _ = try mailbox.synchronize(using: peerB.syncCoordinator, directoryURL: relayDir)

        // Later, user restores V1 backup onto synced Peer C and synchronizes with the relay
        _ = try peerC.bulkImportArchive(v1Archive, scheduleSync: false)
        _ = try mailbox.synchronize(using: peerC.syncCoordinator, directoryURL: relayDir)
        try peerC.reloadFromDatabase()

        do {
            #expect(peerC.documentsByID[originalDoc.id]?.values[titleF.id] == .text("V1 Before Backup"))
        }

        // 2. >25 MB decompressed JSON inside a valid .curioarchive (<1 MB compressed) fails at decodeWorkspaceArchive's 25 MB CSV limit
        let largeBlob = String(repeating: "CurioArchivePayloadBlock_", count: 1_100_000) // ~27.5 MB compressible text
        let largeDoc = DocumentRecord(collectionID: col.id, values: [titleF.id: .text(largeBlob)])
        let largeArchive = CurioWorkspaceArchive(
            collections: [col],
            picklists: [],
            fields: [titleF],
            savedViews: [],
            documents: [largeDoc]
        )
        let encryptedArchive = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(
            largeArchive,
            secret: "ArchivePassphrase2026!",
            iterations: CSVAndJSONCodec.minArchivePBKDF2Iterations
        )
        #expect(encryptedArchive.count < CSVAndJSONCodec.maxImportBytes)

        do {
            let decoded = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(encryptedArchive, secret: "ArchivePassphrase2026!")
            #expect(decoded.documents.count == 1)
        }
    }

    @Test("CURIO-007 & CURIO-008 (API/Spool): Pre-commit spool dequeue destroys drafts when vault is locked, and downsampleAndSanitizeImage lacks 12,000px dimension guard")
    @MainActor
    func curio007_008_shareSpoolPreCommitWipeOnLockedVaultAndPixelBombGuard() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio007-spool-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let spoolDir = tempRoot.appendingPathComponent("spool", isDirectory: true)
        let queue = WebClipSpoolQueue(
            overrideDirectoryURL: spoolDir,
            overrideSymmetricKey: SymmetricKey(size: .bits256)
        )

        let secrets = InMemorySecretStore()
        let vaultMgr = CurioVaultKeyManager(store: secrets)
        let store = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("store"),
            secretStore: secrets,
            vaultKeyManager: vaultMgr
        )
        defer { store.close() }

        let (onlinePolicy, cleanupPolicy) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanupPolicy() }

        var clipsCol = try store.ensureWebClipsCollection()
        clipsCol.isLocked = true
        clipsCol.shortcutsPolicy = .requireBiometrics
        _ = try vaultMgr.resolveOrCreateActiveKey()
        store.unlockedCollectionIDs.insert(clipsCol.id)
        try store.updateCollection(clipsCol)

        // Enable RAM-Only Passphrase Mode and lock session
        try vaultMgr.enableRAMOnlyPassphrase("SpoolPassphrase99!", iterations: 1_000)
        store.lockAllProtectedCollections()
        vaultMgr.lockVolatileSession()

        let clipDraft = WebClipDraftPayload(
            title: "Important Clipped Research",
            urlString: "https://example.com/research"
        )
        try queue.enqueue(clipDraft, enforceSharedOfflineFlag: false)

        // Attempt drain while Web Clips is locked -> throws vaultLocked, yet spool file was already wiped!
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try store.drainPendingWebClipSpool(queue: queue, policy: onlinePolicy)
        }

        // Unlock vault and retry drain
        try vaultMgr.unlockWithPassphraseOrRecoveryKey("SpoolPassphrase99!")
        store.unlockedCollectionIDs.insert(clipsCol.id)
        let recovered = try store.drainPendingWebClipSpool(queue: queue, policy: onlinePolicy)

        do {
            #expect(recovered.count == 1)
        }

        // CURIO-008: 12,500 x 8 PNG exceeds MediaVault's 12,000px dimension ceiling
        let widePixelBombPNG = try Self.makePNGData(width: 12_500, height: 8)
        do {
            #expect(WebClipMetadataParser.downsampleAndSanitizeImage(widePixelBombPNG) == nil)
        }
    }

    @Test("CURIO-017 (API/AutoFill): Mid-flight vault lock during shortcutsAutoFillDocument degrades encryptionKey to nil via try?, writing plaintext cover media to disk")
    @MainActor
    func curio017_failOpenVaultKeyResolutionWritesPlaintextMediaForLockedCollection() async throws {
        defer { AuditScopedURLProtocol.reset() }
        let (onlinePolicy, cleanupPolicy) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanupPolicy() }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio017-vault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let secrets = InMemorySecretStore()
        let vaultMgr = CurioVaultKeyManager(store: secrets)
        let cipher = SecretFieldCipher(store: secrets, vaultKeyManager: vaultMgr)
        let catalog = CatalogService(cipher: cipher, policy: onlinePolicy)
        let store = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("store"),
            secretStore: secrets,
            vaultKeyManager: vaultMgr,
            cipher: cipher,
            catalogService: catalog
        )
        defer { store.close() }

        let mockHost = "93.184.216.34"
        var lockedCol = CollectionSchema(
            name: "Biometric Medical Vault",
            isLocked: true,
            catalogCategory: .customREST,
            customCatalogConfig: CustomRESTCatalogConfig(
                name: "Medical Feed",
                endpointTemplate: "https://\(mockHost)/search?q={{query}}",
                resultsArrayPath: "items",
                titlePath: "title",
                imageURLPath: "image"
            )
        )
        lockedCol.shortcutsPolicy = .requireBiometrics
        let titleF = FieldDefinition(collectionID: lockedCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let scanF = FieldDefinition(collectionID: lockedCol.id, name: "Scan", kind: .image, sortOrder: 1, isCoverImage: true)

        _ = try vaultMgr.resolveOrCreateActiveKey()
        try vaultMgr.enableRAMOnlyPassphrase("MedicalVaultPass99!", iterations: 1_000)
        store.unlockedCollectionIDs.insert(lockedCol.id)
        try store.updateCollection(lockedCol)
        try store.saveField(titleF)
        try store.saveField(scanF)

        let png = try Self.makePNGData(width: 16, height: 16)
        AuditScopedURLProtocol.register(host: mockHost) { req in
            if req.url?.path == "/search" {
                // Simulate background Auto-Lock wiping volatileSessionKey while network catalog search is in flight
                vaultMgr.lockVolatileSession()
                let json = "{\"items\":[{\"title\":\"Confidential MRI\",\"image\":\"https://\(mockHost)/mri.png\"}]}"
                return AuditScopedURLProtocol.MockResponse(
                    statusCode: 200,
                    headers: ["Content-Type": "application/json"],
                    body: Data(json.utf8)
                )
            }
            return AuditScopedURLProtocol.MockResponse(
                statusCode: 200,
                headers: ["Content-Type": "image/png"],
                body: png
            )
        }

        _ = try? await store.shortcutsAutoFillDocument(in: lockedCol.id, query: "MRI")

        let origFiles = (try? FileManager.default.contentsOfDirectory(at: store.mediaVault.originalsDirectory, includingPropertiesForKeys: nil)) ?? []
        let unencryptedOrigFiles = origFiles.filter { !$0.lastPathComponent.hasSuffix(".cenc") && !$0.lastPathComponent.hasPrefix(".") }

        do {
            #expect(unencryptedOrigFiles.isEmpty)
        }
    }

    @Test("CURIO-010 (API/Shortcuts): shortcutsAuthenticateBiometrics prompts biometrics in locked RAM-only mode and leaves Everyday session DEK permanently unlocked in background")
    @MainActor
    func curio010_shortcutsBiometricsRAMOnlyOrderAndBackgroundUnlockRetention() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio010-ramonly-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        // 1. Everyday Keychain Mode: headless background Shortcut leaves collection & 256-bit volatileSessionKey unlocked indefinitely
        let everydaySecrets = InMemorySecretStore()
        let everydayVault = CurioVaultKeyManager(store: everydaySecrets)
        let everydayStore = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("everyday"),
            secretStore: everydaySecrets,
            vaultKeyManager: everydayVault
        )
        defer { everydayStore.close() }

        let everydayHost = MockBiometricShortcutsHostDelegate()
        everydayStore.hostDelegate = everydayHost

        var protectedCol = CollectionSchema(name: "Headless Protected Vault", isLocked: true)
        protectedCol.shortcutsPolicy = .requireBiometrics
        _ = try everydayVault.resolveOrCreateActiveKey()
        everydayStore.unlockedCollectionIDs.insert(protectedCol.id)
        try everydayStore.updateCollection(protectedCol)
        everydayStore.lockAllProtectedCollections()
        everydayVault.lockVolatileSession()
        #expect(everydayVault.isVaultKeyAvailable == false)

        let everydayAuth = await everydayStore.shortcutsAuthenticateBiometrics(for: protectedCol, reason: "Background Summary Shortcut")
        #expect(everydayAuth == true)

        // Yield past current turn to allow any post-intent ephemeral re-lock task to execute
        try await Task.sleep(nanoseconds: 50_000_000)
        do {
            #expect(everydayVault.isVaultKeyAvailable == false)
            #expect(!everydayStore.unlockedCollectionIDs.contains(protectedCol.id))
        }

        // 2. RAM-Only Passphrase Mode (`isVaultKeyAvailable == false`): prompts biometrics before checking RAM-only availability
        let secrets = InMemorySecretStore()
        let vaultMgr = CurioVaultKeyManager(store: secrets)
        let store = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("store"),
            secretStore: secrets,
            vaultKeyManager: vaultMgr
        )
        defer { store.close() }

        let mockHost = MockBiometricShortcutsHostDelegate()
        store.hostDelegate = mockHost

        var lockedCol = CollectionSchema(name: "RAM-Only Protected", isLocked: true)
        lockedCol.shortcutsPolicy = .requireBiometrics
        _ = try vaultMgr.resolveOrCreateActiveKey()
        store.unlockedCollectionIDs.insert(lockedCol.id)
        try store.updateCollection(lockedCol)
        try vaultMgr.enableRAMOnlyPassphrase("VaultSecretPassphrase1!", iterations: 1_000)
        store.lockAllProtectedCollections()
        vaultMgr.lockVolatileSession()

        let authResult = await store.shortcutsAuthenticateBiometrics(for: lockedCol, reason: "Headless Shortcut")
        #expect(authResult == false)

        do {
            #expect(mockHost.biometricPromptCount == 0)
        }
    }

    @Test("CURIO-018 & CURIO-020 (API/MediaVault): writeIncomingSyncedMedia accepts forged SHA-256/extensions, and downloadAndIngestArtwork deletes shared <8x8 blobs")
    func curio018_020_syncedMediaIntegrityAndSharedSmallBlobDeletion() async throws {
        defer { AuditScopedURLProtocol.reset() }
        let (policy, cleanup) = try Self.makeIsolatedPolicy(online: true)
        defer { cleanup() }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio018-020-media-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let vault = try MediaVault(rootDirectory: tempRoot.appendingPathComponent("Media", isDirectory: true))

        // CURIO-018: Forged SHA-256 digest + disallowed `.html` extension accepted by writeIncomingSyncedMedia
        let validSHA = String(repeating: "a", count: 64)
        let forgedRef = MediaReference(
            sha256: validSHA,
            fileExtension: "html",
            originalFilename: "payload.html",
            width: 16,
            height: 16,
            byteSize: 34
        )
        let forgedPayload = Data("<html><script>alert(1)</script></html>".utf8)

        do {
            #expect(throws: CurioSecurityError.self) {
                try vault.writeIncomingSyncedMedia(
                    reference: forgedRef,
                    thumbnailPlaintextBytes: forgedPayload,
                    originalPlaintextBytes: forgedPayload,
                    isLockedCollection: false,
                    encryptionKey: nil,
                    writeOriginals: true
                )
            }
        }

        // CURIO-020: Document A ingests a valid 4x4 PNG swatch; CatalogService.downloadAndIngestArtwork downloads identical 4x4 PNG for Document B and deletes Document A's shared blob!
        let smallSwatchPNG = try Self.makePNGData(width: 4, height: 4)
        let docARef = try vault.ingestImageData(smallSwatchPNG, originalFilename: "swatch.png")
        let docAOrigPath = vault.originalsDirectory.appendingPathComponent(docARef.relativeFileName).path
        #expect(FileManager.default.fileExists(atPath: docAOrigPath) == true)

        let mockHost = "93.184.216.34"
        AuditScopedURLProtocol.register(host: mockHost) { _ in
            AuditScopedURLProtocol.MockResponse(
                statusCode: 200,
                headers: ["Content-Type": "image/png"],
                body: smallSwatchPNG
            )
        }

        let catalog = CatalogService(cipher: SecretFieldCipher(store: InMemorySecretStore()), policy: policy)
        let artURL = try #require(URL(string: "https://\(mockHost)/tiny-swatch.png"))
        await #expect(throws: CurioSecurityError.invalidImagePayload) {
            _ = try await catalog.downloadAndIngestArtwork(from: artURL, into: vault)
        }

        do {
            #expect(FileManager.default.fileExists(atPath: docAOrigPath) == true)
        }
    }

    @Test("CURIO-032, CURIO-033, CURIO-044, CURIO-048, CURIO-049, CURIO-052 (API/Codecs): Custom REST credential export leak, pending remote image JSON nulling, Short ID desync, & Data Bridge parser bugs")
    @MainActor
    func curio032_033_044_048_049_052_apiExportAndDataBridgeEdgeCases() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-cross-api-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("store"),
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        // 1. CURIO-032: exportPlaintextArchiveData leaks CustomRESTCatalogConfig endpoint query credentials
        var restCol = CollectionSchema(
            name: "Custom API Catalog",
            catalogCategory: .customREST,
            customCatalogConfig: CustomRESTCatalogConfig(
                name: "Private Feed",
                endpointTemplate: "https://api.example.com/v1/search?api_key=CUSTOM_ENDPOINT_KEY_42&token=CUSTOM_BEARER_77&q={{query}}",
                resultsArrayPath: "items",
                titlePath: "title"
            )
        )
        try store.updateCollection(restCol)
        restCol = try #require(store.collections.first(where: { $0.id == restCol.id }))
        let titleF = FieldDefinition(collectionID: restCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let imgF = FieldDefinition(collectionID: restCol.id, name: "Poster", kind: .image, sortOrder: 1)
        try store.saveField(titleF)
        try store.saveField(imgF)

        // 2. CURIO-033: Unhydrated pending remote image URL stored on `.image` field turns into `null` in encodeJSONRecordsData
        let pendingURL = "https://93.184.216.34/poster.jpg"
        let docWithPendingImg = try #require(
            try store.createDocument(
                in: restCol.id,
                initialValues: [titleF.id: .text("Solaris"), imgF.id: .text(pendingURL)]
            )
        )

        let exportedPlaintextJSON = String(decoding: try store.exportPlaintextArchiveData(), as: UTF8.self)
        do {
            #expect(!exportedPlaintextJSON.contains("CUSTOM_ENDPOINT_KEY_42"))
            #expect(!exportedPlaintextJSON.contains("CUSTOM_BEARER_77"))
        }

        let bridgeJSONData = SpreadsheetBridgeCodec.encodeJSONRecordsData(
            collection: restCol,
            fields: [titleF, imgF],
            documents: [docWithPendingImg],
            context: store.formulaContext
        )
        let parsedBridgeJSON = try JSONSerialization.jsonObject(with: bridgeJSONData)
        let bridgeArr = try #require(parsedBridgeJSON as? [[String: Any]])
        let bridgeFields = try #require(bridgeArr.first?["fields"] as? [String: Any])
        do {
            #expect((bridgeFields["Poster"] as? String) == pendingURL)
        }

        // 3. CURIO-044: Cross-collection Short ID collision via Spreadsheet Sync desynchronizes in-memory shortID vs SQLite short_id
        let otherCol = CollectionSchema(name: "Secondary Catalog")
        let otherTitleF = FieldDefinition(collectionID: otherCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try store.updateCollection(otherCol)
        try store.saveField(otherTitleF)

        let collidingShortID = docWithPendingImg.shortID
        let csvPayload = "Short ID,Title\n\(collidingShortID),Colliding Imported Row\n"
        _ = try store.upsertSpreadsheetData(Data(csvPayload.utf8), into: otherCol.id)

        let memDocInOther = try #require(store.documents(in: otherCol.id).first)
        let (sqliteDocs, _) = try store.database.fetchAllDocuments()
        let sqlDocInOther = try #require(sqliteDocs.first(where: { $0.id == memDocInOther.id }))
        do {
            #expect(memDocInOther.shortID == sqlDocInOther.shortID)
        }

        // 4. CURIO-048, CURIO-049, CURIO-052: API Data-Bridge number, comma-title link, and Key: URL?k=v / nested object parsers
        do {
            #expect(FieldValue.parseFlexibleNumberString("USD -45.00") == "-45.00")
            #expect(FieldValue.parseFlexibleNumberString("NaN") == nil)
        }

        let commaPlaceDoc = try #require(
            try store.createDocument(in: otherCol.id, initialValues: [otherTitleF.id: .text("Paris, France")])
        )
        var multiDocsField = FieldDefinition(collectionID: restCol.id, name: "Locations", kind: .documents, sortOrder: 2)
        multiDocsField.configuration.targetCollectionID = otherCol.id
        let resolvedLinks = SpreadsheetBridgeCodec.resolveIncomingFieldValue(
            "Paris, France",
            for: multiDocsField,
            in: store.formulaContext
        )
        do {
            #expect(resolvedLinks == .documentRefs([commaPlaceDoc.id]))
        }

        let kvParsed = SpreadsheetBridgeCodec.parseKeyValueAssignments("Website: https://youtube.com/watch?v=abc123")
        let nestedDictString = SpreadsheetBridgeCodec.stringifyJSONValue(["address": "1 Infinite Loop", "latitude": 37.3318])
        do {
            #expect(kvParsed["Website"] == "https://youtube.com/watch?v=abc123")
            #expect(!nestedDictString.contains(";\n"))
        }
    }
}
