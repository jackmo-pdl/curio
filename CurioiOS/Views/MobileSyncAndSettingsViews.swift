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
        case .lists: return "list.bullet.rectangle"
        case .privacyAndSecurity: return "lock.shield.fill"
        case .storageUsage: return "externaldrive.fill"
        case .curioPro: return "crown.fill"
        case .quickGuide: return "book.fill"
        case .help: return "questionmark.circle.fill"
        }
    }

    public var accentHex: String {
        switch self {
        case .spreadsheets: return "#34C759"
        case .shortcuts: return "#5856D6"
        case .urlAutomation: return "#00C7BE"
        case .catalogAPIKeys: return "#007AFF"
        case .lists: return "#32ADE6"
        case .privacyAndSecurity: return "#007AFF"
        case .storageUsage: return "#FF9500"
        case .curioPro: return "#5856D6"
        case .quickGuide: return "#34C759"
        case .help: return "#5856D6"
        }
    }
}

public struct MobileSyncHubView: View {
    @Bindable var store: MobileWorkspaceStore

    public init(store: MobileWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            LinkedDevicesSyncView(store: store, navigationTitle: "Sync")
        }
    }
}

public struct LinkedDevicesSyncView: View {
    @Bindable var store: MobileWorkspaceStore
    public var navigationTitle: String = "Linked Devices & QR Sync"
    public var padSelection: Binding<PadSyncDetailDestination>? = nil

    @State private var showQRScanner: Bool = false
    @State private var isSyncingNow: Bool = false

    public init(
        store: MobileWorkspaceStore,
        navigationTitle: String = "Linked Devices & QR Sync",
        padSelection: Binding<PadSyncDetailDestination>? = nil
    ) {
        self.store = store
        self.navigationTitle = navigationTitle
        self.padSelection = padSelection
    }

    public var body: some View {
        let _ = store.syncStatusRevision
        let peers = store.syncKeyring.trustedPeers
        let localDesc = store.syncKeyring.localDeviceDescriptor
        let isPadSplit = (padSelection != nil)

        return List {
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
                            CurioMobileBadgeIcon(systemName: "qrcode", colorHex: "#5856D6")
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
                            CurioMobileBadgeIcon(systemName: "qrcode", colorHex: "#5856D6")
                            Text("Show Pairing Code")
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeader("Link a Device")
            }
            .textCase(nil)

            Section {
                HStack(spacing: 12) {
                    CurioMobileBadgeIcon(
                        systemName: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone",
                        colorHex: "#34C759"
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
                Button {
                    isSyncingNow = true
                    Task {
                        await store.synchronizeLinkedDevicesNow()
                        isSyncingNow = false
                    }
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "arrow.triangle.2.circlepath", colorHex: "#00C7BE")
                        Text(isSyncingNow ? "Syncing…" : "Sync Now")
                            .foregroundStyle(peers.isEmpty ? .secondary : .primary)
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
                .disabled(isSyncingNow || peers.isEmpty)

                if let padSelection {
                    let isSelected = (padSelection.wrappedValue == .transportOptions)
                    Button {
                        CurioMobileAppleMotion.performSelection {
                            padSelection.wrappedValue = .transportOptions
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "antenna.radiowaves.left.and.right", colorHex: "#FF9500")
                            Text("Sync Transport & Options")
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
                            CurioMobileBadgeIcon(systemName: "antenna.radiowaves.left.and.right", colorHex: "#FF9500")
                            Text("Sync Transport & Options")
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(isPadSplit ? .inline : .automatic)
        .curioMobileCompactNavigationTitle(navigationTitle)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Linked Devices & QR Sync",
                    summary: "Curio links your iPhone, iPad, and Mac directly using independent device keys with zero cloud accounts or servers.",
                    steps: [
                        ("Post-Quantum Device Keys", "Each device generates its own post-quantum hybrid device keypair stored in ThisDeviceOnly Keychain."),
                        ("60-Digit Safety Numbers", "Tap any linked device to view its 60-digit Safety Number or unlink it."),
                        ("Encrypted iCloud Relay & Local Sync", "Syncs fixed-size (4 KB, 64 KB, or 1 MB) padded ciphertext envelopes over local Wi-Fi, Encrypted iCloud Relay, or a Blind Mailbox folder — Apple never sees keys or metadata."),
                        ("Keep on this device only", "Collections with 'Keep on this device only' enabled are strictly excluded from sync.")
                    ]
                )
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
                        UIPasteboard.general.string = session.qrURIString
                        store.showToast("Copied pairing code")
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
                        store.syncStatusRevision &+= 1
                        store.lastSyncSummary = "Paired & synced via Encrypted iCloud Relay"
                        store.showToast("Paired & synced")
                        break
                    }
                }
            }
        }
    }

    private func generateSession() {
        Task {
            let ok = await store.authenticateBiometricsOrPasscode(reason: "Generate a Curio QR pairing code")
            guard ok else { return }
            let syncSettings = CurioSyncSettings.shared
            let cloudRelayActive = syncSettings.isEncryptediCloudRelayEnabled
                && !CurioPrivacyPolicy.shared.isOfflineModeEnabled
                && store.iCloudRelay.isReadyWithoutFolderPrompt
            let port = await store.localPeerSync.prepareListenerForPairingSession(isCloudRelayActive: cloudRelayActive)
            store.syncStatusRevision &+= 1
            let ip = (port != nil) ? LocalPeerSyncService.primaryLocalIPv4Address() : nil
            if let (desc, _) = try? store.syncKeyring.createPairingSession(localHost: ip, localPort: port) {
                activeSession = desc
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
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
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
    private enum FolderPickerMode {
        case blindMailbox
        case iCloudRelay
    }

    @Bindable var store: MobileWorkspaceStore
    @State private var folderPickerMode: FolderPickerMode?
    @State private var showOfflineRelayConsentAlert: Bool = false
    @State private var showSyncDiagnostics: Bool = false

    var body: some View {
        let _ = store.syncStatusRevision
        let _ = store.privacyRefreshRevision
        let syncSettings = CurioSyncSettings.shared
        let relayBacking = store.iCloudRelay.activeTransportBacking

        return List {
            Section {
                Toggle("Local Wi-Fi & Hotspot Peer Sync", isOn: Binding(
                    get: { syncSettings.isLocalPeerSyncEnabled },
                    set: { val in
                        syncSettings.isLocalPeerSyncEnabled = val
                        if val {
                            store.localPeerSync.startListening()
                            store.scheduleAutomaticSyncIfEnabled()
                        } else {
                            store.localPeerSync.stopListening()
                        }
                        store.syncStatusRevision &+= 1
                    }
                ))

                Toggle("Encrypted iCloud Relay", isOn: Binding(
                    get: { syncSettings.isEncryptediCloudRelayEnabled },
                    set: { val in
                        if val {
                            if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                                showOfflineRelayConsentAlert = true
                            } else {
                                enableEncryptediCloudRelay()
                            }
                        } else {
                            syncSettings.isEncryptediCloudRelayEnabled = false
                            store.syncStatusRevision &+= 1
                        }
                    }
                ))

                if syncSettings.isEncryptediCloudRelayEnabled && !ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled {
                    LabeledContent("Relay Backing") {
                        if let path = syncSettings.iCloudRelayFolderDisplayPath, !path.isEmpty {
                            Text((path as NSString).lastPathComponent)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(relayBacking.displayLabel)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button("Choose iCloud Drive Folder…") {
                        folderPickerMode = .iCloudRelay
                    }
                }

                Toggle("Download Full-Resolution Media", isOn: Binding(
                    get: { syncSettings.downloadOriginalsAutomatically },
                    set: { val in
                        syncSettings.downloadOriginalsAutomatically = val
                        store.syncStatusRevision &+= 1
                    }
                ))
            } header: {
                CurioMobileSectionHeader("Encrypted Transports")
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
                    folderPickerMode = .blindMailbox
                }

                if syncSettings.blindMailboxDirectoryPath != nil {
                    Button("Clear Folder", role: .destructive) {
                        syncSettings.blindMailboxDirectoryPath = nil
                        syncSettings.blindMailboxBookmarkData = nil
                        store.syncStatusRevision &+= 1
                    }
                }
            } header: {
                CurioMobileSectionHeader("Blind Mailbox Folder")
            }
            .textCase(nil)

            syncDiagnosticsSection
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Sync Transport & Options")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Sync Transport & Options",
                    summary: "Choose how encrypted sync envelopes travel between your linked devices.",
                    steps: [
                        ("Local Wi-Fi & Hotspot Peer Sync", "Syncs directly over local Wi-Fi or Personal Hotspot via Bonjour — works even while Offline Mode blocks internet traffic."),
                        ("Encrypted iCloud Relay", "Syncs QR-keyed post-quantum XWingMLKEM768X25519 ratcheted, fixed-size (4 KB, 64 KB, or 1 MB) padded ciphertext envelopes through your private iCloud container anywhere — Apple never sees keys, collection names, or metadata."),
                        ("Download Full-Resolution Media", "Automatically transfers original high-resolution images in addition to fast thumbnails."),
                        ("Blind Mailbox Folder", "Syncs padded ciphertext envelopes through any folder in Files (Proton Drive, Syncthing, NAS) without exposing metadata.")
                    ]
                )
            }
        }
        .alert("Offline Mode Is On", isPresented: $showOfflineRelayConsentAlert) {
            Button("Keep Offline", role: .cancel) {}
            Button("Turn Off Offline Mode & Enable") {
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                store.privacyRefreshRevision &+= 1
                enableEncryptediCloudRelay()
            }
        } message: {
            Text("Encrypted iCloud Relay exchanges only QR-keyed post-quantum padded ciphertext over iCloud. Turn off Offline Mode to enable it?")
        }
        .fileImporter(
            isPresented: Binding(
                get: { folderPickerMode != nil },
                set: { if !$0 { folderPickerMode = nil } }
            ),
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            let mode = folderPickerMode
            folderPickerMode = nil
            if case .success(let urls) = result, let folder = urls.first {
                switch mode {
                case .iCloudRelay:
                    store.configureiCloudRelayFolderURL(folder)
                case .blindMailbox, .none:
                    store.saveBlindMailboxFolderURL(folder)
                }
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

    private func enableEncryptediCloudRelay() {
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = true
        store.syncStatusRevision &+= 1
        if store.iCloudRelay.isReadyWithoutFolderPrompt {
            store.scheduleAutomaticSyncIfEnabled()
        } else {
            folderPickerMode = .iCloudRelay
        }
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
                    hex: "#007AFF",
                    title: "Run Tutorial",
                    trailingSymbol: "play.fill"
                ) {
                    store.openOnboardingTutorial()
                }

                categoryButton(.quickGuide)
                categoryButton(.help)

                padHelpActionRow(
                    icon: "graduationcap.fill",
                    hex: "#FF9500",
                    title: "Learn",
                    trailingSymbol: "arrow.up.right"
                ) {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.learnURL)
                }

                padHelpActionRow(
                    icon: "doc.text.magnifyingglass",
                    hex: "#00C7BE",
                    title: "Documentation",
                    trailingSymbol: "arrow.up.right"
                ) {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                }

                padHelpActionRow(
                    icon: "envelope.fill",
                    hex: "#AF52DE",
                    title: "Contact",
                    value: CurioHelpResources.supportEmail,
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
                        .font(.footnote)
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
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: trailingSymbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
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

    public init(store: MobileWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let _ = store.privacyRefreshRevision
        let dbBytes = store.databaseSizeBytes

        return NavigationStack {
            List {
                // Group 1: Spreadsheets, Import & Export
                Section {
                    NavigationLink {
                        SpreadsheetsImportExportSettingsPage(store: store)
                    } label: {
                        settingsRootRow(
                            icon: "tablecells.fill",
                            hex: "#34C759",
                            title: "Spreadsheets, Import & Export"
                        )
                    }
                }

                // Group 2: Siri & Apple Shortcuts, URL & Automation, Catalog API Keys
                Section {
                    NavigationLink {
                        ShortcutsSettingsPage(store: store)
                    } label: {
                        settingsRootRow(
                            icon: "sparkles.rectangle.stack.fill",
                            hex: "#5856D6",
                            title: "Siri & Apple Shortcuts"
                        )
                    }

                    NavigationLink {
                        URLAutomationSettingsPage(store: store)
                    } label: {
                        settingsRootRow(
                            icon: "link",
                            hex: "#00C7BE",
                            title: "URL & Automation"
                        )
                    }

                    NavigationLink {
                        CatalogAPIKeysSettingsPage(store: store)
                    } label: {
                        settingsRootRow(
                            icon: "sparkles",
                            hex: "#007AFF",
                            title: "Catalog Packs & API Keys"
                        )
                    }
                }

                // Group 3: Lists, Privacy & Security, Storage Usage, Curio Pro
                Section {
                    NavigationLink {
                        MobileListsManagerView(store: store)
                    } label: {
                        settingsRootRow(
                            icon: "list.bullet.rectangle",
                            hex: "#32ADE6",
                            title: "Lists"
                        )
                    }

                    NavigationLink {
                        PrivacyAndSecuritySettingsPage(store: store)
                    } label: {
                        settingsRootRow(
                            icon: "lock.shield.fill",
                            hex: "#007AFF",
                            title: "Privacy & Security",
                            value: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "Offline" : nil
                        )
                    }

                    NavigationLink {
                        StorageUsageSettingsPage(store: store)
                    } label: {
                        settingsRootRow(
                            icon: "externaldrive.fill",
                            hex: "#FF9500",
                            title: "Storage Usage",
                            value: dbBytes > 0 ? ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file) : nil
                        )
                    }

                    NavigationLink {
                        CurioProSettingsPage(store: store)
                    } label: {
                        settingsRootRow(
                            icon: "crown.fill",
                            hex: "#5856D6",
                            title: "Curio Pro",
                            value: store.proStore.isProUnlocked ? "Lifetime Active" : "Free Tier"
                        )
                    }
                }

                // Group 4: Help
                Section {
                    Button {
                        store.openOnboardingTutorial()
                    } label: {
                        HStack(spacing: 12) {
                            settingsRootRow(
                                icon: "sparkles",
                                hex: "#007AFF",
                                title: "Run Tutorial"
                            )
                            Image(systemName: "play.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                    NavigationLink {
                        QuickGuideSettingsPage()
                    } label: {
                        settingsRootRow(
                            icon: "book.fill",
                            hex: "#34C759",
                            title: "Quick Guide"
                        )
                    }

                    NavigationLink {
                        MobileHelpSettingsPage(store: store)
                    } label: {
                        settingsRootRow(
                            icon: "questionmark.circle.fill",
                            hex: "#5856D6",
                            title: "Help"
                        )
                    }

                    Button {
                        CurioMobileHelpActions.openExternalURL(CurioHelpResources.learnURL)
                    } label: {
                        HStack(spacing: 12) {
                            settingsRootRow(
                                icon: "graduationcap.fill",
                                hex: "#FF9500",
                                title: "Learn"
                            )
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                    Button {
                        CurioMobileHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                    } label: {
                        HStack(spacing: 12) {
                            settingsRootRow(
                                icon: "doc.text.magnifyingglass",
                                hex: "#00C7BE",
                                title: "Documentation"
                            )
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                    Button {
                        CurioMobileHelpActions.openSupportEmail(store: store)
                    } label: {
                        HStack(spacing: 12) {
                            settingsRootRow(
                                icon: "envelope.fill",
                                hex: "#AF52DE",
                                title: "Contact",
                                value: CurioHelpResources.supportEmail
                            )
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())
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
            .curioMobileCompactNavigationTitle("Settings")
        }
    }

    private func settingsRootRow(
        icon: String,
        hex: String,
        title: String,
        value: String? = nil
    ) -> some View {
        HStack(spacing: 12) {
            CurioMobileBadgeIcon(systemName: icon, colorHex: hex)
            Text(title)
                .foregroundStyle(.primary)
            Spacer()
            if let value, !value.isEmpty {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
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
                ("Dynamic Schema Builder", "Use 'Add or Configure Field' to add any of Curio's 23 field types or update formulas/options."),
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
                            CurioMobileBadgeIcon(systemName: workflow.symbol, colorHex: workflow.colorHex)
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
                CurioMobileBadgeIcon(systemName: spec.symbol, colorHex: spec.colorHex)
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
                    CurioMobileBadgeIcon(systemName: spec.symbol, colorHex: spec.colorHex, size: 34)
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
                    CurioMobileBadgeIcon(systemName: workflow.symbol, colorHex: workflow.colorHex, size: 36)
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
                                Text("\(entry.targetLabel) • \(entry.status)")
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
                        UIPasteboard.general.string = token
                        store.showToast("Copied curio:// automation token")
                    } label: {
                        Label("Copy URL Automation Token", systemImage: "key.fill")
                    }

                    Button {
                        let token = store.rotateURLAutomationToken()
                        UIPasteboard.general.string = token
                        store.showToast("Rotated & copied curio:// automation token")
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

// MARK: - Subpage 2C: `Catalog API Keys`

struct CatalogAPIKeysSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var tmdbKey: String = ""
    @State private var brandfetchKey: String = ""
    @State private var braveSearchKey: String = ""
    @State private var discogsKey: String = ""
    @State private var googleBooksKey: String = ""
    @State private var catalogProxyURL: String = ""

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    MobileCatalogPacksSettingsPage(store: store)
                } label: {
                    LabeledContent("Offline Catalog Packs") {
                        Text("\(store.coreStore.localCatalogIndex.totalIndexedItems().formatted()) items")
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Offline Catalog",
                    infoTitle: "Offline Catalog Packs",
                    summary: "Browse installed reference packs, import .json or .gz pack files offline, or download additional catalog packs."
                )
            }
            .textCase(nil)

            Section {
                mobileAPIKeyRow(
                    label: "TMDB",
                    prompt: "Optional API Key or Read Token",
                    infoTitle: "TMDB (Movies & TV)",
                    infoSummary: "Adds high-resolution movie and TV posters, cast lists, and release metadata from The Movie Database when Online Mode is active. Curio uses the TMDB API when configured, but is not endorsed or certified by TMDB.",
                    text: $tmdbKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Brandfetch",
                    prompt: "Optional Client ID or pk_…",
                    infoTitle: "Brandfetch / Logo.dev",
                    infoSummary: "Fetches company icons and wordmarks when cataloging subscriptions, apps, or vendors online.",
                    text: $brandfetchKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Discogs",
                    prompt: "Optional Personal Token",
                    infoTitle: "Discogs (Vinyl & Music)",
                    infoSummary: "Unlocks detailed vinyl, CD, and cassette pressing editions, catalog numbers, and tracklists from Discogs.",
                    text: $discogsKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Google Books",
                    prompt: "Optional API Key",
                    infoTitle: "Google Books",
                    infoSummary: "Supplements Open Library book and ISBN lookups with additional editions, page counts, and book covers.",
                    text: $googleBooksKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Brave Search",
                    prompt: "Optional Web Image Key",
                    infoTitle: "Brave Web Image Search",
                    infoSummary: "Enables direct web image search inside Curio's image picker using your own Brave Search API key.",
                    text: $braveSearchKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Proxy URL",
                    prompt: "Optional https://proxy.example.com",
                    infoTitle: "Custom Catalog Proxy URL",
                    infoSummary: "Optional self-hosted HTTPS proxy server for routing online catalog lookups through your own endpoint.",
                    text: $catalogProxyURL,
                    isSecret: false
                )
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Optional API Keys",
                    summary: "You do not need any API keys to use Curio. Offline packs, Music, Books, Apps, and Logos work out of the box — add personal keys here only for specialist online sources."
                )
            }
            .textCase(nil)

            Section {
                HStack(spacing: 6) {
                    Button("Save to Keychain") {
                        do {
                            try store.cipher.saveAPIKey(tmdbKey, for: .tmdb)
                            try store.cipher.saveAPIKey(brandfetchKey, for: .brandfetchClientID)
                            try store.cipher.saveAPIKey(braveSearchKey, for: .braveSearch)
                            try store.cipher.saveAPIKey(discogsKey, for: .discogs)
                            try store.cipher.saveAPIKey(googleBooksKey, for: .googleBooks)
                            try store.cipher.saveAPIKey(catalogProxyURL, for: .catalogProxyBaseURL)
                            store.showToast("Saved API keys to Keychain")
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    }
                    .buttonStyle(.borderless)

                    MobileInlineInfoButton(
                        title: "Local Keychain Storage",
                        summary: "Your optional API keys are saved exclusively in the Keychain on this device and are never uploaded to servers. Clear any field and tap Save to remove it."
                    )
                    Spacer()
                }
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Catalog Packs & API Keys")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Catalog Packs & API Keys",
                    summary: "Offline Catalog Packs work right on your device without an internet connection, while Music, Books, Apps, and Logos work automatically when Online Mode is active.",
                    steps: [
                        ("Offline Catalog Packs", "Tap Offline Catalog Packs to view installed packs, import pack files from Files or AirDrop, or download extra packs."),
                        ("Optional API Keys", "Add personal keys only if you want extended TMDB film posters, Discogs vinyl pressings, Google Books editions, or Brave image search."),
                        ("Stored in Keychain Only", "Keys remain strictly on this device. Leave a field blank and tap Save to remove it.")
                    ]
                )
            }
        }
        .onAppear {
            tmdbKey = store.cipher.loadAPIKey(for: .tmdb) ?? ""
            brandfetchKey = store.cipher.loadAPIKey(for: .brandfetchClientID) ?? ""
            braveSearchKey = store.cipher.loadAPIKey(for: .braveSearch) ?? ""
            discogsKey = store.cipher.loadAPIKey(for: .discogs) ?? ""
            googleBooksKey = store.cipher.loadAPIKey(for: .googleBooks) ?? ""
            catalogProxyURL = store.cipher.loadAPIKey(for: .catalogProxyBaseURL) ?? ""
        }
    }

    private func mobileAPIKeyRow(
        label: String,
        prompt: String,
        infoTitle: String,
        infoSummary: String,
        text: Binding<String>,
        isSecret: Bool
    ) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.subheadline)
                    .lineLimit(1)
                MobileInlineInfoButton(title: infoTitle, summary: infoSummary)
            }
            .frame(width: 122, alignment: .leading)

            if isSecret {
                SecureField(prompt, text: text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } else {
                TextField(prompt, text: text)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
    }
}

