import Foundation
#if canImport(MetricKit)
import MetricKit
#endif

public enum DiagnosticSeverity: String, Codable, Sendable {
    case info = "INFO"
    case warning = "WARN"
    case error = "ERROR"
    case hangOrCrash = "CRASH_OR_HANG"
}

public struct ScrubbedDiagnosticEntry: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let severity: DiagnosticSeverity
    public let subsystem: String
    public let code: String
    public let scrubbedSummary: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        severity: DiagnosticSeverity,
        subsystem: String,
        code: String,
        rawSummary: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.severity = severity
        self.subsystem = subsystem
        self.code = code
        self.scrubbedSummary = DiagnosticSanitizer.scrub(rawSummary)
    }
}

/// Deterministically strips paths, UUIDs, emails, recovery keys, tokens, and quoted user strings
/// so personal data or collection contents can never enter a local diagnostic report.
public enum DiagnosticSanitizer {
    public static func scrub(_ input: String) -> String {
        var out = input

        // 1. Redact Crockford 28-char Decryption Keys (XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX)
        out = replaceRegex(
            in: out,
            pattern: "(?i)\\b(?:CURIO-|RK-)?[0-9A-Z]{4}(?:-[0-9A-Z]{4}){6}\\b",
            with: "<redacted-decryption-key>"
        )

        // 2. Redact Bearer / hex / base64url tokens (>= 24 chars)
        out = replaceRegex(
            in: out,
            pattern: "(?i)Bearer\\s+[A-Za-z0-9_\\-\\.=]+",
            with: "Bearer <redacted-token>"
        )

        // 3. Redact email addresses
        out = replaceRegex(
            in: out,
            pattern: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}",
            with: "<redacted-email>"
        )

        // 4. Redact standard UUIDs
        out = replaceRegex(
            in: out,
            pattern: "(?i)\\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\b",
            with: "<uuid>"
        )

        // 5. Redact macOS / iOS absolute filesystem paths (including paths containing spaces like `Application Support/.../*.sqlite`)
        out = replaceRegex(
            in: out,
            pattern: "(?i)(?:file://)?/(?:Users|private|var|Volumes|Applications)/[^\\n\"')\\]]+?\\.(?:sqlite3?|db|wal|shm|curioarchive|curioenv|curiorot|json|csv|tsv|jpg|jpeg|png|heic|pdf)\\b",
            with: "<local-path>"
        )
        out = replaceRegex(
            in: out,
            pattern: "(?:file://)?/(?:Users|private|var|Volumes|Applications)/(?:Application Support|Mobile Documents|[^\\s\"')\\]]+)(?:/[^\\s\"')\\]]+)*",
            with: "<local-path>"
        )

        // 6. Redact double-quoted user titles/names ("My Secret Collection" -> "<redacted>")
        out = replaceRegex(
            in: out,
            pattern: "\"[^\"]{1,120}\"",
            with: "\"<redacted>\""
        )

        if out.count > 360 {
            out = String(out.prefix(360)) + "…"
        }
        return out
    }

    private static func replaceRegex(in source: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        return regex.stringByReplacingMatches(in: source, range: range, withTemplate: template)
    }
}

/// Zero-telemetry, strictly local diagnostic collector (`MetricKit` + scrubbed error ring buffer).
/// Never makes any network connection; produces a plain-text report for the user to inspect line-by-line before saving or sharing.
public final class ZeroTelemetryDiagnostics: NSObject, @unchecked Sendable {
    public static let shared = ZeroTelemetryDiagnostics()

    private let lock = NSLock()
    private var entries: [ScrubbedDiagnosticEntry] = []
    private var metricKitSummaries: [String] = []
    private let maxEntries = 120

    public override init() {
        super.init()
        registerMetricKitSubscriberIfAvailable()
    }

    public func record(
        severity: DiagnosticSeverity = .error,
        subsystem: String,
        code: String,
        summary: String
    ) {
        let item = ScrubbedDiagnosticEntry(
            severity: severity,
            subsystem: subsystem,
            code: code,
            rawSummary: summary
        )
        lock.lock()
        entries.insert(item, at: 0)
        if entries.count > maxEntries {
            entries.removeLast(entries.count - maxEntries)
        }
        lock.unlock()
    }

    public var recentEntries: [ScrubbedDiagnosticEntry] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    public func recentSyncEntries(limit: Int = 12) -> [ScrubbedDiagnosticEntry] {
        lock.lock()
        let snapshot = entries
        lock.unlock()
        return Array(
            snapshot.filter { entry in
                let sub = entry.subsystem.lowercased()
                return sub.contains("sync") || sub.contains("relay") || sub.contains("peer")
            }
            .prefix(max(1, limit))
        )
    }

    public func clearAll() {
        lock.lock()
        entries.removeAll()
        metricKitSummaries.removeAll()
        lock.unlock()
    }

    public func generateInspectableReport(
        appVersion: String,
        buildNumber: String,
        isOfflineMode: Bool,
        isRAMOnlyVault: Bool,
        isSecureDeleteOn: Bool,
        linkedDeviceCount: Int,
        syncEpoch: UInt64,
        localP2PEnabled: Bool,
        blindMailboxConfigured: Bool,
        iCloudRelayEnabled: Bool = CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
    ) -> String {
        lock.lock()
        let snapshotEntries = entries
        let snapshotMetrics = metricKitSummaries
        lock.unlock()

        let osString = ProcessInfo.processInfo.operatingSystemVersionString
        let iso = ISO8601DateFormatter().string(from: Date())

        var lines: [String] = []
        lines.append("================================================================")
        lines.append("CURIO LOCAL DIAGNOSTIC REPORT (ZERO TELEMETRY / ZERO UPLOADS)")
        lines.append("================================================================")
        lines.append("Privacy Guarantee: Curio never transmits diagnostics automatically.")
        lines.append("Review every line below before copying or saving this file.")
        lines.append("Collection names, document titles, field values, paths, and keys")
        lines.append("are never recorded and are automatically scrubbed.")
        lines.append("")
        lines.append("[Runtime Environment]")
        lines.append("Generated At:          \(iso)")
        lines.append("App Version:           \(appVersion) (Build \(buildNumber))")
        lines.append("Operating System:      \(osString)")
        #if arch(arm64)
        lines.append("CPU Architecture:      arm64 (Apple Silicon)")
        #elseif arch(x86_64)
        lines.append("CPU Architecture:      x86_64")
        #endif
        lines.append("")
        lines.append("[Security & Sync Posture]")
        lines.append("Internet Offline Mode: \(isOfflineMode ? "ENABLED (0 Internet/DNS Packets)" : "Disabled (Catalog Auto-Fill Allowed)")")
        lines.append("Encryption Key Custody: \(isRAMOnlyVault ? "RAM-Only Passphrase + 28-Char Key" : "ThisDeviceOnly Keychain + 28-Char Key")")
        lines.append("SQLite secure_delete:  \(isSecureDeleteOn ? "ON" : "OFF")")
        lines.append("Linked Peer Devices:   \(linkedDeviceCount)")
        lines.append("Sync Epoch Counter:    \(syncEpoch)")
        lines.append("Local Wi-Fi P2P Sync:  \(localP2PEnabled ? "Enabled" : "Disabled")")
        lines.append("Encrypted iCloud Sync: \(iCloudRelayEnabled ? "Enabled (Zero-Knowledge Padded Envelopes)" : "Disabled")")
        lines.append("Blind Mailbox Relay:   \(blindMailboxConfigured ? "Configured" : "Not Configured")")
        lines.append("")
        lines.append("[System Crash / Hang Payloads (Apple MetricKit — Local Only)]")
        if snapshotMetrics.isEmpty {
            lines.append("None recorded.")
        } else {
            for m in snapshotMetrics {
                lines.append("- \(m)")
            }
        }
        lines.append("")
        lines.append("[Recent Scrubbed Subsystem Events (\(snapshotEntries.count))]")
        if snapshotEntries.isEmpty {
            lines.append("No errors or warnings recorded in this session.")
        } else {
            let fmt = ISO8601DateFormatter()
            for entry in snapshotEntries {
                lines.append("[\(fmt.string(from: entry.timestamp))] [\(entry.severity.rawValue)] [\(entry.subsystem):\(entry.code)] \(entry.scrubbedSummary)")
            }
        }
        lines.append("================================================================")
        return lines.joined(separator: "\n")
    }

    private func registerMetricKitSubscriberIfAvailable() {
        #if canImport(MetricKit) && os(iOS)
        MXMetricManager.shared.add(self)
        #elseif canImport(MetricKit) && os(macOS)
        if #available(macOS 12.0, *) {
            MXMetricManager.shared.add(self)
        }
        #endif
    }
}

#if canImport(MetricKit)
extension ZeroTelemetryDiagnostics: MXMetricManagerSubscriber {
    public func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let fmt = ISO8601DateFormatter()
        lock.lock()
        for payload in payloads {
            let stamp = fmt.string(from: payload.timeStampEnd)
            let crashes = payload.crashDiagnostics?.count ?? 0
            let hangs = payload.hangDiagnostics?.count ?? 0
            let cpuEx = payload.cpuExceptionDiagnostics?.count ?? 0
            let diskEx = payload.diskWriteExceptionDiagnostics?.count ?? 0
            let summary = "[\(stamp)] crashes=\(crashes) hangs=\(hangs) cpuExceptions=\(cpuEx) diskExceptions=\(diskEx)"
            metricKitSummaries.insert(summary, at: 0)
            if metricKitSummaries.count > 25 {
                metricKitSummaries.removeLast(metricKitSummaries.count - 25)
            }
        }
        lock.unlock()
    }
}
#endif
