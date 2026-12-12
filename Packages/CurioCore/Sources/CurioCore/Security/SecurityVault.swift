import CommonCrypto
import CryptoKit
import CoreGraphics
import Foundation
import ImageIO
import LocalAuthentication
import Security
import UniformTypeIdentifiers

public enum CurioSecurityError: LocalizedError, Sendable, Equatable {
    case invalidKeyData
    case encryptionFailed
    case decryptionFailed
    case authenticationCancelled
    case offlineModeActive
    case providerDisabled(String)
    case vaultLocked
    case invalidRecoveryKey
    case invalidBackupArchive
    case externalAccessDisabled(String)
    case unsafeURL(String)
    case blockedPrivateAddress(String)
    case responseTooLarge(Int)
    case invalidImagePayload
    case imageDimensionsExceeded(Int, Int)
    case pathOutsideAllowlistedVault(String)
    case missingVaultOwnershipMarker

    public var errorDescription: String? {
        switch self {
        case .invalidKeyData:
            return "Invalid cryptographic key material."
        case .encryptionFailed:
            return "Unable to encrypt sensitive data."
        case .decryptionFailed:
            return "Unable to decrypt data (key or authentication tag mismatch)."
        case .authenticationCancelled:
            return "Authentication was cancelled or failed."
        case .offlineModeActive:
            return "Offline Mode is enabled. All outbound network connections are blocked."
        case .providerDisabled(let provider):
            return "\(provider) is disabled in Privacy & Security settings."
        case .vaultLocked:
            return "Vault decryption key is locked. Authenticate to unlock protected records."
        case .invalidRecoveryKey:
            return "Enter a valid 28-character Curio Decryption Key."
        case .invalidBackupArchive:
            return "Unable to decrypt backup archive. Verify your passphrase or Decryption Key."
        case .externalAccessDisabled(let surface):
            return "\(surface) access is currently disabled in Curio Privacy & Security."
        case .unsafeURL(let reason):
            return "Blocked unsafe URL: \(reason)"
        case .blockedPrivateAddress(let host):
            return "Blocked non-public network destination: \(host)"
        case .responseTooLarge(let limit):
            return "Remote payload exceeded \(limit / (1024 * 1024)) MB safety limit."
        case .invalidImagePayload:
            return "File is not a valid decodable image."
        case .imageDimensionsExceeded(let w, let h):
            return "Image dimensions (\(w)×\(h)) exceed decompression safety bounds."
        case .pathOutsideAllowlistedVault(let path):
            return "Refused operation outside allowlisted media vault: \(path)"
        case .missingVaultOwnershipMarker:
            return "Media vault ownership marker is missing; refusing destructive path action."
        }
    }
}

// MARK: - Zero-Trust Privacy Policy & Ephemeral Outbound Request Log

public enum CatalogProviderID: String, CaseIterable, Sendable, Identifiable {
    case openLibrary = "openlibrary"
    case imdb = "imdb"
    case appleITunes = "itunes"
    case musicBrainz = "musicbrainz"
    case wikipedia = "wikipedia"
    case tmdb = "tmdb"
    case brandfetch = "brandfetch"
    case braveSearch = "brave_search"
    case discogs = "discogs"
    case googleBooks = "googlebooks"
    case customREST = "custom_rest"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .openLibrary: return "OpenLibrary"
        case .imdb: return "IMDb"
        case .appleITunes: return "Apple Music, Books & App Store"
        case .musicBrainz: return "MusicBrainz & Cover Art Archive"
        case .wikipedia: return "Wikipedia & Wikimedia"
        case .tmdb: return "TMDB (Film & TV)"
        case .brandfetch: return "Brandfetch & Logo.dev"
        case .braveSearch: return "Web Image Search"
        case .discogs: return "Discogs"
        case .googleBooks: return "Google Books"
        case .customREST: return "Custom HTTPS"
        }
    }
}

public struct OutboundRequestLogEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let host: String
    public let method: String
    public let outcome: String
    public let wasBlocked: Bool

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        host: String,
        method: String = "GET",
        outcome: String,
        wasBlocked: Bool
    ) {
        self.id = id
        self.timestamp = timestamp
        self.host = host
        self.method = method
        self.outcome = outcome
        self.wasBlocked = wasBlocked
    }
}

/// RAM-only audit entry recording local Apple Shortcuts & Siri invocations without disk persistence.
public struct ShortcutsActivityLogEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let actionName: String
    public let targetLabel: String
    public let status: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        actionName: String,
        targetLabel: String,
        status: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.actionName = actionName
        self.targetLabel = targetLabel
        self.status = status
    }
}

/// Centralized privacy & network lockdown configuration.
/// Ships with **Offline Mode ON by default** (`isOfflineModeEnabled = true`) and **EXIF/GPS stripping ON by default**.
public final class CurioPrivacyPolicy: @unchecked Sendable {
    public static let shared = CurioPrivacyPolicy()

    private let lock = NSLock()
    private let defaults: UserDefaults
    private var requestLog: [OutboundRequestLogEntry] = []
    private var shortcutsLog: [ShortcutsActivityLogEntry] = []
    private let maxLogEntries = 100

    private enum Keys {
        static let offlineMode = "curio.privacy.offlineModeEnabled"
        static let autoFillPromptSeen = "curio.privacy.hasSeenAutoFillPrompt"
        static let stripImageMetadata = "curio.privacy.stripImageMetadataOnImport"
        static let allowShortcuts = "curio.privacy.allowAppleShortcutsAccess"
        static let blindShortcutAliases = "curio.privacy.useBlindShortcutAliases"
        static let allowURLScheme = "curio.privacy.allowExternalURLScheme"
        static let excludeBackups = "curio.privacy.excludeFromSystemBackups"
        static let blockScreenCapture = "curio.privacy.blockScreenCapture"
        static let blurWhenInactive = "curio.privacy.blurWhenInactive"
        static let autoLockSeconds = "curio.privacy.autoLockTimeoutSeconds"
        static let disabledProviders = "curio.privacy.disabledCatalogProviders"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// **Offline Mode is ON by default** so Curio emits zero network or DNS packets out of the box.
    public var isOfflineModeEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.offlineMode) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.offlineMode)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.offlineMode)
            lock.unlock()
        }
    }

    public var hasSeenAutoFillConsentPrompt: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.bool(forKey: Keys.autoFillPromptSeen)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.autoFillPromptSeen)
            lock.unlock()
        }
    }

    /// Strips GPS coordinates, camera serials, and EXIF/TIFF timestamps on photo import (`true` by default).
    public var stripImageMetadataOnImport: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.stripImageMetadata) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.stripImageMetadata)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.stripImageMetadata)
            lock.unlock()
        }
    }

    public var allowAppleShortcutsAccess: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.allowShortcuts) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.allowShortcuts)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.allowShortcuts)
            lock.unlock()
        }
    }

    /// Uses opaque `CUR-XXXX` / `DOC-XXXXXX` aliases in Shortcuts pickers & parameters (`true` by default)
    /// so Apple's iCloud Shortcuts sync never learns real collection or document names.
    public var useBlindShortcutAliases: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.blindShortcutAliases) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.blindShortcutAliases)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.blindShortcutAliases)
            lock.unlock()
        }
    }

    public var allowExternalURLScheme: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.allowURLScheme) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.allowURLScheme)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.allowURLScheme)
            lock.unlock()
        }
    }

    public var excludeFromSystemBackups: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.bool(forKey: Keys.excludeBackups)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.excludeBackups)
            lock.unlock()
        }
    }

    public var blockScreenCapture: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.bool(forKey: Keys.blockScreenCapture)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.blockScreenCapture)
            lock.unlock()
        }
    }

    public var blurWhenInactive: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.blurWhenInactive) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.blurWhenInactive)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.blurWhenInactive)
            lock.unlock()
        }
    }

    /// Idle/background auto-lock timeout in seconds (`1` = Immediately on Hide/Sleep, `60` = 1m, `300` = 5m, `900` = 15m, `0` = On Quit Only).
    public var autoLockTimeoutSeconds: Int {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.autoLockSeconds) == nil {
                return 300
            }
            return defaults.integer(forKey: Keys.autoLockSeconds)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.autoLockSeconds)
            lock.unlock()
        }
    }

    public func isProviderEnabled(_ provider: CatalogProviderID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let disabled = Set(defaults.stringArray(forKey: Keys.disabledProviders) ?? [])
        return !disabled.contains(provider.rawValue)
    }

    public func setProviderEnabled(_ enabled: Bool, for provider: CatalogProviderID) {
        lock.lock()
        var disabled = Set(defaults.stringArray(forKey: Keys.disabledProviders) ?? [])
        if enabled {
            disabled.remove(provider.rawValue)
        } else {
            disabled.insert(provider.rawValue)
        }
        defaults.set(Array(disabled).sorted(), forKey: Keys.disabledProviders)
        lock.unlock()
    }

    public func recordOutboundAttempt(host: String, method: String = "GET", outcome: String, wasBlocked: Bool) {
        lock.lock()
        let entry = OutboundRequestLogEntry(
            host: host.isEmpty ? "unknown" : host,
            method: method,
            outcome: outcome,
            wasBlocked: wasBlocked
        )
        requestLog.insert(entry, at: 0)
        if requestLog.count > maxLogEntries {
            requestLog.removeLast(requestLog.count - maxLogEntries)
        }
        lock.unlock()
    }

    public var recentOutboundRequests: [OutboundRequestLogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return requestLog
    }

    public func clearOutboundRequestLog() {
        lock.lock()
        requestLog.removeAll()
        lock.unlock()
    }

    public func recordSyncRelayActivity(
        host: String = "icloud.apple.com",
        method: String = "SYNC",
        statusSummary: String,
        wasBlocked: Bool = false
    ) {
        recordOutboundAttempt(
            host: host,
            method: method,
            outcome: statusSummary,
            wasBlocked: wasBlocked
        )
    }

    public func recordShortcutsActivity(
        actionName: String,
        targetLabel: String,
        status: String = "Completed"
    ) {
        lock.lock()
        let entry = ShortcutsActivityLogEntry(
            actionName: actionName.isEmpty ? "Shortcut" : actionName,
            targetLabel: targetLabel.isEmpty ? "Workspace" : targetLabel,
            status: status
        )
        shortcutsLog.insert(entry, at: 0)
        if shortcutsLog.count > maxLogEntries {
            shortcutsLog.removeLast(shortcutsLog.count - maxLogEntries)
        }
        lock.unlock()
    }

    public var shortcutsActivityLog: [ShortcutsActivityLogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return shortcutsLog
    }

    public func clearShortcutsActivityLog() {
        lock.lock()
        shortcutsLog.removeAll()
        lock.unlock()
    }
}

// MARK: - Keychain & Secret Store Protocol

/// Injectable secret storage boundary (production uses macOS/iOS Keychain; tests use isolated in-memory vault).
public protocol SecretStoreProtocol: Sendable {
    func hasAccount(_ account: String) -> Bool
    func readData(account: String) throws -> Data?
    func writeData(_ data: Data, account: String) throws
    func deleteData(account: String) throws
}

public extension SecretStoreProtocol {
    func hasAccount(_ account: String) -> Bool {
        (try? readData(account: account)) != nil
    }
}

/// Process-lifetime RAM cache for consolidated Keychain bundles so unlocked secrets never trigger repeated IPC/ACL dialogs.
private final class KeychainBundleSessionCache: @unchecked Sendable {
    static let shared = KeychainBundleSessionCache()

    private let lock = NSLock()
    private var bundlesByService: [String: [String: Data]] = [:]

    func cachedAccountData(service: String, account: String) -> (hit: Bool, data: Data?) {
        lock.lock()
        defer { lock.unlock() }
        guard let dict = bundlesByService[service] else {
            return (false, nil)
        }
        return (true, dict[account])
    }

    func cachedBundle(service: String) -> [String: Data]? {
        lock.lock()
        defer { lock.unlock() }
        return bundlesByService[service]
    }

    func storeBundle(_ bundle: [String: Data], for service: String) {
        lock.lock()
        bundlesByService[service] = bundle
        lock.unlock()
    }
}

/// Production Keychain storage (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly` — never synced to iCloud Keychain or backed up unencrypted).
///
/// Architecture hardening against macOS `login.keychain` password-prompt storms:
/// 1. Consolidates all accounts into a **single Keychain entry** (`curio.vault.bundle.v2`) cached in RAM per session, eliminating `3x`–`8x` multi-row ACL prompts.
/// 2. Uses metadata-only `SecItemCopyMatching` (`kSecReturnData: false`) + an account-name index before any secret read so checking unconfigured keys **never** invokes `SecACL` or prompts for a password.
/// 3. Updates existing Keychain items in place via **`SecItemUpdate`** instead of `SecItemDelete` + `SecItemAdd`, preserving the user's `"Always Allow"` ACL across app updates and rebuilds.
public struct KeychainSecretStore: SecretStoreProtocol {
    public let service: String
    private static let bundleAccount = "curio.vault.bundle.v2"

    public init(service: String = "com.curiodb.app.secrets") {
        self.service = service
    }

    private var presentAccountsDefaultsKey: String {
        "curio.keychain.present_accounts.v2.\(service)"
    }

    private func knownPresentAccountsFromDefaults() -> Set<String>? {
        guard let arr = UserDefaults.standard.stringArray(forKey: presentAccountsDefaultsKey) else {
            return nil
        }
        return Set(arr)
    }

    private func savePresentAccountsToDefaults(_ accounts: Set<String>) {
        UserDefaults.standard.set(Array(accounts).sorted(), forKey: presentAccountsDefaultsKey)
    }

    /// Silent metadata-only lookup (`kSecReturnData: false`) — never decrypts secret payload and never triggers a macOS Keychain password dialog.
    private func rawKeychainItemExists(account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: false,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    private func rawReadKeychainData(account: String) throws -> Data? {
        guard rawKeychainItemExists(account: account) else {
            return nil
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        if status == errSecUserCanceled || status == errSecAuthFailed || status == errSecInteractionNotAllowed {
            throw CurioSecurityError.authenticationCancelled
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw CurioSecurityError.invalidKeyData
        }
        return data
    }

    /// Writes or updates in place via `SecItemUpdate` so macOS `login.keychain` ACLs (`Always Allow`) are never wiped out.
    private func rawUpsertKeychainData(_ data: Data, account: String) throws {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus == errSecItemNotFound {
            var insertQuery = baseQuery
            insertQuery[kSecValueData as String] = data
            insertQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(insertQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw CurioSecurityError.encryptionFailed
            }
            return
        }
        throw CurioSecurityError.encryptionFailed
    }

    private func rawDeleteKeychainItem(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }

    private func decodeBundle(_ raw: Data) -> [String: Data] {
        guard let map = try? JSONDecoder().decode([String: String].self, from: raw) else {
            return [:]
        }
        var out: [String: Data] = [:]
        for (k, b64) in map {
            if let d = Data(base64Encoded: b64) {
                out[k] = d
            }
        }
        return out
    }

    private func encodeBundle(_ bundle: [String: Data]) throws -> Data {
        let map = bundle.mapValues { $0.base64EncodedString() }
        return try JSONEncoder().encode(map)
    }

    private func loadOrInitializeBundle() throws -> [String: Data] {
        if let mem = KeychainBundleSessionCache.shared.cachedBundle(service: service) {
            return mem
        }
        if let rawBundle = try rawReadKeychainData(account: Self.bundleAccount) {
            let decoded = decodeBundle(rawBundle)
            KeychainBundleSessionCache.shared.storeBundle(decoded, for: service)
            savePresentAccountsToDefaults(Set(decoded.keys))
            return decoded
        }
        return [:]
    }

    private func persistBundle(_ bundle: [String: Data]) throws {
        KeychainBundleSessionCache.shared.storeBundle(bundle, for: service)
        savePresentAccountsToDefaults(Set(bundle.keys))
        if bundle.isEmpty {
            rawDeleteKeychainItem(account: Self.bundleAccount)
        } else {
            let encoded = try encodeBundle(bundle)
            try rawUpsertKeychainData(encoded, account: Self.bundleAccount)
        }
    }

    public func hasAccount(_ account: String) -> Bool {
        let cached = KeychainBundleSessionCache.shared.cachedAccountData(service: service, account: account)
        if cached.hit {
            return cached.data != nil
        }
        if let indexed = knownPresentAccountsFromDefaults() {
            if indexed.contains(account) {
                return true
            }
            // Also check silent metadata for any pre-v2 legacy item not yet migrated
            return rawKeychainItemExists(account: account)
        }
        if rawKeychainItemExists(account: account) {
            return true
        }
        return rawKeychainItemExists(account: Self.bundleAccount)
    }

    public func readData(account: String) throws -> Data? {
        let cached = KeychainBundleSessionCache.shared.cachedAccountData(service: service, account: account)
        if cached.hit {
            return cached.data
        }

        // Fast silent path: if neither the unified v2 bundle nor a legacy row for `account` exists, touch zero secret data!
        let hasBundle = rawKeychainItemExists(account: Self.bundleAccount)
        let hasLegacyAccount = rawKeychainItemExists(account: account)
        if !hasBundle && !hasLegacyAccount {
            return nil
        }

        // If v2 bundle is already indexed and doesn't list `account` (and no legacy item exists), skip decrypting Keychain.
        if let indexed = knownPresentAccountsFromDefaults(),
           !indexed.contains(account),
           !hasLegacyAccount {
            return nil
        }

        var bundle = hasBundle ? (try loadOrInitializeBundle()) : [:]
        if let value = bundle[account] {
            return value
        }

        // Transparently migrate individual pre-v2 account row into the unified bundle on first access
        if hasLegacyAccount, let legacyData = try rawReadKeychainData(account: account) {
            bundle[account] = legacyData
            try? persistBundle(bundle)
            rawDeleteKeychainItem(account: account)
            return legacyData
        }

        return nil
    }

    public func writeData(_ data: Data, account: String) throws {
        var bundle: [String: Data]
        if KeychainBundleSessionCache.shared.cachedBundle(service: service) != nil || rawKeychainItemExists(account: Self.bundleAccount) {
            bundle = try loadOrInitializeBundle()
        } else {
            bundle = [:]
        }
        bundle[account] = data
        try persistBundle(bundle)
        if account != Self.bundleAccount && rawKeychainItemExists(account: account) {
            rawDeleteKeychainItem(account: account)
        }
    }

    public func deleteData(account: String) throws {
        if KeychainBundleSessionCache.shared.cachedBundle(service: service) != nil || rawKeychainItemExists(account: Self.bundleAccount) {
            var bundle = try loadOrInitializeBundle()
            if bundle.removeValue(forKey: account) != nil {
                try persistBundle(bundle)
            }
        }
        if account != Self.bundleAccount && rawKeychainItemExists(account: account) {
            rawDeleteKeychainItem(account: account)
        }
    }
}

/// Thread-safe in-memory secret store for deterministic unit tests.
public final class InMemorySecretStore: SecretStoreProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: Data] = [:]

    public init() {}

    public func hasAccount(_ account: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return storage[account] != nil
    }

    public func readData(account: String) throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storage[account]
    }

    public func writeData(_ data: Data, account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[account] = data
    }

    public func deleteData(account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: account)
    }
}

// MARK: - PBKDF2-HMAC-SHA256 & Apple-Style 28-Character Zero-Knowledge Recovery Key

public enum PBKDF2KeyDerivator {
    public static let defaultIterations: UInt32 = 600_000

    public static func randomSalt(byteCount: Int = 32) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw CurioSecurityError.invalidKeyData
        }
        return Data(bytes)
    }

    public static func deriveSymmetricKey(
        secret: String,
        salt: Data,
        iterations: UInt32 = defaultIterations
    ) throws -> SymmetricKey {
        let secretData = Data(secret.precomposedStringWithCanonicalMapping.utf8)
        guard !secretData.isEmpty, !salt.isEmpty else {
            throw CurioSecurityError.invalidKeyData
        }
        var derivedBytes = [UInt8](repeating: 0, count: 32)
        defer {
            for idx in derivedBytes.indices { derivedBytes[idx] = 0 }
        }

        let status: Int32 = secretData.withUnsafeBytes { secretRaw in
            salt.withUnsafeBytes { saltRaw in
                let secretPtr = secretRaw.bindMemory(to: Int8.self).baseAddress
                let saltPtr = saltRaw.bindMemory(to: UInt8.self).baseAddress
                return CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    secretPtr,
                    secretData.count,
                    saltPtr,
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    iterations,
                    &derivedBytes,
                    32
                )
            }
        }
        guard status == kCCSuccess else {
            throw CurioSecurityError.invalidKeyData
        }
        return SymmetricKey(data: Data(derivedBytes))
    }
}

/// Generates and validates 28-character Crockford Base32 Zero-Knowledge Decryption Keys (`XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`),
/// matching Apple's Recovery Key / crypto wallet conventions (unambiguous uppercase alphabet, 140-bit CSPRNG entropy, HKDF-SHA256 -> 256-bit AES key).
public enum CrockfordRecoveryKey {
    private static let alphabet: [Character] = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    private static let charToValue: [Character: UInt8] = {
        var map: [Character: UInt8] = [:]
        for (idx, ch) in alphabet.enumerated() {
            map[ch] = UInt8(idx)
        }
        map["O"] = 0
        map["I"] = 1
        map["L"] = 1
        return map
    }()

    public static func generateFormattedKey() throws -> String {
        var randomBytes = [UInt8](repeating: 0, count: 28)
        let status = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        guard status == errSecSuccess else {
            throw CurioSecurityError.invalidKeyData
        }
        defer {
            for i in randomBytes.indices { randomBytes[i] = 0 }
        }
        let chars: [Character] = randomBytes.map { alphabet[Int($0 & 0x1F)] }
        return formatCanonicalCharacters(chars)
    }

    public static func normalizeFormattedKey(_ rawInput: String) throws -> String {
        var cleaned = rawInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        if cleaned.hasPrefix("CURIO-") {
            cleaned.removeFirst(6)
        } else if cleaned.hasPrefix("RK-") {
            cleaned.removeFirst(3)
        }
        cleaned = cleaned.replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")

        guard cleaned.count == 28 else {
            throw CurioSecurityError.invalidRecoveryKey
        }
        var canonicalChars: [Character] = []
        canonicalChars.reserveCapacity(28)
        for ch in cleaned {
            guard let val = charToValue[ch] else {
                throw CurioSecurityError.invalidRecoveryKey
            }
            canonicalChars.append(alphabet[Int(val)])
        }
        return formatCanonicalCharacters(canonicalChars)
    }

    public static func deriveVaultSymmetricKey(fromRecoveryKey rawInput: String) throws -> SymmetricKey {
        let canonical = try normalizeFormattedKey(rawInput)
        let stripped = canonical.replacingOccurrences(of: "-", with: "")
        var fiveBitIndices: [UInt8] = []
        fiveBitIndices.reserveCapacity(28)
        for ch in stripped {
            guard let v = charToValue[ch] else {
                throw CurioSecurityError.invalidRecoveryKey
            }
            fiveBitIndices.append(v)
        }
        let ikm = SymmetricKey(data: Data(fiveBitIndices))
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            salt: Data("curio.recovery.salt.v1".utf8),
            info: Data("curio.vault.dek.aes256.v1".utf8),
            outputByteCount: 32
        )
    }

    private static func formatCanonicalCharacters(_ chars: [Character]) -> String {
        stride(from: 0, to: chars.count, by: 4).map { start in
            String(chars[start..<min(start + 4, chars.count)])
        }.joined(separator: "-")
    }
}

/// Cipher interface consumed by `CurioDatabase` to encrypt/decrypt locked-collection `document_values` at rest.
public protocol VaultRecordCipherProtocol: Sendable {
    var isVaultKeyAvailable: Bool { get }
    func encryptRecordValue(_ plaintextJSON: Data, collectionID: UUID, docID: UUID, fieldID: UUID) throws -> Data
    func decryptRecordValue(_ combinedCiphertext: Data, collectionID: UUID, docID: UUID, fieldID: UUID) throws -> Data
}

private struct WrappedVaultKeyEnvelope: Codable, Sendable {
    var iterations: UInt32
    var saltBase64: String
    var combinedCiphertextBase64: String
}

/// Manages Curio's 256-bit Zero-Knowledge Vault Key (`DEK`), supporting both:
/// 1. **Everyday Hardware Keychain Mode** (`ThisDeviceOnly` Keychain + 28-character Apple-style Decryption Key), and
/// 2. **RAM-Only Passphrase Mode** (no unwrapped key in Keychain or on disk; unwrapped strictly in RAM and zeroed on lock/quit, recoverable via passphrase OR 28-character Decryption Key).
public final class CurioVaultKeyManager: VaultRecordCipherProtocol, @unchecked Sendable {
    private let store: SecretStoreProtocol
    private let lock = NSLock()

    private let recoveryKeyAccount = "curio.vault.recovery_key.v1"
    private let wrappedDEKAccount = "curio.vault.wrapped_dek.v1"
    private let verifierAccount = "curio.vault.key_verifier.v1"

    /// Volatile in-memory session key (wiped immediately when `lockVolatileSession()` is called in RAM-Only Mode).
    private var volatileSessionKey: SymmetricKey?

    public init(store: SecretStoreProtocol = KeychainSecretStore()) {
        self.store = store
    }

    /// True when the user has enabled High-Security RAM-Only Passphrase Mode (unwrapped key removed from Keychain).
    public var isRAMOnlyPassphraseMode: Bool {
        lock.lock()
        defer { lock.unlock() }
        return store.hasAccount(wrappedDEKAccount) && !store.hasAccount(recoveryKeyAccount)
    }

    public var isVaultKeyAvailable: Bool {
        (try? resolveActiveSymmetricKeyLockedOrKeychain()) != nil
    }

    /// Returns the active 256-bit `SymmetricKey` if currently unlocked (or stored in local Keychain mode).
    public var unlockedSymmetricKey: SymmetricKey? {
        try? resolveActiveSymmetricKeyLockedOrKeychain()
    }

    /// Provisions a 28-character Decryption Key on first use (in Everyday Keychain Mode) or returns the existing one if stored in Keychain.
    public func ensureProvisionedAndReadRecoveryKey() throws -> String? {
        lock.lock()
        defer { lock.unlock() }

        if let existingData = try store.readData(account: recoveryKeyAccount),
           let existingStr = String(data: existingData, encoding: .utf8),
           let normalized = try? CrockfordRecoveryKey.normalizeFormattedKey(existingStr) {
            let key = try CrockfordRecoveryKey.deriveVaultSymmetricKey(fromRecoveryKey: normalized)
            try persistVerifierLocked(for: key)
            volatileSessionKey = key
            return normalized
        }

        // If RAM-only passphrase mode is active, the recovery key is intentionally NOT stored on disk/Keychain.
        if (try store.readData(account: wrappedDEKAccount)) != nil {
            return nil
        }

        let freshFormatted = try CrockfordRecoveryKey.generateFormattedKey()
        let key = try CrockfordRecoveryKey.deriveVaultSymmetricKey(fromRecoveryKey: freshFormatted)
        try store.writeData(Data(freshFormatted.utf8), account: recoveryKeyAccount)
        try persistVerifierLocked(for: key)
        volatileSessionKey = key
        return freshFormatted
    }

    /// Unlocks a RAM-Only vault session using either the memorized Vault Passphrase OR the 28-character Decryption Key.
    public func unlockWithPassphraseOrRecoveryKey(_ secretInput: String) throws {
        let trimmed = secretInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CurioSecurityError.decryptionFailed
        }

        lock.lock()
        defer { lock.unlock() }

        // 1. Check if input is the 28-character Decryption Key directly
        if let candidateKey = try? CrockfordRecoveryKey.deriveVaultSymmetricKey(fromRecoveryKey: trimmed) {
            if try verifyCandidateKeyLocked(candidateKey) {
                volatileSessionKey = candidateKey
                return
            }
        }

        // 2. Otherwise unwrap the PBKDF2-protected DEK envelope using the user's passphrase
        guard let envData = try store.readData(account: wrappedDEKAccount),
              let env = try? JSONDecoder().decode(WrappedVaultKeyEnvelope.self, from: envData),
              let salt = Data(base64Encoded: env.saltBase64),
              let combined = Data(base64Encoded: env.combinedCiphertextBase64) else {
            throw CurioSecurityError.decryptionFailed
        }

        let kek = try PBKDF2KeyDerivator.deriveSymmetricKey(
            secret: trimmed,
            salt: salt,
            iterations: env.iterations
        )
        let aad = Data("curio.vault.wrapped_dek.v1:\(env.iterations)".utf8)
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            let dekBytes = try AES.GCM.open(box, using: kek, authenticating: aad)
            guard dekBytes.count == 32 else { throw CurioSecurityError.decryptionFailed }
            let candidate = SymmetricKey(data: dekBytes)
            guard try verifyCandidateKeyLocked(candidate) else {
                throw CurioSecurityError.decryptionFailed
            }
            volatileSessionKey = candidate
        } catch {
            throw CurioSecurityError.decryptionFailed
        }
    }

    /// Switches the vault into **RAM-Only Passphrase Mode**: wraps the 256-bit DEK with PBKDF2-HMAC-SHA256 (600,000 rounds)
    /// and deletes the unwrapped Recovery Key from Keychain so zero unwrapped key material remains at rest.
    public func enableRAMOnlyPassphrase(
        _ passphrase: String,
        iterations: UInt32 = PBKDF2KeyDerivator.defaultIterations
    ) throws {
        let trimmed = passphrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 6 else {
            throw CurioSecurityError.invalidKeyData
        }

        let activeKey = try resolveOrCreateActiveKey()

        lock.lock()
        defer { lock.unlock() }

        let salt = try PBKDF2KeyDerivator.randomSalt(byteCount: 32)
        let kek = try PBKDF2KeyDerivator.deriveSymmetricKey(secret: trimmed, salt: salt, iterations: iterations)
        let aad = Data("curio.vault.wrapped_dek.v1:\(iterations)".utf8)
        let rawDEK = activeKey.withUnsafeBytes { Data($0) }
        let sealed = try AES.GCM.seal(rawDEK, using: kek, authenticating: aad)
        guard let combined = sealed.combined else {
            throw CurioSecurityError.encryptionFailed
        }

        let envelope = WrappedVaultKeyEnvelope(
            iterations: iterations,
            saltBase64: salt.base64EncodedString(),
            combinedCiphertextBase64: combined.base64EncodedString()
        )
        let encoded = try JSONEncoder().encode(envelope)
        try store.writeData(encoded, account: wrappedDEKAccount)
        try persistVerifierLocked(for: activeKey)
        // Purge unwrapped key from Keychain so key lives strictly in RAM while unlocked!
        try store.deleteData(account: recoveryKeyAccount)
        volatileSessionKey = activeKey
    }

    /// Restores Everyday Touch ID Keychain mode by supplying the 28-character Decryption Key.
    public func restoreKeychainMode(withRecoveryKey rawRecoveryKey: String) throws {
        let canonical = try CrockfordRecoveryKey.normalizeFormattedKey(rawRecoveryKey)
        let derived = try CrockfordRecoveryKey.deriveVaultSymmetricKey(fromRecoveryKey: canonical)

        lock.lock()
        defer { lock.unlock() }

        if let existingVerifier = try store.readData(account: verifierAccount), !existingVerifier.isEmpty {
            let expected = computeVerifierTag(for: derived)
            guard expected == existingVerifier else {
                throw CurioSecurityError.invalidRecoveryKey
            }
        }
        try store.writeData(Data(canonical.utf8), account: recoveryKeyAccount)
        try store.deleteData(account: wrappedDEKAccount)
        try persistVerifierLocked(for: derived)
        volatileSessionKey = derived
    }

    /// Imports a 28-character Decryption Key on a fresh installation (e.g., before restoring encrypted data).
    public func importRecoveryKey(_ rawRecoveryKey: String) throws -> String {
        let canonical = try CrockfordRecoveryKey.normalizeFormattedKey(rawRecoveryKey)
        let derived = try CrockfordRecoveryKey.deriveVaultSymmetricKey(fromRecoveryKey: canonical)

        lock.lock()
        defer { lock.unlock() }

        try store.writeData(Data(canonical.utf8), account: recoveryKeyAccount)
        try store.deleteData(account: wrappedDEKAccount)
        try persistVerifierLocked(for: derived)
        volatileSessionKey = derived
        return canonical
    }

    /// Wipes the unwrapped key from active RAM immediately on collection lock, idle timeout, sleep, or app quit.
    public func lockVolatileSession() {
        lock.lock()
        volatileSessionKey = nil
        lock.unlock()
    }

    // MARK: - VaultRecordCipherProtocol

    public func encryptRecordValue(
        _ plaintextJSON: Data,
        collectionID: UUID,
        docID: UUID,
        fieldID: UUID
    ) throws -> Data {
        let key = try resolveOrCreateActiveKey()
        let aad = Data("curio.record.v1:\(collectionID.uuidString):\(docID.uuidString):\(fieldID.uuidString)".utf8)
        let sealed = try AES.GCM.seal(plaintextJSON, using: key, authenticating: aad)
        guard let combined = sealed.combined else {
            throw CurioSecurityError.encryptionFailed
        }
        return combined
    }

    public func decryptRecordValue(
        _ combinedCiphertext: Data,
        collectionID: UUID,
        docID: UUID,
        fieldID: UUID
    ) throws -> Data {
        guard let key = try resolveActiveSymmetricKeyLockedOrKeychain() else {
            throw CurioSecurityError.vaultLocked
        }
        let aad = Data("curio.record.v1:\(collectionID.uuidString):\(docID.uuidString):\(fieldID.uuidString)".utf8)
        do {
            let box = try AES.GCM.SealedBox(combined: combinedCiphertext)
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw CurioSecurityError.decryptionFailed
        }
    }

    // MARK: - Private Helpers

    public func resolveOrCreateActiveKey() throws -> SymmetricKey {
        if let existing = try resolveActiveSymmetricKeyLockedOrKeychain() {
            return existing
        }
        if isRAMOnlyPassphraseMode {
            throw CurioSecurityError.vaultLocked
        }
        _ = try ensureProvisionedAndReadRecoveryKey()
        guard let provisioned = try resolveActiveSymmetricKeyLockedOrKeychain() else {
            throw CurioSecurityError.vaultLocked
        }
        return provisioned
    }

    private func resolveActiveSymmetricKeyLockedOrKeychain() throws -> SymmetricKey? {
        lock.lock()
        defer { lock.unlock() }

        if let memKey = volatileSessionKey {
            return memKey
        }
        guard store.hasAccount(recoveryKeyAccount) else {
            return nil
        }
        if let storedRecovery = try store.readData(account: recoveryKeyAccount),
           let recoveryStr = String(data: storedRecovery, encoding: .utf8),
           let derived = try? CrockfordRecoveryKey.deriveVaultSymmetricKey(fromRecoveryKey: recoveryStr) {
            volatileSessionKey = derived
            return derived
        }
        return nil
    }

    private func computeVerifierTag(for key: SymmetricKey) -> Data {
        let mac = HMAC<SHA256>.authenticationCode(for: Data("curio.vault.verify.v1".utf8), using: key)
        return Data(mac)
    }

    private func persistVerifierLocked(for key: SymmetricKey) throws {
        try store.writeData(computeVerifierTag(for: key), account: verifierAccount)
    }

    private func verifyCandidateKeyLocked(_ candidate: SymmetricKey) throws -> Bool {
        guard let storedVerifier = try store.readData(account: verifierAccount), !storedVerifier.isEmpty else {
            try persistVerifierLocked(for: candidate)
            return true
        }
        let candidateMAC = computeVerifierTag(for: candidate)
        guard candidateMAC.count == storedVerifier.count else { return false }
        var diff: UInt8 = 0
        for (a, b) in zip(candidateMAC, storedVerifier) {
            diff |= (a ^ b)
        }
        return diff == 0
    }
}

// MARK: - SecretFieldCipher (Per-Field `.secret` Encryption + Keychain API Tokens)

/// Known third-party catalog & image discovery API credential slots stored exclusively in Keychain.
public enum CatalogAPIKeyKind: String, CaseIterable, Sendable, Identifiable {
    case tmdb = "api.tmdb.token"
    case brandfetchClientID = "api.brandfetch.client_id"
    case braveSearch = "api.brave.key"
    case discogs = "api.discogs.token"
    case igdbClientID = "api.igdb.client_id"
    case igdbAccessToken = "api.igdb.access_token"
    case googleBooks = "api.googlebooks.key"
    case catalogProxyBaseURL = "api.proxy.base_url"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .tmdb: return "TMDB API Read Token / Key"
        case .brandfetchClientID: return "Brandfetch Client ID / Logo.dev Key"
        case .braveSearch: return "Web Image Search API Key"
        case .discogs: return "Discogs Personal Access Token"
        case .igdbClientID: return "IGDB Client ID"
        case .igdbAccessToken: return "IGDB Bearer Token"
        case .googleBooks: return "Google Books API Key"
        case .catalogProxyBaseURL: return "Cloudflare Worker Proxy Base URL"
        }
    }
}

/// AES-GCM 256-bit authenticated field encryption binding `(collectionID, fieldID)` as AAD.
public struct SecretFieldCipher: Sendable {
    private let store: SecretStoreProtocol
    private let masterKeyAccount = "curio.master.aes256.v1"

    public init(store: SecretStoreProtocol = KeychainSecretStore()) {
        self.store = store
    }

    private func loadOrCreateMasterKey() throws -> SymmetricKey {
        if let existing = try store.readData(account: masterKeyAccount), existing.count == 32 {
            return SymmetricKey(data: existing)
        }
        let fresh = SymmetricKey(size: .bits256)
        let raw = fresh.withUnsafeBytes { Data($0) }
        try store.writeData(raw, account: masterKeyAccount)
        return fresh
    }

    public func encrypt(
        plaintext: String,
        collectionID: UUID,
        fieldID: UUID
    ) throws -> EncryptedSecretEnvelope {
        let key = try loadOrCreateMasterKey()
        let aad = Data("\(collectionID.uuidString):\(fieldID.uuidString)".utf8)
        let sealed = try AES.GCM.seal(Data(plaintext.utf8), using: key, authenticating: aad)
        guard let combined = sealed.combined else {
            throw CurioSecurityError.encryptionFailed
        }
        return EncryptedSecretEnvelope(
            combinedCiphertextBase64: combined.base64EncodedString(),
            keyIdentifier: masterKeyAccount
        )
    }

    public static let demoShowcaseKeyIdentifier = "curio.demo.showcase"

    public func decrypt(
        envelope: EncryptedSecretEnvelope,
        collectionID: UUID,
        fieldID: UUID
    ) throws -> String {
        guard let combined = Data(base64Encoded: envelope.combinedCiphertextBase64) else {
            throw CurioSecurityError.decryptionFailed
        }
        if envelope.keyIdentifier == Self.demoShowcaseKeyIdentifier {
            guard let demoPlain = String(data: combined, encoding: .utf8) else {
                throw CurioSecurityError.decryptionFailed
            }
            return demoPlain
        }
        let key = try loadOrCreateMasterKey()
        let aad = Data("\(collectionID.uuidString):\(fieldID.uuidString)".utf8)
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            let data = try AES.GCM.open(box, using: key, authenticating: aad)
            guard let str = String(data: data, encoding: .utf8) else {
                throw CurioSecurityError.decryptionFailed
            }
            return str
        } catch {
            throw CurioSecurityError.decryptionFailed
        }
    }

    public func saveAPIKey(_ value: String, for kind: CatalogAPIKeyKind) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            try store.deleteData(account: kind.rawValue)
        } else {
            try store.writeData(Data(trimmed.utf8), account: kind.rawValue)
        }
    }

    public func loadAPIKey(for kind: CatalogAPIKeyKind) -> String? {
        guard let data = try? store.readData(account: kind.rawValue),
              let str = String(data: data, encoding: .utf8),
              !str.isEmpty else {
            return nil
        }
        return str
    }
}

/// Biometric / system authentication gate for locked collections and encrypted field reveal.
public enum BiometricGate {
    public static func authenticate(reason: String) async throws -> Bool {
        let context = LAContext()
        var authError: NSError?
        let policy: LAPolicy = .deviceOwnerAuthentication
        guard context.canEvaluatePolicy(policy, error: &authError) else {
            throw CurioSecurityError.authenticationCancelled
        }
        do {
            return try await context.evaluatePolicy(policy, localizedReason: reason)
        } catch {
            throw CurioSecurityError.authenticationCancelled
        }
    }
}

// MARK: - NetworkBoundaryGuard (Offline Lockdown + SSRF Blocker + Ephemeral URLSession)

/// SSRF & outbound URL validator blocking Offline Mode, non-HTTPS schemes, loopback, link-local, metadata, and RFC1918 addresses.
public enum NetworkBoundaryGuard {
    public static let maxPayloadBytes = 15 * 1024 * 1024

    public static func validateOutgoingHTTPSURL(_ url: URL, resolveDNS: Bool = true) throws {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" else {
            throw CurioSecurityError.unsafeURL("Only HTTPS URLs are permitted.")
        }
        guard url.user == nil, url.password == nil else {
            throw CurioSecurityError.unsafeURL("Embedded URL credentials are forbidden.")
        }
        guard let host = url.host?.lowercased(), !host.isEmpty else {
            throw CurioSecurityError.unsafeURL("Missing hostname.")
        }

        let cleanHost = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if cleanHost == "localhost"
            || cleanHost.hasSuffix(".localhost")
            || cleanHost.hasSuffix(".local")
            || cleanHost.hasSuffix(".internal")
            || cleanHost.hasSuffix(".arpa") {
            throw CurioSecurityError.blockedPrivateAddress(cleanHost)
        }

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

        if a == 0 { return true }                           // 0.0.0.0/8
        if a == 10 { return true }                          // 10.0.0.0/8 RFC1918
        if a == 127 { return true }                         // 127.0.0.0/8 Loopback
        if a == 169 && b == 254 { return true }             // 169.254.0.0/16 Link-local / Cloud Metadata
        if a == 172 && (16...31).contains(b) { return true }// 172.16.0.0/12 RFC1918
        if a == 192 && b == 168 { return true }             // 192.168.0.0/16 RFC1918
        if a == 100 && (64...127).contains(b) { return true }// 100.64.0.0/10 CGNAT
        if a >= 224 { return true }                         // Multicast & Reserved
        return false
    }

    public static func isBlockedIPv6(_ ipString: String) -> Bool {
        var addr = in6_addr()
        guard ipString.withCString({ inet_pton(AF_INET6, $0, &addr) }) == 1 else {
            return true
        }
        let bytes = withUnsafeBytes(of: &addr) { Array($0) }
        guard bytes.count == 16 else { return true }

        // Unspecified :: or Loopback ::1
        let first15Zero = bytes.prefix(15).allSatisfy { $0 == 0 }
        if first15Zero && (bytes[15] == 0 || bytes[15] == 1) {
            return true
        }
        // IPv4-mapped ::ffff:a.b.c.d
        let isV4Mapped = bytes[0..<10].allSatisfy({ $0 == 0 }) && bytes[10] == 0xFF && bytes[11] == 0xFF
        if isV4Mapped {
            let v4 = "\(bytes[12]).\(bytes[13]).\(bytes[14]).\(bytes[15])"
            return isBlockedIPv4(v4)
        }
        // Unique local fc00::/7
        if (bytes[0] & 0xFE) == 0xFC { return true }
        // Link-local fe80::/10
        if bytes[0] == 0xFE && (bytes[1] & 0xC0) == 0x80 { return true }
        // Multicast ff00::/8
        if bytes[0] == 0xFF { return true }
        return false
    }

    private static func verifyResolvedAddressesArePublic(hostname: String) throws {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        hints.ai_family = AF_UNSPEC
        var res: UnsafeMutablePointer<addrinfo>?
        let status = hostname.withCString { getaddrinfo($0, nil, &hints, &res) }
        guard status == 0, let head = res else {
            return // Allow URLSession to report standard offline/DNS failure cleanly
        }
        defer { freeaddrinfo(head) }

        var ptr: UnsafeMutablePointer<addrinfo>? = head
        while let info = ptr {
            if info.pointee.ai_family == AF_INET,
               let sockIn = info.pointee.ai_addr?.withMemoryRebound(to: sockaddr_in.self, capacity: 1, { $0.pointee }) {
                var addr = sockIn.sin_addr
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                inet_ntop(AF_INET, &addr, &buffer, socklen_t(INET_ADDRSTRLEN))
                let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                let str = String(decoding: bytes, as: UTF8.self)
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
                if isBlockedIPv6(str) {
                    throw CurioSecurityError.blockedPrivateAddress("\(hostname) -> \(str)")
                }
            }
            ptr = info.pointee.ai_next
        }
    }

    public static func secureFetch(
        request: URLRequest,
        policy: CurioPrivacyPolicy = .shared,
        timeoutInterval: TimeInterval? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url else {
            throw CurioSecurityError.unsafeURL("Missing request URL.")
        }
        let host = url.host?.lowercased() ?? "unknown"
        let method = request.httpMethod ?? "GET"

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

        do {
            try validateOutgoingHTTPSURL(url)
        } catch {
            policy.recordOutboundAttempt(
                host: host,
                method: method,
                outcome: "Blocked (\(error.localizedDescription))",
                wasBlocked: true
            )
            throw error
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

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = resolvedTimeout
        config.timeoutIntervalForResource = max(resolvedTimeout + 3, resolvedTimeout * 1.4)
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil

        let delegate = RedirectValidatingDelegate(policy: policy)
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let (data, response) = try await session.data(for: request)
        guard data.count <= maxPayloadBytes else {
            policy.recordOutboundAttempt(host: host, method: method, outcome: "Blocked (Payload > 15MB)", wasBlocked: true)
            throw CurioSecurityError.responseTooLarge(maxPayloadBytes)
        }
        guard let http = response as? HTTPURLResponse else {
            throw CurioSecurityError.unsafeURL("Invalid HTTP response.")
        }
        let kb = max(1, data.count / 1024)
        policy.recordOutboundAttempt(
            host: host,
            method: method,
            outcome: "HTTP \(http.statusCode) (\(kb) KB)",
            wasBlocked: false
        )
        return (data, http)
    }
}

private final class RedirectValidatingDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    private let policy: CurioPrivacyPolicy

    init(policy: CurioPrivacyPolicy = .shared) {
        self.policy = policy
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard !policy.isOfflineModeEnabled,
              let newURL = request.url,
              (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(newURL)) != nil else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

// MARK: - MediaVault (Content-Addressed Storage + EXIF/GPS Stripping + On-Disk AES-256-GCM Encryption)

/// Content-addressed SHA-256 external media vault with decompression-bomb protection, EXIF/GPS stripping,
/// transparent AES-256-GCM on-disk encryption for locked collections, and symlink-resolved allowlist checks.
public final class MediaVault: Sendable {
    public let rootDirectory: URL
    public let originalsDirectory: URL
    public let thumbnailsDirectory: URL
    private let markerFilename = ".curio-media-vault"
    public static let encryptedFileMagic = Data("CURIOENC".utf8)
    public static let maxImageBytes = 25 * 1024 * 1024
    public static let maxDimensionPixels = 12_000

    public init(rootDirectory: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        let canonicalRoot = rootDirectory.resolvingSymlinksInPath().standardizedFileURL
        self.rootDirectory = canonicalRoot
        self.originalsDirectory = canonicalRoot.appendingPathComponent("Originals", isDirectory: true)
        self.thumbnailsDirectory = canonicalRoot.appendingPathComponent("Thumbnails", isDirectory: true)

        try fm.createDirectory(at: originalsDirectory, withIntermediateDirectories: true)
        try fm.createDirectory(at: thumbnailsDirectory, withIntermediateDirectories: true)

        let markerURL = canonicalRoot.appendingPathComponent(markerFilename)
        if !fm.fileExists(atPath: markerURL.path) {
            try Data("curio-owned-media-vault-v1".utf8).write(to: markerURL, options: .atomic)
        }
    }

    public func ingestImageData(
        _ data: Data,
        originalFilename: String,
        stripMetadata: Bool? = nil,
        encryptionKeyForLockedCollection: SymmetricKey? = nil
    ) throws -> MediaReference {
        guard !data.isEmpty, data.count <= Self.maxImageBytes else {
            throw CurioSecurityError.responseTooLarge(Self.maxImageBytes)
        }

        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let initialSource = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary),
              CGImageSourceGetCount(initialSource) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(initialSource, 0, nil) as? [CFString: Any] else {
            throw CurioSecurityError.invalidImagePayload
        }

        let width = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
        let height = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
        guard width > 0, height > 0 else {
            throw CurioSecurityError.invalidImagePayload
        }
        guard width <= Self.maxDimensionPixels,
              height <= Self.maxDimensionPixels,
              Int64(width) * Int64(height) <= 100_000_000 else {
            throw CurioSecurityError.imageDimensionsExceeded(width, height)
        }

        let shouldStrip = stripMetadata ?? CurioPrivacyPolicy.shared.stripImageMetadataOnImport
        let sanitizedImageBytes: Data
        let finalSource: CGImageSource
        if shouldStrip,
           let stripped = Self.stripSensitiveMetadata(from: initialSource, fallbackData: data),
           let reSource = CGImageSourceCreateWithData(stripped as CFData, sourceOptions as CFDictionary),
           CGImageSourceGetCount(reSource) > 0 {
            sanitizedImageBytes = stripped
            finalSource = reSource
        } else {
            sanitizedImageBytes = data
            finalSource = initialSource
        }

        let digest = SHA256.hash(data: sanitizedImageBytes)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let ext = sanitizedExtension(from: finalSource, fallbackFilename: originalFilename)

        let ref = MediaReference(
            sha256: hex,
            fileExtension: ext,
            originalFilename: sanitizeFilename(originalFilename),
            width: width,
            height: height,
            byteSize: sanitizedImageBytes.count
        )

        let originalTarget = try verifiedVaultChildURL(
            parent: originalsDirectory,
            filename: ref.relativeFileName
        )
        if !FileManager.default.fileExists(atPath: originalTarget.path) {
            if let key = encryptionKeyForLockedCollection {
                let sealed = try sealMediaBytes(sanitizedImageBytes, sha256: hex, using: key)
                try sealed.write(to: originalTarget, options: .atomic)
            } else {
                try sanitizedImageBytes.write(to: originalTarget, options: .atomic)
            }
        } else if let key = encryptionKeyForLockedCollection {
            try encryptMediaFileIfPlaintext(at: originalTarget, sha256: hex, using: key)
        }

        let thumbTarget = try verifiedVaultChildURL(
            parent: thumbnailsDirectory,
            filename: ref.relativeThumbnailName
        )
        if !FileManager.default.fileExists(atPath: thumbTarget.path) {
            try writeDownsampledThumbnail(
                from: finalSource,
                to: thumbTarget,
                maxPixelSize: 480,
                sha256: hex,
                encryptionKey: encryptionKeyForLockedCollection
            )
        } else if let key = encryptionKeyForLockedCollection {
            try encryptMediaFileIfPlaintext(at: thumbTarget, sha256: hex, using: key)
        }

        return ref
    }

    /// Strips GPS coordinates, camera serials, lens data, and EXIF/TIFF/IPTC/MakerApple dictionaries while preserving orientation & pixels.
    public static func stripSensitiveMetadata(from source: CGImageSource, fallbackData: Data) -> Data? {
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }

        let sourceType = (CGImageSourceGetType(source) as String?) ?? UTType.jpeg.identifier
        let supportedDestTypes = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        let targetType = supportedDestTypes.contains(sourceType) ? sourceType : UTType.png.identifier

        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData, targetType as CFString, count, nil) else {
            return nil
        }

        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else {
                return nil
            }
            var cleanProps: [CFString: Any] = [:]
            if let rawProps = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
               let orientation = rawProps[kCGImagePropertyOrientation] {
                cleanProps[kCGImagePropertyOrientation] = orientation
            }
            if targetType == UTType.jpeg.identifier || targetType == UTType.heic.identifier {
                cleanProps[kCGImageDestinationLossyCompressionQuality] = 0.92
            }
            CGImageDestinationAddImage(dest, cgImage, cleanProps as CFDictionary)
        }

        guard CGImageDestinationFinalize(dest), outData.length > 0 else {
            return nil
        }
        return outData as Data
    }

    /// Encrypts both Original and Thumbnail files on disk with `AES-256-GCM` (`CURIOENC` header) when a collection is locked.
    public func encryptMediaOnDisk(_ ref: MediaReference, using key: SymmetricKey) throws {
        let orig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
        try encryptMediaFileIfPlaintext(at: orig, sha256: ref.sha256, using: key)
        let thumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        try encryptMediaFileIfPlaintext(at: thumb, sha256: ref.sha256, using: key)
    }

    /// Decrypts Original and Thumbnail files back to standard image files when a collection is permanently unlocked (and unshared with other locked collections).
    public func decryptMediaOnDisk(_ ref: MediaReference, using key: SymmetricKey) throws {
        let orig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
        try decryptMediaFileIfEncrypted(at: orig, sha256: ref.sha256, using: key)
        let thumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        try decryptMediaFileIfEncrypted(at: thumb, sha256: ref.sha256, using: key)
    }

    public func isMediaEncryptedOnDisk(_ ref: MediaReference) -> Bool {
        guard let orig = try? originalURL(for: ref),
              let handle = try? FileHandle(forReadingFrom: orig) else { return false }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: Self.encryptedFileMagic.count) else { return false }
        return header == Self.encryptedFileMagic
    }

    /// Loads image bytes from disk, transparently decrypting `CURIOENC` AES-256-GCM files strictly in memory when `decryptionKey` is supplied.
    public func loadImageData(
        for ref: MediaReference,
        preferOriginal: Bool,
        decryptionKey: SymmetricKey?
    ) throws -> Data {
        let targetURL = preferOriginal ? try originalURL(for: ref) : try thumbnailURL(for: ref)
        let raw = try Data(contentsOf: targetURL)
        if raw.starts(with: Self.encryptedFileMagic) {
            guard let key = decryptionKey else {
                throw CurioSecurityError.vaultLocked
            }
            return try openSealedMediaBytes(raw, sha256: ref.sha256, using: key)
        }
        return raw
    }

    public func originalURL(for ref: MediaReference) throws -> URL {
        try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
    }

    public func thumbnailURL(for ref: MediaReference) throws -> URL {
        let thumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        if FileManager.default.fileExists(atPath: thumb.path) {
            return thumb
        }
        return try originalURL(for: ref)
    }

    public func deleteUnreferencedMedia(_ ref: MediaReference) throws {
        try verifyOwnershipMarker()
        let orig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
        let thumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        try zeroAndRemoveFileIfExists(at: orig)
        try zeroAndRemoveFileIfExists(at: thumb)
    }

    /// Enforces `/security-and-hardening` derived-path rules:
    /// 1. Ownership marker present before write/delete
    /// 2. Symlinks resolved on parent & target
    /// 3. Strictly under `rootDirectory` at depth >= 2 (`Originals/<file>` or `Thumbnails/<file>`)
    public func verifiedVaultChildURL(parent: URL, filename: String) throws -> URL {
        try verifyOwnershipMarker()
        let cleanLeaf = (filename as NSString).lastPathComponent
        guard cleanLeaf == filename,
              !cleanLeaf.isEmpty,
              cleanLeaf != ".",
              cleanLeaf != "..",
              !cleanLeaf.contains("/") else {
            throw CurioSecurityError.pathOutsideAllowlistedVault(filename)
        }

        let resolvedParent = parent.resolvingSymlinksInPath().standardizedFileURL
        let candidate = resolvedParent.appendingPathComponent(cleanLeaf, isDirectory: false)
        let resolvedCandidate: URL
        if FileManager.default.fileExists(atPath: candidate.path) {
            resolvedCandidate = candidate.resolvingSymlinksInPath().standardizedFileURL
        } else {
            resolvedCandidate = candidate.standardizedFileURL
        }

        let rootComponents = rootDirectory.pathComponents
        let targetComponents = resolvedCandidate.pathComponents
        guard targetComponents.count >= rootComponents.count + 2,
              Array(targetComponents.prefix(rootComponents.count)) == rootComponents else {
            throw CurioSecurityError.pathOutsideAllowlistedVault(resolvedCandidate.path)
        }
        return resolvedCandidate
    }

    private func verifyOwnershipMarker() throws {
        let markerURL = rootDirectory.appendingPathComponent(markerFilename)
        guard FileManager.default.fileExists(atPath: markerURL.path) else {
            throw CurioSecurityError.missingVaultOwnershipMarker
        }
    }

    private func sealMediaBytes(_ plainBytes: Data, sha256: String, using key: SymmetricKey) throws -> Data {
        let aad = Data("curio.media.v1:\(sha256)".utf8)
        let sealed = try AES.GCM.seal(plainBytes, using: key, authenticating: aad)
        guard let combined = sealed.combined else {
            throw CurioSecurityError.encryptionFailed
        }
        var out = Data()
        out.reserveCapacity(Self.encryptedFileMagic.count + combined.count)
        out.append(Self.encryptedFileMagic)
        out.append(combined)
        return out
    }

    private func openSealedMediaBytes(_ fileBytes: Data, sha256: String, using key: SymmetricKey) throws -> Data {
        guard fileBytes.count > Self.encryptedFileMagic.count + 28,
              fileBytes.starts(with: Self.encryptedFileMagic) else {
            throw CurioSecurityError.decryptionFailed
        }
        let combined = fileBytes.dropFirst(Self.encryptedFileMagic.count)
        let aad = Data("curio.media.v1:\(sha256)".utf8)
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw CurioSecurityError.decryptionFailed
        }
    }

    private func encryptMediaFileIfPlaintext(at url: URL, sha256: String, using key: SymmetricKey) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let existing = try Data(contentsOf: url)
        guard !existing.starts(with: Self.encryptedFileMagic) else { return }
        let sealed = try sealMediaBytes(existing, sha256: sha256, using: key)
        overwriteWithZeroesBestEffort(at: url, byteCount: existing.count)
        try sealed.write(to: url, options: .atomic)
    }

    private func decryptMediaFileIfEncrypted(at url: URL, sha256: String, using key: SymmetricKey) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let existing = try Data(contentsOf: url)
        guard existing.starts(with: Self.encryptedFileMagic) else { return }
        let plain = try openSealedMediaBytes(existing, sha256: sha256, using: key)
        try plain.write(to: url, options: .atomic)
    }

    private func zeroAndRemoveFileIfExists(at url: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        if let size = (try? fm.attributesOfItem(atPath: url.path)[.size] as? Int), size > 0 {
            overwriteWithZeroesBestEffort(at: url, byteCount: min(size, Self.maxImageBytes))
        }
        try fm.removeItem(at: url)
    }

    private func overwriteWithZeroesBestEffort(at url: URL, byteCount: Int) {
        guard byteCount > 0, let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        let chunk = Data(repeating: 0, count: min(byteCount, 65_536))
        var remaining = byteCount
        while remaining > 0 {
            let step = min(remaining, chunk.count)
            try? handle.write(contentsOf: step == chunk.count ? chunk : chunk.prefix(step))
            remaining -= step
        }
        try? handle.synchronize()
    }

    private func writeDownsampledThumbnail(
        from source: CGImageSource,
        to destination: URL,
        maxPixelSize: Int,
        sha256: String,
        encryptionKey: SymmetricKey?
    ) throws {
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return
        }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return
        }
        let encodeProps: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.84]
        CGImageDestinationAddImage(dest, cgThumb, encodeProps as CFDictionary)
        if CGImageDestinationFinalize(dest) {
            let thumbBytes = mutableData as Data
            if let key = encryptionKey {
                let sealed = try sealMediaBytes(thumbBytes, sha256: sha256, using: key)
                try sealed.write(to: destination, options: .atomic)
            } else {
                try thumbBytes.write(to: destination, options: .atomic)
            }
        }
    }

    private func sanitizedExtension(from source: CGImageSource, fallbackFilename: String) -> String {
        if let uti = CGImageSourceGetType(source) as String?,
           let utType = UTType(uti),
           let preferred = utType.preferredFilenameExtension?.lowercased() {
            return preferred
        }
        let ext = (fallbackFilename as NSString).pathExtension.lowercased()
        let allowed: Set<String> = ["jpg", "jpeg", "png", "webp", "heic", "gif", "tiff"]
        return allowed.contains(ext) ? ext : "jpg"
    }

    private func sanitizeFilename(_ raw: String) -> String {
        let leaf = (raw as NSString).lastPathComponent
        let cleaned = leaf.replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
        return cleaned.isEmpty ? "cover.jpg" : String(cleaned.prefix(120))
    }
}
