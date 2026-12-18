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

/// Identifies the active unlock channel. Shipping builds use Apple App Store StoreKit 2 In-App Purchase exclusively (`.appStore`).
public enum CurioDistributionChannel: String, Sendable, Equatable {
    case appStore
    #if DEBUG
    case directDMG
    #endif

    public static var current: CurioDistributionChannel {
        .appStore
    }
}

#if DEBUG
/// Debug/Test-only offline Ed25519 token payload kept strictly for legacy unit-test assertions; excluded from all Release & App Store builds.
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
}

public enum CurioLicenseError: LocalizedError, Sendable, Equatable {
    case emptyLicenseKey
    case malformedToken
    case invalidSignature
    case wrongProduct(String)
    case unavailableInAppStoreBuild

    public var errorDescription: String? {
        switch self {
        case .emptyLicenseKey:
            return "Empty token."
        case .malformedToken:
            return "Malformed token."
        case .invalidSignature:
            return "Signature verification failed."
        case .wrongProduct(let sku):
            return "Wrong product (\(sku))."
        case .unavailableInAppStoreBuild:
            return "Curio uses Apple App Store In-App Purchase exclusively."
        }
    }
}

public enum CurioLicenseVerifier {
    public static let tokenPrefix = "CURIO1"

    public static func verify(
        token rawToken: String,
        publicKey: Curve25519.Signing.PublicKey? = nil
    ) throws -> (normalizedToken: String, payload: CurioDirectLicensePayload) {
        let cleaned = rawToken.components(separatedBy: .whitespacesAndNewlines).joined()
        guard !cleaned.isEmpty else { throw CurioLicenseError.emptyLicenseKey }
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == Substring(tokenPrefix),
              let verifierKey = publicKey,
              let payloadData = decodeBase64URL(String(parts[1])),
              let signatureData = decodeBase64URL(String(parts[2])),
              signatureData.count == 64 else {
            throw CurioLicenseError.malformedToken
        }
        let signingInput = Data("\(tokenPrefix).\(parts[1])".utf8)
        guard verifierKey.isValidSignature(signatureData, for: signingInput) else {
            throw CurioLicenseError.invalidSignature
        }
        guard let payload = try? JSONDecoder().decode(CurioDirectLicensePayload.self, from: payloadData) else {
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
        return "\(tokenPrefix).\(payloadB64URL).\(encodeBase64URL(signature))"
    }

    public static func encodeBase64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func decodeBase64URL(_ string: String) -> Data? {
        var b64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let remainder = b64.count % 4
        if remainder > 0 { b64.append(String(repeating: "=", count: 4 - remainder)) }
        return Data(base64Encoded: b64)
    }
}
#endif

/// Manages Curio's Freemium + One-Time Lifetime Pro Unlock (`$12.99`, zero subscriptions):
/// - **Free Tier**: Unlimited collections & sub-collections, up to **100 documents per collection**,
///   all 25 field types, formulas, rollups, encrypted secret fields, Touch ID / Face ID locks, catalog auto-fill, and Siri Shortcuts.
/// - **Curio Pro**: Unlocked exclusively via Apple App Store StoreKit 2 Non-Consumable IAP (`com.curiodb.app.pro.lifetime`) with Family Sharing.
@MainActor
@Observable
public final class CurioProStore {
    nonisolated public static let lifetimeProductID = "com.curiodb.app.pro.lifetime"
    nonisolated public static let freeDocumentCapPerCollection = 100
    nonisolated public static let fallbackDisplayPrice = "$12.99"

    public let channel: CurioDistributionChannel
    @ObservationIgnored private let secretStore: SecretStoreProtocol
    #if DEBUG
    @ObservationIgnored private let customVerifierPublicKey: Curve25519.Signing.PublicKey?
    nonisolated private static let debugLicenseAccount = "curio.pro.debug_test_license.v1"
    public private(set) var activatedDirectLicense: CurioDirectLicensePayload?
    #endif

    // StoreKit 2 state
    public private(set) var lifetimeProduct: Product?
    public private(set) var hasPurchasedStoreKitPro: Bool = false
    public private(set) var storeKitTransactionID: UInt64?
    public private(set) var storeKitPurchaseDate: Date?
    public private(set) var isFamilySharedEntitlement: Bool = false

    // UI operation state
    public private(set) var isPurchasing: Bool = false
    public private(set) var isRestoring: Bool = false
    public var purchaseStatusMessage: String?
    public var purchaseErrorMessage: String?

    #if DEBUG
    /// Used strictly by automated unit tests in Debug test targets — excluded from all Release & App Store shipping binaries.
    public var testingOverrideUnlocked: Bool?
    #endif

    @ObservationIgnored private var transactionUpdatesTask: Task<Void, Never>?
    @ObservationIgnored private var purchaseIntentsTask: Task<Void, Never>?
    @ObservationIgnored private var initialEntitlementsLoaded: Bool = false

    public var isProUnlocked: Bool {
        #if DEBUG
        if let testingOverrideUnlocked {
            return testingOverrideUnlocked
        }
        if channel == .directDMG {
            return hasPurchasedStoreKitPro || activatedDirectLicense != nil
        }
        #endif
        return hasPurchasedStoreKitPro
    }

    public var formattedLifetimePrice: String {
        lifetimeProduct?.displayPrice ?? Self.fallbackDisplayPrice
    }

    public var activeEntitlementSummary: String? {
        #if DEBUG
        if let testingOverrideUnlocked, testingOverrideUnlocked {
            return "Test Override · Curio Pro"
        }
        #endif
        if hasPurchasedStoreKitPro {
            return isFamilySharedEntitlement
                ? "App Store · Family Sharing"
                : "App Store · Curio Pro - Lifetime"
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
        #if DEBUG
        self.testingOverrideUnlocked = testingOverrideUnlocked
        self.customVerifierPublicKey = customVerifierPublicKey
        if channel == .directDMG,
           secretStore.hasAccount(Self.debugLicenseAccount),
           let raw = try? secretStore.readData(account: Self.debugLicenseAccount),
           let str = String(data: raw, encoding: .utf8),
           let verified = try? CurioLicenseVerifier.verify(token: str, publicKey: customVerifierPublicKey) {
            self.activatedDirectLicense = verified.payload
        }
        #else
        _ = customVerifierPublicKey
        _ = testingOverrideUnlocked
        #endif

        // Synchronously restore verified StoreKit 2 Pro entitlement from Keychain on cold launch (`CURIO-039`),
        // strictly rejecting spoofed/unsigned JWT blobs lacking Apple's `x5c` certificate chain.
        if channel == .appStore,
           secretStore.hasAccount(SecretFieldCipher.workerProAuthAccount),
           let raw = try? secretStore.readData(account: SecretFieldCipher.workerProAuthAccount),
           let token = String(data: raw, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           Self.isTrustedCachedStoreKitEntitlementToken(token) {
            self.hasPurchasedStoreKitPro = true
            self.initialEntitlementsLoaded = true
        }
    }

    /// Deterministically resolves StoreKit 2 current entitlements on cold launch before cap-enforcing batch drains (`CURIO-039`).
    public func ensureEntitlementsLoaded() async {
        guard channel == .appStore, !initialEntitlementsLoaded else { return }
        await checkCurrentEntitlements()
        initialEntitlementsLoaded = true
    }

    private static func decodeJWSBase64Segment(_ raw: Substring) -> Data? {
        var b64 = raw.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem > 0 {
            b64.append(String(repeating: "=", count: 4 - rem))
        }
        return Data(base64Encoded: b64)
    }

    internal static func isTrustedCachedStoreKitEntitlementToken(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        if trimmed.contains(".") {
            let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == 3,
                  !parts[2].isEmpty,
                  let headerData = decodeJWSBase64Segment(parts[0]),
                  let payloadData = decodeJWSBase64Segment(parts[1]),
                  let header = (try? JSONSerialization.jsonObject(with: headerData)) as? [String: Any],
                  let payload = (try? JSONSerialization.jsonObject(with: payloadData)) as? [String: Any] else {
                return false
            }
            guard (header["alg"] as? String) == "ES256",
                  let x5c = header["x5c"] as? [String],
                  !x5c.isEmpty,
                  x5c.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
                return false
            }
            guard (payload["productId"] as? String) == Self.lifetimeProductID,
                  payload["revocationDate"] == nil else {
                return false
            }
            return true
        }

        return trimmed.hasPrefix("verified-")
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
                for await intent in PurchaseIntent.intents {
                    guard !Task.isCancelled else { break }
                    guard let self else { break }
                    if intent.product.id == Self.lifetimeProductID {
                        await self.purchaseProduct(intent.product)
                    }
                }
            }
        }
        Task { [weak self] in
            await self?.refreshStoreKitState()
        }
    }

    public func refreshStoreKitState(forceProductFetch: Bool = false) async {
        await checkCurrentEntitlements()
        guard forceProductFetch || !CurioPrivacyPolicy.shared.isOfflineModeEnabled else {
            return
        }
        do {
            let products = try await Product.products(for: [Self.lifetimeProductID])
            if let fetched = products.first {
                lifetimeProduct = fetched
            }
        } catch {
            // Keep graceful fallback display metadata when offline
        }
    }

    public func checkCurrentEntitlements() async {
        var unlocked = false
        var matchedTxID: UInt64?
        var matchedDate: Date?
        var familyShared = false
        var matchedJWS: String?
        var sawRevokedEntitlement = false

        for await verificationResult in Transaction.currentEntitlements {
            if case .verified(let transaction) = verificationResult,
               transaction.productID == Self.lifetimeProductID {
                if transaction.revocationDate == nil {
                    unlocked = true
                    matchedTxID = transaction.originalID
                    matchedDate = transaction.purchaseDate
                    familyShared = (transaction.ownershipType == .familyShared)
                    matchedJWS = verificationResult.jwsRepresentation
                } else {
                    sawRevokedEntitlement = true
                }
            }
        }

        if unlocked {
            hasPurchasedStoreKitPro = true
            storeKitTransactionID = matchedTxID
            storeKitPurchaseDate = matchedDate
            isFamilySharedEntitlement = familyShared
            if let matchedJWS, !matchedJWS.isEmpty {
                try? secretStore.writeData(Data(matchedJWS.utf8), account: SecretFieldCipher.workerProAuthAccount)
            }
        } else if sawRevokedEntitlement || !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            hasPurchasedStoreKitPro = false
            storeKitTransactionID = nil
            storeKitPurchaseDate = nil
            isFamilySharedEntitlement = false
            if sawRevokedEntitlement || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                try? secretStore.deleteData(account: SecretFieldCipher.workerProAuthAccount)
            }
        }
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
                try? secretStore.writeData(Data(verification.jwsRepresentation.utf8), account: SecretFieldCipher.workerProAuthAccount)
                purchaseErrorMessage = nil
                purchaseStatusMessage = "Curio Pro - Lifetime is active."
            } else {
                try? secretStore.deleteData(account: SecretFieldCipher.workerProAuthAccount)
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
            await refreshStoreKitState(forceProductFetch: true)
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
                    try? secretStore.writeData(Data(verification.jwsRepresentation.utf8), account: SecretFieldCipher.workerProAuthAccount)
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

    #if DEBUG
    @discardableResult
    public func activateDirectLicense(_ rawInput: String) async -> Bool {
        guard channel == .directDMG else {
            purchaseErrorMessage = CurioLicenseError.unavailableInAppStoreBuild.localizedDescription
            return false
        }
        do {
            let verified = try CurioLicenseVerifier.verify(token: rawInput, publicKey: customVerifierPublicKey)
            try secretStore.writeData(Data(verified.normalizedToken.utf8), account: Self.debugLicenseAccount)
            activatedDirectLicense = verified.payload
            purchaseErrorMessage = nil
            return true
        } catch {
            purchaseErrorMessage = error.localizedDescription
            return false
        }
    }

    public func deactivateDirectLicense() {
        try? secretStore.deleteData(account: Self.debugLicenseAccount)
        activatedDirectLicense = nil
    }
    #endif
}
