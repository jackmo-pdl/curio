import AppIntents
import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 10. Curio Pro Lifetime Unlock Sheet

public struct CurioProPaywallSheet: View {
    @Bindable var proStore: CurioProStore
    public let activeCollectionName: String?
    public let activeCollectionDocCount: Int?

    @Environment(\.dismiss) private var dismiss

    public init(
        proStore: CurioProStore,
        activeCollectionName: String? = nil,
        activeCollectionDocCount: Int? = nil
    ) {
        self.proStore = proStore
        self.activeCollectionName = activeCollectionName
        self.activeCollectionDocCount = activeCollectionDocCount
    }

    public var body: some View {
        paywallMainBody
            .curioFlexibleSheetFrame(idealWidth: 468, idealHeight: 496)
            .task {
                if proStore.lifetimeProduct == nil {
                    await proStore.refreshStoreKitState()
                }
            }
    }

    private var paywallMainBody: some View {
        ScrollView {
            VStack(spacing: CurioFormMetrics.cardSpacing) {
                heroHeader

                if !proStore.isProUnlocked,
                   let colName = activeCollectionName,
                   let count = activeCollectionDocCount {
                    freeTierProgressCard(collectionName: colName, count: count)
                }

                benefitsCard

                if proStore.isProUnlocked {
                    activeEntitlementCard
                } else {
                    purchaseOrActivationSection
                }

                if let status = proStore.purchaseStatusMessage, !status.isEmpty {
                    feedbackBanner(message: status, isError: false)
                } else if let err = proStore.purchaseErrorMessage, !err.isEmpty {
                    feedbackBanner(message: err, isError: true)
                }

                legalFooter
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .curioFluidScroll {
            headerBar
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 14)
                .padding(.bottom, 8)
        }
    }

    private var headerBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                CurioMacToolbarIcon("xmark")
                    .frame(width: 24, height: 24)
            }
            .curioGlassButton(shape: .circle)
            .accessibilityLabel("Close Curio Pro")

            Spacer()

            if proStore.isProUnlocked {
                Text("Lifetime Active")
                    .font(CurioTypography.badge)
                    .foregroundStyle(Color(hex: "#34C759"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color(hex: "#34C759").opacity(0.14))
                    )
            }
        }
    }

    private var heroHeader: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#5856D6"), Color(hex: "#007AFF")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 52, height: 52)
                    .shadow(color: Color(hex: "#007AFF").opacity(0.24), radius: 10, x: 0, y: 4)

                Image(systemName: "crown.fill")
                    .font(CurioTypography.text(size: 23, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.top, 2)

            Text("Curio Pro")
                .font(CurioTypography.brandDisplay)
                .tracking(-0.3)

            Text(
                proStore.isProUnlocked
                    ? "Unlimited documents are unlocked across every collection."
                    : "Up to \(CurioProStore.freeDocumentCapPerCollection) documents per collection are free. Unlock unlimited documents with one lifetime purchase."
            )
            .font(CurioTypography.rowTitle)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .lineSpacing(2)
            .padding(.horizontal, 8)
        }
    }

    private func freeTierProgressCard(collectionName: String, count: Int) -> some View {
        let cap = CurioProStore.freeDocumentCapPerCollection
        let clamped = min(cap, max(0, count))
        let ratio = Double(clamped) / Double(cap)
        let atCap = count >= cap

        return CurioFormCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(collectionName)
                        .font(CurioTypography.rowTitleSelected)
                        .lineLimit(1)
                    Spacer()
                    Text("\(count) of \(cap) free documents")
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(atCap ? Color(hex: "#FF9500") : .secondary)
                        .monospacedDigit()
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(atCap ? Color(hex: "#FF9500") : Color.accentColor)
                            .frame(width: max(6, geo.size.width * ratio))
                    }
                }
                .frame(height: 6)
            }
            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
            .padding(.vertical, 11)
        }
    }

    private var benefitsCard: some View {
        CurioFormCard {
            VStack(alignment: .leading, spacing: 10) {
                proFeatureRow(
                    icon: "infinity",
                    colorHex: "#007AFF",
                    text: "Unlimited documents in every collection & sub-collection"
                )
                proFeatureRow(
                    icon: "function",
                    colorHex: "#5856D6",
                    text: "All 27 field types, live formulas, cross-links & Charts"
                )
                proFeatureRow(
                    icon: "lock.shield.fill",
                    colorHex: "#34C759",
                    text: "On-device SQLite collections, Touch ID & AES-256 encryption"
                )
                proFeatureRow(
                    icon: "person.2.fill",
                    colorHex: "#FF9500",
                    text: "Universal Purchase with Family Sharing"
                )
            }
            .padding(CurioFormMetrics.rowLeadingPadding)
        }
    }

    private func proFeatureRow(icon: String, colorHex: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(CurioTypography.sectionHeader)
                .foregroundStyle(Color(hex: colorHex))
                .frame(width: 20)
            Text(text)
                .font(CurioTypography.rowTitle)
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
    }

    private var activeEntitlementCard: some View {
        CurioFormCard {
            VStack(spacing: 0) {
                HStack {
                    Label("Curio Pro - Lifetime", systemImage: "checkmark.seal.fill")
                        .font(CurioTypography.rowTitleSemibold)
                        .foregroundStyle(Color(hex: "#34C759"))
                    Spacer()
                    Text("Unlocked")
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)

                if let summary = proStore.activeEntitlementSummary {
                    CurioFormDivider()
                    HStack {
                        Text("Entitlement")
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(summary)
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(minHeight: CurioFormMetrics.rowMinHeight)
                }
            }
        }
    }

    private var purchaseOrActivationSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button(proStore.isRestoring ? "Restoring…" : "Restore Purchase") {
                    Task { await proStore.restorePurchases() }
                }
                .curioPillButton()
                .disabled(proStore.isPurchasing || proStore.isRestoring)

                Button(
                    proStore.isPurchasing
                        ? "Purchasing…"
                        : "Unlock Lifetime Pro — \(proStore.formattedLifetimePrice)"
                ) {
                    Task { await proStore.purchaseLifetimeUnlock() }
                }
                .curioPillButton(prominent: true)
                .disabled(proStore.isPurchasing || proStore.isRestoring)
            }
        }
        .padding(.top, 2)
    }

    private func feedbackBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(CurioTypography.rowTitle)
                .foregroundStyle(isError ? Color(hex: "#FF9500") : Color(hex: "#34C759"))
            Text(message)
                .font(CurioTypography.secondaryMeta)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill((isError ? Color(hex: "#FF9500") : Color(hex: "#34C759")).opacity(0.11))
        )
    }

    private var legalFooter: some View {
        HStack(spacing: 20) {
            Link("Privacy Policy", destination: URL(string: "https://curiodb.app/privacy.html")!)
            Link("Terms of Use", destination: URL(string: "https://curiodb.app/terms.html")!)
        }
        .font(CurioTypography.captionMeta)
        .foregroundStyle(.secondary)
        .padding(.top, 2)
    }
}

// MARK: - 11. Zero-Trust Privacy, Decryption Key & Security Audit Sheets

public struct OfflineAutoFillConsentSheet: View {
    public var onKeepOffline: () -> Void
    public var onAllowAutoFill: () -> Void

    public init(
        onKeepOffline: @escaping () -> Void,
        onAllowAutoFill: @escaping () -> Void
    ) {
        self.onKeepOffline = onKeepOffline
        self.onAllowAutoFill = onAllowAutoFill
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: "wifi.slash", colorHex: "#007AFF")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Allow Online Catalog Auto-Fill?")
                        .font(CurioTypography.sheetTitle)
                    Text("Offline Mode is enabled by default")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                }
            }

            Text("Curio makes zero outbound network or DNS connections unless you allow Online Auto-Fill. When allowed, only your search query is sent over HTTPS to public catalog providers (OpenLibrary, iTunes, MusicBrainz, Wikipedia, or your configured keys) — never your collection records.")
                .font(CurioTypography.secondaryMeta)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("You can turn Offline Mode back on or toggle individual catalog providers anytime in Settings → Privacy & Security.")
                .font(CurioTypography.captionMeta)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Spacer()
                Button("Keep Offline") {
                    onKeepOffline()
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Disable Offline Mode") {
                    onAllowAutoFill()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 416)
    }
}

public struct VaultPassphraseUnlockSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var secretInput: String = ""
    @State private var errorMessage: String?
    @State private var failedAttemptCount: Int = 0

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: "lock.shield.fill", colorHex: "#007AFF")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Unlock Protected Collection")
                        .font(CurioTypography.sheetTitle)
                    Text("Enter your Passphrase or 28-character Decryption Key")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                }
            }

            CurioFormCard {
                SecureField(
                    "",
                    text: $secretInput,
                    prompt: Text("Passphrase or XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX")
                        .foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(CurioTypography.rowTitle)
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)
                .onSubmit {
                    attemptUnlock()
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(Color(hex: "#FF3B30"))
                    .padding(.horizontal, 4)
            } else {
                Text("In RAM-Only Passphrase Mode, your unwrapped key lives exclusively in active memory until locked.")
                    .font(CurioTypography.captionMeta)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    secretInput = ""
                    store.pendingUnlockCollectionID = nil
                    store.showVaultPassphraseUnlockSheet = false
                    dismiss()
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Unlock") {
                    attemptUnlock()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(secretInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.top, 2)
        }
        .padding(20)
        .frame(width: 416)
    }

    private func attemptUnlock() {
        do {
            try store.unlockVaultWithPassphraseOrKey(secretInput)
            secretInput = ""
            errorMessage = nil
            dismiss()
        } catch {
            failedAttemptCount &+= 1
            errorMessage = error.localizedDescription
        }
    }
}

public struct EncryptedBackupRestoreSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var secretInput: String = ""
    @State private var errorMessage: String?

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: "lock.doc.fill", colorHex: "#34C759")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Decrypt Backup Archive")
                        .font(CurioTypography.sheetTitle)
                    Text("Enter the passphrase or Decryption Key used to create this .curioarchive")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                }
            }

            CurioFormCard {
                HStack(spacing: 10) {
                    SecureField(
                        "",
                        text: $secretInput,
                        prompt: Text("Passphrase or 28-character Decryption Key…")
                            .foregroundStyle(.secondary.opacity(0.6))
                    )
                    .textFieldStyle(.plain)
                    .font(CurioTypography.rowTitle)
                    .onSubmit {
                        attemptRestore()
                    }

                    if !store.vaultKeyManager.isRAMOnlyPassphraseMode {
                        Button("Use Key") {
                            Task {
                                if let ok = try? await BiometricGate.authenticate(reason: "Use your Curio Decryption Key to decrypt backup"),
                                   ok,
                                   let rk = try? store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey() {
                                    secretInput = rk
                                }
                            }
                        }
                        .curioPillButton(compact: true)
                    }
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(Color(hex: "#FF3B30"))
                    .padding(.horizontal, 4)
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    secretInput = ""
                    store.pendingEncryptedRestoreData = nil
                    store.showEncryptedRestorePromptSheet = false
                    dismiss()
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Restore") {
                    attemptRestore()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(secretInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.top, 2)
        }
        .padding(20)
        .frame(width: 424)
    }

    private func attemptRestore() {
        guard let data = store.pendingEncryptedRestoreData else {
            dismiss()
            return
        }
        do {
            let archive = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(data, secret: secretInput)
            try store.importWorkspaceArchive(archive)
            secretInput = ""
            errorMessage = nil
            store.pendingEncryptedRestoreData = nil
            store.showEncryptedRestorePromptSheet = false
            store.alertBannerMessage = "Restored encrypted workspace backup."
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct VaultDecryptionKeySheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var revealedRecoveryKey: String?
    @State private var newPassphrase: String = ""
    @State private var confirmPassphrase: String = ""
    @State private var recoveryKeyInput: String = ""
    @State private var pendingDestructiveImportKey: String?
    @State private var showDestructiveImportAlert: Bool = false
    @State private var statusMessage: String?
    @State private var isError: Bool = false

    var body: some View {
        let isRAMOnly = store.vaultKeyManager.isRAMOnlyPassphraseMode

        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader("28-Character Decryption Key")

                    CurioFormCard {
                        if let key = revealedRecoveryKey {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(key)
                                    .font(CurioTypography.codeValue)
                                    .foregroundStyle(.primary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                HStack(spacing: 8) {
                                    Spacer()
                                    Button {
                                        revealedRecoveryKey = nil
                                    } label: {
                                        Image(systemName: "eye.slash")
                                            .font(CurioTypography.sectionHeader)
                                    }
                                    .curioPillButton()
                                    .help("Hide")
                                    .accessibilityLabel("Hide Decryption Key")

                                    Button {
                                        ConcealedClipboard.copySecret(key)
                                        CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
                                        setFeedback("Copied Decryption Key (concealed, expires in 30s).", error: false)
                                    } label: {
                                        Label("Copy", systemImage: "doc.on.doc")
                                    }
                                    .curioPillButton(prominent: true)
                                    .help("Copy Decryption Key")
                                }
                            }
                            .padding(CurioFormMetrics.rowLeadingPadding)
                        } else if isRAMOnly {
                            CurioFormControlRow("Keychain Storage", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                                Text("Removed (RAM-Only Mode)")
                                    .font(CurioTypography.secondaryMeta)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            CurioFormControlRow("Zero-Knowledge Recovery Key", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                                Button {
                                    Task {
                                        do {
                                            let ok = try await BiometricGate.authenticate(reason: "Reveal your 28-character Curio Decryption Key")
                                            if ok {
                                                revealedRecoveryKey = try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                                            }
                                        } catch {
                                            setFeedback("Authentication cancelled.", error: true)
                                        }
                                    }
                                } label: {
                                    Image(systemName: "eye")
                                        .font(CurioTypography.sectionHeader)
                                }
                                .curioPillButton()
                                .help("Reveal")
                                .accessibilityLabel("Reveal Decryption Key")
                            }
                        }
                    }

                    CurioSectionHeader("Key Protection Mode")

                    CurioFormCard {
                        CurioFormControlRow("Current Mode", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Text(isRAMOnly ? "RAM-Only Passphrase" : "Touch ID & Local Keychain")
                                .font(CurioTypography.secondaryMetaMedium)
                                .foregroundStyle(.secondary)
                        }

                        CurioFormDivider()

                        if isRAMOnly {
                            VStack(alignment: .leading, spacing: 10) {
                                SecureField(
                                    "",
                                    text: $recoveryKeyInput,
                                    prompt: Text("Enter 28-character Decryption Key to restore Touch ID mode…")
                                        .foregroundStyle(.secondary.opacity(0.6))
                                )
                                .textFieldStyle(.plain)
                                .font(CurioTypography.rowTitle)

                                HStack {
                                    Spacer()
                                    Button("Restore Touch ID") {
                                        do {
                                            try store.vaultKeyManager.restoreKeychainMode(withRecoveryKey: recoveryKeyInput)
                                            recoveryKeyInput = ""
                                            store.privacyRefreshRevision &+= 1
                                            setFeedback("Restored Touch ID & This-Device-Only Keychain mode.", error: false)
                                        } catch {
                                            setFeedback(error.localizedDescription, error: true)
                                        }
                                    }
                                    .curioPillButton()
                                    .disabled(recoveryKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                }
                            }
                            .padding(CurioFormMetrics.rowLeadingPadding)
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                SecureField(
                                    "",
                                    text: $newPassphrase,
                                    prompt: Text("New Passphrase (min 6 characters)…")
                                        .foregroundStyle(.secondary.opacity(0.6))
                                )
                                .textFieldStyle(.plain)
                                .font(CurioTypography.rowTitle)

                                Divider()

                                SecureField(
                                    "",
                                    text: $confirmPassphrase,
                                    prompt: Text("Confirm Passphrase…")
                                        .foregroundStyle(.secondary.opacity(0.6))
                                )
                                .textFieldStyle(.plain)
                                .font(CurioTypography.rowTitle)

                                HStack {
                                    Spacer()
                                    Button("Enable RAM-Only") {
                                        enableRAMOnlyMode()
                                    }
                                    .curioPillButton()
                                    .disabled(
                                        newPassphrase.trimmingCharacters(in: .whitespacesAndNewlines).count < 6 ||
                                        newPassphrase != confirmPassphrase
                                    )
                                }
                            }
                            .padding(CurioFormMetrics.rowLeadingPadding)
                        }
                    }

                    if !isRAMOnly {
                        CurioSectionHeader("Import Existing Decryption Key")

                        CurioFormCard {
                            HStack(spacing: 10) {
                                SecureField(
                                    "",
                                    text: $recoveryKeyInput,
                                    prompt: Text("XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX")
                                        .foregroundStyle(.secondary.opacity(0.6))
                                )
                                .textFieldStyle(.plain)
                                .font(CurioTypography.rowTitle)

                                Button("Import") {
                                    Task {
                                        await performAuthenticatedRecoveryKeyImport(
                                            candidateKey: recoveryKeyInput,
                                            allowDestructiveReset: false
                                        )
                                    }
                                }
                                .curioPillButton()
                                .disabled(recoveryKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .frame(minHeight: CurioFormMetrics.rowMinHeight)
                        }
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(isError ? Color(hex: "#FF3B30") : Color(hex: "#34C759"))
                            .padding(.horizontal, 6)
                    }
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        revealedRecoveryKey = nil
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                    CurioHeaderInfoButton(
                        title: "Decryption Key & Passphrase",
                        summary: "Curio has zero developer servers and never holds your encryption keys.",
                        steps: [
                            ("28-Character Recovery Key", "Store your 28-character key offline like an Apple Recovery Key. Protected collections cannot be recovered without it."),
                            ("RAM-Only Passphrase Mode", "Wraps your encryption key with 600,000-round PBKDF2-HMAC-SHA256 and deletes the unwrapped key from macOS Keychain so it exists strictly in RAM while unlocked.")
                        ]
                    )
                }
                Text("Decryption Key & Passphrase")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
        .curioFlexibleSheetFrame(idealWidth: 468, idealHeight: 488)
        .onDisappear {
            scrubSensitiveKeyState()
        }
        .onChange(of: store.isAppLocked) { _, locked in
            if locked {
                scrubSensitiveKeyState()
            }
        }
        .onChange(of: store.isApplicationActive) { _, active in
            if !active {
                scrubSensitiveKeyState()
            }
        }
        .onChange(of: store.isAppLocked) { _, locked in
            if locked {
                scrubSensitiveKeyState()
            }
        }
        .onChange(of: store.privacyRefreshRevision) { _, _ in
            if !store.vaultKeyManager.isVaultKeyAvailable {
                scrubSensitiveKeyState()
            }
        }
        .alert("Replace Existing Vault Key?", isPresented: $showDestructiveImportAlert) {
            Button("Cancel", role: .cancel) {
                pendingDestructiveImportKey = nil
            }
            Button("Replace Vault Key", role: .destructive) {
                if let candidate = pendingDestructiveImportKey {
                    pendingDestructiveImportKey = nil
                    Task {
                        await performAuthenticatedRecoveryKeyImport(
                            candidateKey: candidate,
                            allowDestructiveReset: true,
                            skipBiometricPrompt: true
                        )
                    }
                }
            }
        } message: {
            Text("The 28-character Decryption Key you entered does not match the active Vault on this Mac. Replacing it will leave any existing protected collections or encrypted media unreadable unless restored from backup.")
        }
    }

    private func performAuthenticatedRecoveryKeyImport(
        candidateKey: String,
        allowDestructiveReset: Bool,
        skipBiometricPrompt: Bool = false
    ) async {
        let trimmed = candidateKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if !skipBiometricPrompt && store.vaultKeyManager.hasExistingVaultConfiguration {
            do {
                let ok = try await BiometricGate.authenticate(reason: "Import a 28-character Curio Decryption Key")
                guard ok else { return }
            } catch {
                setFeedback("Authentication cancelled.", error: true)
                return
            }
        }

        do {
            _ = try store.vaultKeyManager.importRecoveryKey(
                trimmed,
                allowDestructiveReset: allowDestructiveReset
            )
            CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
            store.pendingFirstTimeDecryptionKey = nil
            recoveryKeyInput = ""
            pendingDestructiveImportKey = nil
            revealedRecoveryKey = nil
            try? store.reloadFromDatabase()
            store.privacyRefreshRevision &+= 1
            setFeedback(
                allowDestructiveReset
                    ? "Replaced Vault Decryption Key."
                    : "Imported 28-character Decryption Key.",
                error: false
            )
        } catch CurioSecurityError.vaultKeyMismatchRequiresDestructiveReset {
            pendingDestructiveImportKey = trimmed
            showDestructiveImportAlert = true
        } catch {
            setFeedback(error.localizedDescription, error: true)
        }
    }

    private func enableRAMOnlyMode() {
        Task {
            do {
                let ok = try await BiometricGate.authenticate(reason: "Enable RAM-Only Passphrase Mode in Curio")
                guard ok else { return }
                // Ensure the user has provisioned a recovery key before removing it from Keychain
                _ = try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                try store.vaultKeyManager.enableRAMOnlyPassphrase(newPassphrase)
                CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
                newPassphrase = ""
                confirmPassphrase = ""
                revealedRecoveryKey = nil
                store.privacyRefreshRevision &+= 1
                setFeedback("Enabled RAM-Only Passphrase Mode. Unwrapped key removed from Keychain.", error: false)
            } catch {
                setFeedback(error.localizedDescription, error: true)
            }
        }
    }

    private func setFeedback(_ text: String, error: Bool) {
        statusMessage = text
        isError = error
    }

    private func scrubSensitiveKeyState() {
        revealedRecoveryKey = nil
        newPassphrase = ""
        confirmPassphrase = ""
        recoveryKeyInput = ""
        pendingDestructiveImportKey = nil
    }
}

struct MacFirstTimeDecryptionKeySheet: View {
    @Bindable var store: WorkspaceStore
    let decryptionKey: String

    @Environment(\.colorScheme) private var colorScheme
    @State private var didCopyKey: Bool = false
    @State private var didSaveFile: Bool = false
    @State private var hasConfirmedSaved: Bool = false
    @State private var saveErrorMessage: String?

    private var canFinish: Bool {
        didCopyKey || didSaveFile || hasConfirmedSaved
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Save and Copy Your Decryption Key")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)

                Text("Curio encrypts your content on your Mac and has no servers or accounts. Save and copy this 28-character Decryption Key somewhere safe — Curio cannot access or recover your content if you lose this key.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(decryptionKey)
                .font(CurioTypography.codeFieldValue)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05))
                )

            HStack(spacing: 10) {
                Button {
                    ConcealedClipboard.copySecret(decryptionKey)
                    withAnimation(CurioSymbolMicroMotion.quickSpring) {
                        didCopyKey = true
                    }
                    hasConfirmedSaved = true
                    saveErrorMessage = nil
                } label: {
                    Label(
                        didCopyKey ? "Copied Decryption Key" : "Copy Decryption Key",
                        systemImage: didCopyKey ? "checkmark" : "doc.on.doc"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .controlSize(.large)

                Button {
                    saveRecoveryKeyFile()
                } label: {
                    Label(
                        didSaveFile ? "Saved Recovery Key" : "Save Recovery Key…",
                        systemImage: didSaveFile ? "checkmark" : "square.and.arrow.down"
                    )
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            if let saveErrorMessage {
                Text(saveErrorMessage)
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }

            Toggle("I saved my Decryption Key in a safe place", isOn: $hasConfirmedSaved)
                .toggleStyle(.checkbox)
                .font(.body)
                .tint(.blue)

            Divider()

            HStack {
                Spacer()
                Button("Done") {
                    CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
                    store.pendingFirstTimeDecryptionKey = nil
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .keyboardShortcut(.defaultAction)
                .disabled(!canFinish)
            }
        }
        .padding(24)
        .frame(width: 460)
        .interactiveDismissDisabled(!canFinish)
        .onDisappear {
            if canFinish {
                CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
            }
        }
    }

    private func saveRecoveryKeyFile() {
        let panel = NSSavePanel()
        panel.title = "Save Curio Decryption Key"
        panel.nameFieldStringValue = "Curio-Decryption-Key.txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let targetURL = panel.url else { return }
        let contents = CurioPrivacyPolicy.formattedRecoveryKeyDocument(recoveryKey: decryptionKey)
        do {
            try Data(contents.utf8).write(to: targetURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: targetURL.path)
            didSaveFile = true
            hasConfirmedSaved = true
            saveErrorMessage = nil
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }
}

struct OutboundNetworkActivitySheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared
        let entries = policy.recentOutboundRequests

        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader(
                    "Allowed Online Catalog Providers",
                    helpTitle: "Allowed Online Catalog Providers",
                    helpMessage: "Choose which online catalog services Curio may contact when Offline Mode is turned off. Disabled providers are blocked immediately."
                )

                    CurioFormCard {
                        ForEach(Array(CatalogProviderID.allCases.enumerated()), id: \.element.id) { idx, provider in
                            CurioFormToggleRow(
                                provider.displayName,
                                isOn: Binding(
                                    get: { policy.isProviderEnabled(provider) },
                                    set: { enabled in
                                        policy.setProviderEnabled(enabled, for: provider)
                                        store.privacyRefreshRevision &+= 1
                                    }
                                )
                            )
                            if idx < CatalogProviderID.allCases.count - 1 {
                                CurioFormDivider()
                            }
                        }
                    }

                    HStack {
                        CurioSectionHeader(
                            "Session Outbound Log",
                            helpTitle: "In-Memory Network Log",
                            helpMessage: "Shows every permitted or blocked internet request during this session. Kept in RAM only and never written to disk."
                        )
                        Spacer()
                        if !entries.isEmpty {
                            Button("Clear") {
                                policy.clearOutboundRequestLog()
                                store.privacyRefreshRevision &+= 1
                            }
                            .curioPillButton(compact: true)
                        }
                    }

                    CurioFormCard {
                        if entries.isEmpty {
                            HStack {
                                Text("Zero outbound connections recorded in this session.")
                                    .font(CurioTypography.secondaryMeta)
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .frame(minHeight: CurioFormMetrics.rowMinHeight)
                        } else {
                            ForEach(Array(entries.prefix(30).enumerated()), id: \.element.id) { idx, entry in
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(entry.wasBlocked ? Color(hex: "#FF9500") : Color(hex: "#34C759"))
                                        .frame(width: 7, height: 7)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.host)
                                            .font(CurioTypography.codeSecondary)
                                        Text(entry.outcome)
                                            .font(CurioTypography.captionMeta)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                        .font(CurioTypography.codeCaption)
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, 8)

                                if idx < min(entries.count, 30) - 1 {
                                    CurioFormDivider()
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                }
                Text("Catalog Providers & Network Log")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
        .curioFlexibleSheetFrame(idealWidth: 468, idealHeight: 530)
    }
}

struct PrivacyAuditProofSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared
        let dbPath = store.database.databaseURL.path

        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader("Live Runtime Posture")

                    CurioFormCard {
                        auditStatusRow("Cloud Accounts & Telemetry SDKs", value: "None (Zero Third-Party Frameworks)")
                        CurioFormDivider()
                        auditStatusRow("Outbound Network Lockdown", value: policy.isOfflineModeEnabled ? "Offline (0 Packets)" : "Catalog Auto-Fill Allowed")
                        CurioFormDivider()
                        auditStatusRow("Encryption Key Architecture", value: store.vaultKeyManager.isRAMOnlyPassphraseMode ? "RAM-Only Passphrase + 28-Char Key" : "ThisDeviceOnly Keychain + 28-Char Key")
                        CurioFormDivider()
                        auditStatusRow("Protected Record & Media Cipher", value: "AES-256-GCM (Authenticated)")
                        CurioFormDivider()
                        auditStatusRow("SQLite PRAGMA secure_delete", value: store.database.isSecureDeleteEnabled ? "Enabled (Overwrites Deleted Pages)" : "Standard")
                        CurioFormDivider()
                        auditStatusRow("Photo GPS & EXIF Stripping", value: policy.stripImageMetadataOnImport ? "Enabled" : "Off")
                        CurioFormDivider()
                        auditStatusRow(
                            "Local Wi-Fi Peer Sync",
                            value: CurioSyncSettings.shared.isLocalPeerSyncEnabled ? "Opted In (E2EE Bonjour)" : "Off (CloudKit / Offline Only)"
                        )
                    }

                    CurioSectionHeader("Independent Terminal Verification")

                    CurioFormCard {
                        auditCommandRow(
                            title: "Inspect Linked Frameworks",
                            command: "otool -L /Applications/Curio.app/Contents/MacOS/Curio"
                        )
                        CurioFormDivider()
                        auditCommandRow(
                            title: "Inspect Code Signature & Entitlements",
                            command: "codesign -d --entitlements - /Applications/Curio.app"
                        )
                        CurioFormDivider()
                        auditCommandRow(
                            title: "Verify SQLite secure_delete Flag",
                            command: "sqlite3 \"\(dbPath)\" \"PRAGMA secure_delete;\""
                        )
                    }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                    CurioHeaderInfoButton(
                        title: "Security & Privacy Audit",
                        summary: "Curio runs exclusively on your Mac with zero developer servers, accounts, or telemetry SDKs.",
                        steps: [
                            ("Zero Server Custody", "Curio cannot read, sell, or hand over your database to anyone."),
                            ("Hardware Encryption", "Enable macOS FileVault (and Apple Advanced Data Protection if using iCloud Drive) for full-disk encryption alongside Curio's AES-256-GCM protected collections.")
                        ]
                    )
                }
                Text("Security & Privacy Audit")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
        .curioFlexibleSheetFrame(idealWidth: 476, idealHeight: 496)
    }

    private func auditStatusRow(_ label: String, value: String) -> some View {
        CurioFormControlRow(label, trailingInset: CurioFormMetrics.rowTrailingPadding) {
            Text(value)
                .font(CurioTypography.secondaryMetaMedium)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func auditCommandRow(title: String, command: String) -> some View {
        CurioFormControlRow(title, trailingInset: CurioFormMetrics.rowTrailingPadding) {
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                store.alertBannerMessage = "Copied audit command for Terminal."
            }
            .curioPillButton()
        }
    }
}

// MARK: - 12. Signal-Inspired QR Device Linking, Safety Numbers & Scrubbed Diagnostics Sheets

public struct LinkedDevicesSyncSheet: View {
    private enum MacSyncModeDestination: String, Identifiable {
        case localWiFiAndHotspot
        case encryptediCloudRelay

        var id: String { rawValue }
    }

    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var activeSession: QRPairingSessionDescriptor?
    @State private var offlineOfferToken: String?
    @State private var joinURIInput: String = ""
    @State private var isSyncingNow: Bool = false
    @State private var isPairingPeer: Bool = false
    @State private var selectedPeer: TrustedPeerDevice?
    @State private var selectedSyncMode: MacSyncModeDestination?
    @State private var unlinkPrompt: CurioConfirmationAlertPrompt?
    @State private var statusBanner: String?
    @State private var showiCloudOfflineConsentAlert: Bool = false
    @State private var showAdvancedSyncOptions: Bool = false
    @State private var showSyncDiagnostics: Bool = false

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let _ = store.syncStatusRevision
        let _ = store.privacyRefreshRevision
        let syncSettings = CurioSyncSettings.shared
        let peers = store.syncKeyring.trustedPeers
        let localDesc = store.syncKeyring.localDeviceDescriptor

        return Group {
            if let peer = selectedPeer {
                peerDeviceDetailPage(for: peer)
            } else if let mode = selectedSyncMode {
                syncModeDetailPage(for: mode, syncSettings: syncSettings)
            } else {
                mainSyncPage(syncSettings: syncSettings, peers: peers, localDeviceName: localDesc.deviceName)
            }
        }
        .curioFlexibleSheetFrame(idealWidth: 478, idealHeight: 556)
        .alert("Turn Off Offline Mode for Encrypted iCloud Relay?", isPresented: $showiCloudOfflineConsentAlert) {
            Button("Keep Offline", role: .cancel) {}
            Button("Disable Offline Mode") {
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                store.privacyRefreshRevision &+= 1
                completeEnableEncryptediCloudRelay()
            }
        } message: {
            Text("Encrypted iCloud Relay sends only QR-keyed post-quantum padded ciphertext over iCloud — never collection names, document titles, or encryption keys.")
        }
        .onDisappear {
            if activeSession != nil {
                store.syncKeyring.cancelAllActivePairingSessions()
            }
        }
        .onChange(of: store.isAppLocked) { _, locked in
            if locked {
                activeSession = nil
                offlineOfferToken = nil
            }
        }
        .onChange(of: store.privacyRefreshRevision) { _, _ in
            if store.vaultKeyManager.hasExistingVaultConfiguration && !store.vaultKeyManager.isVaultKeyAvailable {
                activeSession = nil
                offlineOfferToken = nil
            }
        }
        .task(id: activeSession?.sessionID) {
            guard let session = activeSession else { return }
            while !Task.isCancelled && Date() < session.expiresAt {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                guard !Task.isCancelled,
                      CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
                      !CurioPrivacyPolicy.shared.isOfflineModeEnabled else {
                    continue
                }
                if (try? await store.iCloudRelay.approvePendingPairingRequestIfPresent(
                    descriptor: session,
                    using: store.syncCoordinator
                )) == true {
                    try? store.reloadFromDatabase()
                    activeSession = nil
                    offlineOfferToken = nil
                    store.lastSyncErrorMessage = nil
                    statusBanner = "Linked device over Encrypted iCloud Relay."
                    store.syncStatusRevision &+= 1
                    CurioTipKitCoordinator.markSyncServiceUsed()
                    break
                }
            }
        }
    }

    private func mainSyncPage(
        syncSettings: CurioSyncSettings,
        peers: [TrustedPeerDevice],
        localDeviceName: String
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                // 0. Live Sync Status Summary Card
                let visualState = store.homeSyncVisualState
                CurioFormCard {
                    HStack(spacing: 11) {
                        Image(systemName: visualState.symbolName)
                            .font(CurioTypography.sheetTitle)
                            .foregroundStyle(visualState.iconColor(for: colorScheme))
                            .frame(width: 24, height: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.homeSyncStatusSummaryTitle)
                                .font(CurioTypography.rowTitleSemibold)
                                .foregroundStyle(.primary)
                            Text(store.homeSyncStatusDetailText)
                                .font(CurioTypography.captionMeta)
                                .foregroundStyle(visualState == .error ? visualState.iconColor(for: colorScheme) : .secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)
                }

                // 1. Optical QR Pairing Card (for Local Wi-Fi / Hotspot or Separate Apple IDs)
                CurioSectionHeader("Link via QR (Local Wi-Fi or Separate Apple ID)")

                CurioFormCard {
                    if let session = activeSession {
                        VStack(spacing: 12) {
                            CurioQRCodeImageView(payload: session.qrURIString, size: 172)

                            VStack(spacing: 3) {
                                Text("Scan in Curio on iPhone or iPad")
                                    .font(CurioTypography.rowTitleSemibold)
                                Text("Expires \(session.expiresAt, style: .relative)")
                                    .font(CurioTypography.captionMeta)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }

                            HStack(spacing: 8) {
                                Button("Copy Link") {
                                    ConcealedClipboard.copySecret(session.qrURIString)
                                    statusBanner = "Copied pairing link (concealed, clears in 45s)."
                                }
                                .curioPillButton()

                                Button("Refresh") {
                                    generatePairingCodeAfterAuth()
                                }
                                .curioPillButton()

                                Button("Hide") {
                                    activeSession = nil
                                    offlineOfferToken = nil
                                }
                                .curioPillButton()
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(16)
                    } else {
                        CurioFormControlRow("QR Pairing Code", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Show Code…") {
                                generatePairingCodeAfterAuth()
                            }
                            .curioPillButton(prominent: true)
                        }
                    }

                    CurioFormDivider()

                    HStack(spacing: 8) {
                        TextField(
                            "",
                            text: $joinURIInput,
                            prompt: Text("Or paste curio-pair:// link…")
                                .foregroundStyle(.secondary.opacity(0.6))
                        )
                        .textFieldStyle(.plain)
                        .font(CurioTypography.codeSecondary)

                        Button(isPairingPeer ? "Linking…" : "Join") {
                            joinPeerByURI()
                        }
                        .curioPillButton()
                        .disabled(isPairingPeer || joinURIInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(minHeight: CurioFormMetrics.rowMinHeight)
                }

                if let banner = statusBanner ?? store.lastSyncSummary, !banner.isEmpty {
                    Text(banner)
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.top, -4)
                }

                // 2. Linked Devices (clean rows -> click device to open separate Details page)
                CurioSectionHeader("Linked Devices")

                CurioFormCard {
                    HStack(spacing: 10) {
                        Image(systemName: "laptopcomputer")
                            .font(CurioTypography.fieldValueMedium)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 22)
                        Text(localDeviceName)
                            .font(CurioTypography.rowTitleSelected)
                        Spacer()
                        Text("This Mac")
                            .font(CurioTypography.captionMetaMedium)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)

                    ForEach(peers) { peer in
                        CurioFormDivider(leadingInset: 46)
                        Button {
                            withAnimation(CurioMotion.fluidSpring) {
                                selectedPeer = peer
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: peer.platform.lowercased().contains("mac") ? "desktopcomputer" : (peer.platform.lowercased().contains("pad") ? "ipad" : "iphone"))
                                    .font(CurioTypography.fieldValueMedium)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22)

                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(peer.deviceName)
                                        .font(CurioTypography.rowTitleSelected)
                                        .foregroundStyle(.primary)
                                    Text(peer.lastSyncedAt.map { "Last synced \($0.formatted(.relative(presentation: .named)))" } ?? "Linked")
                                        .font(CurioTypography.captionMeta)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer(minLength: 8)

                                Image(systemName: "chevron.forward")
                                    .font(CurioTypography.badge)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 3. Two Primary Zero-Knowledge Encrypted Sync Modes (Included in Free & Pro)
                CurioSectionHeader("Sync Modes")

                CurioFormCard {
                    syncModeChevronRow(
                        title: "Local Wi-Fi & Hotspot",
                        iconName: "wifi",
                        iconColorHex: "#0088FF",
                        isOn: syncSettings.isLocalPeerSyncEnabled
                    ) {
                        withAnimation(CurioMotion.fluidSpring) {
                            selectedSyncMode = .localWiFiAndHotspot
                        }
                    }

                    CurioFormDivider(leadingInset: 46)

                    syncModeChevronRow(
                        title: "Encrypted iCloud Relay",
                        iconName: "icloud.fill",
                        iconColorHex: "#0088FF",
                        isOn: syncSettings.isEncryptediCloudRelayEnabled
                    ) {
                        withAnimation(CurioMotion.fluidSpring) {
                            selectedSyncMode = .encryptediCloudRelay
                        }
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Sync Now", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        let syncActive = isSyncingNow || store.isRunningSyncNow
                        Button {
                            isSyncingNow = true
                            Task {
                                await store.synchronizeLinkedDevicesNow()
                                isSyncingNow = false
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(CurioTypography.badge)
                                Text(syncActive ? "Syncing…" : "Sync Now")
                            }
                        }
                        .curioPillButton(prominent: true)
                        .disabled(syncActive || (peers.isEmpty && !store.canRunSameAppleIDCloudAutoSync))
                    }
                }

                CurioFormCard {
                    DisclosureGroup(isExpanded: $showAdvancedSyncOptions) {
                        VStack(spacing: 0) {
                            CurioFormDivider()

                            CurioFormToggleRow(
                                "Download Full-Resolution Media",
                                isOn: Binding(
                                    get: { syncSettings.downloadOriginalsAutomatically },
                                    set: { val in
                                        syncSettings.downloadOriginalsAutomatically = val
                                        store.syncStatusRevision &+= 1
                                    }
                                )
                            )

                            CurioFormDivider()

                            CurioFormControlRow("Blind Mailbox Folder", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                                HStack(spacing: 6) {
                                    if let path = syncSettings.blindMailboxDirectoryPath, !path.isEmpty {
                                        Text((path as NSString).lastPathComponent)
                                            .font(CurioTypography.secondaryMeta)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                        Button("Clear") {
                                            syncSettings.blindMailboxDirectoryPath = nil
                                            syncSettings.blindMailboxBookmarkData = nil
                                            store.syncStatusRevision &+= 1
                                        }
                                        .curioPillButton(compact: true)
                                    }
                                    Button("Choose…") {
                                        chooseBlindMailboxFolder()
                                    }
                                    .curioPillButton()
                                }
                            }
                        }
                        .padding(.top, 4)
                    } label: {
                        HStack {
                            Text("Advanced Options")
                                .font(CurioTypography.secondaryMetaMedium)
                            Spacer()
                            if let path = syncSettings.blindMailboxDirectoryPath, !path.isEmpty {
                                Text((path as NSString).lastPathComponent)
                                    .font(CurioTypography.captionMeta)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 9)
                }

                let syncLogs = ZeroTelemetryDiagnostics.shared.recentSyncEntries(limit: 10)
                CurioFormCard {
                    DisclosureGroup(isExpanded: $showSyncDiagnostics) {
                        VStack(alignment: .leading, spacing: 6) {
                            if syncLogs.isEmpty {
                                Text("No transport warnings or recent sync events recorded in this session.")
                                    .font(CurioTypography.captionMeta)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 4)
                            } else {
                                ForEach(syncLogs) { item in
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(item.severity.rawValue)
                                                .font(CurioTypography.codeCaption)
                                                .foregroundStyle(item.severity == .info ? Color.secondary : (item.severity == .warning ? Color.orange : Color.red))
                                            Text(item.code)
                                                .font(CurioTypography.codeCaption)
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                            Text(item.timestamp, style: .time)
                                                .font(CurioTypography.captionMeta)
                                                .foregroundStyle(.tertiary)
                                        }
                                        Text(item.scrubbedSummary)
                                            .font(CurioTypography.captionMeta)
                                            .foregroundStyle(.primary)
                                            .textSelection(.enabled)
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                    } label: {
                        HStack {
                            Text("Sync Diagnostics")
                                .font(CurioTypography.secondaryMetaMedium)
                            Spacer()
                            if !syncLogs.isEmpty {
                                Text("\(syncLogs.count)")
                                    .font(CurioTypography.codeCaption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 9)
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                    CurioHeaderInfoButton(
                        title: "Zero-Knowledge Encrypted Sync",
                        summary: "Devices signed into the same Apple ID connect automatically via end-to-end encrypted iCloud Keychain when Encrypted iCloud Relay is enabled — or link any device optically via QR code.",
                        steps: [
                            ("Encrypted iCloud Relay", "Automatically discovers your Mac, iPhone, and iPad on the same Apple ID via E2EE iCloud Keychain and exchanges fixed-bucket (4 KB / 64 KB / 1 MB) padded ciphertext."),
                            ("Local Wi-Fi & Hotspot Peer Sync", "Syncs directly peer-to-peer over Bonjour TCP on your local network, even while Offline Mode is enabled."),
                            ("Blind Mailbox Folder", "Syncs sealed envelopes through any custom folder such as Proton Drive, Syncthing, Nextcloud, or NAS.")
                        ],
                        example: "Compare the 60-digit Safety Number on any linked device to verify cryptographic authenticity."
                    )
                }
                Text("Devices & Encrypted Sync")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
    }

    private func syncModeChevronRow(
        title: String,
        iconName: String,
        iconColorHex: String,
        isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                CurioSettingsBadgeIcon(systemName: iconName, colorHex: iconColorHex)

                Text(title)
                    .font(CurioTypography.rowTitleSelected)
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                Text(isOn ? "On" : "Off")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)

                Image(systemName: "chevron.forward")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
            .frame(minHeight: CurioFormMetrics.rowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func syncModeDetailPage(
        for mode: MacSyncModeDestination,
        syncSettings: CurioSyncSettings
    ) -> some View {
        let isLocalWiFi = (mode == .localWiFiAndHotspot)
        let pageTitle = isLocalWiFi ? "Local Wi-Fi & Hotspot" : "Encrypted iCloud Relay"
        let iconName = isLocalWiFi ? "wifi" : "icloud.fill"
        let bullets: [String] = isLocalWiFi
            ? [
                "Syncs directly peer-to-peer between your Mac, iPhone, and iPad over local Wi-Fi or Personal Hotspot.",
                "Works even while Offline Mode is enabled — requires zero internet access, accounts, or servers.",
                "Protected end-to-end with QR-keyed post-quantum encryption and verifiable 60-digit Safety Numbers."
            ]
            : [
                "Automatically connects your Mac, iPhone, and iPad on the same Apple ID via end-to-end encrypted iCloud Keychain — no QR scan needed.",
                "Exchanges only fixed-size (4 KB, 64 KB, or 1 MB) padded ciphertext envelopes through your private iCloud container.",
                "Zero cloud key custody — neither Apple nor Curio ever sees collection names, item titles, or unencrypted keys (RAM-Only Vault keys are never uploaded)."
            ]

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    CurioFormToggleRow(
                        pageTitle,
                        isOn: Binding(
                            get: {
                                isLocalWiFi
                                    ? syncSettings.isLocalPeerSyncEnabled
                                    : syncSettings.isEncryptediCloudRelayEnabled
                            },
                            set: { enabled in
                                if isLocalWiFi {
                                    syncSettings.isLocalPeerSyncEnabled = enabled
                                    if enabled {
                                        store.localPeerSync.startListening()
                                        store.scheduleAutomaticSyncIfEnabled(delayNanoseconds: 250_000_000)
                                    } else {
                                        store.localPeerSync.stopListening()
                                    }
                                    CurioTipKitCoordinator.markSyncServiceUsed()
                                    store.syncStatusRevision &+= 1
                                } else {
                                    handleEncryptediCloudRelayToggle(enabled)
                                }
                            }
                        ),
                        iconName: iconName,
                        iconColor: Color.curioSystemIconColor(hex: "#0088FF", colorScheme: colorScheme)
                    )

                    if !isLocalWiFi && syncSettings.isEncryptediCloudRelayEnabled {
                        CurioFormDivider()

                        CurioFormToggleRow(
                            "Automatic Same-Apple-ID Sync",
                            isOn: Binding(
                                get: { syncSettings.isSameAppleIDAutoSyncEnabled },
                                set: { autoEnabled in
                                    syncSettings.isSameAppleIDAutoSyncEnabled = autoEnabled
                                    store.syncStatusRevision &+= 1
                                    if autoEnabled {
                                        store.scheduleAutomaticSyncIfEnabled(delayNanoseconds: 200_000_000)
                                    }
                                }
                            )
                        )

                        if store.isThisDeviceRevokedFromSameAppleIDSync {
                            CurioFormDivider()

                            CurioFormControlRow("This Mac Was Unlinked", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                                Button("Reconnect This Mac") {
                                    store.reconnectThisDeviceToSameAppleIDSync()
                                }
                                .curioPillButton(prominent: true)
                            }
                        }
                    }

                    if !isLocalWiFi
                        && syncSettings.isEncryptediCloudRelayEnabled
                        && !ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled
                        && !ZeroKnowledgeiCloudRelay.isUbiquityContainerEntitled {
                        CurioFormDivider()

                        CurioFormControlRow("iCloud Relay Folder", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            HStack(spacing: 6) {
                                if let displayPath = syncSettings.iCloudRelayFolderDisplayPath, !displayPath.isEmpty {
                                    Text((displayPath as NSString).lastPathComponent)
                                        .font(CurioTypography.secondaryMeta)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Button("Choose…") {
                                    _ = chooseiCloudRelayFolder()
                                }
                                .curioPillButton()
                            }
                        }
                    }
                }

                CurioSectionHeader("How It Works")

                CurioFormCard {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(bullets.enumerated()), id: \.offset) { _, point in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Circle()
                                    .fill(Color.curioSystemIconColor(hex: "#0088FF", colorScheme: colorScheme))
                                    .frame(width: 6, height: 6)
                                    .offset(y: -1)
                                Text(point)
                                    .font(CurioTypography.secondaryMeta)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        withAnimation(CurioMotion.fluidSpring) {
                            selectedSyncMode = nil
                        }
                    } label: {
                        CurioMacToolbarIcon("chevron.backward")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Back to Sync")
                    Spacer()
                }
                Text(pageTitle)
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
    }

    private func peerDeviceDetailPage(for peer: TrustedPeerDevice) -> some View {
        let safety = store.syncKeyring.safetyNumber(with: peer)
        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader("Device")

                CurioFormCard {
                    CurioFormControlRow("Name", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(peer.deviceName)
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                    }
                    CurioFormDivider()
                    CurioFormControlRow("Platform", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(peer.platform)
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                    }
                    CurioFormDivider()
                    CurioFormControlRow("Status", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(peer.lastSyncedAt.map { "Synced \($0.formatted(.relative(presentation: .named)))" } ?? "Linked")
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                    }
                }

                CurioSectionHeader("Safety Number")

                CurioFormCard {
                    VStack(spacing: 12) {
                        Text(safety)
                            .font(CurioTypography.codeFieldValue)
                            .multilineTextAlignment(.center)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)

                        Text("Compare these 60 digits with Curio on \"\(peer.deviceName)\" to verify your encrypted connection.")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(16)

                    CurioFormDivider()

                    CurioFormControlRow("Verification Code", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Copy Safety Number") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(safety, forType: .string)
                            statusBanner = "Copied Safety Number."
                        }
                        .curioPillButton()
                    }
                }

                CurioFormCard {
                    CurioFormControlRow("Remove Access", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Unlink Device…") {
                            unlinkPrompt = CurioDestructiveImpact.unlinkPeerPrompt(peerName: peer.deviceName) {
                                store.unlinkPeerDevice(peer.deviceID)
                                statusBanner = "Unlinked \(peer.deviceName)."
                                withAnimation(CurioMotion.fluidSpring) {
                                    selectedPeer = nil
                                }
                            }
                        }
                        .foregroundStyle(.red)
                        .curioPillButton()
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .alert(
            unlinkPrompt?.title ?? "Unlink Device?",
            isPresented: Binding(
                get: { unlinkPrompt != nil },
                set: { if !$0 { unlinkPrompt = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) {
                unlinkPrompt = nil
            }
            if let prompt = unlinkPrompt {
                Button(prompt.confirmButtonTitle, role: .destructive) {
                    let action = prompt.onConfirm
                    unlinkPrompt = nil
                    action()
                }
            }
        } message: {
            if let prompt = unlinkPrompt {
                Text(prompt.message)
            }
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        withAnimation(CurioMotion.fluidSpring) {
                            selectedPeer = nil
                        }
                    } label: {
                        CurioMacToolbarIcon("chevron.backward")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Back to Linked Devices")
                    Spacer()
                }
                Text(peer.deviceName)
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
    }

    private func generatePairingCodeAfterAuth() {
        Task {
            let authed = (try? await BiometricGate.authenticate(reason: "Link a trusted device to your Curio workspace")) ?? false
            guard authed else {
                statusBanner = "Authentication cancelled."
                return
            }
            if store.collections.contains(where: \.isLocked),
               !store.vaultKeyManager.isVaultKeyAvailable {
                statusBanner = "Unlock a protected collection first so your decryption key can be encapsulated for the new device."
                return
            }
            if store.vaultKeyManager.hasExistingVaultConfiguration,
               !store.vaultKeyManager.isVaultKeyAvailable {
                if store.vaultKeyManager.isRAMOnlyPassphraseMode {
                    statusBanner = "Unlock your RAM-Only Vault Passphrase first so your decryption key can be encapsulated for the new device."
                    return
                }
                do {
                    _ = try store.vaultKeyManager.resolveOrCreateActiveKey()
                } catch {
                    statusBanner = "Unlock your Vault Decryption Key first before linking a new device."
                    return
                }
            }
            let syncSettings = CurioSyncSettings.shared
            let cloudRelayActive = syncSettings.isEncryptediCloudRelayEnabled && !CurioPrivacyPolicy.shared.isOfflineModeEnabled
            let port = await store.localPeerSync.prepareListenerForPairingSession(isCloudRelayActive: cloudRelayActive)
            store.syncStatusRevision &+= 1
            let lanIP = (port != nil) ? LocalPeerSyncService.primaryLocalIPv4Address() : nil
            do {
                let (desc, offer) = try store.syncKeyring.createPairingSession(localHost: lanIP, localPort: port)
                activeSession = desc
                offlineOfferToken = offer
                CurioTipKitCoordinator.markSyncServiceUsed()
                if let lanIP, let port, port > 0 {
                    statusBanner = "Listening on local network (\(lanIP):\(port))"
                } else if cloudRelayActive {
                    statusBanner = "Ready to link over Encrypted iCloud Relay."
                } else {
                    statusBanner = "Connect to Wi-Fi or Personal Hotspot for local QR pairing, or enable Encrypted iCloud Relay."
                }
            } catch {
                statusBanner = error.localizedDescription
            }
        }
    }

    private func joinPeerByURI() {
        let trimmed = joinURIInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isPairingPeer = true
        Task {
            do {
                try await store.localPeerSync.pairOverLocalNetwork(qrURI: trimmed)
                try? store.reloadFromDatabase()
                joinURIInput = ""
                store.lastSyncErrorMessage = nil
                statusBanner = "Linked device and completed initial encrypted sync."
                store.syncStatusRevision &+= 1
                CurioTipKitCoordinator.markSyncServiceUsed()
            } catch let localError {
                if CurioSyncSettings.shared.isEncryptediCloudRelayEnabled && !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                    do {
                        let descriptor = try QRPairingSessionDescriptor.parse(qrURI: trimmed)
                        try await store.iCloudRelay.depositPairingRequest(descriptor: descriptor, using: store.syncCoordinator)
                        statusBanner = "Waiting for host approval over Encrypted iCloud Relay…"
                        var linked = false
                        for _ in 0..<15 {
                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                            if try await store.iCloudRelay.pollPairingGrant(descriptor: descriptor, using: store.syncCoordinator) {
                                linked = true
                                break
                            }
                        }
                        if linked {
                            try? store.reloadFromDatabase()
                            joinURIInput = ""
                            store.lastSyncErrorMessage = nil
                            statusBanner = "Linked device over Encrypted iCloud Relay."
                            store.syncStatusRevision &+= 1
                            CurioTipKitCoordinator.markSyncServiceUsed()
                        } else {
                            store.lastSyncErrorMessage = "Timed out waiting for host approval over iCloud Relay."
                            statusBanner = "Timed out waiting for host approval over iCloud Relay."
                            store.syncStatusRevision &+= 1
                        }
                    } catch {
                        store.lastSyncErrorMessage = error.localizedDescription
                        statusBanner = error.localizedDescription
                        store.syncStatusRevision &+= 1
                    }
                } else {
                    store.lastSyncErrorMessage = localError.localizedDescription
                    statusBanner = localError.localizedDescription
                    store.syncStatusRevision &+= 1
                }
            }
            isPairingPeer = false
        }
    }

    private func handleEncryptediCloudRelayToggle(_ requested: Bool) {
        let syncSettings = CurioSyncSettings.shared
        guard requested else {
            syncSettings.isEncryptediCloudRelayEnabled = false
            CurioTipKitCoordinator.markSyncServiceUsed()
            store.syncStatusRevision &+= 1
            return
        }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            showiCloudOfflineConsentAlert = true
            return
        }
        completeEnableEncryptediCloudRelay()
    }

    private func completeEnableEncryptediCloudRelay() {
        let syncSettings = CurioSyncSettings.shared
        if !ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled && !store.iCloudRelay.isReadyWithoutFolderPrompt {
            guard chooseiCloudRelayFolder() else {
                syncSettings.isEncryptediCloudRelayEnabled = false
                store.syncStatusRevision &+= 1
                return
            }
        }
        syncSettings.isEncryptediCloudRelayEnabled = true
        if ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled {
            NSApplication.shared.registerForRemoteNotifications()
        }
        CurioTipKitCoordinator.markSyncServiceUsed()
        statusBanner = "Enabled Encrypted iCloud Relay (\(store.iCloudRelay.activeTransportBacking.displayLabel))."
        store.syncStatusRevision &+= 1
        store.scheduleAutomaticSyncIfEnabled(delayNanoseconds: 200_000_000)
    }

    @discardableResult
    private func chooseiCloudRelayFolder() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Enable iCloud Relay"
        panel.message = "Select your iCloud Drive folder so Curio can exchange zero-knowledge padded sync envelopes in CurioEncryptedRelay."

        if let defaultRoot = ZeroKnowledgeiCloudRelay.defaultLocaliCloudDriveRootURL,
           FileManager.default.fileExists(atPath: defaultRoot.path) {
            let suggestedSubfolder = defaultRoot.appendingPathComponent(
                ZeroKnowledgeiCloudRelay.relaySubfolderName,
                isDirectory: true
            )
            try? FileManager.default.createDirectory(at: suggestedSubfolder, withIntermediateDirectories: true)
            panel.directoryURL = FileManager.default.fileExists(atPath: suggestedSubfolder.path)
                ? suggestedSubfolder
                : defaultRoot
        }

        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            return false
        }
        do {
            let configuredURL = try ZeroKnowledgeiCloudRelay.configureRelayDirectoryBookmark(from: selectedURL)
            statusBanner = "Configured iCloud Relay folder: \(configuredURL.lastPathComponent)"
            store.syncStatusRevision &+= 1
            return true
        } catch {
            statusBanner = error.localizedDescription
            return false
        }
    }

    private func chooseBlindMailboxFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Sync Folder"
        panel.message = "Choose an iCloud Drive, Proton Drive, Syncthing, or local folder for blinded encrypted sync envelopes."
        if panel.runModal() == .OK, let url = panel.url {
            let bookmark = (try? url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )) ?? (try? url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ))
            CurioSyncSettings.shared.blindMailboxBookmarkData = bookmark
            CurioSyncSettings.shared.blindMailboxDirectoryPath = url.path
            store.syncStatusRevision &+= 1
            statusBanner = "Configured Blind Mailbox folder: \(url.lastPathComponent)"
        }
    }
}

/// Displays the strictly scrubbed, zero-telemetry plain-text report on screen for line-by-line user inspection before copying or saving.
public struct LocalDiagnosticsReportSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var reportText: String = ""

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                }
                Text("Local Diagnostic Report")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)

            Text("Zero telemetry: Curio never uploads crash logs or diagnostics automatically. Inspect every line below — paths, UUIDs, keys, and collection/document names are automatically scrubbed.")
                .font(CurioTypography.secondaryMeta)
                .foregroundStyle(.secondary)
                .padding(.horizontal, CurioSpacing.lg)

            ScrollView {
                Text(reportText)
                    .font(CurioTypography.codeCaption)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(CurioSpacing.md)
            }
            .curioFluidScroll(edgeBlurLength: 18)
            .curioGroupedCard(cornerRadius: 12)
            .padding(.horizontal, CurioSpacing.lg)

            HStack(spacing: 8) {
                Button("Clear") {
                    ZeroTelemetryDiagnostics.shared.clearAll()
                    reportText = store.generateInspectableDiagnosticReport()
                }
                .curioPillButton()

                Spacer()

                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(reportText, forType: .string)
                    store.alertBannerMessage = "Copied scrubbed diagnostic report."
                }
                .curioPillButton()

                Button("Save…") {
                    let panel = NSSavePanel()
                    panel.nameFieldStringValue = "Curio-Diagnostics-Report.txt"
                    panel.allowedContentTypes = [.plainText]
                    if panel.runModal() == .OK, let url = panel.url {
                        do {
                            try Data(reportText.utf8).write(to: url, options: .atomic)
                            store.showUndoDeleteBanner = false
                            store.alertBannerMessage = "Saved diagnostic report."
                        } catch {
                            store.showUndoDeleteBanner = false
                            store.alertBannerMessage = error.localizedDescription
                        }
                    }
                }
                .curioPillButton(prominent: true)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .padding(.bottom, CurioSpacing.md)
        }
        .curioFlexibleSheetFrame(idealWidth: 520, idealHeight: 470)
        .onAppear {
            reportText = store.generateInspectableDiagnosticReport()
        }
    }
}

