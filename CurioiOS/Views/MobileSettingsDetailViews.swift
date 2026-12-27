import AppIntents
import CurioCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Subpage 3B: `Privacy & Security` + Dedicated Progressive-Disclosure Subpages

struct MobileInlineInfoButton: View {
    let title: String
    let summary: String
    var steps: [(heading: String, detail: String)] = []
    var example: String? = nil

    @State private var showSheet: Bool = false

    var body: some View {
        Button {
            showSheet = true
        } label: {
            Image(systemName: "info.circle")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.vertical, 2)
                .padding(.horizontal, 2)
                .contentShape(Circle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("About \(title)")
        .sheet(isPresented: $showSheet) {
            MobileInfoGuideSheet(
                title: title,
                summary: summary,
                steps: steps,
                example: example
            )
            .presentationDetents([.medium, .large])
        }
    }
}

struct CurioMobileSectionHeaderWithInfo: View {
    let title: String
    var infoTitle: String? = nil
    let summary: String
    var steps: [(heading: String, detail: String)] = []

    var body: some View {
        HStack(spacing: 6) {
            CurioMobileSectionHeader(title)
            MobileInlineInfoButton(
                title: infoTitle ?? title,
                summary: summary,
                steps: steps
            )
        }
        .textCase(nil)
    }
}

struct PrivacyAndSecuritySettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared
        let totalOfflineItems = store.coreStore.localCatalogIndex.totalIndexedItems()

        return List {
            Section {
                Toggle(isOn: Binding(
                    get: { policy.isOfflineModeEnabled },
                    set: { val in
                        withAnimation(CurioSymbolMicroMotion.quickSpring) {
                            policy.isOfflineModeEnabled = val
                            store.privacyRefreshRevision &+= 1
                        }
                    }
                )) {
                    HStack(spacing: 8) {
                        CurioOfflineModeStatusIcon(isOffline: policy.isOfflineModeEnabled)
                            .foregroundStyle(Color(hex: "#007AFF"))
                            .frame(width: 22)
                        Text("Offline Mode")
                        MobileInlineInfoButton(
                            title: "Offline Mode",
                            summary: "Blocks all outbound internet connections from Curio. Your collections, notes, barcodes, and offline catalog packs continue working normally.",
                            steps: [
                                ("When On", "Zero internet requests are allowed."),
                                ("When Off", "Permits online catalog auto-fill, pack downloads, and Web Clips.")
                            ]
                        )
                    }
                }

                NavigationLink("Outbound Network Activity") {
                    OutboundNetworkActivityPage(store: store)
                }

                NavigationLink {
                    MobileCatalogPacksSettingsPage(store: store)
                } label: {
                    LabeledContent("Offline Catalog Packs") {
                        Text("\(totalOfflineItems.formatted()) items")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                let bioName = BiometricGate.biometricDisplayName
                Toggle(isOn: Binding(
                    get: { policy.isAppLockEnabled },
                    set: { nextValue in
                        Task { @MainActor in
                            _ = await store.setAppLockEnabled(nextValue)
                        }
                    }
                )) {
                    HStack(spacing: 6) {
                        Label("App Lock (\(bioName))", systemImage: BiometricGate.biometricSymbolName)
                        MobileInlineInfoButton(
                            title: "App Lock (\(bioName))",
                            summary: "Locks the entire Curio app behind \(bioName) whenever you open Curio or return after your Auto-Lock timer.",
                            steps: [
                                ("Automatic Unlock", "Prompts \(bioName) automatically as soon as Curio comes to the foreground."),
                                ("Emergency Recovery", "Your 28-character Decryption Key or RAM-Only Passphrase can also unlock Curio if biometrics are unavailable.")
                            ]
                        )
                    }
                }

                HStack(spacing: 8) {
                    Text("Auto-Lock")
                    MobileInlineInfoButton(
                        title: "Automatic Re-Lock Timer",
                        summary: "Controls how long Curio and unlocked protected collections stay open in the background before requiring \(bioName) or your passphrase again."
                    )
                    Spacer()
                    Picker("Auto-Lock", selection: Binding(
                        get: { policy.autoLockTimeoutSeconds },
                        set: { val in
                            Task { @MainActor in
                                await store.configureAutoLockTimeout(val)
                            }
                        }
                    )) {
                        Text("Immediately").tag(1)
                        Text("After 1 Minute").tag(60)
                        Text("After 5 Minutes").tag(300)
                        Text("After 15 Minutes").tag(900)
                        Text("On Relaunch Only").tag(0)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                HStack(spacing: 6) {
                    Button("Lock Curio Now") {
                        store.lockAppNow()
                    }
                    .buttonStyle(.borderless)

                    MobileInlineInfoButton(
                        title: "Lock Curio Now",
                        summary: "Immediately locks the entire Curio app behind \(bioName) and clears active collection decryption keys from memory."
                    )
                    Spacer()
                }

                NavigationLink("Decryption Key & Passphrase") {
                    VaultDecryptionKeyPage(store: store)
                }

                HStack(spacing: 6) {
                    Button("Lock Protected Collections") {
                        store.lockAllProtectedCollections()
                        store.showToast("Locked protected collections")
                    }
                    .buttonStyle(.borderless)

                    MobileInlineInfoButton(
                        title: "Lock Protected Collections",
                        summary: "Immediately locks every currently unlocked collection and notebook and clears active decryption keys from memory."
                    )
                    Spacer()
                }

                if store.coreStore.blockedFreeTierShareSpoolCount > 0 {
                    HStack {
                        Text("Paused Shared Items (\(store.coreStore.blockedFreeTierShareSpoolCount))")
                            .font(.subheadline)
                        Spacer()
                        Button("Retry") {
                            store.coreStore.resetFreeTierBlockedShareSpoolNotifications()
                            store.ingestPendingShareItems(silent: false)
                            store.privacyRefreshRevision &+= 1
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("Clear", role: .destructive) {
                            store.coreStore.discardBlockedFreeTierShareSpoolEntries()
                            store.privacyRefreshRevision &+= 1
                            store.showToast("Cleared paused shared items")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "App Lock & Encryption",
                    summary: "Protect the entire Curio app with \(BiometricGate.biometricDisplayName) and encrypt sensitive collections on your device with keys that only you control."
                )
            }
            .textCase(nil)

            Section {
                ForEach(store.collections) { col in
                    Toggle(isOn: Binding(
                        get: { col.isLocked },
                        set: { val in
                            var copy = col
                            copy.isLocked = val
                            store.updateCollection(copy)
                        }
                    )) {
                        HStack(spacing: 10) {
                            CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 26)
                            Text(col.name)
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Protected Collections",
                    infoTitle: "Protected Collections & Notebooks",
                    summary: "Turning on protection encrypts every document, note, field value, and attached photo in that collection or notebook on disk using AES-256-GCM.",
                    steps: [
                        ("Face ID or Passphrase Required", "Locked items cannot be opened without your authentication."),
                        ("Hidden While Locked", "Locked content stays excluded from global search, widgets, and Shortcuts until unlocked.")
                    ]
                )
            }
            .textCase(nil)

            Section {
                Toggle(isOn: Binding(
                    get: { policy.stripImageMetadataOnImport },
                    set: { policy.stripImageMetadataOnImport = $0; store.privacyRefreshRevision &+= 1 }
                )) {
                    HStack(spacing: 6) {
                        Text("Strip Photo GPS & Metadata")
                        MobileInlineInfoButton(
                            title: "Strip Photo GPS & Metadata",
                            summary: "Automatically removes hidden camera location (GPS), timestamps, and device serial numbers from photos and cover images when you add them."
                        )
                    }
                }

                Toggle(isOn: Binding(
                    get: { policy.blurWhenInactive },
                    set: { policy.blurWhenInactive = $0; store.privacyRefreshRevision &+= 1 }
                )) {
                    HStack(spacing: 6) {
                        Text("Blur Protected Views in Background")
                        MobileInlineInfoButton(
                            title: "Privacy Blur in App Switcher",
                            summary: "Covers your screen with a privacy blur whenever you switch apps so sensitive information isn't visible in the iOS App Switcher."
                        )
                    }
                }

                Toggle(isOn: Binding(
                    get: { policy.excludeFromSystemBackups },
                    set: { policy.excludeFromSystemBackups = $0; store.applyBackupExclusionPolicy() }
                )) {
                    HStack(spacing: 6) {
                        Text("Exclude from System Backups")
                        MobileInlineInfoButton(
                            title: "Exclude from Device Backups",
                            summary: "Marks Curio's local database folder so standard iCloud or Finder device backups skip it. You can still export password-encrypted .curioarchive backups anytime in Spreadsheets, Import & Export."
                        )
                    }
                }

                NavigationLink("Verifiable Privacy Proof") {
                    VerifiablePrivacyProofPage(store: store)
                }

                NavigationLink("Local Diagnostics") {
                    LocalDiagnosticsPage(store: store)
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Data Hygiene & Access",
                    summary: "Control camera metadata removal, app-switcher privacy blur, system backup exclusions, and local privacy verification."
                )
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Privacy & Security")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Privacy & Security",
                    summary: "Curio runs locally on your device with zero accounts, zero cloud servers, and zero telemetry.",
                    steps: [
                        ("Offline Mode", "Blocks all outbound internet requests until you turn it off for online auto-fill or Web Clips."),
                        ("Protected Collections", "Encrypts every document value and image attachment on disk, gated by Face ID or your RAM-Only Passphrase."),
                        ("Data Hygiene", "Deleted database rows are overwritten and photo GPS/EXIF metadata is stripped on import.")
                    ]
                )
            }
        }
        .sheet(
            isPresented: Binding(
                get: { store.pendingFirstTimeDecryptionKey != nil },
                set: { if !$0 { store.pendingFirstTimeDecryptionKey = nil } }
            )
        ) {
            if let key = store.pendingFirstTimeDecryptionKey {
                MobileFirstTimeDecryptionKeySheet(store: store, decryptionKey: key)
            }
        }
    }
}

struct MobileFirstTimeDecryptionKeySheet: View {
    @Bindable var store: MobileWorkspaceStore
    let decryptionKey: String

    @State private var didCopyKey: Bool = false
    @State private var hasConfirmedSaved: Bool = false

    private var canFinish: Bool {
        didCopyKey || hasConfirmedSaved
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Save and Copy Your Decryption Key")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text("Curio encrypts your content on your device and has no servers or accounts. Save and copy this 28-character Decryption Key somewhere safe — Curio cannot access or recover your content if you lose this key.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(decryptionKey)
                        .font(.system(.body, design: .monospaced).weight(.medium))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(.tertiarySystemFill))
                        )

                    VStack(spacing: 12) {
                        Button {
                            store.copySensitiveSecret(decryptionKey)
                            CurioSymbolMicroMotion.fireLightImpact()
                            withAnimation(CurioSymbolMicroMotion.quickSpring) {
                                didCopyKey = true
                            }
                            hasConfirmedSaved = true
                        } label: {
                            Label(
                                didCopyKey ? "Copied Decryption Key" : "Copy Decryption Key",
                                systemImage: didCopyKey ? "checkmark" : "doc.on.doc"
                            )
                            .curioCopyCheckmarkTransition()
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                        .controlSize(.large)

                        ShareLink(
                            item: CurioPrivacyPolicy.formattedRecoveryKeyDocument(recoveryKey: decryptionKey),
                            preview: SharePreview("Curio Decryption Key")
                        ) {
                            Label("Save Recovery Key…", systemImage: "square.and.arrow.up")
                                .font(.body)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.blue)
                        .controlSize(.large)
                    }

                    Toggle("I saved my Decryption Key in a safe place", isOn: $hasConfirmedSaved)
                        .font(.body)
                        .tint(.blue)
                        .padding(.top, 4)
                }
                .padding(20)
            }
            .navigationTitle("Decryption Key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
                        store.pendingFirstTimeDecryptionKey = nil
                    }
                    .fontWeight(.semibold)
                    .disabled(!canFinish)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(!canFinish)
        .onDisappear {
            if canFinish {
                CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
            }
        }
    }
}

struct OutboundNetworkActivityPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var refreshTick: Int = 0

    var body: some View {
        let _ = refreshTick
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return List {
            Section {
                ForEach(CatalogProviderID.allCases) { provider in
                    Toggle(provider.displayName, isOn: Binding(
                        get: { policy.isProviderEnabled(provider) },
                        set: {
                            policy.setProviderEnabled($0, for: provider)
                            refreshTick &+= 1
                            store.privacyRefreshRevision &+= 1
                        }
                    ))
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Allowed Online Catalog Providers",
                    summary: "Choose which online providers Curio is allowed to query when Offline Mode is turned off. Turning off a provider blocks all requests to that service."
                )
            }
            .textCase(nil)

            Section {
                if policy.recentOutboundRequests.isEmpty {
                    Text("Zero outbound connections in this session.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(policy.recentOutboundRequests) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.host)
                                    .font(.system(.footnote, design: .monospaced))
                                Text(entry.outcome)
                                    .font(.caption)
                                    .foregroundStyle(entry.wasBlocked ? .orange : .secondary)
                            }
                            Spacer()
                            Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                    }

                    Button("Clear Log") {
                        policy.clearOutboundRequestLog()
                        refreshTick &+= 1
                    }
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Session Outbound Log",
                    summary: "Records every permitted or blocked internet request made during this session. Stored in memory only and cleared automatically when you close Curio."
                )
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Outbound Network Activity")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Outbound Network Activity",
                    summary: "Control exactly which online catalog sources can be contacted when Offline Mode is off, and inspect an ephemeral in-memory log of every request."
                )
            }
        }
    }
}

struct VaultDecryptionKeyPage: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var revealedKey: String?
    @State private var newPassphrase: String = ""
    @State private var recoveryInput: String = ""
    @State private var importKeyInput: String = ""
    @State private var pendingDestructiveImportKey: String?
    @State private var showDestructiveImportAlert: Bool = false

    var body: some View {
        Form {
            Section {
                if let key = revealedKey {
                    Text(key)
                        .font(.system(.subheadline, design: .monospaced))
                        .textSelection(.enabled)

                    Button {
                        store.copySensitiveSecret(key)
                        CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
                    } label: {
                        Label("Copy Key (Clears in 45s)", systemImage: "doc.on.doc")
                    }

                    Button {
                        revealedKey = nil
                    } label: {
                        Label("Hide Key", systemImage: "eye.slash")
                    }
                    .help("Hide")
                } else {
                    Button {
                        Task {
                            let ok = await store.authenticateBiometricsOrPasscode(reason: "Reveal your 28-character Decryption Key")
                            guard ok else { return }
                            revealedKey = try? store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                        }
                    } label: {
                        Label("Reveal Decryption Key…", systemImage: "eye")
                    }
                    .help("Reveal")
                    .disabled(store.vaultKeyManager.isRAMOnlyPassphraseMode)
                }
            } header: {
                CurioMobileSectionHeader("28-Character Decryption Key")
            }
            .textCase(nil)

            Section {
                if store.vaultKeyManager.isRAMOnlyPassphraseMode {
                    LabeledContent("Mode", value: "RAM-Only Active")

                    TextField("28-character Decryption Key", text: $recoveryInput)
                        .font(.system(.footnote, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Restore Face ID Keychain Mode") {
                        do {
                            try store.vaultKeyManager.restoreKeychainMode(withRecoveryKey: recoveryInput)
                            recoveryInput = ""
                            store.privacyRefreshRevision &+= 1
                            store.showToast("Restored Face ID Keychain mode")
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    }
                    .disabled(recoveryInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } else {
                    SecureField("Set Passphrase (min 6 characters)", text: $newPassphrase)

                    Button("Enable RAM-Only Passphrase Mode") {
                        Task {
                            let ok = await store.authenticateBiometricsOrPasscode(reason: "Enable RAM-Only Passphrase Mode")
                            guard ok else { return }
                            do {
                                _ = try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                                try store.vaultKeyManager.enableRAMOnlyPassphrase(newPassphrase)
                                CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
                                newPassphrase = ""
                                revealedKey = nil
                                store.privacyRefreshRevision &+= 1
                                store.showToast("Enabled RAM-Only Passphrase Mode")
                            } catch {
                                store.showToast(error.localizedDescription)
                            }
                        }
                    }
                    .disabled(newPassphrase.trimmingCharacters(in: .whitespacesAndNewlines).count < 6)
                }
            } header: {
                CurioMobileSectionHeader("RAM-Only Passphrase Mode")
            }
            .textCase(nil)

            if !store.vaultKeyManager.isRAMOnlyPassphraseMode {
                Section {
                    SecureField("XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX", text: $importKeyInput)
                        .font(.system(.footnote, design: .monospaced))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .privacySensitive()

                    Button("Import Decryption Key") {
                        let candidate = importKeyInput
                        Task { @MainActor in
                            await performAuthenticatedRecoveryKeyImport(candidate, allowDestructiveReset: false)
                        }
                    }
                    .disabled(importKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    CurioMobileSectionHeaderWithInfo(
                        title: "Import Existing Decryption Key",
                        summary: "Import a 28-character Decryption Key saved from a previous Curio backup or another device."
                    )
                }
                .textCase(nil)
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Decryption Key")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            scrubSensitiveKeyState()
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
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            scrubSensitiveKeyState()
        }
        .alert("Replace Existing Vault Key?", isPresented: $showDestructiveImportAlert) {
            Button("Cancel", role: .cancel) {
                pendingDestructiveImportKey = nil
            }
            Button("Replace Vault Key", role: .destructive) {
                guard let key = pendingDestructiveImportKey else { return }
                pendingDestructiveImportKey = nil
                Task { @MainActor in
                    await performAuthenticatedRecoveryKeyImport(key, allowDestructiveReset: true)
                }
            }
        } message: {
            Text("The Decryption Key you entered does not match the encrypted collections currently stored on this device. Replacing the vault key will make existing local protected items unreadable unless you still have their original key.")
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Decryption Key",
                    summary: "Store your 28-character Decryption Key in a safe offline place. Because Curio has zero servers, nobody else can recover encrypted collections without your key or passphrase.",
                    steps: [
                        ("Face ID Keychain Mode", "Stores your decryption key in ThisDeviceOnly Keychain gated by Face ID or device passcode."),
                        ("RAM-Only Passphrase Mode", "Removes the unwrapped key from Keychain so your decryption key exists in RAM only while unlocked.")
                    ]
                )
            }
        }
    }

    private func scrubSensitiveKeyState() {
        revealedKey = nil
        newPassphrase = ""
        recoveryInput = ""
        importKeyInput = ""
        pendingDestructiveImportKey = nil
    }

    @MainActor
    private func performAuthenticatedRecoveryKeyImport(_ rawKey: String, allowDestructiveReset: Bool) async {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if !allowDestructiveReset && store.vaultKeyManager.hasExistingVaultConfiguration {
            let ok = await store.authenticateBiometricsOrPasscode(
                reason: "Import a 28-character Curio Decryption Key"
            )
            guard ok else { return }
        }

        do {
            _ = try store.vaultKeyManager.importRecoveryKey(trimmed, allowDestructiveReset: allowDestructiveReset)
            CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup = true
            store.pendingFirstTimeDecryptionKey = nil
            importKeyInput = ""
            revealedKey = nil
            try? store.reloadFromDatabase()
            store.privacyRefreshRevision &+= 1
            store.showToast(
                allowDestructiveReset
                    ? "Replaced device vault key"
                    : "Imported Decryption Key"
            )
        } catch CurioSecurityError.vaultKeyMismatchRequiresDestructiveReset {
            pendingDestructiveImportKey = trimmed
            showDestructiveImportAlert = true
        } catch {
            store.showToast(error.localizedDescription)
        }
    }
}

struct VerifiablePrivacyProofPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return List {
            Section {
                LabeledContent("Cloud Accounts & Telemetry", value: "None")
                LabeledContent("Network Lockdown", value: policy.isOfflineModeEnabled ? "Offline" : "Catalog Allowed")
                LabeledContent(
                    "Encryption Key Storage",
                    value: store.vaultKeyManager.isRAMOnlyPassphraseMode ? "RAM-Only Passphrase" : "ThisDeviceOnly Keychain"
                )
                LabeledContent("Document & Media Cipher", value: "AES-256-GCM")
                LabeledContent("SQLite secure_delete", value: store.database.isSecureDeleteEnabled ? "Enabled" : "Standard")
                LabeledContent("Photo Metadata Stripping", value: policy.stripImageMetadataOnImport ? "Enabled" : "Off")
                LabeledContent(
                    "Apple Shortcuts & Siri",
                    value: policy.allowAppleShortcutsAccess ? "Per-Collection Policy" : "Disabled"
                )
                LabeledContent(
                    "Encrypted iCloud Relay",
                    value: CurioSyncSettings.shared.isEncryptediCloudRelayEnabled ? "Enabled (Zero-Knowledge)" : "Off"
                )
            } header: {
                CurioMobileSectionHeader("Live Runtime Posture")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Verifiable Privacy Proof")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Verifiable Privacy Proof",
                    summary: "Curio embeds zero analytics, crash reporters, or third-party SDKs, and runs entirely inside your local device sandbox."
                )
            }
        }
    }
}

struct LocalDiagnosticsPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var report: String = ""

    var body: some View {
        List {
            Section {
                Text(report)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(.vertical, 4)
            } header: {
                CurioMobileSectionHeader("Inspectable Report")
            }
            .textCase(nil)

            Section {
                Button("Copy Report") {
                    UIPasteboard.general.string = report
                    store.showToast("Copied scrubbed report")
                }

                ShareLink(item: report) {
                    Text("Share Report…")
                }

                Button("Clear Diagnostics", role: .destructive) {
                    ZeroTelemetryDiagnostics.shared.clearAll()
                    report = store.generateInspectableDiagnosticReport()
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Local Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Local Diagnostics",
                    summary: "Curio never uploads diagnostics automatically. File paths, UUIDs, keys, and collection or document names are scrubbed locally before inspection."
                )
            }
        }
        .onAppear {
            report = store.generateInspectableDiagnosticReport()
        }
    }
}

// MARK: - Subpage 3C: `Storage Usage`

struct StorageUsageSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let dbBytes = store.databaseSizeBytes
        let mediaBytes = store.mediaVaultSizeBytes

        return List {
            Section {
                LabeledContent("Collections", value: "\(store.collections.count)")
                LabeledContent("Documents", value: "\(store.orderedDocumentIDs.count)")
                LabeledContent("Lists", value: "\(store.picklists.count)")
            }

            Section {
                LabeledContent("Database Size", value: ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file))
                LabeledContent("Media Attachments Size", value: ByteCountFormatter.string(fromByteCount: mediaBytes, countStyle: .file))

                Button("Compact Database") {
                    do {
                        try store.database.compactAndWipeFreeSpace()
                        store.privacyRefreshRevision &+= 1
                        store.showToast("Compacted database")
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                }

                Button("Add Example Collections…") {
                    store.requestInstallExampleCollectionsConfirmation()
                }
            } header: {
                CurioMobileSectionHeader("On-Device Storage")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Storage Usage")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Storage Usage",
                    summary: "Your workspace is stored locally in SQLite WAL mode with PRAGMA secure_delete = ON alongside content-addressed encrypted media attachments."
                )
            }
        }
    }
}

// MARK: - Subpage 3D & Modal Sheet: `Curio Pro` (1:1 Mac Verbiage: `documents`)

struct CurioProSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        MobileProPaywallContent(
            proStore: store.proStore,
            activeCollectionName: store.activeCollection?.name,
            activeCollectionDocCount: store.activeCollection.map { store.documents(in: $0.id).count }
        )
        .navigationTitle("Curio Pro")
        .navigationBarTitleDisplayMode(.inline)
    }
}

public struct MobileProPaywallSheet: View {
    @Bindable var proStore: CurioProStore
    public var activeCollectionName: String?
    public var activeCollectionDocCount: Int?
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
        NavigationStack {
            MobileProPaywallContent(
                proStore: proStore,
                activeCollectionName: activeCollectionName,
                activeCollectionDocCount: activeCollectionDocCount
            )
            .navigationTitle("Curio Pro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
    }
}

struct MobileProPaywallContent: View {
    @Bindable var proStore: CurioProStore
    var activeCollectionName: String?
    var activeCollectionDocCount: Int?

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    CurioMobileBadgeIcon(systemName: "crown.fill", colorHex: "#5856D6", size: 52)
                        .padding(.top, 6)

                    Text("Curio Pro")
                        .font(.title2.weight(.bold))

                    Text(
                        proStore.isProUnlocked
                            ? "Unlimited documents are unlocked across iPhone, iPad, and Mac."
                            : "Up to \(CurioProStore.freeDocumentCapPerCollection) documents per collection are free. Unlock unlimited documents with one lifetime purchase."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            if !proStore.isProUnlocked,
               let colName = activeCollectionName,
               let count = activeCollectionDocCount {
                Section {
                    LabeledContent(colName, value: "\(count) / \(CurioProStore.freeDocumentCapPerCollection) documents")
                }
            }

            Section {
                Label("Unlimited documents in every collection", systemImage: "infinity")
                Label("All 23 field types, Group fields & live formulas", systemImage: "function")
                Label("Encrypted Device Sync & Protected Collections", systemImage: "lock.shield.fill")
                Label("Universal Purchase + Family Sharing", systemImage: "person.2.fill")
            } header: {
                CurioMobileSectionHeader("Included in Curio Pro")
            }
            .textCase(nil)

            Section {
                if proStore.isProUnlocked {
                    Label("Lifetime Active", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                        .fontWeight(.semibold)
                    if let summary = proStore.activeEntitlementSummary {
                        LabeledContent("Entitlement", value: summary)
                    }
                } else {
                    Button {
                        Task { await proStore.purchaseLifetimeUnlock() }
                    } label: {
                        Text(proStore.isPurchasing ? "Purchasing…" : "Unlock Lifetime Pro — \(proStore.formattedLifetimePrice)")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(proStore.isPurchasing || proStore.isRestoring)

                    Button(proStore.isRestoring ? "Restoring…" : "Restore Purchase") {
                        Task { await proStore.restorePurchases() }
                    }
                    .disabled(proStore.isPurchasing || proStore.isRestoring)
                }

                if let status = proStore.purchaseStatusMessage, !status.isEmpty {
                    Label(status, systemImage: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.green)
                } else if let err = proStore.purchaseErrorMessage, !err.isEmpty {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            } footer: {
                HStack(spacing: 20) {
                    Link("Privacy Policy", destination: URL(string: "https://curiodb.app/privacy.html")!)
                    Link("Terms of Use", destination: URL(string: "https://curiodb.app/terms.html")!)
                }
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 6)
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .task {
            if proStore.lifetimeProduct == nil {
                await proStore.refreshStoreKitState()
            }
        }
    }
}

// MARK: - Subpage 4: `Quick Guide` (Clean List of 6 Topics -> Separate Detail Page per Topic)

enum MobileQuickGuideTopic: String, CaseIterable, Identifiable {
    case collections
    case fieldsAndFormulas
    case documentsAndLinks
    case summaryExplorerCharts
    case spreadsheetsImportExport
    case shortcutsAndDeepLinks

    var id: String { rawValue }

    var numberTitle: String {
        switch self {
        case .collections: return "1. Collections & Sub-collections"
        case .fieldsAndFormulas: return "2. Fields, Dividers & Formulas"
        case .documentsAndLinks: return "3. Documents & Cross-References"
        case .summaryExplorerCharts: return "4. Summary, Explorer & Charts"
        case .spreadsheetsImportExport: return "5. Spreadsheets, Import & Export"
        case .shortcutsAndDeepLinks: return "6. Siri Shortcuts & Deep Links"
        }
    }

    var shortTitle: String {
        switch self {
        case .collections: return "Collections & Sub-collections"
        case .fieldsAndFormulas: return "Fields, Dividers & Formulas"
        case .documentsAndLinks: return "Documents & Cross-References"
        case .summaryExplorerCharts: return "Summary, Explorer & Charts"
        case .spreadsheetsImportExport: return "Spreadsheets, Import & Export"
        case .shortcutsAndDeepLinks: return "Shortcuts & Deep Links"
        }
    }

    var iconName: String {
        switch self {
        case .collections: return "folder.fill.badge.plus"
        case .fieldsAndFormulas: return "slider.horizontal.3"
        case .documentsAndLinks: return "link.circle.fill"
        case .summaryExplorerCharts: return "chart.pie.fill"
        case .spreadsheetsImportExport: return "tablecells.fill"
        case .shortcutsAndDeepLinks: return "sparkles.rectangle.stack.fill"
        }
    }

    var colorHex: String {
        switch self {
        case .collections: return "#007AFF"
        case .fieldsAndFormulas: return "#5856D6"
        case .documentsAndLinks: return "#34C759"
        case .summaryExplorerCharts: return "#FF9500"
        case .spreadsheetsImportExport: return "#00C7BE"
        case .shortcutsAndDeepLinks: return "#AF52DE"
        }
    }

    var overview: String {
        switch self {
        case .collections:
            return "Organize books, subscriptions, research, inventory, or media into structured collections — and nest sub-collections cleanly inside parent folders."
        case .fieldsAndFormulas:
            return "Customize every collection with 23 specialized field types — including repeating Group fields, Conditional Visibility rules, live Formulas, and cross-collection Summary rollups."
        case .documentsAndLinks:
            return "Capture rich documents with cover art, encrypted passwords, and two-way relational links that connect documents across collections."
        case .summaryExplorerCharts:
            return "Aggregate live totals in the Summary card, switch between List, Gallery, Table, and Board views, or open the Charts modal."
        case .spreadsheetsImportExport:
            return "Round-trip tables effortlessly with Apple Numbers, Excel, and Google Sheets without creating duplicate rows, or back up your entire workspace."
        case .shortcutsAndDeepLinks:
            return "Automate Curio with 12 native Apple Shortcuts actions and zero-code curio:// quick-capture and deep-link URLs."
        }
    }

    var steps: [(heading: String, detail: String)] {
        switch self {
        case .collections:
            return [
                ("Create a Collection", "Tap + in Collections to start from a custom schema, import a CSV file, or pick a curated template."),
                ("Nest Sub-collections", "Set Location to any parent collection when creating or editing a collection."),
                ("Protect Sensitive Data", "Enable 'Protect with password / Face ID' for AES-256-GCM encryption at rest, or 'Keep on this device only' to exclude a collection from sync."),
                ("Pin Key Documents", "Swipe right on any document or tap the pin icon so important items stay handy in the Pinned tab.")
            ]
        case .fieldsAndFormulas:
            return [
                ("Open Fields", "Open any collection or document and tap ⋯ → Fields to add, edit, or reorder fields."),
                ("Repeating Group Fields", "Add a Group field to capture either a fixed number of numbered slots or a dynamic '+ Add' list of any item type."),
                ("Conditional Field Visibility", "Enable 'Show Only When Conditions Match' on any field to dynamically show or hide fields based on visual rules or formulas."),
                ("Write Live Formulas", "Add a Formula field and tap field tokens like {Amount} to compute math, conditionals, or cross-link expressions."),
                ("Aggregate with Summary Fields", "Add a Summary field pointing to a Document, Documents, or Inverse Relationship field to calculate Count, Sum, Average, Min, or Max.")
            ]
        case .documentsAndLinks:
            return [
                ("Add & Edit Documents", "Tap the compose icon (pencil in a square) in a collection or document to create a new document, or tap the dials icon next to it inside a document to edit that document."),
                ("Link Across Collections", "Add a Document (single link) or Documents (multi-link) field targeting another collection."),
                ("Automatic Two-Way Relationships", "Keep 'Add Inverse Relationship' enabled so the target collection automatically lists every back-linked document."),
                ("Auto-Fill & Barcode Scan", "Enable 'Auto fill from online catalog' on a collection to scan ISBN/EAN barcodes or search public catalogs.")
            ]
        case .summaryExplorerCharts:
            return [
                ("Configure Summary", "Tap ⋯ → Summary in a collection to show live document counts, Sums, Averages, Mins, or Maxes."),
                ("Switch View Modes", "Tap the View Mode button in the toolbar to switch cleanly between List, Gallery, Table, and Board."),
                ("Open Charts Modal", "Tap the Charts button or ⋯ → Charts to open Bar, Donut, and Trend Swift Charts in a popup sheet.")
            ]
        case .spreadsheetsImportExport:
            return [
                ("Copy & Paste Tables", "Open Settings → Spreadsheets, Import & Export to copy a collection for Numbers, Excel, or Google Sheets."),
                ("Idempotent Sync", "Paste & Sync Rows or Sync Spreadsheet File matches rows by Short ID or Title — updating existing documents cleanly without duplicates."),
                ("Encrypted Backups", "Export a zero-knowledge AES-256-GCM encrypted .curioarchive or lossless JSON backup anytime.")
            ]
        case .shortcutsAndDeepLinks:
            return [
                ("Apple Shortcuts", "Search for 'Curio' in Apple Shortcuts to automate Add Document, Find Documents, Calculate Summary, and Sync Spreadsheet."),
                ("Instant URL Capture", "Open curio://add?collection=Name&title=Item&Field=Value links from notes, launchers, or bookmarklets.")
            ]
        }
    }

    var example: String {
        switch self {
        case .collections:
            return "Collections → + → Custom / Import CSV / Templates"
        case .fieldsAndFormulas:
            return "IF({Duration} == \"Year\", {Amount} / 12, {Amount})\nROUND({Price} * 1.0825, 2)"
        case .documentsAndLinks:
            return "curio://open?id=AB12CD"
        case .summaryExplorerCharts:
            return "View Mode → List, Gallery, Table, Board  |  ⋯ → Charts"
        case .spreadsheetsImportExport:
            return "Matched columns on Paste/Sync: Short ID, Title, and Field Names"
        case .shortcutsAndDeepLinks:
            return "curio://add?collection=Subscriptions&title=Linear&Amount=10"
        }
    }
}

struct QuickGuideSettingsPage: View {
    var body: some View {
        List {
            Section {
                ForEach(MobileQuickGuideTopic.allCases) { topic in
                    NavigationLink {
                        QuickGuideTopicDetailPage(topic: topic)
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: topic.iconName, colorHex: topic.colorHex)
                            Text(topic.numberTitle)
                                .font(.body)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Quick Guide")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct QuickGuideTopicDetailPage: View {
    let topic: MobileQuickGuideTopic
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 12) {
                    CurioMobileBadgeIcon(systemName: topic.iconName, colorHex: topic.colorHex, size: 34)
                    Text(topic.overview)
                        .font(.subheadline)
                }
                .padding(.vertical, 4)
            }

            Section {
                ForEach(Array(topic.steps.enumerated()), id: \.offset) { idx, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(idx + 1)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.curioAccessibleForeground(hex: topic.colorHex, colorScheme: colorScheme))
                            .frame(width: 22, height: 22)
                            .background(Color(hex: topic.colorHex).opacity(0.14), in: Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            Text(step.heading)
                                .font(.subheadline.weight(.semibold))
                            Text(step.detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                CurioMobileSectionHeader("How to Use It")
            }
            .textCase(nil)

            Section {
                Text(topic.example)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(.vertical, 2)
            } header: {
                CurioMobileSectionHeader("Example")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle(topic.shortTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Subpage: `Offline Catalog Packs` (Uncrowded Progressive Disclosure with `i` & `>`)

struct MobileCatalogPacksSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var refreshNonce: Int = 0
    @State private var showPackFileImporter: Bool = false
    @State private var manifestURLInput: String = LocalCatalogIndex.defaultOfficialManifestURLString
    @State private var fetchedManifest: CurioCatalogManifest?
    @State private var fetchedManifestURL: URL?
    @State private var isFetchingManifest: Bool = false
    @State private var installingPackID: String?

    var body: some View {
        let _ = store.coreStore.dataRevision
        let _ = refreshNonce
        let index = store.coreStore.localCatalogIndex
        let totalItems = index.totalIndexedItems()
        let categoryCounts = index.categoryItemCounts()
        let activeCategoryCount = CatalogCategory.allCases.filter { $0 != .customREST && (categoryCounts[$0] ?? 0) > 0 }.count
        let packs = index.installedPacks()

        List {
            Section {
                HStack(spacing: 6) {
                    Text("Indexed Items")
                    MobileInlineInfoButton(
                        title: "Indexed Offline Items",
                        summary: "Total reference items stored locally on this device across built-in packs, imported packs, and saved lookups. Searches happen directly on your device without connecting to the internet — even while Offline Mode is on."
                    )
                    Spacer()
                    Text(totalItems.formatted())
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                if activeCategoryCount > 0 {
                    NavigationLink {
                        MobileCatalogCategoriesPage(store: store)
                    } label: {
                        LabeledContent("Categories") {
                            Text("\(activeCategoryCount)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }

                HStack(spacing: 6) {
                    Button {
                        showPackFileImporter = true
                    } label: {
                        Label("Import Pack File…", systemImage: "shippingbox.and.arrow.backward")
                    }
                    .buttonStyle(.borderless)

                    MobileInlineInfoButton(
                        title: "Import Pack File",
                        summary: "Add a .curiocatalog.json or .curiocatalog.json.gz pack file from the Files app or AirDrop. Works 100% offline without turning off Offline Mode."
                    )
                    Spacer()
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Offline Catalog",
                    summary: "Items in your offline catalog are ready immediately when adding or auto-filling documents — with zero internet requests."
                )
            }
            .textCase(nil)

            if !packs.isEmpty {
                Section {
                    ForEach(packs) { pack in
                        NavigationLink {
                            MobileCatalogPackDetailPage(
                                store: store,
                                pack: pack,
                                onDidRemove: { refreshNonce &+= 1 }
                            )
                        } label: {
                            LabeledContent(pack.cleanDisplayName) {
                                Text("\(pack.itemCount.formatted()) items")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                } header: {
                    CurioMobileSectionHeaderWithInfo(
                        title: "Installed Packs",
                        summary: "Tap any pack to view what it includes, check its verification status, or remove imported packs without affecting your saved documents."
                    )
                }
                .textCase(nil)
            }

            Section {
                HStack(spacing: 10) {
                    TextField("https://…/packs/v1/manifest.json", text: $manifestURLInput)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { fetchRemoteManifest() }

                    if isFetchingManifest {
                        ProgressView()
                    } else {
                        Button("Check") {
                            fetchRemoteManifest()
                        }
                        .disabled(manifestURLInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if let manifest = fetchedManifest, let baseURL = fetchedManifestURL {
                    let downloadable = manifest.packs.filter { $0.packID != LocalCatalogIndex.bundledCorePackID }
                    if downloadable.isEmpty {
                        Text("No additional packs listed at this address.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(downloadable) { descriptor in
                            let installedMatch = packs.first { $0.packID == descriptor.packID }
                            let isUpToDate = installedMatch?.sha256.lowercased() == descriptor.sha256.lowercased()
                            let sizeLabel = ByteCountFormatter.string(fromByteCount: Int64(descriptor.byteCount), countStyle: .file)

                            HStack(alignment: .center, spacing: 8) {
                                Text(descriptor.cleanDisplayName)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)

                                MobileInlineInfoButton(
                                    title: descriptor.cleanDisplayName,
                                    summary: (descriptor.description?.isEmpty == false)
                                        ? descriptor.description!
                                        : "Contains \(descriptor.itemCount.formatted()) reference items (\(sizeLabel) download).",
                                    steps: [
                                        ("Items", "\(descriptor.itemCount.formatted())"),
                                        ("Download Size", sizeLabel)
                                    ]
                                )

                                Spacer(minLength: 8)

                                Text("\(descriptor.itemCount.formatted())")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()

                                if installingPackID == descriptor.packID {
                                    ProgressView()
                                } else if isUpToDate {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                        .accessibilityLabel("Installed and up to date")
                                } else {
                                    Button(installedMatch == nil ? "Install" : "Update") {
                                        installRemoteDescriptor(descriptor, relativeTo: baseURL)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    .disabled(installingPackID != nil)
                                }
                            }
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Online Pack Directory",
                    summary: "Check an HTTPS pack directory URL to browse and download additional catalog packs.",
                    steps: [
                        ("Requires Online Access", "Turn off Offline Mode temporarily in Privacy & Security before checking or downloading online packs."),
                        ("Verified Downloads", "Every downloaded pack is automatically checked for file integrity before installation.")
                    ]
                )
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Offline Catalog Packs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Offline Catalog Packs",
                    summary: "Catalog packs store pre-cleaned movies, books, games, music, artworks, and reference items directly on your device so auto-fill works without an internet connection.",
                    steps: [
                        ("Offline File Import", "Import .curiocatalog.json or .curiocatalog.json.gz files from Files or AirDrop anytime — even while Offline Mode is on."),
                        ("Pack Details", "Tap any installed pack to inspect its details, integrity verification, or remove it cleanly.")
                    ]
                )
            }
        }
        .fileImporter(
            isPresented: $showPackFileImporter,
            allowedContentTypes: [.json, .gzip, .data],
            allowsMultipleSelection: true
        ) { result in
            handleImportedFiles(result)
        }
    }

    private func handleImportedFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            store.showToast(error.localizedDescription)
        case .success(let urls):
            guard !urls.isEmpty else { return }
            var totalImported = 0
            for url in urls {
                do {
                    let meta = try store.coreStore.importCatalogPackFile(from: url)
                    totalImported += meta.itemCount
                } catch {
                    store.showToast(error.localizedDescription)
                    return
                }
            }
            refreshNonce &+= 1
            store.showToast("Added \(totalImported.formatted()) catalog items")
        }
    }

    private func fetchRemoteManifest() {
        let trimmed = manifestURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            store.showToast("Offline Mode is on — import a local file or turn off Offline Mode first")
            return
        }
        isFetchingManifest = true
        Task { @MainActor in
            defer { isFetchingManifest = false }
            do {
                let (manifest, url) = try await store.coreStore.fetchRemoteCatalogManifest(from: trimmed)
                fetchedManifest = manifest
                fetchedManifestURL = url
            } catch {
                store.showToast(error.localizedDescription)
            }
        }
    }

    private func installRemoteDescriptor(_ descriptor: CurioCatalogManifestPackDescriptor, relativeTo baseURL: URL) {
        installingPackID = descriptor.packID
        Task { @MainActor in
            defer { installingPackID = nil }
            do {
                let meta = try await store.coreStore.installRemoteCatalogPack(descriptor, relativeTo: baseURL)
                refreshNonce &+= 1
                store.showToast("Installed \(meta.cleanDisplayName) (\(meta.itemCount.formatted()) items)")
            } catch {
                store.showToast(error.localizedDescription)
            }
        }
    }
}

struct MobileCatalogCategoriesPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let _ = store.coreStore.dataRevision
        let counts = store.coreStore.localCatalogIndex.categoryItemCounts()
        let active = CatalogCategory.allCases.filter { $0 != .customREST && (counts[$0] ?? 0) > 0 }

        List {
            Section {
                ForEach(active, id: \.id) { cat in
                    LabeledContent {
                        Text((counts[cat] ?? 0).formatted())
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    } label: {
                        Label(cat.displayName, systemImage: cat.symbolName)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Included Categories")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MobileCatalogPackDetailPage: View {
    @Bindable var store: MobileWorkspaceStore
    let pack: CurioCatalogPackMetadata
    var onDidRemove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirmRemoval: Bool = false

    var body: some View {
        let isBuiltIn = (pack.packID == LocalCatalogIndex.bundledCorePackID)
        let isOnlineCache = (pack.packID == LocalCatalogIndex.onlineCachePackID)

        List {
            Section {
                HStack(spacing: 6) {
                    Text("Type")
                    MobileInlineInfoButton(
                        title: pack.cleanDisplayName,
                        summary: pack.friendlyExplanation
                    )
                    Spacer()
                    Text(pack.friendlyTypeLabel)
                        .foregroundStyle(.secondary)
                }

                LabeledContent("Items") {
                    Text(pack.itemCount.formatted())
                        .monospacedDigit()
                }

                LabeledContent("Added") {
                    Text(pack.importedAt.formatted(date: .abbreviated, time: .omitted))
                }

                if !isOnlineCache {
                    HStack(spacing: 6) {
                        Text("Verification")
                        MobileInlineInfoButton(
                            title: "File Integrity Verification",
                            summary: "Curio checks each catalog pack's cryptographic SHA-256 fingerprint before indexing so corrupted or modified files are rejected automatically.",
                            example: "SHA-256:\n\(pack.sha256)"
                        )
                        Spacer()
                        Label("Verified", systemImage: "checkmark.seal.fill")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.green)
                    }
                }
            }

            Section {
                LabeledContent("Pack ID") {
                    Text(pack.packID)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                if !isOnlineCache {
                    Button {
                        UIPasteboard.general.string = pack.sha256
                        store.showToast("Copied verification hash")
                    } label: {
                        Label("Copy Verification Hash", systemImage: "doc.on.doc")
                    }
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Technical Details",
                    summary: "Internal pack identifier and curation metadata recorded when this pack was built.",
                    steps: [("Source", pack.sourcePipeline)]
                )
            }
            .textCase(nil)

            if !isBuiltIn {
                Section {
                    Button(role: .destructive) {
                        confirmRemoval = true
                    } label: {
                        Text(isOnlineCache ? "Clear Saved Lookups…" : "Remove Catalog Pack…")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle(pack.cleanDisplayName)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            isOnlineCache ? "Clear Saved Online Lookups?" : "Remove \(pack.cleanDisplayName)?",
            isPresented: $confirmRemoval,
            titleVisibility: .visible
        ) {
            Button(isOnlineCache ? "Clear Saved Lookups" : "Remove Pack", role: .destructive) {
                if let removed = try? store.coreStore.removeCatalogPack(packID: pack.packID) {
                    onDidRemove()
                    store.showToast("Removed \(removed.formatted()) catalog items")
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes \(pack.itemCount.formatted()) entries from offline catalog search. Your saved collection documents remain untouched.")
        }
    }
}

// MARK: - Full-Screen Face ID / Biometric App Lock Shield (`MobileAppLockOverlayView`)

struct MobileAppLockOverlayView: View {
    @Bindable var store: MobileWorkspaceStore

    @Environment(\.colorScheme) private var colorScheme
    @State private var showFallbackKeyAlert: Bool = false
    @State private var fallbackSecretInput: String = ""
    @State private var showFallbackErrorAlert: Bool = false

    var body: some View {
        let bioName = BiometricGate.biometricDisplayName
        let bioSymbol = BiometricGate.biometricSymbolName

        ZStack {
            Rectangle()
                .fill(.ultraThickMaterial)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.20 : 0.12))
                        .frame(width: 84, height: 84)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.accentColor.opacity(0.26), lineWidth: 1)
                        )

                    Image(systemName: bioSymbol)
                        .font(.largeTitle.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                        .curioLockSymbolEffects(failedAttemptCount: store.passphraseFailureRevision)
                }

                VStack(spacing: 8) {
                    Text("Curio Locked")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.primary)

                    Text("Unlock with \(bioName) to access your collections, notes, and barcodes.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 310)
                }

                if let statusMsg = store.appLockStatusMessage, !statusMsg.isEmpty {
                    Text(statusMsg)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: 340)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.055))
                        )
                }

                Spacer()

                VStack(spacing: 12) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        Task { @MainActor in
                            _ = await store.unlockAppWithBiometrics()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if store.isAppUnlockInProgress {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: bioSymbol)
                                    .font(.headline)
                            }
                            Text(store.isAppUnlockInProgress ? "Authenticating…" : "Unlock with \(bioName)")
                                .font(.body.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: 320)
                        .frame(height: 52)
                        .background(Capsule().fill(Color(hex: "#007AFF")))
                        .shadow(color: Color(hex: "#007AFF").opacity(0.28), radius: 12, y: 5)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isAppUnlockInProgress)

                    if store.vaultKeyManager.isRAMOnlyPassphraseMode || store.vaultKeyManager.hasKeychainProvisionedKey {
                        Button {
                            fallbackSecretInput = ""
                            showFallbackKeyAlert = true
                        } label: {
                            Text(store.vaultKeyManager.isRAMOnlyPassphraseMode ? "Unlock with Passphrase…" : "Use 28-Character Decryption Key…")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 36)
            }
            .padding(.horizontal, 24)
        }
        .onAppear {
            store.triggerAutoAppUnlockOnOverlayAppearIfEligible()
        }
        .alert("Unlock Curio", isPresented: $showFallbackKeyAlert) {
            SecureField("Passphrase or 28-character Key", text: $fallbackSecretInput)
            Button("Cancel", role: .cancel) {
                fallbackSecretInput = ""
            }
            Button("Unlock") {
                let secret = fallbackSecretInput
                fallbackSecretInput = ""
                if !store.unlockAppWithFallbackSecret(secret) {
                    showFallbackErrorAlert = true
                }
            }
        } message: {
            Text("Enter your Curio Passphrase or 28-character Decryption Key.")
        }
        .alert("Could Not Unlock", isPresented: $showFallbackErrorAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("That passphrase or decryption key did not match.")
        }
    }
}

// MARK: - Top-Level Privacy & App Lock UIWindow Shield (`SEC-03`)

struct MobileInactivePrivacyBlurShieldView: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
            VStack(spacing: 10) {
                Image(systemName: "lock.shield.fill")
                    .font(.largeTitle)
                    .imageScale(.large)
                    .foregroundStyle(Color.accentColor)
                Text("Curio Protected")
                    .font(.headline)
            }
        }
    }
}

private struct MobileTopLevelPrivacyShieldContent: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        if store.isAppLocked {
            MobileAppLockOverlayView(store: store)
        } else if !store.isSceneActive && CurioPrivacyPolicy.shared.blurWhenInactive {
            MobileInactivePrivacyBlurShieldView()
        } else {
            Color.clear.allowsHitTesting(false)
        }
    }
}

struct MobileTopLevelPrivacyShieldWindowHost: UIViewRepresentable {
    @Bindable var store: MobileWorkspaceStore
    let isShieldActive: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        let coord = context.coordinator
        view.onWindowDidMove = { [weak coord] window in
            coord?.syncShieldWindow(anchorWindow: window)
        }
        coord.updateState(store: store, isShieldActive: isShieldActive, anchorView: view)
        return view
    }

    func updateUIView(_ uiView: AnchorView, context: Context) {
        context.coordinator.updateState(store: store, isShieldActive: isShieldActive, anchorView: uiView)
    }

    static func dismantleUIView(_ uiView: AnchorView, coordinator: Coordinator) {
        coordinator.tearDownShieldWindow()
    }

    final class AnchorView: UIView {
        var onWindowDidMove: ((UIWindow?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindowDidMove?(window)
        }
    }

    @MainActor
    final class Coordinator {
        private var shieldWindow: UIWindow?
        private var hostingController: UIHostingController<MobileTopLevelPrivacyShieldContent>?
        private weak var previousKeyWindow: UIWindow?
        private weak var latestStore: MobileWorkspaceStore?
        private var latestShieldActive: Bool = false

        func updateState(store: MobileWorkspaceStore, isShieldActive: Bool, anchorView: UIView) {
            latestStore = store
            latestShieldActive = isShieldActive
            syncShieldWindow(anchorWindow: anchorView.window)
        }

        func syncShieldWindow(anchorWindow: UIWindow?) {
            guard let store = latestStore else { return }
            guard latestShieldActive else {
                hideShieldWindow()
                return
            }

            let resolvedScene = anchorWindow?.windowScene
                ?? UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .first { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
                ?? UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .first
            guard let scene = resolvedScene else { return }

            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)

            let window: UIWindow
            if let existing = shieldWindow, existing.windowScene === scene {
                window = existing
            } else {
                shieldWindow?.isHidden = true
                let created = UIWindow(windowScene: scene)
                created.windowLevel = .alert + 1
                created.backgroundColor = .clear
                let host = UIHostingController(rootView: MobileTopLevelPrivacyShieldContent(store: store))
                host.view.backgroundColor = .clear
                created.rootViewController = host
                self.hostingController = host
                self.shieldWindow = created
                window = created
            }

            hostingController?.rootView = MobileTopLevelPrivacyShieldContent(store: store)
            window.isUserInteractionEnabled = true

            if window.isHidden {
                if let currentKey = scene.windows.first(where: { $0.isKeyWindow && $0 !== window }) {
                    previousKeyWindow = currentKey
                }
                window.isHidden = false
            }
            if store.isAppLocked && !window.isKeyWindow {
                window.makeKeyAndVisible()
            }
        }

        private func hideShieldWindow() {
            guard let window = shieldWindow, !window.isHidden else { return }
            let restoreTarget = previousKeyWindow
            previousKeyWindow = nil
            window.isHidden = true
            if let restoreTarget, !restoreTarget.isHidden {
                restoreTarget.makeKey()
            }
        }

        func tearDownShieldWindow() {
            hideShieldWindow()
            hostingController = nil
            shieldWindow = nil
        }
    }
}
