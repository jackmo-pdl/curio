import CommonCrypto
import CryptoKit
import CoreGraphics
import Foundation
import ImageIO
import LocalAuthentication
import Security
import UniformTypeIdentifiers

// MARK: - Zero-Trust Privacy Policy & Ephemeral Outbound Request Log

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
        static let appLockEnabled = "curio.privacy.isAppLockEnabled"
        static let autoLockSeconds = "curio.privacy.autoLockTimeoutSeconds"
        static let decryptionKeyBackupAcknowledged = "curio.privacy.hasAcknowledgedDecryptionKeyBackup"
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
            let isStandardDefaults = (defaults === UserDefaults.standard)
            lock.unlock()
            if isStandardDefaults {
                WebClipSpoolQueue.shared.syncOfflineModeFlag(isOffline: newValue)
                NotificationCenter.default.post(name: .curioOfflineModeDidChange, object: self)
            }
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

    /// Requires Face ID / Touch ID (or device passcode) to unlock the entire Curio app on launch and after the Auto-Lock interval.
    public var isAppLockEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.bool(forKey: Keys.appLockEnabled)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.appLockEnabled)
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

    /// Tracks whether the user has been prompted to save and copy their 28-character Decryption Key
    /// when configuring App Lock or Auto-Lock for the first time.
    public var hasAcknowledgedDecryptionKeyBackup: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.bool(forKey: Keys.decryptionKeyBackupAcknowledged)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.decryptionKeyBackupAcknowledged)
            lock.unlock()
        }
    }

    /// Builds a plain-text recovery document containing the user's 28-character Decryption Key and zero-knowledge reminder.
    public static func formattedRecoveryKeyDocument(recoveryKey: String) -> String {
        """
        Curio Decryption Key
        ====================

        \(recoveryKey)

        Save and copy this 28-character Decryption Key to a safe place (such as a password manager or offline backup).

        Important: Curio encrypts your content locally on your device and has no servers or accounts. Curio cannot access your content or recover your data if you lose this Decryption Key.
        """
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
final class KeychainBundleSessionCache: @unchecked Sendable {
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
/// Canonical runtime identifiers for Curio (`com.curiodb.app`).
public enum CurioRuntimeProfile: Sendable {
    public static let appSupportDirectoryName = "Curio"
    public static let defaultKeychainService = "com.curiodb.app.secrets"
    public static let defaultLoopbackPort: UInt16 = 51420
    public static let primaryURLScheme = "curio"
}

public struct KeychainSecretStore: SecretStoreProtocol {
    public let service: String
    private static let bundleAccount = "curio.vault.bundle.v2"
    /// Vault master/wrapped keys live in standalone Keychain entries (never bundled with sync state or cached in `KeychainBundleSessionCache`).
    private static let standaloneVaultAccounts: Set<String> = [
        "curio.vault.recovery_key.v1",
        "curio.vault.wrapped_dek.v1",
        "curio.vault.raw_dek.v1"
    ]

    public init(service: String = CurioRuntimeProfile.defaultKeychainService) {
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
        if Self.standaloneVaultAccounts.contains(account) {
            if rawKeychainItemExists(account: account) {
                return true
            }
            if let indexed = knownPresentAccountsFromDefaults(), indexed.contains(account) {
                return true
            }
            return false
        }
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
        if Self.standaloneVaultAccounts.contains(account) {
            if rawKeychainItemExists(account: account),
               let standalone = try rawReadKeychainData(account: account) {
                return standalone
            }
            // One-time migration out of `curio.vault.bundle.v2` into a standalone Keychain entry
            if rawKeychainItemExists(account: Self.bundleAccount) {
                var bundle = try loadOrInitializeBundle()
                if let migrated = bundle.removeValue(forKey: account) {
                    try rawUpsertKeychainData(migrated, account: account)
                    try? persistBundle(bundle)
                    return migrated
                }
            }
            return nil
        }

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
        if Self.standaloneVaultAccounts.contains(account) {
            try rawUpsertKeychainData(data, account: account)
            if KeychainBundleSessionCache.shared.cachedBundle(service: service) != nil || rawKeychainItemExists(account: Self.bundleAccount) {
                var bundle = try loadOrInitializeBundle()
                if bundle.removeValue(forKey: account) != nil {
                    try? persistBundle(bundle)
                }
            }
            return
        }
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

/// Cipher interface consumed by `CurioDatabase` to encrypt/decrypt locked-collection `document_values` at rest.
public protocol VaultRecordCipherProtocol: Sendable {
    var isVaultKeyAvailable: Bool { get }
    func encryptRecordValue(_ plaintextJSON: Data, collectionID: UUID, docID: UUID, fieldID: UUID) throws -> Data
    func decryptRecordValue(_ combinedCiphertext: Data, collectionID: UUID, docID: UUID, fieldID: UUID) throws -> Data
}

struct WrappedVaultKeyEnvelope: Codable, Sendable {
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
    private let rawDEKAccount = "curio.vault.raw_dek.v1"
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
        return store.hasAccount(wrappedDEKAccount) && !store.hasAccount(recoveryKeyAccount) && !store.hasAccount(rawDEKAccount)
    }

    /// True when a 28-character Decryption Key has been provisioned in Keychain.
    public var hasKeychainProvisionedKey: Bool {
        lock.lock()
        defer { lock.unlock() }
        return store.hasAccount(recoveryKeyAccount) || store.hasAccount(rawDEKAccount)
    }

    public var isVaultKeyAvailable: Bool {
        lock.lock()
        defer { lock.unlock() }
        return volatileSessionKey != nil
    }

    /// Returns the active 256-bit `SymmetricKey` strictly when the current session has been unlocked.
    /// Cold app launch leaves this `nil` even in Everyday Keychain Mode until biometric/passphrase unlock or explicit provisioning runs.
    public var unlockedSymmetricKey: SymmetricKey? {
        lock.lock()
        defer { lock.unlock() }
        return volatileSessionKey
    }

    /// Temporarily loads the Everyday Keychain vault key strictly for the duration of a background sync operation,
    /// wiping `volatileSessionKey` back to `nil` on exit if the interactive UI session was locked.
    public func withEphemeralSyncUnlockIfAvailable<T>(_ body: () throws -> T) rethrows -> T {
        let hadSessionKey: Bool = {
            lock.lock()
            defer { lock.unlock() }
            return volatileSessionKey != nil
        }()
        if !hadSessionKey, !isRAMOnlyPassphraseMode {
            _ = try? loadEverydayKeyIntoVolatileSession()
        }
        defer {
            if !hadSessionKey {
                lockVolatileSession()
            }
        }
        return try body()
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
        try store.deleteData(account: rawDEKAccount)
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
        try store.deleteData(account: rawDEKAccount)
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
        try store.deleteData(account: rawDEKAccount)
        try persistVerifierLocked(for: derived)
        volatileSessionKey = derived
        return canonical
    }

    /// Provisions a 256-bit DEK unpacked from an authenticated `.curioarchive` restore onto a fresh device (without overwriting a conflicting local vault key).
    public func importRestoredArchiveDEK(_ rawDEK: Data) throws {
        guard rawDEK.count == 32 else {
            throw CurioSecurityError.invalidKeyData
        }
        let candidate = SymmetricKey(data: rawDEK)
        lock.lock()
        defer { lock.unlock() }

        if let existingVerifier = try store.readData(account: verifierAccount), !existingVerifier.isEmpty {
            let expected = computeVerifierTag(for: candidate)
            guard expected == existingVerifier else {
                // Local vault already holds a different key; keep existing key untouched
                return
            }
            volatileSessionKey = candidate
            return
        }
        if !store.hasAccount(wrappedDEKAccount) && !store.hasAccount(recoveryKeyAccount) {
            try store.writeData(rawDEK, account: rawDEKAccount)
        }
        try persistVerifierLocked(for: candidate)
        volatileSessionKey = candidate
    }

    /// Installs an ephemeral session DEK granted during a RAM-Only Passphrase peer handshake (`vaultRawDEK`), without writing unwrapped bytes to disk.
    public func acceptEphemeralPeerDEK(_ rawDEK: Data) throws {
        guard rawDEK.count == 32 else {
            throw CurioSecurityError.invalidKeyData
        }
        let candidate = SymmetricKey(data: rawDEK)
        lock.lock()
        defer { lock.unlock() }

        if let existingVerifier = try store.readData(account: verifierAccount), !existingVerifier.isEmpty {
            let expected = computeVerifierTag(for: candidate)
            guard expected == existingVerifier else {
                throw CurioSecurityError.invalidRecoveryKey
            }
        } else {
            try persistVerifierLocked(for: candidate)
        }
        volatileSessionKey = candidate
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
        guard let key = unlockedSymmetricKey else {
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
        if let existing = unlockedSymmetricKey {
            return existing
        }
        if let loaded = try loadEverydayKeyIntoVolatileSession() {
            return loaded
        }
        if isRAMOnlyPassphraseMode {
            throw CurioSecurityError.vaultLocked
        }
        _ = try ensureProvisionedAndReadRecoveryKey()
        guard let provisioned = unlockedSymmetricKey else {
            throw CurioSecurityError.vaultLocked
        }
        return provisioned
    }

    private func loadEverydayKeyIntoVolatileSession() throws -> SymmetricKey? {
        lock.lock()
        defer { lock.unlock() }

        if let memKey = volatileSessionKey {
            return memKey
        }
        if store.hasAccount(recoveryKeyAccount),
           let storedRecovery = try store.readData(account: recoveryKeyAccount),
           let recoveryStr = String(data: storedRecovery, encoding: .utf8),
           let derived = try? CrockfordRecoveryKey.deriveVaultSymmetricKey(fromRecoveryKey: recoveryStr) {
            volatileSessionKey = derived
            return derived
        }
        if store.hasAccount(rawDEKAccount),
           let rawDEK = try store.readData(account: rawDEKAccount),
           rawDEK.count == 32 {
            let derived = SymmetricKey(data: rawDEK)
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
    case googleBooks = "api.googlebooks.key"
    case catalogProxyBaseURL = "api.proxy.base_url"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .tmdb: return "TMDB API Read Token / Key"
        case .brandfetchClientID: return "Brandfetch Client ID / Logo.dev Key"
        case .braveSearch: return "Web Image Search API Key"
        case .discogs: return "Discogs Personal Access Token"
        case .googleBooks: return "Google Books API Key"
        case .catalogProxyBaseURL: return "Cloudflare Worker Proxy Base URL"
        }
    }
}

/// AES-GCM 256-bit authenticated field encryption derived via `HKDF<SHA256>` from the 256-bit Vault DEK (`"curio.vault.hkdf.v2"`),
/// binding `(collectionID, docID, fieldID)` as AAD while retaining lossless local read fallback for `"curio.master.aes256.v1"`.
public struct SecretFieldCipher: Sendable {
    private let store: SecretStoreProtocol
    private let vaultKeyManager: CurioVaultKeyManager?
    private let legacyMasterKeyAccount = "curio.master.aes256.v1"
    private let standaloneRecoveryKeyAccount = "curio.vault.recovery_key.v1"
    private let standaloneRawDEKAccount = "curio.vault.raw_dek.v1"

    public static let vaultHKDFKeyIdentifier = "curio.vault.hkdf.v2"
    public static let demoShowcaseKeyIdentifier = "curio.demo.showcase"

    public init(
        store: SecretStoreProtocol = KeychainSecretStore(),
        vaultKeyManager: CurioVaultKeyManager? = nil
    ) {
        self.store = store
        self.vaultKeyManager = vaultKeyManager
    }

    private static func deriveHKDFSecretFieldKey(from vaultDEK: SymmetricKey) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: vaultDEK,
            salt: Data("curio.secret.hkdf.salt.v2".utf8),
            info: Data("curio.secret.field.key.v2".utf8),
            outputByteCount: 32
        )
    }

    private static func v2AAD(collectionID: UUID, docID: UUID?, fieldID: UUID) -> Data {
        let docComponent = docID?.uuidString ?? "*"
        return Data("curio.secret.v2:\(collectionID.uuidString):\(docComponent):\(fieldID.uuidString)".utf8)
    }

    private func resolveVaultSecretFieldKey(createIfMissing: Bool) throws -> SymmetricKey {
        if let mgr = vaultKeyManager {
            if let mem = mgr.unlockedSymmetricKey {
                return Self.deriveHKDFSecretFieldKey(from: mem)
            }
            if createIfMissing {
                let resolved = try mgr.resolveOrCreateActiveKey()
                return Self.deriveHKDFSecretFieldKey(from: resolved)
            }
            throw CurioSecurityError.vaultLocked
        }

        if store.hasAccount(standaloneRecoveryKeyAccount),
           let data = try store.readData(account: standaloneRecoveryKeyAccount),
           let str = String(data: data, encoding: .utf8) {
            let dek = try CrockfordRecoveryKey.deriveVaultSymmetricKey(fromRecoveryKey: str)
            return Self.deriveHKDFSecretFieldKey(from: dek)
        }
        if store.hasAccount(standaloneRawDEKAccount),
           let raw = try store.readData(account: standaloneRawDEKAccount),
           raw.count == 32 {
            return Self.deriveHKDFSecretFieldKey(from: SymmetricKey(data: raw))
        }
        guard createIfMissing else {
            throw CurioSecurityError.vaultLocked
        }
        let freshFormatted = try CrockfordRecoveryKey.generateFormattedKey()
        let dek = try CrockfordRecoveryKey.deriveVaultSymmetricKey(fromRecoveryKey: freshFormatted)
        // Single atomic write (`writeDataCalls == 1`) when `SecretFieldCipher` is used standalone
        try store.writeData(Data(freshFormatted.utf8), account: standaloneRecoveryKeyAccount)
        return Self.deriveHKDFSecretFieldKey(from: dek)
    }

    private func loadLegacyV1MasterKey() throws -> SymmetricKey {
        guard store.hasAccount(legacyMasterKeyAccount),
              let existing = try store.readData(account: legacyMasterKeyAccount),
              existing.count == 32 else {
            throw CurioSecurityError.decryptionFailed
        }
        return SymmetricKey(data: existing)
    }

    public func encrypt(
        plaintext: String,
        collectionID: UUID,
        fieldID: UUID,
        docID: UUID? = nil
    ) throws -> EncryptedSecretEnvelope {
        let key = try resolveVaultSecretFieldKey(createIfMissing: true)
        let aad = Self.v2AAD(collectionID: collectionID, docID: docID, fieldID: fieldID)
        let sealed = try AES.GCM.seal(Data(plaintext.utf8), using: key, authenticating: aad)
        guard let combined = sealed.combined else {
            throw CurioSecurityError.encryptionFailed
        }
        return EncryptedSecretEnvelope(
            combinedCiphertextBase64: combined.base64EncodedString(),
            keyIdentifier: Self.vaultHKDFKeyIdentifier
        )
    }

    public func decrypt(
        envelope: EncryptedSecretEnvelope,
        collectionID: UUID,
        fieldID: UUID,
        docID: UUID? = nil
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

        if envelope.keyIdentifier == Self.vaultHKDFKeyIdentifier {
            let key = try resolveVaultSecretFieldKey(createIfMissing: false)
            let box = try? AES.GCM.SealedBox(combined: combined)
            guard let sealedBox = box else {
                throw CurioSecurityError.decryptionFailed
            }
            var candidateAADs: [Data] = [Self.v2AAD(collectionID: collectionID, docID: docID, fieldID: fieldID)]
            if docID != nil {
                candidateAADs.append(Self.v2AAD(collectionID: collectionID, docID: nil, fieldID: fieldID))
            }
            for aad in candidateAADs {
                if let clear = try? AES.GCM.open(sealedBox, using: key, authenticating: aad),
                   let str = String(data: clear, encoding: .utf8) {
                    return str
                }
            }
            throw CurioSecurityError.decryptionFailed
        }

        // Lossless local v1 read fallback (`"curio.master.aes256.v1"` / `"curio.default.aes256"`)
        let legacyKey = try loadLegacyV1MasterKey()
        let legacyAAD = Data("\(collectionID.uuidString):\(fieldID.uuidString)".utf8)
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            let data = try AES.GCM.open(box, using: legacyKey, authenticating: legacyAAD)
            guard let str = String(data: data, encoding: .utf8) else {
                throw CurioSecurityError.decryptionFailed
            }
            return str
        } catch {
            throw CurioSecurityError.decryptionFailed
        }
    }

    /// Re-encrypts `.secret` and `.group([.secret])` envelopes when duplicating or moving a document across collections/fields/IDs,
    /// upgrading legacy v1 secrets to `"curio.vault.hkdf.v2"` and scrubbing any un-decryptable ciphertexts to `.empty`.
    public func rebindSecretValue(
        _ value: FieldValue,
        fromCollectionID: UUID,
        fromDocID: UUID?,
        fromFieldID: UUID,
        toCollectionID: UUID,
        toDocID: UUID,
        toFieldID: UUID
    ) -> FieldValue {
        switch value {
        case .secret(let env):
            if env.keyIdentifier == Self.demoShowcaseKeyIdentifier && fromCollectionID == toCollectionID && fromFieldID == toFieldID {
                return .secret(env)
            }
            guard let plain = try? decrypt(envelope: env, collectionID: fromCollectionID, fieldID: fromFieldID, docID: fromDocID),
                  let reEncrypted = try? encrypt(plaintext: plain, collectionID: toCollectionID, fieldID: toFieldID, docID: toDocID) else {
                return .empty
            }
            return .secret(reEncrypted)

        case .group(let items):
            var reboundItems: [FieldValue] = []
            reboundItems.reserveCapacity(items.count)
            for item in items {
                if case .secret = item {
                    reboundItems.append(
                        rebindSecretValue(
                            item,
                            fromCollectionID: fromCollectionID,
                            fromDocID: fromDocID,
                            fromFieldID: fromFieldID,
                            toCollectionID: toCollectionID,
                            toDocID: toDocID,
                            toFieldID: toFieldID
                        )
                    )
                } else {
                    reboundItems.append(item)
                }
            }
            return reboundItems.allSatisfy(\.isEmpty) ? .empty : .group(reboundItems)

        default:
            return value
        }
    }

    /// Re-encrypts `.secret` and `.group([.secret])` envelopes from an imported `.curioarchive`'s source Vault DEK
    /// onto this device's active local Vault DEK so cross-device restores remain decryptable without split-key corruption.
    public func reencryptArchiveSecretValue(
        _ value: FieldValue,
        sourceVaultDEK: SymmetricKey,
        collectionID: UUID,
        docID: UUID,
        fieldID: UUID
    ) throws -> FieldValue {
        let sourceHKDF = Self.deriveHKDFSecretFieldKey(from: sourceVaultDEK)

        func rewrap(_ env: EncryptedSecretEnvelope) throws -> FieldValue {
            if env.keyIdentifier == Self.demoShowcaseKeyIdentifier {
                return .secret(env)
            }
            if env.keyIdentifier == Self.vaultHKDFKeyIdentifier,
               let combined = Data(base64Encoded: env.combinedCiphertextBase64),
               let sealedBox = try? AES.GCM.SealedBox(combined: combined) {
                let candidateAADs = [
                    Self.v2AAD(collectionID: collectionID, docID: docID, fieldID: fieldID),
                    Self.v2AAD(collectionID: collectionID, docID: nil, fieldID: fieldID)
                ]
                for aad in candidateAADs {
                    if let clear = try? AES.GCM.open(sealedBox, using: sourceHKDF, authenticating: aad),
                       let plain = String(data: clear, encoding: .utf8) {
                        let rebound = try encrypt(
                            plaintext: plain,
                            collectionID: collectionID,
                            fieldID: fieldID,
                            docID: docID
                        )
                        return .secret(rebound)
                    }
                }
            }
            if let alreadyLocalPlain = try? decrypt(
                envelope: env,
                collectionID: collectionID,
                fieldID: fieldID,
                docID: docID
            ) {
                let rebound = try encrypt(
                    plaintext: alreadyLocalPlain,
                    collectionID: collectionID,
                    fieldID: fieldID,
                    docID: docID
                )
                return .secret(rebound)
            }
            throw CurioSecurityError.decryptionFailed
        }

        switch value {
        case .secret(let env):
            return try rewrap(env)
        case .group(let items):
            var out: [FieldValue] = []
            out.reserveCapacity(items.count)
            for item in items {
                if case .secret(let env) = item {
                    out.append(try rewrap(env))
                } else {
                    out.append(item)
                }
            }
            return out.allSatisfy(\.isEmpty) ? .empty : .group(out)
        default:
            return value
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

    public static let workerProAuthAccount = "curio.pro.worker_auth.v1"
    public static let directLicenseAccount = "curio.pro.direct_license.v1"
    public static let urlAutomationTokenAccount = "curio.automation.url_token.v1"

    /// Loads the optional Pro entitlement credential (`CURIO1.` Ed25519 license or StoreKit 2 signed JWS)
    /// attached to Curio's Cloudflare Worker `/brave/images` proxy for higher Pro rate limits.
    public func loadWorkerAuthBearerToken() -> String? {
        for account in [Self.workerProAuthAccount, Self.directLicenseAccount] {
            if let data = try? store.readData(account: account),
               let token = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !token.isEmpty {
                return token
            }
        }
        return nil
    }

    /// Returns the user's Keychain-backed `curio://add?token=...` automation token, creating a 192-bit random token on first request.
    @discardableResult
    public func ensureURLAutomationToken() -> String {
        if store.hasAccount(Self.urlAutomationTokenAccount),
           let data = try? store.readData(account: Self.urlAutomationTokenAccount),
           let existing = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !existing.isEmpty {
            return existing
        }
        return rotateURLAutomationToken()
    }

    /// Generates and persists a fresh 192-bit Keychain token for headless `curio://add?token=...` automation.
    @discardableResult
    public func rotateURLAutomationToken() -> String {
        var randomBytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        let encoded = Data(randomBytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let token = "curio_url_\(encoded)"
        try? store.writeData(Data(token.utf8), account: Self.urlAutomationTokenAccount)
        return token
    }

    /// Constant-time verification of a `curio://add?token=...` query parameter against Keychain without triggering prompts if unconfigured.
    public func verifyURLAutomationToken(_ candidate: String?) -> Bool {
        guard let candidate = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
              !candidate.isEmpty,
              store.hasAccount(Self.urlAutomationTokenAccount),
              let storedData = try? store.readData(account: Self.urlAutomationTokenAccount),
              let expected = String(data: storedData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !expected.isEmpty else {
            return false
        }
        let lhs = Array(candidate.utf8)
        let rhs = Array(expected.utf8)
        guard lhs.count == rhs.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<lhs.count {
            diff |= lhs[i] ^ rhs[i]
        }
        return diff == 0
    }
}

// MARK: - NetworkBoundaryGuard (Offline Lockdown + SSRF Blocker + Ephemeral URLSession)

/// SSRF & outbound URL validator blocking Offline Mode, non-HTTPS schemes, loopback, link-local, metadata, and RFC1918 addresses.
public enum NetworkBoundaryGuard {
    public static let maxPayloadBytes = 15 * 1024 * 1024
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

    private static func validateOutgoingHTTPSURLAsync(_ url: URL, timeoutSeconds: TimeInterval) async throws {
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
        timeoutInterval: TimeInterval? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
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
            let (data, http) = try await session.bytes(for: request, streamingWith: delegate, maxPayloadBytes: maxPayloadBytes, fallbackHost: host, fallbackMethod: method)
            if let blocked = delegate.blockedError {
                throw blocked
            }
            if http.expectedContentLength > Int64(maxPayloadBytes) || data.count > maxPayloadBytes {
                policy.recordOutboundAttempt(
                    host: host,
                    method: method,
                    outcome: "Blocked (Payload > 15MB)",
                    wasBlocked: true
                )
                throw CurioSecurityError.responseTooLarge(maxPayloadBytes)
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
    private var streamingActive = false
    private var streamingCompleted = false
    private var streamingPreCancelled = false
    private var streamingMaxBytes = NetworkBoundaryGuard.maxPayloadBytes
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
        let shouldResolveRedirectDNS = (origHost == nil) || (origHost != nextHost)

        do {
            try NetworkBoundaryGuard.validateOutgoingHTTPSURL(newURL, resolveDNS: shouldResolveRedirectDNS)
        } catch let secErr as CurioSecurityError {
            recordBlockedRedirectOrPeer(
                error: secErr,
                host: nextHost ?? targetHost,
                method: method,
                outcome: "Blocked Redirect (\(secErr.localizedDescription))",
                task: task
            )
            completionHandler(nil)
            return
        } catch {
            let wrapped = CurioSecurityError.unsafeURL(error.localizedDescription)
            recordBlockedRedirectOrPeer(
                error: wrapped,
                host: nextHost ?? targetHost,
                method: method,
                outcome: "Blocked Redirect (\(error.localizedDescription))",
                task: task
            )
            completionHandler(nil)
            return
        }

        var sanitized = request
        let origScheme = response.url?.scheme?.lowercased() ?? "https"
        let nextScheme = newURL.scheme?.lowercased() ?? "https"
        let origPort = response.url?.port ?? (origScheme == "http" ? 80 : 443)
        let nextPort = newURL.port ?? (nextScheme == "http" ? 80 : 443)
        let isSameOrigin = (origScheme == nextScheme) && (origHost == nextHost) && (origPort == nextPort)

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
        completionHandler(sanitized)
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
        if http.expectedContentLength > Int64(maxBytes) {
            let err = CurioSecurityError.responseTooLarge(maxBytes)
            recordBlockedRedirectOrPeer(
                error: err,
                host: host,
                method: method,
                outcome: "Blocked (Content-Length > 15MB)",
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
        let host = dataTask.currentRequest?.url?.host?.lowercased() ?? streamingFallbackHost
        let method = dataTask.currentRequest?.httpMethod ?? streamingFallbackMethod
        if streamingBuffer.count + data.count > maxBytes {
            lock.unlock()
            let err = CurioSecurityError.responseTooLarge(maxBytes)
            recordBlockedRedirectOrPeer(
                error: err,
                host: host,
                method: method,
                outcome: "Blocked (Payload > 15MB)",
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
        let payload = streamingBuffer
        streamingBuffer = Data()
        lock.unlock()

        if let blocked {
            cont?.resume(with: .failure(blocked))
            return
        }
        if let error {
            cont?.resume(with: .failure(error))
            return
        }
        guard let resp else {
            cont?.resume(with: .failure(CurioSecurityError.unsafeURL("Invalid HTTP response.")))
            return
        }
        if resp.expectedContentLength > Int64(maxBytes) || payload.count > maxBytes {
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


