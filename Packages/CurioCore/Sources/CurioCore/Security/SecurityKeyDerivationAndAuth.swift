import CommonCrypto
import CryptoKit
import Foundation
import LocalAuthentication
import Security

public enum CurioSecurityError: LocalizedError, CustomLocalizedStringResourceConvertible, Sendable, Equatable {
    case invalidKeyData
    case encryptionFailed
    case decryptionFailed
    case authenticationCancelled
    case offlineModeActive
    case providerDisabled(String)
    case vaultLocked
    case invalidRecoveryKey
    case vaultKeyMismatchRequiresDestructiveReset
    case invalidBackupArchive
    case externalAccessDisabled(String)
    case unsafeURL(String)
    case blockedPrivateAddress(String)
    case responseTooLarge(Int)
    case invalidImagePayload
    case invalidAttachmentPayload
    case imageDimensionsExceeded(Int, Int)
    case pathOutsideAllowlistedVault(String)
    case missingVaultOwnershipMarker

    public var localizedStringResource: LocalizedStringResource {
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
            return "Collection is locked. Authenticate in Curio to unlock protected collections."
        case .invalidRecoveryKey:
            return "Enter a valid 28-character Curio Decryption Key."
        case .vaultKeyMismatchRequiresDestructiveReset:
            return "This Decryption Key does not match the active Vault on this device. Replacing it would make existing protected collections unreadable unless explicitly reset."
        case .invalidBackupArchive:
            return "Unable to decrypt backup archive. Verify your passphrase or Decryption Key."
        case .externalAccessDisabled(let surface):
            return "\(surface) access is currently disabled in Curio Privacy & Security."
        case .unsafeURL(let reason):
            return "Blocked unsafe URL: \(reason)"
        case .blockedPrivateAddress(let host):
            return "Blocked non-public network destination: \(host)"
        case .responseTooLarge(let limit):
            if limit >= 1024 * 1024 {
                return "Remote payload exceeded \(limit / (1024 * 1024)) MB safety limit."
            }
            return "Remote payload exceeded \(max(1, limit / 1024)) KB safety limit."
        case .invalidImagePayload:
            return "File is not a valid decodable image."
        case .invalidAttachmentPayload:
            return "File format is unsupported, corrupted, or exceeds the 50 MB attachment limit."
        case .imageDimensionsExceeded(let w, let h):
            return "Image dimensions (\(w)×\(h)) exceed decompression safety bounds."
        case .pathOutsideAllowlistedVault(let path):
            return "Refused operation outside allowlisted media vault: \(path)"
        case .missingVaultOwnershipMarker:
            return "Media vault ownership marker is missing; refusing destructive path action."
        }
    }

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
            return "Decryption key is locked. Authenticate to unlock protected collections."
        case .invalidRecoveryKey:
            return "Enter a valid 28-character Curio Decryption Key."
        case .vaultKeyMismatchRequiresDestructiveReset:
            return "This Decryption Key does not match the active Vault on this device. Replacing it would make existing protected collections unreadable unless explicitly reset."
        case .invalidBackupArchive:
            return "Unable to decrypt backup archive. Verify your passphrase or Decryption Key."
        case .externalAccessDisabled(let surface):
            return "\(surface) access is currently disabled in Curio Privacy & Security."
        case .unsafeURL(let reason):
            return "Blocked unsafe URL: \(reason)"
        case .blockedPrivateAddress(let host):
            return "Blocked non-public network destination: \(host)"
        case .responseTooLarge(let limit):
            if limit >= 1024 * 1024 {
                return "Remote payload exceeded \(limit / (1024 * 1024)) MB safety limit."
            }
            return "Remote payload exceeded \(max(1, limit / 1024)) KB safety limit."
        case .invalidImagePayload:
            return "File is not a valid decodable image."
        case .invalidAttachmentPayload:
            return "File format is unsupported, corrupted, or exceeds the 50 MB attachment limit."
        case .imageDimensionsExceeded(let w, let h):
            return "Image dimensions (\(w)×\(h)) exceed decompression safety bounds."
        case .pathOutsideAllowlistedVault(let path):
            return "Refused operation outside allowlisted media vault: \(path)"
        case .missingVaultOwnershipMarker:
            return "Media vault ownership marker is missing; refusing destructive path action."
        }
    }
}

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

public extension Notification.Name {
    static let curioOfflineModeDidChange = Notification.Name("com.curiodb.app.offlineModeDidChange")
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

public enum BiometricAuthStatus: Sendable, Equatable {
    case authenticated
    case cancelled
    case unavailable(String)
}

/// Biometric / system authentication gate for App Lock, locked collections, and encrypted field reveal.
public enum BiometricGate {
    public static var biometricDisplayName: String {
        let context = LAContext()
        var err: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err)
        switch context.biometryType {
        case .faceID:
            return "Face ID"
        case .touchID:
            return "Touch ID"
        case .opticID:
            return "Optic ID"
        case .none:
            #if os(macOS)
            return "Touch ID"
            #else
            return "Face ID"
            #endif
        @unknown default:
            return "Biometrics"
        }
    }

    public static var biometricSymbolName: String {
        let context = LAContext()
        var err: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err)
        switch context.biometryType {
        case .faceID:
            return "faceid"
        case .touchID:
            return "touchid"
        case .opticID:
            return "opticid"
        case .none:
            #if os(macOS)
            return "touchid"
            #else
            return "faceid"
            #endif
        @unknown default:
            return "lock.shield.fill"
        }
    }

    public static func authenticateWithStatus(reason: String) async -> BiometricAuthStatus {
        // 1. Prioritize direct biometrics (Face ID / Touch ID / Optic ID) first so enrolled Face ID
        //    is invoked directly (including on iOS Simulator when Features -> Face ID -> Enrolled is active).
        let bioContext = LAContext()
        var bioError: NSError?
        if bioContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &bioError) {
            do {
                let ok = try await bioContext.evaluatePolicy(
                    .deviceOwnerAuthenticationWithBiometrics,
                    localizedReason: reason
                )
                if ok {
                    return .authenticated
                }
            } catch let laError as LAError {
                switch laError.code {
                case .userCancel, .appCancel, .systemCancel:
                    return .cancelled
                default:
                    // Fall through to deviceOwnerAuthentication (passcode/password fallback) when available.
                    break
                }
            } catch {
                // Fall through to deviceOwnerAuthentication fallback.
            }
        }

        // 2. Fall back to device owner authentication (Face ID / Touch ID + device passcode / Mac login password).
        let ownerContext = LAContext()
        var ownerError: NSError?
        if ownerContext.canEvaluatePolicy(.deviceOwnerAuthentication, error: &ownerError) {
            do {
                let ok = try await ownerContext.evaluatePolicy(
                    .deviceOwnerAuthentication,
                    localizedReason: reason
                )
                return ok ? .authenticated : .cancelled
            } catch {
                return .cancelled
            }
        }

        // 3. Neither biometrics nor device passcode is enrolled on this device / simulator.
        #if targetEnvironment(simulator)
        return .unavailable("Face ID is not enrolled in Simulator. Choose Features → Face ID → Enrolled in the Simulator menu, then trigger Matching Face (⌥⌘M).")
        #elseif os(macOS)
        return .unavailable("Touch ID or a Mac login password is required in System Settings → Touch ID & Password.")
        #else
        return .unavailable("Enable Face ID & Passcode in iOS Settings to use biometric lock.")
        #endif
    }

    public static func authenticate(reason: String) async throws -> Bool {
        switch await authenticateWithStatus(reason: reason) {
        case .authenticated:
            return true
        case .cancelled, .unavailable:
            throw CurioSecurityError.authenticationCancelled
        }
    }
}
