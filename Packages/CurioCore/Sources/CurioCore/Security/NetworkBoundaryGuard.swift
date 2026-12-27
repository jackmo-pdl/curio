import Darwin
import Foundation

// MARK: - NetworkBoundaryGuard (Offline Lockdown + SSRF Blocker + Ephemeral URLSession)

/// SSRF & outbound URL validator blocking Offline Mode, non-HTTPS schemes, loopback, link-local, metadata, and RFC1918 addresses.
public enum NetworkBoundaryGuard {
    public static let maxPayloadBytes = 15 * 1024 * 1024
    public static let maxRedirectHops = 5
    private static let dnsTestHookLock = NSLock()
    nonisolated(unsafe) private static var _customDNSResolverForTesting: (@Sendable (String) throws -> [String])?

    public static func setCustomDNSResolverForTesting(_ resolver: (@Sendable (String) throws -> [String])?) {
        dnsTestHookLock.lock()
        _customDNSResolverForTesting = resolver
        dnsTestHookLock.unlock()
    }

    private static func currentCustomDNSResolverForTesting() -> (@Sendable (String) throws -> [String])? {
        dnsTestHookLock.lock()
        defer { dnsTestHookLock.unlock() }
        return _customDNSResolverForTesting
    }

    private static let dnsResolutionQueue = DispatchQueue(
        label: "com.curiodb.network.dns-guard",
        qos: .userInitiated,
        attributes: .concurrent
    )

    private final class AsyncDNSContinuationGate: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Void, Error>?

        init(_ continuation: CheckedContinuation<Void, Error>) {
            self.continuation = continuation
        }

        func resume(with result: Result<Void, Error>) {
            lock.lock()
            let pending = continuation
            continuation = nil
            lock.unlock()
            pending?.resume(with: result)
        }
    }

    private final class SyncDNSOutcomeBox: @unchecked Sendable {
        private let lock = NSLock()
        private var result: Result<Void, Error>?

        func store(_ outcome: Result<Void, Error>) {
            lock.lock()
            if result == nil {
                result = outcome
            }
            lock.unlock()
        }

        func take() -> Result<Void, Error>? {
            lock.lock()
            defer { lock.unlock() }
            return result
        }
    }

    private static func normalizedCleanHostname(from url: URL) throws -> String {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" else {
            throw CurioSecurityError.unsafeURL("Only HTTPS URLs are permitted.")
        }
        guard url.user == nil, url.password == nil else {
            throw CurioSecurityError.unsafeURL("Embedded URL credentials are forbidden.")
        }
        guard let host = url.host?.lowercased(), !host.isEmpty else {
            throw CurioSecurityError.unsafeURL("Missing hostname.")
        }

        var cleanHost = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        while cleanHost.hasSuffix(".") {
            cleanHost.removeLast()
        }
        guard !cleanHost.isEmpty else {
            throw CurioSecurityError.unsafeURL("Missing hostname.")
        }
        if cleanHost == "localhost"
            || cleanHost.hasSuffix(".localhost")
            || cleanHost.hasSuffix(".local")
            || cleanHost.hasSuffix(".internal")
            || cleanHost.hasSuffix(".arpa") {
            throw CurioSecurityError.blockedPrivateAddress(cleanHost)
        }
        if cleanHost == "invalid" || cleanHost.hasSuffix(".invalid") {
            throw CurioSecurityError.unsafeURL("Reserved invalid domain: \(cleanHost)")
        }
        return cleanHost
    }

    public static func validateOutgoingHTTPSURL(_ url: URL, resolveDNS: Bool = true) throws {
        let cleanHost = try normalizedCleanHostname(from: url)

        if isIPv4Literal(cleanHost) {
            if isBlockedIPv4(cleanHost) {
                throw CurioSecurityError.blockedPrivateAddress(cleanHost)
            }
            return
        }

        if cleanHost.contains(":") {
            if isBlockedIPv6(cleanHost) {
                throw CurioSecurityError.blockedPrivateAddress(cleanHost)
            }
            return
        }

        if resolveDNS {
            try verifyResolvedAddressesArePublic(hostname: cleanHost)
        }
    }

    fileprivate static func validateOutgoingHTTPSURLAsync(_ url: URL, timeoutSeconds: TimeInterval) async throws {
        let cleanHost = try normalizedCleanHostname(from: url)

        if isIPv4Literal(cleanHost) {
            if isBlockedIPv4(cleanHost) {
                throw CurioSecurityError.blockedPrivateAddress(cleanHost)
            }
            return
        }

        if cleanHost.contains(":") {
            if isBlockedIPv6(cleanHost) {
                throw CurioSecurityError.blockedPrivateAddress(cleanHost)
            }
            return
        }

        try await verifyResolvedAddressesArePublicAsync(
            hostname: cleanHost,
            timeoutSeconds: max(0.5, min(timeoutSeconds, 5.0))
        )
    }

    public static func isIPv4Literal(_ host: String) -> Bool {
        var addr = in_addr()
        return host.withCString { inet_pton(AF_INET, $0, &addr) == 1 }
    }

    public static func isBlockedIPv4(_ ipString: String) -> Bool {
        var addr = in_addr()
        guard ipString.withCString({ inet_pton(AF_INET, $0, &addr) }) == 1 else {
            return true
        }
        let ip = UInt32(bigEndian: addr.s_addr)
        let a = (ip >> 24) & 0xFF
        let b = (ip >> 16) & 0xFF
        let c = (ip >> 8) & 0xFF

        if a == 0 { return true }                             // 0.0.0.0/8 Unspecified / This network
        if a == 10 { return true }                            // 10.0.0.0/8 RFC 1918
        if a == 100 && (64...127).contains(b) { return true } // 100.64.0.0/10 RFC 6598 CGNAT
        if a == 127 { return true }                           // 127.0.0.0/8 Loopback
        if a == 169 && b == 254 { return true }               // 169.254.0.0/16 Link-local / Cloud Metadata
        if a == 172 && (16...31).contains(b) { return true }  // 172.16.0.0/12 RFC 1918
        if a == 192 && b == 0 && c == 0 { return true }       // 192.0.0.0/24 RFC 6890 IETF Protocol Assignments
        if a == 192 && b == 0 && c == 2 { return true }       // 192.0.2.0/24 RFC 5737 TEST-NET-1
        if a == 192 && b == 88 && c == 99 { return true }     // 192.88.99.0/24 RFC 7526 6to4 Relay Anycast
        if a == 192 && b == 168 { return true }               // 192.168.0.0/16 RFC 1918
        if a == 198 && (b == 18 || b == 19) { return true }   // 198.18.0.0/15 RFC 2544 Benchmarking / VM Bridge
        if a == 198 && b == 51 && c == 100 { return true }    // 198.51.100.0/24 RFC 5737 TEST-NET-2
        if a == 203 && b == 0 && c == 113 { return true }     // 203.0.113.0/24 RFC 5737 TEST-NET-3
        if a >= 224 { return true }                           // 224.0.0.0/4 Multicast & 240.0.0.0/4 Reserved/Broadcast
        return false
    }

    public static func isBlockedIPv6(_ ipString: String) -> Bool {
        if ipString.contains("%") {
            return true
        }
        var addr = in6_addr()
        guard ipString.withCString({ inet_pton(AF_INET6, $0, &addr) }) == 1 else {
            return true
        }
        let bytes = withUnsafeBytes(of: &addr) { Array($0) }
        guard bytes.count == 16 else { return true }

        // Unspecified ::, Loopback ::1, and RFC 4291 deprecated IPv4-compatible ::a.b.c.d (::/96)
        if bytes[0..<12].allSatisfy({ $0 == 0 }) {
            return true
        }
        // IPv4-mapped ::ffff:a.b.c.d (::ffff:0:0/96)
        let isV4Mapped = bytes[0..<10].allSatisfy({ $0 == 0 }) && bytes[10] == 0xFF && bytes[11] == 0xFF
        if isV4Mapped {
            let v4 = "\(bytes[12]).\(bytes[13]).\(bytes[14]).\(bytes[15])"
            return isBlockedIPv4(v4)
        }
        // IPv4-translated ::ffff:0:a.b.c.d (::ffff:0:0:0/96)
        if bytes[0..<8].allSatisfy({ $0 == 0 }) && bytes[8] == 0xFF && bytes[9] == 0xFF && bytes[10] == 0 && bytes[11] == 0 {
            let v4 = "\(bytes[12]).\(bytes[13]).\(bytes[14]).\(bytes[15])"
            return isBlockedIPv4(v4)
        }
        // RFC 8215 Local-Use NAT64 64:ff9b:1::/48 (entire /48 is private/local-use)
        if bytes[0] == 0x00 && bytes[1] == 0x64 && bytes[2] == 0xFF && bytes[3] == 0x9B && bytes[4] == 0x00 && bytes[5] == 0x01 {
            return true
        }
        // RFC 6052 Well-Known NAT64 64:ff9b::/96
        if bytes[0] == 0x00 && bytes[1] == 0x64 && bytes[2] == 0xFF && bytes[3] == 0x9B {
            if bytes[4..<12].allSatisfy({ $0 == 0 }) {
                let v4 = "\(bytes[12]).\(bytes[13]).\(bytes[14]).\(bytes[15])"
                return isBlockedIPv4(v4)
            }
            return true
        }
        // Discard-Only 100::/64 (RFC 6666)
        if bytes[0] == 0x01 && bytes[1] == 0x00 && bytes[2..<8].allSatisfy({ $0 == 0 }) {
            return true
        }
        // Documentation 2001:db8::/32 (RFC 3849)
        if bytes[0] == 0x20 && bytes[1] == 0x01 && bytes[2] == 0x0D && bytes[3] == 0xB8 {
            return true
        }
        // Teredo 2001:0000::/32 (client IPv4 XORed with 0xFF in bytes[12..15])
        if bytes[0] == 0x20 && bytes[1] == 0x01 && bytes[2] == 0x00 && bytes[3] == 0x00 {
            let v4 = "\(bytes[12] ^ 0xFF).\(bytes[13] ^ 0xFF).\(bytes[14] ^ 0xFF).\(bytes[15] ^ 0xFF)"
            return isBlockedIPv4(v4)
        }
        // 6to4 2002::/16 embedding IPv4 in bytes[2..5]
        if bytes[0] == 0x20 && bytes[1] == 0x02 {
            let v4 = "\(bytes[2]).\(bytes[3]).\(bytes[4]).\(bytes[5])"
            return isBlockedIPv4(v4)
        }
        // Unique local fc00::/7
        if (bytes[0] & 0xFE) == 0xFC { return true }
        // Link-local fe80::/10 & deprecated site-local fec0::/10
        if bytes[0] == 0xFE && ((bytes[1] & 0xC0) == 0x80 || (bytes[1] & 0xC0) == 0xC0) { return true }
        // Multicast ff00::/8
        if bytes[0] == 0xFF { return true }
        return false
    }

    private static func performBlockingDNSVerification(hostname: String) throws {
        if let customResolver = currentCustomDNSResolverForTesting() {
            let resolvedIPs = try customResolver(hostname)
            guard !resolvedIPs.isEmpty else {
                throw CurioSecurityError.unsafeURL("No public addresses resolved for \(hostname)")
            }
            for rawIP in resolvedIPs {
                let cleanIP = rawIP.trimmingCharacters(in: CharacterSet(charactersIn: "[] \t\r\n"))
                if isIPv4Literal(cleanIP) {
                    if isBlockedIPv4(cleanIP) {
                        throw CurioSecurityError.blockedPrivateAddress("\(hostname) -> \(cleanIP)")
                    }
                } else if cleanIP.contains(":") {
                    if isBlockedIPv6(cleanIP) {
                        throw CurioSecurityError.blockedPrivateAddress("\(hostname) -> \(cleanIP)")
                    }
                } else {
                    throw CurioSecurityError.unsafeURL("Invalid resolved address for \(hostname): \(cleanIP)")
                }
            }
            return
        }

        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        hints.ai_family = AF_UNSPEC
        var res: UnsafeMutablePointer<addrinfo>?
        let status = hostname.withCString { getaddrinfo($0, nil, &hints, &res) }
        guard status == 0, let head = res else {
            throw CurioSecurityError.unsafeURL("Unable to resolve hostname: \(hostname)")
        }
        defer { freeaddrinfo(head) }

        var sawAddress = false
        var ptr: UnsafeMutablePointer<addrinfo>? = head
        while let info = ptr {
            if info.pointee.ai_family == AF_INET,
               let sockIn = info.pointee.ai_addr?.withMemoryRebound(to: sockaddr_in.self, capacity: 1, { $0.pointee }) {
                var addr = sockIn.sin_addr
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                inet_ntop(AF_INET, &addr, &buffer, socklen_t(INET_ADDRSTRLEN))
                let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                let str = String(decoding: bytes, as: UTF8.self)
                sawAddress = true
                if isBlockedIPv4(str) {
                    throw CurioSecurityError.blockedPrivateAddress("\(hostname) -> \(str)")
                }
            } else if info.pointee.ai_family == AF_INET6,
                      let sockIn6 = info.pointee.ai_addr?.withMemoryRebound(to: sockaddr_in6.self, capacity: 1, { $0.pointee }) {
                var addr = sockIn6.sin6_addr
                var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
                inet_ntop(AF_INET6, &addr, &buffer, socklen_t(INET6_ADDRSTRLEN))
                let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                let str = String(decoding: bytes, as: UTF8.self)
                sawAddress = true
                if isBlockedIPv6(str) {
                    throw CurioSecurityError.blockedPrivateAddress("\(hostname) -> \(str)")
                }
            }
            ptr = info.pointee.ai_next
        }

        guard sawAddress else {
            throw CurioSecurityError.unsafeURL("No public addresses resolved for \(hostname)")
        }
    }

    private static func verifyResolvedAddressesArePublic(
        hostname: String,
        timeoutSeconds: TimeInterval = 4.0
    ) throws {
        let sem = DispatchSemaphore(value: 0)
        let box = SyncDNSOutcomeBox()
        dnsResolutionQueue.async {
            do {
                try performBlockingDNSVerification(hostname: hostname)
                box.store(.success(()))
            } catch {
                box.store(.failure(error))
            }
            sem.signal()
        }
        let waitOutcome = sem.wait(timeout: .now() + max(0.5, timeoutSeconds))
        if waitOutcome == .timedOut {
            throw CurioSecurityError.unsafeURL("DNS resolution timed out for \(hostname)")
        }
        if let res = box.take() {
            try res.get()
        }
    }

    private static func verifyResolvedAddressesArePublicAsync(
        hostname: String,
        timeoutSeconds: TimeInterval
    ) async throws {
        try Task.checkCancellation()
        final class GateHolder: @unchecked Sendable {
            private let lock = NSLock()
            private var gate: AsyncDNSContinuationGate?
            private var preCancelled = false

            func install(_ newGate: AsyncDNSContinuationGate) {
                lock.lock()
                let cancelled = preCancelled
                if !cancelled {
                    gate = newGate
                }
                lock.unlock()
                if cancelled {
                    newGate.resume(with: .failure(CancellationError()))
                }
            }

            func cancel() {
                lock.lock()
                preCancelled = true
                let current = gate
                gate = nil
                lock.unlock()
                current?.resume(with: .failure(CancellationError()))
            }
        }

        let holder = GateHolder()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                let gate = AsyncDNSContinuationGate(cont)
                holder.install(gate)

                dnsResolutionQueue.async {
                    do {
                        try performBlockingDNSVerification(hostname: hostname)
                        gate.resume(with: .success(()))
                    } catch {
                        gate.resume(with: .failure(error))
                    }
                }

                dnsResolutionQueue.asyncAfter(deadline: .now() + max(0.5, timeoutSeconds)) {
                    gate.resume(with: .failure(CurioSecurityError.unsafeURL("DNS resolution timed out for \(hostname)")))
                }
            }
        } onCancel: {
            holder.cancel()
        }
    }

    public static func secureFetch(
        request: URLRequest,
        policy: CurioPrivacyPolicy = .shared,
        timeoutInterval: TimeInterval? = nil,
        maxBytes: Int = NetworkBoundaryGuard.maxPayloadBytes,
        truncateAtMaxBytes: Bool = false
    ) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        guard let url = request.url else {
            throw CurioSecurityError.unsafeURL("Missing request URL.")
        }
        let host = url.host?.lowercased() ?? "unknown"
        let method = request.httpMethod ?? "GET"
        let effectiveMaxBytes = max(1024, min(maxBytes, maxPayloadBytes))

        // Hard air-gap check BEFORE any DNS lookup (`getaddrinfo`) or socket creation!
        if policy.isOfflineModeEnabled {
            policy.recordOutboundAttempt(
                host: host,
                method: method,
                outcome: "Blocked (Offline Mode)",
                wasBlocked: true
            )
            throw CurioSecurityError.offlineModeActive
        }

        let resolvedTimeout: TimeInterval = {
            if let timeoutInterval, timeoutInterval > 0 {
                return timeoutInterval
            }
            if request.timeoutInterval > 0 && request.timeoutInterval < 60 {
                return request.timeoutInterval
            }
            return 12
        }()

        do {
            try await validateOutgoingHTTPSURLAsync(url, timeoutSeconds: resolvedTimeout)
        } catch let cancelErr as CancellationError {
            throw cancelErr
        } catch {
            policy.recordOutboundAttempt(
                host: host,
                method: method,
                outcome: "Blocked (\(error.localizedDescription))",
                wasBlocked: true
            )
            throw error
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = resolvedTimeout
        config.timeoutIntervalForResource = max(resolvedTimeout + 3, resolvedTimeout * 1.4)
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil

        let delegate = RedirectValidatingDelegate(policy: policy)
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        do {
            let (data, http) = try await session.bytes(
                for: request,
                streamingWith: delegate,
                maxPayloadBytes: effectiveMaxBytes,
                truncateAtMaxBytes: truncateAtMaxBytes,
                fallbackHost: host,
                fallbackMethod: method
            )
            if let blocked = delegate.blockedError {
                throw blocked
            }
            if (!truncateAtMaxBytes && http.expectedContentLength > Int64(effectiveMaxBytes)) || data.count > effectiveMaxBytes {
                let limitLabel = effectiveMaxBytes >= 1024 * 1024
                    ? "\(effectiveMaxBytes / (1024 * 1024))MB"
                    : "\(max(1, effectiveMaxBytes / 1024))KB"
                policy.recordOutboundAttempt(
                    host: host,
                    method: method,
                    outcome: "Blocked (Payload > \(limitLabel))",
                    wasBlocked: true
                )
                throw CurioSecurityError.responseTooLarge(effectiveMaxBytes)
            }

            let kb = max(1, data.count / 1024)
            policy.recordOutboundAttempt(
                host: host,
                method: method,
                outcome: "HTTP \(http.statusCode) (\(kb) KB)",
                wasBlocked: false
            )
            return (data, http)
        } catch {
            if let blocked = delegate.blockedError {
                if !delegate.didRecordBlockedAttempt {
                    policy.recordOutboundAttempt(
                        host: host,
                        method: method,
                        outcome: "Blocked (\(blocked.localizedDescription))",
                        wasBlocked: true
                    )
                }
                throw blocked
            }
            throw error
        }
    }
}

final class RedirectValidatingDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let policy: CurioPrivacyPolicy
    private let lock = NSLock()
    private var _blockedError: CurioSecurityError?
    private var _didRecordBlockedAttempt = false
    private var redirectCountByTaskID: [Int: Int] = [:]
    private var streamingActive = false
    private var streamingCompleted = false
    private var streamingPreCancelled = false
    private var streamingMaxBytes = NetworkBoundaryGuard.maxPayloadBytes
    private var streamingTruncateAtMaxBytes = false
    private var streamingTruncatedReached = false
    private var streamingFallbackHost = "unknown"
    private var streamingFallbackMethod = "GET"
    private var streamingResponse: HTTPURLResponse?
    private var streamingBuffer = Data()
    private var streamingContinuation: CheckedContinuation<(Data, HTTPURLResponse), Error>?
    private weak var streamingDataTask: URLSessionDataTask?

    private static let sensitiveHeaderNames: [String] = [
        "Authorization",
        "X-Subscription-Token",
        "Cookie",
        "X-API-Key",
        "Proxy-Authorization"
    ]

    private static let sensitiveQueryParamNames: Set<String> = [
        "api_key",
        "apikey",
        "key",
        "token",
        "access_token",
        "auth_token",
        "refresh_token",
        "secret",
        "client_secret",
        "client_id",
        "password",
        "passwd",
        "bearer",
        "sig",
        "signature",
        "c"
    ]

    var blockedError: CurioSecurityError? {
        lock.lock()
        defer { lock.unlock() }
        return _blockedError
    }

    var didRecordBlockedAttempt: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _didRecordBlockedAttempt
    }

    init(policy: CurioPrivacyPolicy = .shared) {
        self.policy = policy
    }

    private final class RedirectCompletionBox: @unchecked Sendable {
        private let lock = NSLock()
        private var handler: ((URLRequest?) -> Void)?

        init(_ handler: @escaping (URLRequest?) -> Void) {
            self.handler = handler
        }

        func complete(_ request: URLRequest?) {
            lock.lock()
            let cb = handler
            handler = nil
            lock.unlock()
            cb?(request)
        }
    }

    private func recordBlockedRedirectOrPeer(
        error: CurioSecurityError,
        host: String,
        method: String,
        outcome: String,
        task: URLSessionTask
    ) {
        var shouldLog = false
        lock.lock()
        if _blockedError == nil {
            _blockedError = error
            _didRecordBlockedAttempt = true
            shouldLog = true
        }
        lock.unlock()
        if shouldLog {
            policy.recordOutboundAttempt(
                host: host,
                method: method,
                outcome: outcome,
                wasBlocked: true
            )
        }
        task.cancel()
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        let method = request.httpMethod ?? "GET"
        let targetHost = request.url?.host?.lowercased() ?? response.url?.host?.lowercased() ?? "redirect"

        if policy.isOfflineModeEnabled {
            recordBlockedRedirectOrPeer(
                error: .offlineModeActive,
                host: targetHost,
                method: method,
                outcome: "Blocked Redirect (Offline Mode)",
                task: task
            )
            completionHandler(nil)
            return
        }

        guard let newURL = request.url else {
            recordBlockedRedirectOrPeer(
                error: .unsafeURL("Missing redirect URL."),
                host: targetHost,
                method: method,
                outcome: "Blocked Redirect (Missing URL)",
                task: task
            )
            completionHandler(nil)
            return
        }

        let origHost = response.url?.host?.lowercased()
        let nextHost = newURL.host?.lowercased()
        let hopCount: Int = {
            lock.lock()
            defer { lock.unlock() }
            let next = (redirectCountByTaskID[task.taskIdentifier] ?? 0) + 1
            redirectCountByTaskID[task.taskIdentifier] = next
            return next
        }()
        if hopCount > NetworkBoundaryGuard.maxRedirectHops {
            recordBlockedRedirectOrPeer(
                error: .unsafeURL("Exceeded maximum HTTP redirect hops (\(NetworkBoundaryGuard.maxRedirectHops))."),
                host: nextHost ?? targetHost,
                method: method,
                outcome: "Blocked Redirect (Max Hops Exceeded)",
                task: task
            )
            completionHandler(nil)
            return
        }

        let dnsTimeout = min(8.0, max(2.0, session.configuration.timeoutIntervalForRequest))
        let origScheme = response.url?.scheme?.lowercased() ?? "https"
        let nextScheme = newURL.scheme?.lowercased() ?? "https"
        let origPort = response.url?.port ?? (origScheme == "http" ? 80 : 443)
        let nextPort = newURL.port ?? (nextScheme == "http" ? 80 : 443)
        let isSameOrigin = (origScheme == nextScheme) && (origHost == nextHost) && (origPort == nextPort)

        // SEC-10: Always re-resolve DNS asynchronously on EVERY redirect (including same-host 307 redirects)
        // so short-TTL DNS rebinding to loopback / RFC1918 / link-local is blocked before opening the redirect socket
        // and without blocking URLSession's delegate queue via DispatchSemaphore.
        let completionBox = RedirectCompletionBox(completionHandler)
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else {
                completionBox.complete(nil)
                return
            }
            if self.policy.isOfflineModeEnabled {
                self.recordBlockedRedirectOrPeer(
                    error: .offlineModeActive,
                    host: nextHost ?? targetHost,
                    method: method,
                    outcome: "Blocked Redirect (Offline Mode)",
                    task: task
                )
                completionBox.complete(nil)
                return
            }
            do {
                try await NetworkBoundaryGuard.validateOutgoingHTTPSURLAsync(newURL, timeoutSeconds: dnsTimeout)
            } catch let secErr as CurioSecurityError {
                self.recordBlockedRedirectOrPeer(
                    error: secErr,
                    host: nextHost ?? targetHost,
                    method: method,
                    outcome: "Blocked Redirect (\(secErr.localizedDescription))",
                    task: task
                )
                completionBox.complete(nil)
                return
            } catch {
                let wrapped = CurioSecurityError.unsafeURL(error.localizedDescription)
                self.recordBlockedRedirectOrPeer(
                    error: wrapped,
                    host: nextHost ?? targetHost,
                    method: method,
                    outcome: "Blocked Redirect (\(error.localizedDescription))",
                    task: task
                )
                completionBox.complete(nil)
                return
            }

            var sanitized = request
            if !isSameOrigin {
                for headerName in Self.sensitiveHeaderNames {
                    sanitized.setValue(nil, forHTTPHeaderField: headerName)
                }
                if let allHeaders = sanitized.allHTTPHeaderFields {
                    let lowerSensitive = Set(Self.sensitiveHeaderNames.map { $0.lowercased() })
                    for key in allHeaders.keys where lowerSensitive.contains(key.lowercased()) {
                        sanitized.setValue(nil, forHTTPHeaderField: key)
                    }
                }
                if var comps = URLComponents(url: newURL, resolvingAgainstBaseURL: false),
                   let items = comps.queryItems {
                    let filtered = items.filter { !Self.sensitiveQueryParamNames.contains($0.name.lowercased()) }
                    if filtered.count != items.count {
                        comps.queryItems = filtered.isEmpty ? nil : filtered
                        if let cleanedURL = comps.url {
                            sanitized.url = cleanedURL
                        }
                    }
                }
            }
            completionBox.complete(sanitized)
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didFinishCollecting metrics: URLSessionTaskMetrics
    ) {
        for tx in metrics.transactionMetrics {
            guard let rawRemote = tx.remoteAddress, !rawRemote.isEmpty else { continue }
            let cleanIP = rawRemote.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            if NetworkBoundaryGuard.isIPv4Literal(cleanIP) {
                if NetworkBoundaryGuard.isBlockedIPv4(cleanIP) {
                    recordBlockedRedirectOrPeer(
                        error: .blockedPrivateAddress(cleanIP),
                        host: tx.request.url?.host?.lowercased() ?? cleanIP,
                        method: tx.request.httpMethod ?? "GET",
                        outcome: "Blocked Peer IP (\(cleanIP))",
                        task: task
                    )
                    return
                }
            } else if cleanIP.contains(":") {
                if NetworkBoundaryGuard.isBlockedIPv6(cleanIP) {
                    recordBlockedRedirectOrPeer(
                        error: .blockedPrivateAddress(cleanIP),
                        host: tx.request.url?.host?.lowercased() ?? cleanIP,
                        method: tx.request.httpMethod ?? "GET",
                        outcome: "Blocked Peer IP (\(cleanIP))",
                        task: task
                    )
                    return
                }
            }
        }
    }

    fileprivate func beginChunkStreaming(
        task: URLSessionDataTask,
        maxPayloadBytes: Int,
        truncateAtMaxBytes: Bool,
        fallbackHost: String,
        fallbackMethod: String,
        continuation: CheckedContinuation<(Data, HTTPURLResponse), Error>
    ) {
        lock.lock()
        if streamingPreCancelled {
            lock.unlock()
            task.cancel()
            continuation.resume(with: .failure(CancellationError()))
            return
        }
        streamingActive = true
        streamingCompleted = false
        streamingMaxBytes = maxPayloadBytes
        streamingTruncateAtMaxBytes = truncateAtMaxBytes
        streamingTruncatedReached = false
        streamingFallbackHost = fallbackHost
        streamingFallbackMethod = fallbackMethod
        streamingResponse = nil
        streamingBuffer.removeAll(keepingCapacity: false)
        streamingDataTask = task
        streamingContinuation = continuation
        lock.unlock()
        task.resume()
    }

    fileprivate func cancelStreamingFromTaskCancellation() {
        lock.lock()
        streamingPreCancelled = true
        let taskToCancel = streamingDataTask
        guard streamingActive, !streamingCompleted else {
            lock.unlock()
            taskToCancel?.cancel()
            return
        }
        streamingCompleted = true
        let cont = streamingContinuation
        streamingContinuation = nil
        streamingBuffer.removeAll(keepingCapacity: false)
        lock.unlock()
        taskToCancel?.cancel()
        cont?.resume(with: .failure(CancellationError()))
    }

    private func finishStreamingOnce(with result: Result<(Data, HTTPURLResponse), Error>) {
        lock.lock()
        guard streamingActive, !streamingCompleted else {
            lock.unlock()
            return
        }
        streamingCompleted = true
        let cont = streamingContinuation
        streamingContinuation = nil
        streamingBuffer.removeAll(keepingCapacity: false)
        lock.unlock()
        cont?.resume(with: result)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        lock.lock()
        let isStreaming = streamingActive
        let isCompleted = streamingCompleted
        let maxBytes = streamingMaxBytes
        let truncate = streamingTruncateAtMaxBytes
        let host = dataTask.currentRequest?.url?.host?.lowercased() ?? streamingFallbackHost
        let method = dataTask.currentRequest?.httpMethod ?? streamingFallbackMethod
        let preBlocked = _blockedError
        lock.unlock()

        guard isStreaming else {
            completionHandler(.allow)
            return
        }
        if isCompleted {
            completionHandler(.cancel)
            return
        }
        if let preBlocked {
            completionHandler(.cancel)
            dataTask.cancel()
            finishStreamingOnce(with: .failure(preBlocked))
            return
        }
        guard let http = response as? HTTPURLResponse else {
            let err = CurioSecurityError.unsafeURL("Invalid HTTP response.")
            completionHandler(.cancel)
            dataTask.cancel()
            finishStreamingOnce(with: .failure(err))
            return
        }
        if !truncate && http.expectedContentLength > Int64(maxBytes) {
            let limitLabel = maxBytes >= 1024 * 1024 ? "\(maxBytes / (1024 * 1024))MB" : "\(max(1, maxBytes / 1024))KB"
            let err = CurioSecurityError.responseTooLarge(maxBytes)
            recordBlockedRedirectOrPeer(
                error: err,
                host: host,
                method: method,
                outcome: "Blocked (Content-Length > \(limitLabel))",
                task: dataTask
            )
            completionHandler(.cancel)
            finishStreamingOnce(with: .failure(err))
            return
        }

        lock.lock()
        streamingResponse = http
        if http.expectedContentLength > 0 {
            streamingBuffer.reserveCapacity(min(Int(http.expectedContentLength), maxBytes))
        }
        lock.unlock()
        completionHandler(.allow)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive data: Data
    ) {
        lock.lock()
        guard streamingActive, !streamingCompleted else {
            lock.unlock()
            return
        }
        if let preBlocked = _blockedError {
            lock.unlock()
            dataTask.cancel()
            finishStreamingOnce(with: .failure(preBlocked))
            return
        }
        let maxBytes = streamingMaxBytes
        let truncate = streamingTruncateAtMaxBytes
        let host = dataTask.currentRequest?.url?.host?.lowercased() ?? streamingFallbackHost
        let method = dataTask.currentRequest?.httpMethod ?? streamingFallbackMethod
        if streamingBuffer.count + data.count > maxBytes {
            if truncate, streamingResponse != nil {
                if !streamingTruncatedReached {
                    let remaining = max(0, maxBytes - streamingBuffer.count)
                    if remaining > 0 {
                        streamingBuffer.append(data.prefix(remaining))
                    }
                    streamingTruncatedReached = true
                }
                lock.unlock()
                // SEC-10: Cancel `dataTask` and allow `didFinishCollecting metrics` + `didCompleteWithError`
                // to verify connected socket `tx.remoteAddress` BEFORE resuming the caller with truncated bytes!
                dataTask.cancel()
                return
            }
            lock.unlock()
            let limitLabel = maxBytes >= 1024 * 1024 ? "\(maxBytes / (1024 * 1024))MB" : "\(max(1, maxBytes / 1024))KB"
            let err = CurioSecurityError.responseTooLarge(maxBytes)
            recordBlockedRedirectOrPeer(
                error: err,
                host: host,
                method: method,
                outcome: "Blocked (Payload > \(limitLabel))",
                task: dataTask
            )
            finishStreamingOnce(with: .failure(err))
            return
        }
        streamingBuffer.append(data)
        lock.unlock()
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        lock.lock()
        guard streamingActive, !streamingCompleted else {
            lock.unlock()
            return
        }
        streamingCompleted = true
        let cont = streamingContinuation
        streamingContinuation = nil
        let blocked = _blockedError
        let resp = streamingResponse
        let maxBytes = streamingMaxBytes
        let truncate = streamingTruncateAtMaxBytes
        let didTruncate = streamingTruncatedReached
        let payload = streamingBuffer
        streamingBuffer = Data()
        lock.unlock()

        if let blocked {
            cont?.resume(with: .failure(blocked))
            return
        }
        if let error {
            let nsErr = error as NSError
            let isExpectedTruncateCancel = didTruncate
                && nsErr.domain == NSURLErrorDomain
                && nsErr.code == NSURLErrorCancelled
            if !isExpectedTruncateCancel {
                cont?.resume(with: .failure(error))
                return
            }
        }
        guard let resp else {
            cont?.resume(with: .failure(CurioSecurityError.unsafeURL("Invalid HTTP response.")))
            return
        }
        if (!truncate && resp.expectedContentLength > Int64(maxBytes)) || payload.count > maxBytes {
            cont?.resume(with: .failure(CurioSecurityError.responseTooLarge(maxBytes)))
            return
        }
        cont?.resume(with: .success((payload, resp)))
    }
}

private extension URLSession {
    func bytes(
        for request: URLRequest,
        streamingWith delegate: RedirectValidatingDelegate,
        maxPayloadBytes: Int,
        truncateAtMaxBytes: Bool,
        fallbackHost: String,
        fallbackMethod: String
    ) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = self.dataTask(with: request)
                delegate.beginChunkStreaming(
                    task: task,
                    maxPayloadBytes: maxPayloadBytes,
                    truncateAtMaxBytes: truncateAtMaxBytes,
                    fallbackHost: fallbackHost,
                    fallbackMethod: fallbackMethod,
                    continuation: continuation
                )
            }
        } onCancel: {
            delegate.cancelStreamingFromTaskCancellation()
        }
    }
}
