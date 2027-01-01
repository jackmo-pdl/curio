import AppIntents
import CurioCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - 1. Shared Low-Density `LinkedDevicesSyncView` (`Sync` Tab + `Settings → Privacy & Security → Linked Devices & QR Sync`)

public enum PadSyncDetailDestination: Hashable {
    case overview
    case showPairingCode
    case peer(UUID)
    case localWiFiMode
    case encryptediCloudRelayMode
    case transportOptions
}

public enum PadSettingsCategory: String, CaseIterable, Identifiable, Hashable {
    case spreadsheets
    case shortcuts
    case urlAutomation
    case catalogAPIKeys
    case lists
    case privacyAndSecurity
    case storageUsage
    case curioPro
    case quickGuide
    case help

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .spreadsheets: return "Spreadsheets, Import & Export"
        case .shortcuts: return "Siri & Apple Shortcuts"
        case .urlAutomation: return "URL & Automation"
        case .catalogAPIKeys: return "Catalog Packs & API Keys"
        case .lists: return "Lists"
        case .privacyAndSecurity: return "Privacy & Security"
        case .storageUsage: return "Storage Usage"
        case .curioPro: return "Curio Pro"
        case .quickGuide: return "Quick Guide"
        case .help: return "Help"
        }
    }

    public var iconName: String {
        switch self {
        case .spreadsheets: return "tablecells.fill"
        case .shortcuts: return "sparkles.rectangle.stack.fill"
        case .urlAutomation: return "link"
        case .catalogAPIKeys: return "sparkles"
        case .lists: return "list.bullet.clipboard"
        case .privacyAndSecurity: return "lock.shield.fill"
        case .storageUsage: return "externaldrive.fill"
        case .curioPro: return "crown.fill"
        case .quickGuide: return "book.fill"
        case .help: return "questionmark.circle.fill"
        }
    }

    public var accentHex: String {
        CurioSemanticAccentHex.settingsClassicBlue
    }
}

public struct MobileSyncHubView: View {
    @Bindable var store: MobileWorkspaceStore
    public var onDismissModal: (() -> Void)? = nil

    public init(store: MobileWorkspaceStore, onDismissModal: (() -> Void)? = nil) {
        self.store = store
        self.onDismissModal = onDismissModal
    }

    public var body: some View {
        NavigationStack {
            LinkedDevicesSyncView(
                store: store,
                navigationTitle: "Sync",
                onDismissModal: onDismissModal
            )
        }
    }
}

public struct LinkedDevicesSyncView: View {
    @Bindable var store: MobileWorkspaceStore
    public var navigationTitle: String = "Linked Devices & QR Sync"
    public var padSelection: Binding<PadSyncDetailDestination>? = nil
    public var onDismissModal: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var showQRScanner: Bool = false
    @State private var isSyncingNow: Bool = false
    @State private var showOfflineRelayConsentAlert: Bool = false
    @State private var showiCloudRelayFolderPicker: Bool = false

    public init(
        store: MobileWorkspaceStore,
        navigationTitle: String = "Linked Devices & QR Sync",
        padSelection: Binding<PadSyncDetailDestination>? = nil,
        onDismissModal: (() -> Void)? = nil
    ) {
        self.store = store
        self.navigationTitle = navigationTitle
        self.padSelection = padSelection
        self.onDismissModal = onDismissModal
    }

    public var body: some View {
        let _ = store.syncStatusRevision
        let _ = store.privacyRefreshRevision
        let syncSettings = CurioSyncSettings.shared
        let peers = store.syncKeyring.trustedPeers
        let localDesc = store.syncKeyring.localDeviceDescriptor
        let isPadSplit = (padSelection != nil)
        let visualState = store.homeSyncVisualState

        return List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: visualState.symbolName)
                        .font(.headline)
                        .foregroundStyle(visualState.iconColor(for: colorScheme))
                        .frame(width: 28, height: 28)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.homeSyncStatusSummaryTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(store.homeSyncStatusDetailText)
                            .font(.caption)
                            .foregroundStyle(visualState == .error ? visualState.iconColor(for: colorScheme) : .secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 2)
            }

            Section {
                Button {
                    showQRScanner = true
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "qrcode.viewfinder", colorHex: "#007AFF")
                        Text("Scan QR Code")
                            .foregroundStyle(.primary)
                        Spacer()
                        CurioAppleDisclosureChevron()
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                if let padSelection {
                    let isSelected = (padSelection.wrappedValue == .showPairingCode)
                    Button {
                        CurioMobileAppleMotion.performSelection {
                            padSelection.wrappedValue = .showPairingCode
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "qrcode", colorHex: "#007AFF")
                            Text("Show Pairing Code")
                                .fontWeight(isSelected ? .semibold : .regular)
                                .foregroundStyle(.primary)
                            Spacer()
                            CurioAppleDisclosureChevron()
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                    .listRowBackground(
                        isSelected ? Color.accentColor.opacity(0.13) : Color(.secondarySystemGroupedBackground)
                    )
                } else {
                    NavigationLink {
                        ShowPairingCodePage(store: store)
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "qrcode", colorHex: "#007AFF")
                            Text("Show Pairing Code")
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeader("Link via QR (Local Wi-Fi or Separate Apple ID)")
            }
            .textCase(nil)

            Section {
                HStack(spacing: 12) {
                    CurioMobileBadgeIcon(
                        systemName: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone",
                        colorHex: "#007AFF"
                    )
                    Text(localDesc.deviceName)
                        .lineLimit(1)
                    Spacer()
                    Text("This Device")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                ForEach(peers) { peer in
                    let peerRowLabel = HStack(spacing: 12) {
                        CurioMobileBadgeIcon(
                            systemName: peer.platform.lowercased().contains("mac")
                                ? "laptopcomputer"
                                : (peer.platform.lowercased().contains("pad") ? "ipad" : "iphone"),
                            colorHex: "#007AFF"
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(peer.deviceName)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(peer.lastSyncedAt.map { "Last synced \($0.formatted(.relative(presentation: .named)))" } ?? "Linked")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }

                    if let padSelection {
                        let isSelected = (padSelection.wrappedValue == .peer(peer.deviceID))
                            || (padSelection.wrappedValue == .overview && peers.first?.deviceID == peer.deviceID)
                        Button {
                            CurioMobileAppleMotion.performSelection {
                                padSelection.wrappedValue = .peer(peer.deviceID)
                            }
                        } label: {
                            HStack(spacing: 8) {
                                peerRowLabel
                                CurioAppleDisclosureChevron()
                            }
                        }
                        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                        .listRowBackground(
                            isSelected ? Color.accentColor.opacity(0.13) : Color(.secondarySystemGroupedBackground)
                        )
                    } else {
                        NavigationLink {
                            PeerDeviceSafetyDetailPage(store: store, peer: peer)
                        } label: {
                            peerRowLabel
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeader("Linked Devices")
            }
            .textCase(nil)

            Section {
                if let padSelection {
                    let isSelected = (padSelection.wrappedValue == .localWiFiMode)
                    Button {
                        CurioMobileAppleMotion.performSelection {
                            padSelection.wrappedValue = .localWiFiMode
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "wifi", colorHex: "#0088FF")
                            Text("Local Wi-Fi & Hotspot")
                                .fontWeight(isSelected ? .semibold : .regular)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(syncSettings.isLocalPeerSyncEnabled ? "On" : "Off")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            CurioAppleDisclosureChevron()
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                    .listRowBackground(
                        isSelected ? Color.accentColor.opacity(0.13) : Color(.secondarySystemGroupedBackground)
                    )
                } else {
                    NavigationLink {
                        MobileSyncModeDetailPage(store: store, mode: .localWiFi)
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "wifi", colorHex: "#0088FF")
                            Text("Local Wi-Fi & Hotspot")
                            Spacer()
                            Text(syncSettings.isLocalPeerSyncEnabled ? "On" : "Off")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let padSelection {
                    let isSelected = (padSelection.wrappedValue == .encryptediCloudRelayMode)
                    Button {
                        CurioMobileAppleMotion.performSelection {
                            padSelection.wrappedValue = .encryptediCloudRelayMode
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "icloud.fill", colorHex: "#0088FF")
                            Text("Encrypted iCloud Relay")
                                .fontWeight(isSelected ? .semibold : .regular)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(syncSettings.isEncryptediCloudRelayEnabled ? "On" : "Off")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            CurioAppleDisclosureChevron()
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                    .listRowBackground(
                        isSelected ? Color.accentColor.opacity(0.13) : Color(.secondarySystemGroupedBackground)
                    )
                } else {
                    NavigationLink {
                        MobileSyncModeDetailPage(store: store, mode: .iCloudRelay)
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "icloud.fill", colorHex: "#0088FF")
                            Text("Encrypted iCloud Relay")
                            Spacer()
                            Text(syncSettings.isEncryptediCloudRelayEnabled ? "On" : "Off")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Button {
                    isSyncingNow = true
                    Task {
                        await store.synchronizeLinkedDevicesNow()
                        isSyncingNow = false
                    }
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(
                            systemName: "arrow.triangle.2.circlepath",
                            colorHex: CurioSemanticAccentHex.settingsClassicBlue,
                            isRotating: isSyncingNow || store.isSynchronizingInFlight
                        )
                        let syncDisabled = isSyncingNow || (peers.isEmpty && !store.canRunSameAppleIDCloudAutoSync)
                        Text((isSyncingNow || store.isSynchronizingInFlight) ? "Syncing…" : "Sync Now")
                            .foregroundStyle(syncDisabled ? .secondary : .primary)
                        Spacer()
                        if isSyncingNow {
                            ProgressView()
                        } else if let summary = store.lastSyncSummary, !summary.isEmpty {
                            Text(summary)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(isSyncingNow || (peers.isEmpty && !store.canRunSameAppleIDCloudAutoSync))

                if let padSelection {
                    let isSelected = (padSelection.wrappedValue == .transportOptions)
                    Button {
                        CurioMobileAppleMotion.performSelection {
                            padSelection.wrappedValue = .transportOptions
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "slider.horizontal.3", colorHex: CurioSemanticAccentHex.settingsClassicBlue)
                            Text("Advanced & Diagnostics")
                                .fontWeight(isSelected ? .semibold : .regular)
                                .foregroundStyle(.primary)
                            Spacer()
                            CurioAppleDisclosureChevron()
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                    .listRowBackground(
                        isSelected ? Color.accentColor.opacity(0.13) : Color(.secondarySystemGroupedBackground)
                    )
                } else {
                    NavigationLink {
                        SyncTransportOptionsPage(store: store)
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "slider.horizontal.3", colorHex: CurioSemanticAccentHex.settingsClassicBlue)
                            Text("Advanced & Diagnostics")
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeader("Sync Modes")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(isPadSplit ? .inline : (navigationTitle == "Sync" ? .large : .inline))
        .curioMobileCompactNavigationTitle(navigationTitle)
        .toolbar {
            if let onDismissModal {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onDismissModal) {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Done")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Devices & Encrypted Sync",
                    summary: "Devices signed into the same Apple ID connect automatically via end-to-end encrypted iCloud Keychain when Encrypted iCloud Relay is enabled — or link any device optically via QR code.",
                    steps: [
                        ("Encrypted iCloud Relay", "Automatically discovers your iPhone, iPad, and Mac on the same Apple ID via E2EE iCloud Keychain and exchanges fixed-size (4 KB, 64 KB, or 1 MB) padded ciphertext."),
                        ("Local Wi-Fi & Hotspot", "Syncs directly peer-to-peer over Bonjour on local Wi-Fi or Personal Hotspot — even while Offline Mode is enabled."),
                        ("60-Digit Safety Numbers", "Tap any linked device to compare its 60-digit Safety Number or unlink it."),
                        ("Keep on this device only", "Collections marked 'Keep on this device only' are strictly excluded from sync.")
                    ]
                )
            }
        }
        .alert("Offline Mode Is On", isPresented: $showOfflineRelayConsentAlert) {
            Button("Keep Offline", role: .cancel) {}
            Button("Disable Offline Mode") {
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                store.privacyRefreshRevision &+= 1
                enableEncryptediCloudRelay()
            }
        } message: {
            Text("Encrypted iCloud Relay exchanges only QR-keyed post-quantum padded ciphertext over iCloud. Turn off Offline Mode to enable it?")
        }
        .fileImporter(
            isPresented: $showiCloudRelayFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let folder = urls.first {
                store.configureiCloudRelayFolderURL(folder)
            }
        }
        .fullScreenCover(isPresented: $showQRScanner) {
            CameraScannerSheet(mode: .qrDevicePairing) { uri in
                Task {
                    do {
                        try await store.pairWithScannedQRURI(uri)
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                }
            }
        }
    }

    private func enableEncryptediCloudRelay() {
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = true
        if ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled {
            UIApplication.shared.registerForRemoteNotifications()
        }
        CurioTipKitCoordinator.markSyncServiceUsed()
        store.syncStatusRevision &+= 1
        if store.iCloudRelay.isReadyWithoutFolderPrompt {
            store.scheduleAutomaticSyncIfEnabled()
        } else {
            showiCloudRelayFolderPicker = true
        }
    }
}

struct ShowPairingCodePage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var activeSession: QRPairingSessionDescriptor?
    @State private var manualJoinURI: String = ""
    @State private var isJoining: Bool = false

    var body: some View {
        List {
            Section {
                if let session = activeSession {
                    VStack(spacing: 14) {
                        CurioQRCodeImageView(payload: session.qrURIString, size: 192)
                        VStack(spacing: 3) {
                            Text("Expires \(session.expiresAt, style: .relative)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            if let host = session.localHost, let port = session.localPort, port > 0 {
                                Text("Listening on local network (\(host):\(port))")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)

                    Button {
                        store.copySensitiveSecret(session.qrURIString)
                    } label: {
                        Label("Copy Pairing Link", systemImage: "doc.on.doc")
                    }

                    Button {
                        generateSession()
                    } label: {
                        Label("Refresh Code", systemImage: "arrow.clockwise")
                    }
                } else {
                    Button {
                        generateSession()
                    } label: {
                        Label("Generate Pairing Code", systemImage: "qrcode")
                    }
                }
            }

            Section {
                TextField("curio-pair://v1?…", text: $manualJoinURI)
                    .font(.system(.subheadline, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button(isJoining ? "Linking…" : "Link Device") {
                    let trimmed = manualJoinURI.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    isJoining = true
                    Task {
                        do {
                            try await store.pairWithScannedQRURI(trimmed)
                            manualJoinURI = ""
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                        isJoining = false
                    }
                }
                .disabled(isJoining || manualJoinURI.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } header: {
                CurioMobileSectionHeader("Link by Pairing Link")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Show Pairing Code")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if activeSession == nil {
                generateSession()
            }
        }
        .onDisappear {
            if activeSession != nil {
                store.syncKeyring.cancelAllActivePairingSessions()
            }
        }
        .onChange(of: store.isAppLocked) { _, locked in
            if locked {
                activeSession = nil
            }
        }
        .onChange(of: store.privacyRefreshRevision) { _, _ in
            if store.vaultKeyManager.hasExistingVaultConfiguration && !store.vaultKeyManager.isVaultKeyAvailable {
                activeSession = nil
            }
        }
        .task(id: activeSession?.sessionID) {
            guard let session = activeSession else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled else { break }
                if CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
                    && !CurioPrivacyPolicy.shared.isOfflineModeEnabled
                    && store.iCloudRelay.isReadyWithoutFolderPrompt {
                    if (try? await store.iCloudRelay.approvePendingPairingRequestIfPresent(
                        descriptor: session,
                        using: store.syncCoordinator
                    )) == true {
                        try? store.reloadFromDatabase()
                        store.lastSyncErrorMessage = nil
                        store.syncStatusRevision &+= 1
                        store.lastSyncSummary = "Paired & synced via Encrypted iCloud Relay"
                        CurioTipKitCoordinator.markSyncServiceUsed()
                        store.showToast("Paired & synced")
                        break
                    }
                }
            }
        }
    }

    private func generateSession() {
        Task {
            let hasProtected = store.collections.contains(where: \.isLocked)
            if hasProtected && !store.vaultKeyManager.isVaultKeyAvailable {
                store.showToast("Unlock a protected collection before linking a new device")
                return
            }
            if store.vaultKeyManager.isRAMOnlyPassphraseMode && !store.vaultKeyManager.isVaultKeyAvailable {
                store.showToast("Unlock your RAM-Only Vault Passphrase before linking a new device")
                return
            }
            let ok = await store.authenticateBiometricsOrPasscode(reason: "Generate a Curio QR pairing code")
            guard ok else { return }
            if store.vaultKeyManager.hasExistingVaultConfiguration && !store.vaultKeyManager.isVaultKeyAvailable {
                do {
                    _ = try store.vaultKeyManager.resolveOrCreateActiveKey()
                } catch {
                    store.showToast("Unlock your Vault Decryption Key before linking a new device")
                    return
                }
            }
            let syncSettings = CurioSyncSettings.shared
            let cloudRelayActive = syncSettings.isEncryptediCloudRelayEnabled
                && !CurioPrivacyPolicy.shared.isOfflineModeEnabled
                && store.iCloudRelay.isReadyWithoutFolderPrompt
            let port = await store.localPeerSync.prepareListenerForPairingSession(isCloudRelayActive: cloudRelayActive)
            store.syncStatusRevision &+= 1
            let ip = (port != nil) ? LocalPeerSyncService.primaryLocalIPv4Address() : nil
            if let (desc, _) = try? store.syncKeyring.createPairingSession(localHost: ip, localPort: port) {
                activeSession = desc
                CurioTipKitCoordinator.markSyncServiceUsed()
            }
        }
    }
}

struct PeerDeviceSafetyDetailPage: View {
    @Bindable var store: MobileWorkspaceStore
    let peer: TrustedPeerDevice
    @Environment(\.dismiss) private var dismiss
    @State private var unlinkPrompt: CurioConfirmationAlertPrompt?

    var body: some View {
        let safety = store.syncKeyring.safetyNumber(with: peer)

        return List {
            Section {
                LabeledContent("Name", value: peer.deviceName)
                LabeledContent("Platform", value: peer.platform)
                LabeledContent(
                    "Status",
                    value: peer.lastSyncedAt.map { "Synced \($0.formatted(.relative(presentation: .named)))" } ?? "Linked"
                )
            } header: {
                CurioMobileSectionHeader("Device")
            }
            .textCase(nil)

            Section {
                Text(safety)
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)

                Button {
                    UIPasteboard.general.string = safety
                    store.showToast("Copied Safety Number")
                } label: {
                    Label("Copy Safety Number", systemImage: "doc.on.doc")
                }
            } header: {
                CurioMobileSectionHeader("Safety Number")
            }
            .textCase(nil)

            Section {
                Button(role: .destructive) {
                    unlinkPrompt = CurioDestructiveImpact.unlinkPeerPrompt(peerName: peer.deviceName) {
                        store.unlinkPeerDevice(peer.deviceID)
                        dismiss()
                    }
                } label: {
                    Label("Unlink Device…", systemImage: "trash")
                }
            }
        }
        .listStyle(.insetGrouped)
        .alert(
            unlinkPrompt?.title ?? "Unlink Device?",
            isPresented: Binding(
                get: { unlinkPrompt != nil },
                set: { if !$0 { unlinkPrompt = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) { unlinkPrompt = nil }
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
        .curioMobileListEdgeBlur()
        .navigationTitle(peer.deviceName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Safety Number",
                    summary: "Compare these 60 digits with Curio on \"\(peer.deviceName)\". Matching digits verify your end-to-end post-quantum encrypted channel."
                )
            }
        }
    }
}

struct SyncTransportOptionsPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var showBlindMailboxFolderPicker: Bool = false
    @State private var showSyncDiagnostics: Bool = false

    var body: some View {
        let _ = store.syncStatusRevision
        let syncSettings = CurioSyncSettings.shared

        return List {
            Section {
                Toggle("Download Full-Resolution Media", isOn: Binding(
                    get: { syncSettings.downloadOriginalsAutomatically },
                    set: { val in
                        syncSettings.downloadOriginalsAutomatically = val
                        store.syncStatusRevision &+= 1
                    }
                ))
            } header: {
                CurioMobileSectionHeader("Media Sync")
            }
            .textCase(nil)

            Section {
                LabeledContent("Folder") {
                    if let path = syncSettings.blindMailboxDirectoryPath, !path.isEmpty {
                        Text((path as NSString).lastPathComponent)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Not Configured")
                            .foregroundStyle(.secondary)
                    }
                }

                Button("Choose Folder…") {
                    showBlindMailboxFolderPicker = true
                }

                if syncSettings.blindMailboxDirectoryPath != nil {
                    Button("Clear Folder", role: .destructive) {
                        syncSettings.blindMailboxDirectoryPath = nil
                        syncSettings.blindMailboxBookmarkData = nil
                        store.syncStatusRevision &+= 1
                    }
                }
            } header: {
                CurioMobileSectionHeader("Custom Blind Mailbox Folder")
            }
            .textCase(nil)

            syncDiagnosticsSection
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Advanced & Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Advanced Sync & Diagnostics",
                    summary: "Configure full-resolution media downloads, optional custom folder sync, and zero-telemetry local diagnostics.",
                    steps: [
                        ("Download Full-Resolution Media", "Automatically transfers original high-resolution images in addition to fast thumbnails."),
                        ("Custom Blind Mailbox Folder", "Optionally exchange padded ciphertext envelopes through any folder in Files (Proton Drive, Syncthing, NAS) without exposing metadata."),
                        ("Sync Diagnostics", "Session-only scrubbed event log stored purely in device RAM.")
                    ]
                )
            }
        }
        .fileImporter(
            isPresented: $showBlindMailboxFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let folder = urls.first {
                store.saveBlindMailboxFolderURL(folder)
            }
        }
    }

    private func diagnosticSeverityColor(_ severity: DiagnosticSeverity) -> Color {
        switch severity {
        case .info: return Color.secondary
        case .warning: return Color.orange
        case .error, .hangOrCrash: return Color.red
        }
    }

    @ViewBuilder
    private var syncDiagnosticsSection: some View {
        let syncLogs = ZeroTelemetryDiagnostics.shared.recentSyncEntries(limit: 10)
        Section {
            DisclosureGroup(isExpanded: $showSyncDiagnostics) {
                if syncLogs.isEmpty {
                    Text("No transport warnings or recent sync events recorded on this session.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(syncLogs) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.severity.rawValue)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(diagnosticSeverityColor(item.severity))
                                Text(item.code)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(item.timestamp, style: .time)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Text(item.scrubbedSummary)
                                .font(.caption)
                                .foregroundStyle(.primary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            } label: {
                HStack {
                    Text("Sync Diagnostics")
                    Spacer()
                    if !syncLogs.isEmpty {
                        Text("\(syncLogs.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            CurioMobileSectionHeader("Diagnostics")
        }
        .textCase(nil)
    }
}

// MARK: - 2. Root `Settings` Menu (Exact 4-Group Mac Structure, Zero Wall-of-Text Clutter)

public struct PadSyncDetailColumnView: View {
    @Bindable var store: MobileWorkspaceStore
    @Binding public var selection: PadSyncDetailDestination

    public init(store: MobileWorkspaceStore, selection: Binding<PadSyncDetailDestination>) {
        self.store = store
        self._selection = selection
    }

    public var body: some View {
        let _ = store.syncStatusRevision
        let peers = store.syncKeyring.trustedPeers

        Group {
            switch selection {
            case .showPairingCode:
                ShowPairingCodePage(store: store)
                    .curioPadReadableColumn(maxWidth: 640)
            case .localWiFiMode:
                MobileSyncModeDetailPage(store: store, mode: .localWiFi)
                    .curioPadReadableColumn(maxWidth: 640)
            case .encryptediCloudRelayMode:
                MobileSyncModeDetailPage(store: store, mode: .iCloudRelay)
                    .curioPadReadableColumn(maxWidth: 640)
            case .transportOptions:
                SyncTransportOptionsPage(store: store)
                    .curioPadReadableColumn(maxWidth: 660)
            case .peer(let id):
                if let peer = peers.first(where: { $0.deviceID == id }) {
                    PeerDeviceSafetyDetailPage(store: store, peer: peer)
                        .curioPadReadableColumn(maxWidth: 640)
                } else if let firstPeer = peers.first {
                    PeerDeviceSafetyDetailPage(store: store, peer: firstPeer)
                        .curioPadReadableColumn(maxWidth: 640)
                } else {
                    ShowPairingCodePage(store: store)
                        .curioPadReadableColumn(maxWidth: 640)
                }
            case .overview:
                if let firstPeer = peers.first {
                    PeerDeviceSafetyDetailPage(store: store, peer: firstPeer)
                        .curioPadReadableColumn(maxWidth: 640)
                } else {
                    ShowPairingCodePage(store: store)
                        .curioPadReadableColumn(maxWidth: 640)
                }
            }
        }
        .id(selection)
        .transition(.opacity)
        .animation(CurioMobileAppleMotion.selectionSpring, value: selection)
    }
}

public struct PadSettingsContentColumnView: View {
    @Bindable var store: MobileWorkspaceStore
    @Binding public var selection: PadSettingsCategory

    public init(store: MobileWorkspaceStore, selection: Binding<PadSettingsCategory>) {
        self.store = store
        self._selection = selection
    }

    public var body: some View {
        let _ = store.privacyRefreshRevision
        let dbBytes = store.databaseSizeBytes

        List {
            Section {
                categoryButton(.spreadsheets)
            }

            Section {
                categoryButton(.shortcuts)
                categoryButton(.urlAutomation)
                categoryButton(.catalogAPIKeys)
            }

            Section {
                categoryButton(.lists)
                categoryButton(
                    .privacyAndSecurity,
                    value: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "Offline" : nil
                )
                categoryButton(
                    .storageUsage,
                    value: dbBytes > 0 ? ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file) : nil
                )
                categoryButton(
                    .curioPro,
                    value: store.proStore.isProUnlocked ? "Lifetime Active" : "Free Tier"
                )
            }

            Section {
                padHelpActionRow(
                    icon: "sparkles",
                    hex: CurioSemanticAccentHex.settingsClassicBlue,
                    title: "Getting Started",
                    trailingSymbol: "chevron.forward"
                ) {
                    DispatchQueue.main.async {
                        store.openGettingStartedGuide()
                    }
                }

                categoryButton(.quickGuide)
                categoryButton(.help)

                padHelpActionRow(
                    icon: "book.closed.fill",
                    hex: CurioSemanticAccentHex.settingsClassicBlue,
                    title: "Learn",
                    trailingSymbol: "arrow.up.right"
                ) {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.learnURL)
                }

                padHelpActionRow(
                    icon: "doc.text.fill",
                    hex: CurioSemanticAccentHex.settingsClassicBlue,
                    title: "Documentation",
                    trailingSymbol: "arrow.up.right"
                ) {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                }

                padHelpActionRow(
                    icon: "envelope.fill",
                    hex: CurioSemanticAccentHex.settingsClassicBlue,
                    title: "Contact",
                    trailingSymbol: "arrow.up.right"
                ) {
                    CurioMobileHelpActions.openSupportEmail(store: store)
                }
                .contextMenu {
                    Button {
                        CurioMobileHelpActions.copySupportEmail(store: store)
                    } label: {
                        Label("Copy Email Address", systemImage: "doc.on.doc")
                    }
                }
            } header: {
                CurioMobileSectionHeader("Help")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func categoryButton(_ category: PadSettingsCategory, value: String? = nil) -> some View {
        let isSelected = (selection == category)
        return Button {
            CurioMobileAppleMotion.performSelection {
                selection = category
            }
        } label: {
            HStack(spacing: 12) {
                CurioMobileBadgeIcon(systemName: category.iconName, colorHex: category.accentHex)
                Text(category.title)
                    .font(isSelected ? .body.weight(.semibold) : .body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                if let value, !value.isEmpty {
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                CurioAppleDisclosureChevron()
            }
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
        .listRowBackground(
            isSelected ? Color.accentColor.opacity(0.13) : Color(.secondarySystemGroupedBackground)
        )
    }

    private func padHelpActionRow(
        icon: String,
        hex: String,
        title: String,
        value: String? = nil,
        trailingSymbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                CurioMobileBadgeIcon(systemName: icon, colorHex: hex)
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                if let value, !value.isEmpty {
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                CurioAppleTrailingAccessoryIcon(systemName: trailingSymbol)
            }
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
    }
}

public struct PadSettingsDetailColumnView: View {
    @Bindable var store: MobileWorkspaceStore
    public let category: PadSettingsCategory
    public var onSelectCategory: ((PadSettingsCategory) -> Void)?

    public init(
        store: MobileWorkspaceStore,
        category: PadSettingsCategory,
        onSelectCategory: ((PadSettingsCategory) -> Void)? = nil
    ) {
        self.store = store
        self.category = category
        self.onSelectCategory = onSelectCategory
    }

    public var body: some View {
        Group {
            switch category {
            case .spreadsheets:
                SpreadsheetsImportExportSettingsPage(store: store)
            case .shortcuts:
                ShortcutsSettingsPage(store: store)
            case .urlAutomation:
                URLAutomationSettingsPage(store: store)
            case .catalogAPIKeys:
                CatalogAPIKeysSettingsPage(store: store)
            case .lists:
                MobileListsManagerView(store: store)
            case .privacyAndSecurity:
                PrivacyAndSecuritySettingsPage(store: store)
            case .storageUsage:
                StorageUsageSettingsPage(store: store)
            case .curioPro:
                CurioProSettingsPage(store: store)
            case .quickGuide:
                QuickGuideSettingsPage()
            case .help:
                MobileHelpSettingsPage(
                    store: store,
                    onOpenQuickGuide: onSelectCategory.map { callback in
                        { callback(.quickGuide) }
                    }
                )
            }
        }
        .id(category)
        .transition(.opacity)
        .animation(CurioMobileAppleMotion.selectionSpring, value: category)
        .curioPadReadableColumn(maxWidth: 680)
    }
}

public struct MobileSettingsView: View {
    @Bindable var store: MobileWorkspaceStore
    public var onDismissModal: (() -> Void)? = nil
    @State private var activeDestination: PadSettingsCategory?

    public init(store: MobileWorkspaceStore, onDismissModal: (() -> Void)? = nil) {
        self.store = store
        self.onDismissModal = onDismissModal
    }

    public var body: some View {
        let _ = store.privacyRefreshRevision
        let dbBytes = store.databaseSizeBytes

        return NavigationStack {
            List {
                // Group 1: Spreadsheets, Import & Export
                Section {
                    settingsButtonRow(
                        icon: "tablecells.fill",
                        hex: PadSettingsCategory.spreadsheets.accentHex,
                        title: "Spreadsheets, Import & Export"
                    ) {
                        activeDestination = .spreadsheets
                    }
                }

                // Group 2: Siri & Apple Shortcuts, URL & Automation, Catalog API Keys
                Section {
                    settingsButtonRow(
                        icon: "sparkles.rectangle.stack.fill",
                        hex: PadSettingsCategory.shortcuts.accentHex,
                        title: "Siri & Apple Shortcuts"
                    ) {
                        activeDestination = .shortcuts
                    }

                    settingsButtonRow(
                        icon: "link",
                        hex: PadSettingsCategory.urlAutomation.accentHex,
                        title: "URL & Automation"
                    ) {
                        activeDestination = .urlAutomation
                    }

                    settingsButtonRow(
                        icon: "sparkles",
                        hex: PadSettingsCategory.catalogAPIKeys.accentHex,
                        title: "Catalog Packs & API Keys"
                    ) {
                        activeDestination = .catalogAPIKeys
                    }
                }

                // Group 3: Lists, Privacy & Security, Storage Usage, Curio Pro
                Section {
                    settingsButtonRow(
                        icon: "list.bullet.clipboard",
                        hex: PadSettingsCategory.lists.accentHex,
                        title: "Lists"
                    ) {
                        activeDestination = .lists
                    }

                    settingsButtonRow(
                        icon: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "lock.shield.fill" : "wifi",
                        hex: PadSettingsCategory.privacyAndSecurity.accentHex,
                        title: "Privacy & Security",
                        value: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "Offline" : nil
                    ) {
                        activeDestination = .privacyAndSecurity
                    }

                    settingsButtonRow(
                        icon: "externaldrive.fill",
                        hex: PadSettingsCategory.storageUsage.accentHex,
                        title: "Storage Usage",
                        value: dbBytes > 0 ? ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file) : nil
                    ) {
                        activeDestination = .storageUsage
                    }

                    settingsButtonRow(
                        icon: "crown.fill",
                        hex: PadSettingsCategory.curioPro.accentHex,
                        title: "Curio Pro",
                        value: store.proStore.isProUnlocked ? "Lifetime Active" : "Free Tier"
                    ) {
                        activeDestination = .curioPro
                    }
                }

                // Group 4: Help
                Section {
                    settingsButtonRow(
                        icon: "sparkles",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
                        title: "Getting Started"
                    ) {
                        onDismissModal?()
                        DispatchQueue.main.async {
                            store.openGettingStartedGuide()
                        }
                    }

                    settingsButtonRow(
                        icon: "book.fill",
                        hex: PadSettingsCategory.quickGuide.accentHex,
                        title: "Quick Guide"
                    ) {
                        activeDestination = .quickGuide
                    }

                    settingsButtonRow(
                        icon: "questionmark.circle.fill",
                        hex: PadSettingsCategory.help.accentHex,
                        title: "Help"
                    ) {
                        activeDestination = .help
                    }

                    settingsButtonRow(
                        icon: "book.closed.fill",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
                        title: "Learn",
                        trailingSymbol: "arrow.up.right"
                    ) {
                        CurioMobileHelpActions.openExternalURL(CurioHelpResources.learnURL)
                    }

                    settingsButtonRow(
                        icon: "doc.text.fill",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
                        title: "Documentation",
                        trailingSymbol: "arrow.up.right"
                    ) {
                        CurioMobileHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                    }

                    settingsButtonRow(
                        icon: "envelope.fill",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
                        title: "Contact",
                        trailingSymbol: "arrow.up.right"
                    ) {
                        CurioMobileHelpActions.openSupportEmail(store: store)
                    }
                    .contextMenu {
                        Button {
                            CurioMobileHelpActions.copySupportEmail(store: store)
                        } label: {
                            Label("Copy Email Address", systemImage: "doc.on.doc")
                        }
                    }
                } header: {
                    CurioMobileSectionHeader("Help")
                }
                .textCase(nil)
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .curioMobileCompactNavigationTitle("Settings")
            .toolbar {
                if let onDismissModal {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(action: onDismissModal) {
                            CurioAppleToolbarIcon("xmark")
                        }
                        .accessibilityLabel("Done")
                    }
                }
            }
            .navigationDestination(item: $activeDestination) { category in
                switch category {
                case .spreadsheets:
                    SpreadsheetsImportExportSettingsPage(store: store)
                case .shortcuts:
                    ShortcutsSettingsPage(store: store)
                case .urlAutomation:
                    URLAutomationSettingsPage(store: store)
                case .catalogAPIKeys:
                    CatalogAPIKeysSettingsPage(store: store)
                case .lists:
                    MobileListsManagerView(store: store)
                case .privacyAndSecurity:
                    PrivacyAndSecuritySettingsPage(store: store)
                case .storageUsage:
                    StorageUsageSettingsPage(store: store)
                case .curioPro:
                    CurioProSettingsPage(store: store)
                case .quickGuide:
                    QuickGuideSettingsPage()
                case .help:
                    MobileHelpSettingsPage(store: store, onDismissModal: onDismissModal)
                }
            }
        }
        .id(store.settingsNavigationResetID)
    }

    private func settingsButtonRow(
        icon: String,
        hex: String,
        title: String,
        value: String? = nil,
        trailingSymbol: String = "chevron.forward",
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                CurioMobileBadgeIcon(systemName: icon, colorHex: hex, size: 28)
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                if let value, !value.isEmpty {
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                CurioAppleTrailingAccessoryIcon(systemName: trailingSymbol)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
    }
}

// MARK: - Subpage 1: `Spreadsheets, Import & Export`

struct ExportBinaryFileDocument: FileDocument {
    static var readableContentTypes: [UTType] {
        [
            .commaSeparatedText,
            .tabSeparatedText,
            .plainText,
            .json,
            UTType(filenameExtension: "md"),
            UTType.curioArchive,
            .data
        ].compactMap { $0 }
    }
    static var writableContentTypes: [UTType] { readableContentTypes }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct SpreadsheetsImportExportSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var targetCollectionID: UUID?
    @State private var selectedExportFormat: SpreadsheetExportFormat = .csvExcelBOM
    @State private var exportedDoc: ExportBinaryFileDocument?
    @State private var exportedContentType: UTType = .commaSeparatedText
    @State private var exportedFilename: String = "Export.csv"
    @State private var showCollectionFileExporter: Bool = false

    @State private var showSpreadsheetSyncImporter: Bool = false
    @State private var showNewCSVImporter: Bool = false
    @State private var showBackupImporter: Bool = false

    @State private var showEncryptedBackupPrompt: Bool = false
    @State private var backupPassphrase: String = ""
    @State private var pendingImportData: Data?
    @State private var showDecryptRestoreAlert: Bool = false
    @State private var importDecryptSecret: String = ""

    private var activeCol: CollectionSchema? {
        let unlocked = store.unlockedCollections
        if let id = targetCollectionID, let hit = unlocked.first(where: { $0.id == id }) {
            return hit
        }
        if let sel = store.activeCollection, store.isCollectionAccessible(sel) {
            return sel
        }
        return unlocked.first
    }

    var body: some View {
        let unlocked = store.unlockedCollections

        return List {
            Section {
                if !unlocked.isEmpty {
                    Picker("Collection", selection: Binding<UUID?>(
                        get: { activeCol?.id },
                        set: { targetCollectionID = $0 }
                    )) {
                        ForEach(unlocked) { col in
                            Text(col.name).tag(UUID?.some(col.id))
                        }
                    }
                }

                Button("Copy Table to Clipboard") {
                    if let col = activeCol {
                        store.copyCollectionAsTSVToClipboard(col.id)
                    }
                }
                .disabled(activeCol == nil)

                Button("Paste & Sync Rows") {
                    if let col = activeCol {
                        store.pasteSpreadsheetRowsFromClipboard(into: col.id)
                    }
                }
                .disabled(activeCol == nil)

                Button("Sync Spreadsheet File…") {
                    showSpreadsheetSyncImporter = true
                }
                .disabled(activeCol == nil)

                Picker("Export Format", selection: $selectedExportFormat) {
                    Text("CSV").tag(SpreadsheetExportFormat.csvExcelBOM)
                    Text("TSV").tag(SpreadsheetExportFormat.tsv)
                    Text("Markdown").tag(SpreadsheetExportFormat.markdownTable)
                    Text("JSON").tag(SpreadsheetExportFormat.jsonRecords)
                }

                Button("Export Collection…") {
                    guard let col = activeCol,
                          let payload = store.exportCollectionTable(collectionID: col.id, format: selectedExportFormat) else {
                        return
                    }
                    exportedDoc = ExportBinaryFileDocument(data: Data(payload.content.utf8))
                    exportedContentType = Self.utType(for: selectedExportFormat)
                    exportedFilename = payload.filename
                    showCollectionFileExporter = true
                }
                .disabled(activeCol == nil)
            } header: {
                CurioMobileSectionHeader("Active Collection")
            }
            .textCase(nil)

            Section {
                Button("Import Spreadsheet (.csv, .tsv)…") {
                    showNewCSVImporter = true
                }
            } header: {
                CurioMobileSectionHeader("New Collection")
            }
            .textCase(nil)

            Section {
                Button("Back Up Workspace (.curioarchive)…") {
                    backupPassphrase = ""
                    showEncryptedBackupPrompt = true
                }

                Button("Export Plaintext JSON Archive…") {
                    Task { @MainActor in
                        if store.collections.contains(where: \.isLocked) {
                            let ok = await store.authenticateBiometricsOrPasscode(
                                reason: "Export unencrypted Plaintext JSON workspace archive"
                            )
                            guard ok else { return }
                        }
                        do {
                            let snap = try store.makeWorkspaceArchiveSnapshot(includeEncryptedVaultKey: false)
                            let data = try CSVAndJSONCodec.encodeWorkspaceArchive(snap)
                            exportedDoc = ExportBinaryFileDocument(data: data)
                            exportedContentType = .json
                            exportedFilename = "Curio-Workspace-Backup.json"
                            showCollectionFileExporter = true
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    }
                }

                Button("Restore from Backup…") {
                    showBackupImporter = true
                }
            } header: {
                CurioMobileSectionHeader("Workspace Backup")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Spreadsheets, Import & Export")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Spreadsheets, Import & Export",
                    summary: "Round-trip tables with Apple Numbers, Excel, and Google Sheets, or back up your workspace.",
                    steps: [
                        ("Clipboard Sync", "Copy Table copies tab-separated rows with evaluated formulas. Paste & Sync updates matching Short IDs or Titles in place without creating duplicate documents."),
                        ("Multi-Format Export", "Export any unlocked collection as CSV, TSV, Markdown table, or JSON."),
                        ("Encrypted .curioarchive", "Encrypts all collections, schemas, lists, and documents with AES-256-GCM and 600,000-round PBKDF2-HMAC-SHA256.")
                    ]
                )
            }
        }
        .alert("Back Up Encrypted Archive", isPresented: $showEncryptedBackupPrompt) {
            SecureField("Passphrase or 28-character Key", text: $backupPassphrase)
            Button("Cancel", role: .cancel) {}
            Button("Export") {
                let trimmed = backupPassphrase.trimmingCharacters(in: .whitespacesAndNewlines)
                backupPassphrase = ""
                guard trimmed.count >= 6 else {
                    store.showToast("Passphrase must be at least 6 characters")
                    return
                }
                Task { @MainActor in
                    let requiresBiometricGate = store.collections.contains(where: \.isLocked)
                        || store.fieldsByCollection.values.contains(where: { fields in
                            fields.contains(where: { $0.kind == .secret || ($0.kind == .group && $0.configuration.groupItemKind == .secret) })
                        })
                    if requiresBiometricGate {
                        let ok = await store.authenticateBiometricsOrPasscode(
                            reason: "Authenticate to export protected collections and secrets"
                        )
                        guard ok else { return }
                    }
                    do {
                        let snap = try store.makeWorkspaceArchiveSnapshot(includeEncryptedVaultKey: true)
                        let data = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(snap, secret: trimmed)
                        exportedDoc = ExportBinaryFileDocument(data: data)
                        exportedContentType = .curioArchive
                        exportedFilename = "Curio-Backup.curioarchive"
                        showCollectionFileExporter = true
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                }
            }
        } message: {
            Text("Enter a passphrase (at least 6 characters) or your 28-character Decryption Key.")
        }
        .fileExporter(
            isPresented: $showCollectionFileExporter,
            document: exportedDoc,
            contentType: exportedContentType,
            defaultFilename: exportedFilename
        ) { res in
            switch res {
            case .success:
                store.showToast("Saved \(exportedFilename)")
            case .failure(let error):
                store.showToast(error.localizedDescription)
            }
        }
        .fileImporter(
            isPresented: $showSpreadsheetSyncImporter,
            allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText],
            allowsMultipleSelection: false
        ) { res in
            if case .success(let urls) = res, let url = urls.first, let col = activeCol {
                store.syncSpreadsheetFile(from: url, into: col.id)
            }
        }
        .fileImporter(
            isPresented: $showNewCSVImporter,
            allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText],
            allowsMultipleSelection: false
        ) { res in
            if case .success(let urls) = res, let url = urls.first {
                _ = store.importCSVFile(from: url)
            }
        }
        .fileImporter(
            isPresented: $showBackupImporter,
            allowedContentTypes: [.curioArchive, .data, .json],
            allowsMultipleSelection: false
        ) { res in
            if case .success(let urls) = res, let url = urls.first {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    if CSVAndJSONCodec.isEncryptedWorkspaceArchive(data) {
                        pendingImportData = data
                        importDecryptSecret = ""
                        showDecryptRestoreAlert = true
                    } else {
                        let plain = try CSVAndJSONCodec.decodeWorkspaceArchive(data)
                        try store.restoreWorkspaceArchive(plain)
                        store.showToast("Restored workspace backup")
                    }
                } catch {
                    store.showToast(error.localizedDescription)
                }
            }
        }
        .alert("Decrypt .curioarchive", isPresented: $showDecryptRestoreAlert) {
            SecureField("Passphrase or 28-character Key", text: $importDecryptSecret)
            Button("Cancel", role: .cancel) { pendingImportData = nil }
            Button("Restore") {
                if let data = pendingImportData {
                    do {
                        let arch = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(data, secret: importDecryptSecret)
                        try store.restoreWorkspaceArchive(arch)
                        store.showToast("Restored encrypted backup")
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                }
                pendingImportData = nil
            }
        }
    }

    private static func utType(for format: SpreadsheetExportFormat) -> UTType {
        switch format {
        case .csvUTF8, .csvExcelBOM:
            return .commaSeparatedText
        case .tsv:
            return .tabSeparatedText
        case .markdownTable:
            return UTType(filenameExtension: "md") ?? .plainText
        case .jsonRecords:
            return .json
        }
    }
}

// MARK: - Subpage 2A: `Siri & Apple Shortcuts` (Clean Rows -> Separate Action Detail Page)

struct ShortcutActionSpec: Identifiable {
    var id: String { title }
    let symbol: String
    let colorHex: String
    let title: String
    let shortcutFileName: String?
    let summary: String
    let steps: [(heading: String, detail: String)]
    let example: String?

    init(
        symbol: String,
        colorHex: String,
        title: String,
        shortcutFileName: String? = nil,
        summary: String,
        steps: [(heading: String, detail: String)],
        example: String?
    ) {
        self.symbol = symbol
        self.colorHex = colorHex
        self.title = title
        self.shortcutFileName = shortcutFileName
        self.summary = summary
        self.steps = steps
        self.example = example
    }
}

fileprivate func bundledStarterShortcutTempURL(named shortcutFileName: String) -> URL? {
    let bundledURL = Bundle.main.url(
        forResource: shortcutFileName,
        withExtension: "shortcut",
        subdirectory: "StarterShortcuts"
    ) ?? Bundle.main.url(forResource: shortcutFileName, withExtension: "shortcut")

    guard let src = bundledURL else { return nil }
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("CurioShortcuts", isDirectory: true)
    try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    let destURL = tempDir.appendingPathComponent("\(shortcutFileName).shortcut")
    if !FileManager.default.fileExists(atPath: destURL.path) {
        try? FileManager.default.copyItem(at: src, to: destURL)
    }
    return FileManager.default.fileExists(atPath: destURL.path) ? destURL : src
}

struct ShortcutsSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var showQuickRecipesSheet: Bool = false

    private static let documentActions: [ShortcutActionSpec] = [
        ShortcutActionSpec(
            symbol: "plus.circle.fill",
            colorHex: "#007AFF",
            title: "Add, Clone, Pin & Lookup Documents",
            shortcutFileName: "Add Document in Curio",
            summary: "Add Document, Clone as Clean Template, Pin/Unpin, Get Document by ID / IDs, Get Documents in Collection, and Get Documents by Saved View.",
            steps: [
                ("Choose Collection or View", "Create structured documents or evaluate any Saved Smart View's live filters and sort order."),
                ("Short ID & Batch Lookups", "Fetch records directly by 6-character Short ID (e.g. UQO6FR) or UUID.")
            ],
            example: "Amount = 14.99\nDuration = Month\nActive = true"
        ),
        ShortcutActionSpec(
            symbol: "sparkles",
            colorHex: "#34C759",
            title: "Auto-Fill Document from Online Catalog",
            shortcutFileName: "Auto-Fill from Catalog in Curio",
            summary: "Looks up a book ISBN, movie, album, or topic and saves metadata + cover artwork locally.",
            steps: [
                ("Pass Query or ISBN", "Select a Collection and provide a title or barcode."),
                ("Automatic Mapping", "Curio populates matching fields and cover art automatically.")
            ],
            example: "Query: \"Dune Frank Herbert\""
        ),
        ShortcutActionSpec(
            symbol: "curlybraces.square.fill",
            colorHex: "#0A84FF",
            title: "Update Values, Dictionary, Images & Groups",
            shortcutFileName: "Update Values with Dictionary in Curio",
            summary: "Set single fields, batch Key = Value lines, pass a native Shortcuts Dictionary / REST API JSON, attach Photos/Camera images, or append to Groups & Tags.",
            steps: [
                ("Shortcuts Dictionary", "Pipe any Shortcuts 'Dictionary' or web API JSON response directly into Update Values with Dictionary."),
                ("Attach Photos", "Use Set Image Field or Cover to store EXIF-scrubbed photos onto any Image field.")
            ],
            example: "{\"Status\": \"Finished\", \"Tags\": [\"Matter\", \"Thread\"]}"
        ),
        ShortcutActionSpec(
            symbol: "trash.fill",
            colorHex: "#FF3B30",
            title: "Delete Document",
            shortcutFileName: "Delete Document in Curio",
            summary: "Deletes a document from an unlocked collection with optional confirmation.",
            steps: [
                ("Target Document", "Pass a Document returned by Find Documents or Get Documents by View.")
            ],
            example: nil
        )
    ]

    private static let queryActions: [ShortcutActionSpec] = [
        ShortcutActionSpec(
            symbol: "magnifyingglass",
            colorHex: "#5856D6",
            title: "Find Collections, Documents, Lists, Views & Summaries",
            shortcutFileName: "Find Documents in Curio",
            summary: "Instant search across Collections, Documents (FTS5), Shared Lists, List Items, Saved Smart Views, and live Summary Bar metrics.",
            steps: [
                ("Find & Filter Category", "Browse all 6 Find actions grouped cleanly under Curio's 'Find & Filter' section in Apple Shortcuts.")
            ],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "doc.text.magnifyingglass",
            colorHex: "#AF52DE",
            title: "Get Typed Values (Date, Decimal, Image, Location, Links)",
            shortcutFileName: "Get Document Field in Curio",
            summary: "Read any field as a native Date, Decimal, Integer, Checkbox, Duration, Linked Document(s), Group/Tag list, Image file, Location/Maps URL, or full JSON.",
            steps: [
                ("Direct Cross-App Output", "Connect Date values to Calendar/Reminders, Decimals to Health/Numbers, Locations to Apple Maps, and Images to Photos/OCR.")
            ],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "chart.bar.xaxis",
            colorHex: "#FF9500",
            title: "Calculate Collection Summary",
            shortcutFileName: "Calculate Summary in Curio",
            summary: "Computes live Sum, Average, Min, Max, % Checked, or Overview across any unlocked collection.",
            steps: [
                ("Pick Metric", "Select a Collection, Function, and target numeric or Formula field.")
            ],
            example: nil
        )
    ]

    private static let workspaceActions: [ShortcutActionSpec] = [
        ShortcutActionSpec(
            symbol: "slider.horizontal.3",
            colorHex: "#007AFF",
            title: "Collections, Schema Fields & Shared Lists",
            shortcutFileName: "Add or Configure Field in Curio",
            summary: "Create/Delete Collections, inspect/add/configure/remove Schema Fields (including Formulas, Selects & Relationships), and manage Shared Lists & List Items.",
            steps: [
                ("Dynamic Schema Builder", "Use 'Add or Configure Field' to add any of Curio's 27 field types or update formulas/options."),
                ("Shared Lists", "Use Add List, Add List Item, Find or Add List Item, Get List Items, and Delete List Item.")
            ],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "arrow.triangle.2.circlepath",
            colorHex: "#00C7BE",
            title: "Sync & Export Spreadsheets",
            shortcutFileName: "Export Spreadsheet from Curio",
            summary: "Idempotently upsert CSV/TSV rows by Short ID or Title, or export collections as CSV, TSV, Markdown, or JSON.",
            steps: [("Numbers & Excel Bridge", "Chain exported files straight into Save File, Share, Numbers, or Excel.")],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "rectangle.stack.fill",
            colorHex: "#5856D6",
            title: "Open Collection, View, Charts, Map, Form, or Document",
            shortcutFileName: "Open Collection Map in Curio",
            summary: "Jump straight to any Collection, Saved View, Swift Charts Explorer, multi-pin Apple Map, pre-filled New Document Form, Document, or Pinned Items.",
            steps: [("Interactive Form", "Use 'Open New Document Form' to pre-populate fields and finish editing interactively.")],
            example: nil
        )
    ]

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return List {
            Section {
                HStack {
                    ShortcutsLink()
                    Spacer()
                }
                .padding(.vertical, 2)

                Button {
                    showQuickRecipesSheet = true
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "wand.and.stars", colorHex: "#007AFF")
                        Text("Quick Recipes")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("On-Device")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Section {
                Toggle("Allow Apple Shortcuts & Siri", isOn: Binding(
                    get: { policy.allowAppleShortcutsAccess },
                    set: { val in
                        policy.allowAppleShortcutsAccess = val
                        store.privacyRefreshRevision &+= 1
                        CurioShortcutsProvider.updateAppShortcutParameters()
                    }
                ))

                Toggle("Use Blind Alias Codes", isOn: Binding(
                    get: { policy.useBlindShortcutAliases },
                    set: { val in
                        policy.useBlindShortcutAliases = val
                        store.privacyRefreshRevision &+= 1
                        CurioShortcutsProvider.updateAppShortcutParameters()
                    }
                ))

                NavigationLink {
                    ShortcutsActivityLogPage(store: store)
                } label: {
                    LabeledContent("Shortcuts Activity") {
                        Text("\(policy.shortcutsActivityLog.count)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            } header: {
                CurioMobileSectionHeader("Shortcuts Privacy")
            }
            .textCase(nil)

            if !store.collections.isEmpty {
                Section {
                    ForEach(store.collections) { col in
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 28)

                            Text(col.name)
                                .font(.body)
                                .lineLimit(1)

                            Spacer(minLength: 8)

                            Menu {
                                Button {
                                    var copy = col
                                    copy.shortcutsPolicy = .allowed
                                    store.updateCollection(copy)
                                } label: {
                                    if col.shortcutsPolicy == .allowed {
                                        Label("Allowed", systemImage: "checkmark")
                                    } else {
                                        Text("Allowed")
                                    }
                                }

                                Button {
                                    var copy = col
                                    copy.shortcutsPolicy = .requireBiometrics
                                    store.updateCollection(copy)
                                } label: {
                                    if col.shortcutsPolicy == .requireBiometrics {
                                        Label("Require Face ID", systemImage: "checkmark")
                                    } else {
                                        Text("Require Face ID")
                                    }
                                }

                                Button {
                                    var copy = col
                                    copy.shortcutsPolicy = .disabled
                                    store.updateCollection(copy)
                                } label: {
                                    if col.shortcutsPolicy == .disabled {
                                        Label("Hidden", systemImage: "checkmark")
                                    } else {
                                        Text("Hidden")
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(shortcutsPolicyShortLabel(col.effectiveShortcutsPolicy))
                                        .font(.subheadline)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption2)
                                }
                                .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    CurioMobileSectionHeader("Shortcuts Access")
                }
                .textCase(nil)
            }

            Section {
                ForEach(CurioShortcutShowcaseCatalog.workflows) { workflow in
                    NavigationLink {
                        ShortcutWorkflowDetailPage(store: store, workflow: workflow)
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: workflow.symbol, colorHex: CurioSemanticAccentHex.settingsClassicBlue)
                            Text(workflow.title)
                                .font(.body)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 2)
                    }
                }
            } header: {
                CurioMobileSectionHeader("Featured Workflows & Automations")
            }
            .textCase(nil)

            Section {
                ForEach(Self.documentActions) { action in
                    shortcutActionLink(action)
                }
            } header: {
                CurioMobileSectionHeader("Documents & Catalog")
            }
            .textCase(nil)

            Section {
                ForEach(Self.queryActions) { action in
                    shortcutActionLink(action)
                }
            } header: {
                CurioMobileSectionHeader("Search & Summaries")
            }
            .textCase(nil)

            Section {
                ForEach(Self.workspaceActions) { action in
                    shortcutActionLink(action)
                }
            } header: {
                CurioMobileSectionHeader("Spreadsheets & Navigation")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Siri & Apple Shortcuts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Siri & Apple Shortcuts",
                    summary: "Automate Curio on iPhone, iPad, and Mac using Apple Shortcuts with per-collection access control.",
                    steps: [
                        ("Per-Collection Shortcuts Access", "Set each collection to Allowed, Require Face ID, or Hidden. Protected and device-only collections default to Hidden unless Require Face ID is chosen."),
                        ("Shortcuts Activity", "Inspect recent Apple Shortcuts and Siri actions executed during the current session in volatile memory."),
                        ("Quick Recipes", "Use built-in Quick Recipes for instant local shorthand capture without Apple Shortcuts or iCloud.")
                    ]
                )
            }
        }
        .sheet(isPresented: $showQuickRecipesSheet) {
            MobileQuickRecipesSheet(store: store)
        }
    }

    private func shortcutsPolicyShortLabel(_ policy: CollectionShortcutsPolicy) -> String {
        switch policy {
        case .allowed: return "Allowed"
        case .requireBiometrics: return "Require Face ID"
        case .disabled: return "Hidden"
        }
    }

    private func shortcutActionLink(_ spec: ShortcutActionSpec) -> some View {
        NavigationLink {
            ShortcutActionDetailPage(spec: spec)
        } label: {
            HStack(spacing: 12) {
                CurioMobileBadgeIcon(systemName: spec.symbol, colorHex: CurioSemanticAccentHex.settingsClassicBlue)
                Text(spec.title)
            }
        }
    }
}

struct ShortcutActionDetailPage: View {
    let spec: ShortcutActionSpec

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    CurioMobileBadgeIcon(systemName: spec.symbol, colorHex: CurioSemanticAccentHex.settingsClassicBlue, size: 34)
                    Text(spec.summary)
                        .font(.subheadline)
                }
                .padding(.vertical, 4)

                if let fileName = spec.shortcutFileName,
                   let shortcutURL = bundledStarterShortcutTempURL(named: fileName) {
                    ShareLink(item: shortcutURL) {
                        Label("Add Shortcut", systemImage: "square.2.layers.3d.fill")
                            .font(.body.weight(.medium))
                    }
                }
            }

            if !spec.steps.isEmpty {
                Section {
                    ForEach(Array(spec.steps.enumerated()), id: \.offset) { idx, step in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(idx + 1). \(step.heading)")
                                .font(.subheadline.weight(.semibold))
                            Text(step.detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    CurioMobileSectionHeader("How It Works")
                }
                .textCase(nil)
            }

            if let example = spec.example {
                Section {
                    Text(example)
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                } header: {
                    CurioMobileSectionHeader("Example")
                }
                .textCase(nil)
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle(spec.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ShortcutWorkflowDetailPage: View {
    @Bindable var store: MobileWorkspaceStore
    let workflow: CurioShortcutWorkflowSpec

    private var matchingCollectionExists: Bool {
        guard let tplName = workflow.recommendedTemplateName else { return true }
        return store.collections.contains { $0.name.caseInsensitiveCompare(tplName) == .orderedSame }
    }

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 12) {
                    CurioMobileBadgeIcon(systemName: workflow.symbol, colorHex: CurioSemanticAccentHex.settingsClassicBlue, size: 36)
                    Text(workflow.summary)
                        .font(.subheadline)
                }
                .padding(.vertical, 4)

                if !matchingCollectionExists,
                   let tplID = workflow.recommendedTemplateID,
                   let tplName = workflow.recommendedTemplateName {
                    Button {
                        do {
                            let created = try store.shortcutsCreateCollection(name: tplName, templateID: tplID)
                            CurioShortcutsProvider.updateAppShortcutParameters()
                            store.showToast("Created '\(created.name)'")
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    } label: {
                        Label("Add Collection", systemImage: "folder.badge.plus")
                    }
                }

                if let shortcutURL = bundledStarterShortcutTempURL(named: workflow.shortcutFileName) {
                    ShareLink(item: shortcutURL) {
                        Label("Add Shortcut", systemImage: "square.2.layers.3d.fill")
                            .font(.body.weight(.medium))
                    }
                }
            }

            Section {
                ForEach(Array(workflow.steps.enumerated()), id: \.offset) { idx, step in
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(idx + 1). \(step.heading)")
                            .font(.subheadline.weight(.semibold))
                        Text(step.detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                CurioMobileSectionHeader("Multi-Step Shortcut Flow")
            }
            .textCase(nil)

            Section {
                Text(workflow.automationTrigger)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            } header: {
                CurioMobileSectionHeader("iPhone Personal Automation Setup")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle(workflow.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ShortcutsActivityLogPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var refreshTick: Int = 0

    var body: some View {
        let _ = refreshTick
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared
        let entries = policy.shortcutsActivityLog

        return List {
            Section {
                if entries.isEmpty {
                    Text("Zero Shortcuts runs in this session.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(entries) { entry in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.actionName)
                                    .font(.subheadline.weight(.medium))
                                Text("\(entry.targetLabel) — \(entry.status)")
                                    .font(.caption)
                                    .foregroundStyle(entry.status.contains("Blocked") ? .orange : .secondary)
                            }
                            Spacer(minLength: 8)
                            Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 2)
                    }

                    Button("Clear Activity Log", role: .destructive) {
                        policy.clearShortcutsActivityLog()
                        refreshTick &+= 1
                        store.privacyRefreshRevision &+= 1
                    }
                }
            } header: {
                CurioMobileSectionHeader("Session Shortcuts Activity")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Shortcuts Activity")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Shortcuts Activity",
                    summary: "Curio keeps an ephemeral RAM-only log of Apple Shortcuts and Siri requests during the current session — never written to disk."
                )
            }
        }
    }
}

// MARK: - Subpage 2B: `URL & Automation`

struct URLAutomationSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return List {
            Section {
                Toggle("Allow curio:// External Links", isOn: Binding(
                    get: { policy.allowExternalURLScheme },
                    set: { val in
                        policy.allowExternalURLScheme = val
                        store.privacyRefreshRevision &+= 1
                    }
                ))

                if policy.allowExternalURLScheme {
                    Button {
                        let token = store.ensureURLAutomationToken()
                        store.copySensitiveSecret(token)
                    } label: {
                        Label("Copy URL Automation Token", systemImage: "key.fill")
                    }

                    Button {
                        let token = store.rotateURLAutomationToken()
                        store.copySensitiveSecret(token)
                    } label: {
                        Label("Rotate URL Automation Token", systemImage: "arrow.clockwise")
                    }
                }
            } footer: {
                if policy.allowExternalURLScheme {
                    Text("Append &token=<Token> to curio://add links for trusted headless quick-capture into Allowed collections.")
                }
            }

            Section {
                urlCopyRow(
                    title: "Add Document",
                    url: "curio://add?collection=Books&title=Dune"
                )
                urlCopyRow(
                    title: "Open Document by Short ID",
                    url: "curio://open?id=AB12CD"
                )
                urlCopyRow(
                    title: "Open Collection",
                    url: "curio://collection?name=Books"
                )
                urlCopyRow(
                    title: "Open Pinned",
                    url: "curio://pinned"
                )
            } header: {
                CurioMobileSectionHeader("Quick-Copy URL Templates")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("URL & Automation")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "URL & Automation",
                    summary: "Trigger instant document capture and deep links from Markdown notes, bookmarklets, or launchers using curio:// URLs.",
                    steps: [
                        ("curio://add", "Pass collection, title, pinned=true, and any Field=Value query parameters to create a document."),
                        ("curio://open", "Pass id=<ShortID> or uuid=<UUID> to jump straight to any document."),
                        ("curio://collection", "Pass name=<CollectionName> to open a collection directly.")
                    ],
                    example: "curio://add?collection=Subscriptions&title=Linear&Amount=10"
                )
            }
        }
    }

    private func urlCopyRow(title: String, url: String) -> some View {
        Button {
            UIPasteboard.general.string = url
            store.showToast("Copied \(title) URL")
        } label: {
            LabeledContent(title) {
                Image(systemName: "doc.on.doc")
                    .font(.footnote)
                    .foregroundStyle(Color.accentColor)
            }
        }
        .foregroundStyle(.primary)
    }
}

