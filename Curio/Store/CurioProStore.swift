#if os(macOS)
import AppKit
#else
import UIKit
#endif
import CryptoKit
import CurioCore
import Foundation
import Observation
import StoreKit

/// Identifies how this copy of Curio was distributed so each edition uses its compliant unlock mechanism:
/// - `.appStore`: Mac/iOS App Store build — uses StoreKit 2 In-App Purchase exclusively (App Review Guideline 3.1.1 compliant; zero external links or license inputs).
/// - `.directDMG`: Website `.dmg` download — free download (100 docs/collection), unlocked via online checkout + Ed25519-signed license key stored in Keychain.
public enum CurioDistributionChannel: String, Sendable, Equatable {
    case appStore
    case directDMG

    public static var current: CurioDistributionChannel {
        #if CURIO_APP_STORE || !os(macOS)
        return .appStore
        #else
        if let receiptURL = Bundle.main.appStoreReceiptURL,
           receiptURL.path.contains("_MASReceipt"),
           FileManager.default.fileExists(atPath: receiptURL.path) {
            return .appStore
        }
        return .directDMG
        #endif
    }
}

/// Cryptographically signed payload embedded inside a Direct `.dmg` Lifetime Pro license (`CURIO1.<payload>.<sig>`).
public struct CurioDirectLicensePayload: Codable, Sendable, Equatable {
    public let licenseID: String
    public let purchaserEmail: String
    public let productID: String
    public let edition: String
    public let issuedAt: TimeInterval

    public init(
        licenseID: String,
        purchaserEmail: String,
        productID: String = CurioProStore.lifetimeProductID,
        edition: String = "lifetime",
        issuedAt: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.licenseID = licenseID
        self.purchaserEmail = purchaserEmail
        self.productID = productID
        self.edition = edition
        self.issuedAt = issuedAt
    }

    public var issuedDate: Date {
        Date(timeIntervalSince1970: issuedAt)
    }
}

public enum CurioLicenseError: LocalizedError, Sendable, Equatable {
    case emptyLicenseKey
    case malformedToken
    case invalidSignature
    case wrongProduct(String)
    case activationServerError(String)
    case unavailableInAppStoreBuild

    public var errorDescription: String? {
        switch self {
        case .emptyLicenseKey:
            return "Enter your Curio Pro license key to activate."
        case .malformedToken:
            return "That license key appears incomplete. Copy the full CURIO1-... key from your receipt."
        case .invalidSignature:
            return "License signature verification failed. Check that no characters were cut off."
        case .wrongProduct(let sku):
            return "This license key belongs to a different product (\(sku))."
        case .activationServerError(let reason):
            return reason
        case .unavailableInAppStoreBuild:
            return "Mac App Store builds use Apple In-App Purchase."
        }
    }
}

/// Verifies (and in tests/CLI, signs) offline-capable Ed25519 `CURIO1.<payload>.<signature>` license tokens.
public enum CurioLicenseVerifier {
    public static let tokenPrefix = "CURIO1"
    /// Production Ed25519 public key (32 bytes, Base64). Corresponding private key lives exclusively on the checkout webhook server.
    public static let defaultPublicKeyBase64 = "y8Ri+2jQBZpe1til7vqediXMBrHyb012GFJX1Sh7yL8="

    public static func defaultPublicKey() throws -> Curve25519.Signing.PublicKey {
        guard let raw = Data(base64Encoded: defaultPublicKeyBase64), raw.count == 32 else {
            throw CurioSecurityError.invalidKeyData
        }
        return try Curve25519.Signing.PublicKey(rawRepresentation: raw)
    }

    public static func verify(
        token rawToken: String,
        publicKey: Curve25519.Signing.PublicKey? = nil
    ) throws -> (normalizedToken: String, payload: CurioDirectLicensePayload) {
        let cleaned = rawToken
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
        guard !cleaned.isEmpty else {
            throw CurioLicenseError.emptyLicenseKey
        }

        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == Substring(tokenPrefix) else {
            throw CurioLicenseError.malformedToken
        }

        let payloadB64URL = String(parts[1])
        let sigB64URL = String(parts[2])

        guard let payloadData = decodeBase64URL(payloadB64URL),
              let signatureData = decodeBase64URL(sigB64URL),
              signatureData.count == 64 else {
            throw CurioLicenseError.malformedToken
        }

        let signingInput = Data("\(tokenPrefix).\(payloadB64URL)".utf8)
        let verifierKey = try publicKey ?? defaultPublicKey()

        guard verifierKey.isValidSignature(signatureData, for: signingInput) else {
            throw CurioLicenseError.invalidSignature
        }

        let payload: CurioDirectLicensePayload
        do {
            payload = try JSONDecoder().decode(CurioDirectLicensePayload.self, from: payloadData)
        } catch {
            throw CurioLicenseError.malformedToken
        }

        guard payload.productID == CurioProStore.lifetimeProductID else {
            throw CurioLicenseError.wrongProduct(payload.productID)
        }

        return (cleaned, payload)
    }

    public static func sign(
        payload: CurioDirectLicensePayload,
        privateKey: Curve25519.Signing.PrivateKey
    ) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payloadData = try encoder.encode(payload)
        let payloadB64URL = encodeBase64URL(payloadData)
        let signingInput = Data("\(tokenPrefix).\(payloadB64URL)".utf8)
        let signature = try privateKey.signature(for: signingInput)
        let sigB64URL = encodeBase64URL(signature)
        return "\(tokenPrefix).\(payloadB64URL).\(sigB64URL)"
    }

    public static func encodeBase64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func decodeBase64URL(_ string: String) -> Data? {
        var b64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = b64.count % 4
        if remainder > 0 {
            b64.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: b64)
    }
}

/// Manages Curio's Freemium + One-Time Lifetime Pro Unlock (`$12.99`, zero subscriptions):
/// - **Free Tier (Both Mac App Store & Direct `.dmg`)**: Unlimited collections & sub-collections, up to **100 documents per collection**,
///   all 22 field types, formulas, rollups, encrypted secret fields, Touch ID locks, catalog auto-fill, and Siri Shortcuts included.
/// - **Mac App Store Edition (`.appStore`)**: Unlocks strictly via StoreKit 2 Non-Consumable IAP (`com.curiodb.app.pro.lifetime`) with Family Sharing.
/// - **Direct `.dmg` Edition (`.directDMG`)**: Unlocks via online web checkout + Ed25519-signed license key (`CURIO1-...`) stored in Keychain.
@MainActor
@Observable
public final class CurioProStore {
    nonisolated public static let lifetimeProductID = "com.curiodb.app.pro.lifetime"
    nonisolated public static let freeDocumentCapPerCollection = 100
    nonisolated public static let fallbackDisplayPrice = "$12.99"
    nonisolated public static let keychainLicenseAccount = "curio.pro.direct_license.v1"

    #if !CURIO_APP_STORE
    nonisolated public static let directCheckoutURL = URL(string: "https://curiodb.app/pricing.html#checkout")!
    nonisolated public static let directActivationEndpoint = URL(string: "https://curiodb.app/api/licenses/activate")!
    #endif

    public let channel: CurioDistributionChannel
    private let secretStore: SecretStoreProtocol
    private let customVerifierPublicKey: Curve25519.Signing.PublicKey?

    // StoreKit 2 state
    public private(set) var lifetimeProduct: Product?
    public private(set) var hasPurchasedStoreKitPro: Bool = false
    public private(set) var storeKitTransactionID: UInt64?
    public private(set) var storeKitPurchaseDate: Date?
    public private(set) var isFamilySharedEntitlement: Bool = false

    // Direct .dmg license state
    public private(set) var activatedDirectLicense: CurioDirectLicensePayload?

    // UI operation state
    public private(set) var isPurchasing: Bool = false
    public private(set) var isRestoring: Bool = false
    public private(set) var isActivatingLicense: Bool = false
    public var purchaseStatusMessage: String?
    public var purchaseErrorMessage: String?

    /// Used strictly by automated unit tests (and `#if DEBUG` QA simulation) — nil in production user sessions.
    public var testingOverrideUnlocked: Bool?

    @ObservationIgnored private var transactionUpdatesTask: Task<Void, Never>?
    @ObservationIgnored private var purchaseIntentsTask: Task<Void, Never>?

    public var isProUnlocked: Bool {
        if let testingOverrideUnlocked {
            return testingOverrideUnlocked
        }
        switch channel {
        case .appStore:
            return hasPurchasedStoreKitPro
        case .directDMG:
            return hasPurchasedStoreKitPro || activatedDirectLicense != nil
        }
    }

    public var formattedLifetimePrice: String {
        switch channel {
        case .appStore:
            return lifetimeProduct?.displayPrice ?? Self.fallbackDisplayPrice
        case .directDMG:
            return Self.fallbackDisplayPrice
        }
    }

    public var activeEntitlementSummary: String? {
        if let testingOverrideUnlocked, testingOverrideUnlocked {
            return "Test Override · Curio Pro"
        }
        if hasPurchasedStoreKitPro {
            return isFamilySharedEntitlement
                ? "App Store · Family Sharing"
                : "App Store · Curio Pro - Lifetime"
        }
        if let license = activatedDirectLicense {
            return "Direct License · \(license.purchaserEmail)"
        }
        return nil
    }

    public init(
        channel: CurioDistributionChannel = .current,
        secretStore: SecretStoreProtocol = KeychainSecretStore(),
        customVerifierPublicKey: Curve25519.Signing.PublicKey? = nil,
        testingOverrideUnlocked: Bool? = nil
    ) {
        self.channel = channel
        self.secretStore = secretStore
        self.customVerifierPublicKey = customVerifierPublicKey
        self.testingOverrideUnlocked = testingOverrideUnlocked

        if channel == .directDMG {
            loadPersistedDirectLicense()
        }
    }

    deinit {
        transactionUpdatesTask?.cancel()
        purchaseIntentsTask?.cancel()
    }

    public func canInsertDocuments(currentCountInCollection: Int, adding: Int = 1) -> Bool {
        if isProUnlocked { return true }
        return (currentCountInCollection + adding) <= Self.freeDocumentCapPerCollection
    }

    public func remainingFreeDocuments(currentCountInCollection: Int) -> Int {
        max(0, Self.freeDocumentCapPerCollection - currentCountInCollection)
    }

    // MARK: - StoreKit 2 Lifecycle & Purchase Flow

    /// Starts long-lived StoreKit 2 listeners for `Transaction.updates`, App Store `PurchaseIntent.intents` (Promoted IAP),
    /// and refreshes current entitlements. Safe to call multiple times (idempotent).
    public func startLifecycleListeners() {
        guard channel == .appStore,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }
        if transactionUpdatesTask == nil {
            transactionUpdatesTask = Task(priority: .utility) { [weak self] in
                for await verification in Transaction.updates {
                    guard !Task.isCancelled else { break }
                    await self?.processTransactionVerification(verification)
                }
            }
        }
        if purchaseIntentsTask == nil {
            purchaseIntentsTask = Task(priority: .utility) { [weak self] in
                if #available(macOS 14.4, *) {
                    for await intent in PurchaseIntent.intents {
                        guard !Task.isCancelled else { break }
                        guard let self else { break }
                        if intent.product.id == Self.lifetimeProductID {
                            await self.purchaseProduct(intent.product)
                        }
                    }
                }
            }
        }
        Task { [weak self] in
            await self?.refreshStoreKitState()
        }
    }

    public func refreshStoreKitState() async {
        do {
            let products = try await Product.products(for: [Self.lifetimeProductID])
            if let fetched = products.first {
                lifetimeProduct = fetched
            }
        } catch {
            // Keep graceful fallback display metadata when offline
        }
        await checkCurrentEntitlements()
    }

    public func checkCurrentEntitlements() async {
        var unlocked = false
        var matchedTxID: UInt64?
        var matchedDate: Date?
        var familyShared = false

        for await verificationResult in Transaction.currentEntitlements {
            if case .verified(let transaction) = verificationResult,
               transaction.productID == Self.lifetimeProductID,
               transaction.revocationDate == nil {
                unlocked = true
                matchedTxID = transaction.originalID
                matchedDate = transaction.purchaseDate
                familyShared = (transaction.ownershipType == .familyShared)
            }
        }

        hasPurchasedStoreKitPro = unlocked
        storeKitTransactionID = matchedTxID
        storeKitPurchaseDate = matchedDate
        isFamilySharedEntitlement = familyShared
    }

    private func processTransactionVerification(_ verification: VerificationResult<Transaction>) async {
        switch verification {
        case .verified(let transaction):
            guard transaction.productID == Self.lifetimeProductID else {
                await transaction.finish()
                return
            }
            if transaction.revocationDate == nil {
                hasPurchasedStoreKitPro = true
                storeKitTransactionID = transaction.originalID
                storeKitPurchaseDate = transaction.purchaseDate
                isFamilySharedEntitlement = (transaction.ownershipType == .familyShared)
                purchaseErrorMessage = nil
                purchaseStatusMessage = "Curio Pro - Lifetime is active."
            } else {
                await checkCurrentEntitlements()
            }
            await transaction.finish()
        case .unverified:
            purchaseErrorMessage = "App Store could not verify the transaction signature."
        }
    }

    public func purchaseLifetimeUnlock() async {
        guard !isPurchasing else { return }
        isPurchasing = true
        purchaseStatusMessage = nil
        purchaseErrorMessage = nil
        defer { isPurchasing = false }

        if lifetimeProduct == nil {
            await refreshStoreKitState()
        }

        guard let product = lifetimeProduct else {
            purchaseErrorMessage = "Unable to connect to the App Store right now. Check your internet connection and try again."
            return
        }

        await purchaseProduct(product)
    }

    private func purchaseProduct(_ product: Product) async {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    hasPurchasedStoreKitPro = true
                    storeKitTransactionID = transaction.originalID
                    storeKitPurchaseDate = transaction.purchaseDate
                    isFamilySharedEntitlement = (transaction.ownershipType == .familyShared)
                    await transaction.finish()
                    purchaseErrorMessage = nil
                    purchaseStatusMessage = "Thank you! Curio Pro - Lifetime is unlocked."
                case .unverified:
                    purchaseErrorMessage = "Purchase signature could not be verified by StoreKit."
                }
            case .userCancelled:
                break
            case .pending:
                purchaseStatusMessage = "Purchase is pending approval (such as Ask to Buy). Curio Pro will unlock automatically once approved."
            @unknown default:
                break
            }
        } catch {
            purchaseErrorMessage = error.localizedDescription
        }
    }

    public func restorePurchases() async {
        guard !isRestoring else { return }
        isRestoring = true
        purchaseStatusMessage = nil
        purchaseErrorMessage = nil
        defer { isRestoring = false }

        do {
            try await AppStore.sync()
            await checkCurrentEntitlements()
            if hasPurchasedStoreKitPro {
                purchaseStatusMessage = "Restored your Curio Pro - Lifetime purchase."
            } else {
                purchaseErrorMessage = "No previous Curio Pro purchase was found on this Apple Account."
            }
        } catch {
            purchaseErrorMessage = "Could not connect to the App Store to restore purchases."
        }
    }

    // MARK: - Direct .dmg Online Checkout & Cryptographic License Activation

    private static let defaultsLicenseTokenKey = "curio.pro.direct_license.token.v2"
    private static let defaultsLicenseMigratedKey = "curio.pro.direct_license.migrated.v2"

    private var usesKeychainFreeDefaultsStorage: Bool {
        secretStore is KeychainSecretStore
    }

    private func loadPersistedDirectLicense() {
        if usesKeychainFreeDefaultsStorage {
            if let token = UserDefaults.standard.string(forKey: Self.defaultsLicenseTokenKey),
               let verified = try? CurioLicenseVerifier.verify(token: token, publicKey: customVerifierPublicKey) {
                activatedDirectLicense = verified.payload
                return
            }
            if !UserDefaults.standard.bool(forKey: Self.defaultsLicenseMigratedKey) {
                UserDefaults.standard.set(true, forKey: Self.defaultsLicenseMigratedKey)
                if secretStore.hasAccount(Self.keychainLicenseAccount),
                   let rawData = try? secretStore.readData(account: Self.keychainLicenseAccount),
                   let token = String(data: rawData, encoding: .utf8),
                   let verified = try? CurioLicenseVerifier.verify(token: token, publicKey: customVerifierPublicKey) {
                    UserDefaults.standard.set(verified.normalizedToken, forKey: Self.defaultsLicenseTokenKey)
                    try? secretStore.deleteData(account: Self.keychainLicenseAccount)
                    activatedDirectLicense = verified.payload
                    return
                }
            }
            activatedDirectLicense = nil
            return
        }

        guard let rawData = try? secretStore.readData(account: Self.keychainLicenseAccount),
              let token = String(data: rawData, encoding: .utf8),
              let verified = try? CurioLicenseVerifier.verify(token: token, publicKey: customVerifierPublicKey) else {
            activatedDirectLicense = nil
            return
        }
        activatedDirectLicense = verified.payload
    }

    #if !CURIO_APP_STORE
    public func openDirectWebCheckout() {
        #if os(macOS)
        NSWorkspace.shared.open(Self.directCheckoutURL)
        #else
        UIApplication.shared.open(Self.directCheckoutURL)
        #endif
    }
    #endif

    /// Verifies and stores a Direct `.dmg` license token (`CURIO1-...`), or exchanges an online order code for a signed token.
    @discardableResult
    public func activateDirectLicense(_ rawInput: String) async -> Bool {
        guard channel == .directDMG else {
            purchaseErrorMessage = CurioLicenseError.unavailableInAppStoreBuild.localizedDescription
            return false
        }
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            purchaseErrorMessage = CurioLicenseError.emptyLicenseKey.localizedDescription
            return false
        }

        isActivatingLicense = true
        purchaseStatusMessage = nil
        purchaseErrorMessage = nil
        defer { isActivatingLicense = false }

        do {
            let resolvedToken: String
            #if !CURIO_APP_STORE
            if !trimmed.hasPrefix("\(CurioLicenseVerifier.tokenPrefix).") {
                resolvedToken = try await exchangeOrderCodeOnline(trimmed)
            } else {
                resolvedToken = trimmed
            }
            #else
            resolvedToken = trimmed
            #endif

            let verified = try CurioLicenseVerifier.verify(
                token: resolvedToken,
                publicKey: customVerifierPublicKey
            )
            if usesKeychainFreeDefaultsStorage {
                UserDefaults.standard.set(verified.normalizedToken, forKey: Self.defaultsLicenseTokenKey)
                UserDefaults.standard.set(true, forKey: Self.defaultsLicenseMigratedKey)
            } else {
                try secretStore.writeData(Data(verified.normalizedToken.utf8), account: Self.keychainLicenseAccount)
            }
            activatedDirectLicense = verified.payload
            purchaseStatusMessage = "Activated Curio Pro Lifetime for \(verified.payload.purchaserEmail)."
            return true
        } catch {
            purchaseErrorMessage = error.localizedDescription
            return false
        }
    }

    public func deactivateDirectLicense() {
        guard channel == .directDMG else { return }
        if usesKeychainFreeDefaultsStorage {
            UserDefaults.standard.removeObject(forKey: Self.defaultsLicenseTokenKey)
        }
        try? secretStore.deleteData(account: Self.keychainLicenseAccount)
        activatedDirectLicense = nil
        purchaseErrorMessage = nil
        purchaseStatusMessage = "Removed license key from this Mac."
    }

    #if !CURIO_APP_STORE
    private struct OnlineActivationRequest: Encodable {
        let code: String
        let productID: String
    }

    private struct OnlineActivationResponse: Decodable {
        let licenseToken: String?
        let error: String?
    }

    private func exchangeOrderCodeOnline(_ orderCode: String) async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        let session = URLSession(configuration: config)

        var request = URLRequest(url: Self.directActivationEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(
            OnlineActivationRequest(code: orderCode, productID: Self.lifetimeProductID)
        )

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw CurioLicenseError.malformedToken
        }

        guard let http = response as? HTTPURLResponse else {
            throw CurioLicenseError.activationServerError("Unexpected license server response.")
        }
        let decoded = try? JSONDecoder().decode(OnlineActivationResponse.self, from: data)
        guard (200...299).contains(http.statusCode), let token = decoded?.licenseToken, !token.isEmpty else {
            throw CurioLicenseError.activationServerError(
                decoded?.error ?? "Invalid license key. Paste the full CURIO1-... key from your email receipt."
            )
        }
        return token
    }
    #endif
}
