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

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .spreadsheets: return "Spreadsheets, Import & Export"
        case .shortcuts: return "Siri & Apple Shortcuts"
        case .urlAutomation: return "URL & Automation"
        case .catalogAPIKeys: return "Catalog API Keys"
        case .lists: return "Lists"
        case .privacyAndSecurity: return "Privacy & Security"
        case .storageUsage: return "Storage Usage"
        case .curioPro: return "Curio Pro"
        case .quickGuide: return "Quick Guide"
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
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)

                if let padSelection {
                    let isSelected = (padSelection.wrappedValue == .showPairingCode)
                    Button {
                        padSelection.wrappedValue = .showPairingCode
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "qrcode", colorHex: "#5856D6")
                            Text("Show Pairing Code")
                                .fontWeight(isSelected ? .semibold : .regular)
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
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
                            systemName: peer.platform.lowercased().contains("watch")
                                ? "applewatch"
                                : (peer.platform.lowercased().contains("mac")
                                    ? "laptopcomputer"
                                    : (peer.platform.lowercased().contains("pad") ? "ipad" : "iphone")),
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
                            padSelection.wrappedValue = .peer(peer.deviceID)
                        } label: {
                            peerRowLabel
                        }
                        .buttonStyle(.plain)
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
                        padSelection.wrappedValue = .transportOptions
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "antenna.radiowaves.left.and.right", colorHex: "#FF9500")
                            Text("Sync Transport & Options")
                                .fontWeight(isSelected ? .semibold : .regular)
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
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

                NavigationLink {
                    MobileWatchCompanionSettingsView(store: store)
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "applewatch.watchface", colorHex: "#34C759")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple Watch & Wrist Workflows")
                            Text("1-tap buttons, pinned collections & pairing")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(isPadSplit ? .inline : .automatic)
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
        .sheet(isPresented: $showQRScanner) {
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

private struct ShowPairingCodePage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var activeSession: QRPairingSessionDescriptor?
    @State private var manualJoinURI: String = ""
    @State private var isJoining: Bool = false

    var body: some View {
        List {
            Section {
                if let session = activeSession {
                    VStack(spacing: 14) {
                        MobileQRCodeImageView(payload: session.qrURIString, size: 192)
                        Text("Expires \(session.expiresAt, style: .relative)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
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
            store.localPeerSync.startListening()
            try? await Task.sleep(nanoseconds: 80_000_000)
            let ip = LocalPeerSyncService.primaryLocalIPv4Address()
            let port = store.localPeerSync.listeningPort
            if let (desc, _) = try? store.syncKeyring.createPairingSession(localHost: ip, localPort: port) {
                activeSession = desc
            }
        }
    }
}

private struct PeerDeviceSafetyDetailPage: View {
    @Bindable var store: MobileWorkspaceStore
    let peer: TrustedPeerDevice
    @Environment(\.dismiss) private var dismiss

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
                    store.unlinkPeerDevice(peer.deviceID)
                    dismiss()
                } label: {
                    Label("Unlink Device", systemImage: "trash")
                }
            }
        }
        .listStyle(.insetGrouped)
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

private struct SyncTransportOptionsPage: View {
    private enum FolderPickerMode {
        case blindMailbox
        case iCloudRelay
    }

    @Bindable var store: MobileWorkspaceStore
    @State private var folderPickerMode: FolderPickerMode?
    @State private var showOfflineRelayConsentAlert: Bool = false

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
                categoryButton(.quickGuide)
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func categoryButton(_ category: PadSettingsCategory, value: String? = nil) -> some View {
        let isSelected = (selection == category)
        return Button {
            selection = category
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
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(
            isSelected ? Color.accentColor.opacity(0.13) : Color(.secondarySystemGroupedBackground)
        )
    }
}

public struct PadSettingsDetailColumnView: View {
    @Bindable var store: MobileWorkspaceStore
    public let category: PadSettingsCategory

    public init(store: MobileWorkspaceStore, category: PadSettingsCategory) {
        self.store = store
        self.category = category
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
            }
        }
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
                            title: "Catalog API Keys"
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

                // Group 4: Quick Guide
                Section {
                    NavigationLink {
                        QuickGuideSettingsPage()
                    } label: {
                        settingsRootRow(
                            icon: "book.fill",
                            hex: "#34C759",
                            title: "Quick Guide"
                        )
                    }
                }
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
            .navigationTitle("Settings")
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

private struct ExportBinaryFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data, .plainText, .json] }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct SpreadsheetsImportExportSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var targetCollectionID: UUID?
    @State private var selectedExportFormat: SpreadsheetExportFormat = .csvExcelBOM
    @State private var exportedDoc: ExportBinaryFileDocument?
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
                Button("Back Up Encrypted Archive (.curioarchive)…") {
                    backupPassphrase = ""
                    showEncryptedBackupPrompt = true
                }

                Button("Back Up Lossless JSON…") {
                    if let snap = try? store.makeWorkspaceArchiveSnapshot(),
                       let data = try? CSVAndJSONCodec.encodeWorkspaceArchive(snap) {
                        exportedDoc = ExportBinaryFileDocument(data: data)
                        exportedFilename = "Curio-Workspace-Backup.json"
                        showCollectionFileExporter = true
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
                guard trimmed.count >= 6 else {
                    store.showToast("Passphrase must be at least 6 characters")
                    return
                }
                if let snap = try? store.makeWorkspaceArchiveSnapshot(),
                   let data = try? CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(snap, secret: trimmed) {
                    exportedDoc = ExportBinaryFileDocument(data: data)
                    exportedFilename = "Curio-Backup.curioarchive"
                    showCollectionFileExporter = true
                }
            }
        } message: {
            Text("Enter a passphrase (at least 6 characters) or your 28-character Decryption Key.")
        }
        .fileExporter(
            isPresented: $showCollectionFileExporter,
            document: exportedDoc,
            contentType: .data,
            defaultFilename: exportedFilename
        ) { res in
            if case .success = res {
                store.showToast("Saved \(exportedFilename)")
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
            allowedContentTypes: [.data, .json],
            allowsMultipleSelection: false
        ) { res in
            if case .success(let urls) = res, let url = urls.first {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    if CSVAndJSONCodec.isEncryptedWorkspaceArchive(data) {
                        pendingImportData = data
                        importDecryptSecret = ""
                        showDecryptRestoreAlert = true
                    } else if let plain = try? CSVAndJSONCodec.decodeWorkspaceArchive(data) {
                        try? store.restoreWorkspaceArchive(plain)
                        store.showToast("Restored workspace backup")
                    }
                }
            }
        }
        .alert("Decrypt .curioarchive", isPresented: $showDecryptRestoreAlert) {
            SecureField("Passphrase or 28-character Key", text: $importDecryptSecret)
            Button("Cancel", role: .cancel) { pendingImportData = nil }
            Button("Restore") {
                if let data = pendingImportData,
                   let arch = try? CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(data, secret: importDecryptSecret) {
                    try? store.restoreWorkspaceArchive(arch)
                    store.showToast("Restored encrypted backup")
                } else {
                    store.showToast("Invalid passphrase or archive")
                }
                pendingImportData = nil
            }
        }
    }
}

// MARK: - Subpage 2A: `Siri & Apple Shortcuts` (Clean Rows -> Separate Action Detail Page)

private struct ShortcutActionSpec: Identifiable {
    let id = UUID()
    let symbol: String
    let colorHex: String
    let title: String
    let summary: String
    let steps: [(heading: String, detail: String)]
    let example: String?
}

private struct ShortcutsSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var showQuickRecipesSheet: Bool = false

    private let documentActions: [ShortcutActionSpec] = [
        ShortcutActionSpec(
            symbol: "plus.circle.fill",
            colorHex: "#007AFF",
            title: "Add Document",
            summary: "Creates a new document with Title, Pin toggle, and optional multi-field 'Key = Value' lines or JSON.",
            steps: [
                ("Choose Collection", "Pick a target Collection and enter the Document Title."),
                ("Populate Fields", "Pass 'Field Name = Value' lines or JSON to set multiple fields at once.")
            ],
            example: "Amount = 14.99\nDuration = Month\nActive = true"
        ),
        ShortcutActionSpec(
            symbol: "pencil.circle.fill",
            colorHex: "#0A84FF",
            title: "Update Document",
            summary: "Updates one or multiple fields and Pin status on an existing document.",
            steps: [
                ("Select Document", "Pass a Document from Find Documents or pick one directly."),
                ("Set New Values", "Provide 'Field Name = New Value' lines or JSON.")
            ],
            example: "Status = Finished\nRating = 5"
        ),
        ShortcutActionSpec(
            symbol: "sparkles",
            colorHex: "#34C759",
            title: "Auto-Fill Document from Online Catalog",
            summary: "Looks up a book ISBN, movie, album, or topic and saves metadata + cover artwork into MediaVault.",
            steps: [
                ("Pass Query or ISBN", "Select a Collection and provide a title or barcode."),
                ("Automatic Mapping", "Curio populates matching fields and cover art automatically.")
            ],
            example: "Query: \"Dune Frank Herbert\""
        ),
        ShortcutActionSpec(
            symbol: "trash.fill",
            colorHex: "#FF3B30",
            title: "Delete Document",
            summary: "Deletes a document from an unlocked collection.",
            steps: [
                ("Target Document", "Pass a Document returned by Find Documents.")
            ],
            example: nil
        )
    ]

    private let queryActions: [ShortcutActionSpec] = [
        ShortcutActionSpec(
            symbol: "magnifyingglass",
            colorHex: "#5856D6",
            title: "Find Documents",
            summary: "Runs instant SQLite FTS5 search across unlocked collections with optional Pinned filter.",
            steps: [
                ("Search Query", "Enter a keyword or leave blank to list documents in a collection."),
                ("Filter", "Optionally scope by Collection, Pinned Only, and limit.")
            ],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "doc.text.magnifyingglass",
            colorHex: "#AF52DE",
            title: "Get Document Field or JSON",
            summary: "Reads any field value (including live Formulas & Summary rollups) or returns full JSON.",
            steps: [
                ("Pass Document", "Connect a Document from Find Documents."),
                ("Field Name", "Enter a Field Name, or leave blank for full JSON.")
            ],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "chart.bar.xaxis",
            colorHex: "#FF9500",
            title: "Calculate Collection Summary",
            summary: "Computes live Sum, Average, Min, Max, or Count across any unlocked collection.",
            steps: [
                ("Pick Metric", "Select a Collection, Function, and target numeric or Formula field.")
            ],
            example: nil
        )
    ]

    private let workspaceActions: [ShortcutActionSpec] = [
        ShortcutActionSpec(
            symbol: "arrow.triangle.2.circlepath",
            colorHex: "#00C7BE",
            title: "Sync Spreadsheet into Collection",
            summary: "Upserts CSV or TSV rows by Short ID or Title without creating duplicates.",
            steps: [("Pass CSV/TSV", "Provide spreadsheet text or a file from Numbers, Excel, or Files.")],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "tablecells.fill",
            colorHex: "#30B0C7",
            title: "Export Collection to Spreadsheet",
            summary: "Exports any unlocked collection as CSV, TSV, Markdown, or JSON.",
            steps: [("Choose Format", "Chain the exported file into Save File or Share.")],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "folder.fill.badge.plus",
            colorHex: "#007AFF",
            title: "Create Collection",
            summary: "Creates a new collection from a template or blank custom schema.",
            steps: [("Name & Template", "Specify the collection name and starter template.")],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "rectangle.stack.fill",
            colorHex: "#5856D6",
            title: "Open Collection",
            summary: "Opens Curio directly to the chosen collection.",
            steps: [("Select Collection", "Choose which collection to open.")],
            example: nil
        ),
        ShortcutActionSpec(
            symbol: "doc.richtext.fill",
            colorHex: "#34C759",
            title: "Open Document",
            summary: "Opens a specific document directly in Curio.",
            steps: [("Select Document", "Pass a Document entity to open it immediately.")],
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
                    if let url = URL(string: "shortcuts://") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "sparkles.rectangle.stack.fill", colorHex: "#5856D6")
                        Text("Open Apple Shortcuts")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }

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
                        Image(systemName: "chevron.right")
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
                    }
                ))

                Toggle("Hide Names in iCloud Shortcuts", isOn: Binding(
                    get: { policy.useBlindShortcutAliases },
                    set: { val in
                        policy.useBlindShortcutAliases = val
                        store.privacyRefreshRevision &+= 1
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

                            VStack(alignment: .leading, spacing: 3) {
                                Text(col.name)
                                    .font(.body)
                                    .lineLimit(1)

                                Button {
                                    UIPasteboard.general.string = col.shortcutsAliasCode
                                    store.showToast("Copied \(col.shortcutsAliasCode)")
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(col.shortcutsAliasCode)
                                            .font(.system(.caption2, design: .monospaced).weight(.semibold))
                                        Image(systemName: "doc.on.doc")
                                            .font(.system(size: 9, weight: .semibold))
                                    }
                                    .foregroundStyle(Color.accentColor)
                                }
                                .buttonStyle(.plain)
                            }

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

                                Divider()

                                Button {
                                    UIPasteboard.general.string = col.shortcutsAliasCode
                                    store.showToast("Copied \(col.shortcutsAliasCode)")
                                } label: {
                                    Label("Copy \(col.shortcutsAliasCode)", systemImage: "doc.on.doc")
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
                ForEach(documentActions) { action in
                    shortcutActionLink(action)
                }
            } header: {
                CurioMobileSectionHeader("Documents & Catalog")
            }
            .textCase(nil)

            Section {
                ForEach(queryActions) { action in
                    shortcutActionLink(action)
                }
            } header: {
                CurioMobileSectionHeader("Search & Summaries")
            }
            .textCase(nil)

            Section {
                ForEach(workspaceActions) { action in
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
                    summary: "Automate Curio on iPhone, iPad, and Mac using Apple Shortcuts while protecting sensitive collection names from iCloud sync.",
                    steps: [
                        ("Hide Names in iCloud Shortcuts", "Replaces real collection and document titles in Shortcuts pickers with opaque CUR-XXXX and Short ID tokens so Apple's iCloud Shortcuts sync never learns your vault structure."),
                        ("Per-Collection Shortcuts Access", "Set each collection to Allowed, Require Face ID, or Hidden. Protected and device-only collections default to Hidden unless Require Face ID is chosen."),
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

private struct ShortcutActionDetailPage: View {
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

private struct ShortcutsActivityLogPage: View {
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

private struct URLAutomationSettingsPage: View {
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

private struct CatalogAPIKeysSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var tmdbKey: String = ""
    @State private var brandfetchKey: String = ""
    @State private var discogsKey: String = ""
    @State private var googleBooksKey: String = ""
    @State private var workerProxyURL: String = ""

    var body: some View {
        Form {
            Section {
                SecureField("TMDB API Key / Read Token (Film)", text: $tmdbKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                SecureField("Brandfetch Client ID or Logo.dev pk_ Key", text: $brandfetchKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                SecureField("Discogs Personal Token", text: $discogsKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                SecureField("Google Books API Key", text: $googleBooksKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                TextField("Optional Cloudflare Worker Proxy (https://…)", text: $workerProxyURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                CurioMobileSectionHeader("Media, Logo & Web Search Keys")
            } footer: {
                Text("Music (Apple iTunes 1000×1000 & Cover Art Archive), Books (Open Library), Apps, Brandfetch, and Web Image Search work automatically with zero setup whenever Online Services are enabled. This product uses the TMDB API when configured, but is not endorsed or certified by TMDB.")
            }
            .textCase(nil)

            Section {
                Button("Save to Keychain") {
                    try? store.cipher.saveAPIKey(tmdbKey, for: .tmdb)
                    try? store.cipher.saveAPIKey(brandfetchKey, for: .brandfetchClientID)
                    try? store.cipher.saveAPIKey(discogsKey, for: .discogs)
                    try? store.cipher.saveAPIKey(googleBooksKey, for: .googleBooks)
                    try? store.cipher.saveAPIKey(workerProxyURL, for: .catalogProxyBaseURL)
                    store.showToast("Saved API keys to Keychain")
                }
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Catalog API Keys")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Catalog & Image API Keys",
                    summary: "Music, Books, Apps, IMDb, Brandfetch, and Web Image Search work out of the box with zero keys. Add optional keys for TMDB textless posters & logos, Brandfetch/Logo.dev dark-mode wordmarks, or an HTTPS Cloudflare Worker proxy.",
                    steps: [
                        ("This-Device-Only Keychain", "Keys are stored exclusively in your local Keychain."),
                        ("Clear Anytime", "Leave a field blank and tap Save to remove a stored token.")
                    ]
                )
            }
        }
        .onAppear {
            tmdbKey = store.cipher.loadAPIKey(for: .tmdb) ?? ""
            brandfetchKey = store.cipher.loadAPIKey(for: .brandfetchClientID) ?? ""
            discogsKey = store.cipher.loadAPIKey(for: .discogs) ?? ""
            googleBooksKey = store.cipher.loadAPIKey(for: .googleBooks) ?? ""
            workerProxyURL = store.cipher.loadAPIKey(for: .catalogProxyBaseURL) ?? ""
        }
    }
}

// MARK: - Subpage 3B: `Privacy & Security` + Dedicated Progressive-Disclosure Subpages

private struct PrivacyAndSecuritySettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return List {
            Section {
                Toggle("Offline Mode", isOn: Binding(
                    get: { policy.isOfflineModeEnabled },
                    set: { val in
                        policy.isOfflineModeEnabled = val
                        store.privacyRefreshRevision &+= 1
                    }
                ))

                NavigationLink("Outbound Network Activity") {
                    OutboundNetworkActivityPage(store: store)
                }
            }

            Section {
                NavigationLink("Vault Decryption Key") {
                    VaultDecryptionKeyPage(store: store)
                }

                NavigationLink("Linked Devices & QR Sync") {
                    LinkedDevicesSyncView(store: store, navigationTitle: "Linked Devices & QR Sync")
                }

                Picker("Auto-Lock", selection: Binding(
                    get: { policy.autoLockTimeoutSeconds },
                    set: { val in
                        policy.autoLockTimeoutSeconds = val
                        store.privacyRefreshRevision &+= 1
                    }
                )) {
                    Text("Immediately").tag(1)
                    Text("After 1 Minute").tag(60)
                    Text("After 5 Minutes").tag(300)
                    Text("After 15 Minutes").tag(900)
                    Text("Never").tag(0)
                }

                Button("Lock Protected Collections") {
                    store.lockAllProtectedCollections()
                    store.showToast("Locked protected collections")
                }
            } header: {
                CurioMobileSectionHeader("Encryption & Sync")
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
                CurioMobileSectionHeader("Protected Collections")
            }
            .textCase(nil)

            Section {
                Toggle("Strip Photo GPS & Metadata", isOn: Binding(
                    get: { policy.stripImageMetadataOnImport },
                    set: { policy.stripImageMetadataOnImport = $0; store.privacyRefreshRevision &+= 1 }
                ))

                Toggle("Blur Protected Views in Background", isOn: Binding(
                    get: { policy.blurWhenInactive },
                    set: { policy.blurWhenInactive = $0; store.privacyRefreshRevision &+= 1 }
                ))

                Toggle("Allow Apple Shortcuts & Siri", isOn: Binding(
                    get: { policy.allowAppleShortcutsAccess },
                    set: { policy.allowAppleShortcutsAccess = $0; store.privacyRefreshRevision &+= 1 }
                ))

                Toggle("Allow curio:// External Links", isOn: Binding(
                    get: { policy.allowExternalURLScheme },
                    set: { policy.allowExternalURLScheme = $0; store.privacyRefreshRevision &+= 1 }
                ))

                Toggle("Exclude from System Backups", isOn: Binding(
                    get: { policy.excludeFromSystemBackups },
                    set: { policy.excludeFromSystemBackups = $0; store.applyBackupExclusionPolicy() }
                ))

                Button("Wipe Deleted Free Space") {
                    try? store.database.compactAndWipeFreeSpace()
                    store.showToast("Compacted database & wiped free pages")
                }

                NavigationLink("Verifiable Privacy Proof") {
                    VerifiablePrivacyProofPage(store: store)
                }

                NavigationLink("Local Diagnostics") {
                    LocalDiagnosticsPage(store: store)
                }
            } header: {
                CurioMobileSectionHeader("Data Hygiene & Access")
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
                        ("Offline Mode", "Blocks all outbound internet requests until you explicitly allow catalog auto-fill."),
                        ("AES-256-GCM Protected Collections", "Encrypts every document value and media attachment on disk, gated by Face ID or your RAM-Only Passphrase."),
                        ("Forensic Hygiene", "SQLite secure_delete overwrites deleted rows, and photo EXIF/GPS metadata is stripped on import.")
                    ]
                )
            }
        }
    }
}

private struct OutboundNetworkActivityPage: View {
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
                CurioMobileSectionHeader("Allowed Online Catalog Providers")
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
                CurioMobileSectionHeader("Session Outbound Log")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Outbound Network Activity")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct VaultDecryptionKeyPage: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var revealedKey: String?
    @State private var newPassphrase: String = ""
    @State private var recoveryInput: String = ""

    var body: some View {
        Form {
            Section {
                if let key = revealedKey {
                    Text(key)
                        .font(.system(.subheadline, design: .monospaced))
                        .textSelection(.enabled)

                    Button("Copy Key (Clears in 30s)") {
                        store.copySensitiveSecret(key)
                    }

                    Button("Hide Key") {
                        revealedKey = nil
                    }
                } else {
                    Button("Reveal Decryption Key…") {
                        Task {
                            let ok = await store.authenticateBiometricsOrPasscode(reason: "Reveal your 28-character Decryption Key")
                            guard ok else { return }
                            revealedKey = try? store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                        }
                    }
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
                        if (try? store.vaultKeyManager.restoreKeychainMode(withRecoveryKey: recoveryInput)) != nil {
                            recoveryInput = ""
                            store.privacyRefreshRevision &+= 1
                            store.showToast("Restored Face ID Keychain mode")
                        } else {
                            store.showToast("Invalid 28-character Decryption Key")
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
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Vault Decryption Key")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Vault Decryption Key",
                    summary: "Store your 28-character Decryption Key in a safe offline place. Because Curio has zero servers, nobody else can recover encrypted collections without your key or passphrase.",
                    steps: [
                        ("Face ID Keychain Mode", "Stores your vault key in ThisDeviceOnly Keychain gated by Face ID or device passcode."),
                        ("RAM-Only Passphrase Mode", "Removes the unwrapped key from Keychain so your vault key exists in RAM only while unlocked.")
                    ]
                )
            }
        }
    }
}

private struct VerifiablePrivacyProofPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return List {
            Section {
                LabeledContent("Cloud Accounts & Telemetry", value: "None")
                LabeledContent("Network Lockdown", value: policy.isOfflineModeEnabled ? "Offline" : "Catalog Allowed")
                LabeledContent(
                    "Vault Key Storage",
                    value: store.vaultKeyManager.isRAMOnlyPassphraseMode ? "RAM-Only Passphrase" : "ThisDeviceOnly Keychain"
                )
                LabeledContent("Document & Media Cipher", value: "AES-256-GCM")
                LabeledContent("SQLite secure_delete", value: store.database.isSecureDeleteEnabled ? "Enabled" : "Standard")
                LabeledContent("Photo Metadata Stripping", value: policy.stripImageMetadataOnImport ? "Enabled" : "Off")
                LabeledContent("iCloud Shortcuts Aliases", value: policy.useBlindShortcutAliases ? "Blind CUR-XXXX Active" : "Plain Names")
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

private struct LocalDiagnosticsPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var report: String = ""

    var body: some View {
        List {
            Section {
                Text(report)
                    .font(.system(size: 11.5, design: .monospaced))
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

private struct StorageUsageSettingsPage: View {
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
                LabeledContent("MediaVault Size", value: ByteCountFormatter.string(fromByteCount: mediaBytes, countStyle: .file))

                Button("Compact Database") {
                    try? store.database.compactAndWipeFreeSpace()
                    store.privacyRefreshRevision &+= 1
                    store.showToast("Compacted database")
                }

                Button("Add Example Collections") {
                    if let count = try? store.installExampleCollections(overwriteExisting: true) {
                        UserDefaults.standard.set(true, forKey: CurioExampleShowcase.seedDefaultsKey)
                        store.showToast("Loaded \(count) example collections")
                    }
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
                    summary: "Your workspace is stored locally in SQLite WAL mode with PRAGMA secure_delete = ON alongside content-addressed MediaVault attachments."
                )
            }
        }
    }
}

// MARK: - Subpage 3D & Modal Sheet: `Curio Pro` (1:1 Mac Verbiage: `documents`)

private struct CurioProSettingsPage: View {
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
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

private struct MobileProPaywallContent: View {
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
                            ? "Every collection in your workspace supports unlimited documents across iPhone, iPad, and Mac."
                            : "Unlimited collections and up to \(CurioProStore.freeDocumentCapPerCollection) documents per collection are always free. Unlock unlimited documents everywhere with one lifetime purchase."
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
                Label("Post-Quantum QR Sync & AES-256 Vaults", systemImage: "lock.shield.fill")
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
                } else {
                    Button {
                        Task { await proStore.purchaseLifetimeUnlock() }
                    } label: {
                        Text(proStore.isPurchasing ? "Purchasing…" : "Unlock Lifetime Pro — \(proStore.formattedLifetimePrice)")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }

                    Button("Restore Purchases") {
                        Task { await proStore.restorePurchases() }
                    }
                }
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

private enum MobileQuickGuideTopic: String, CaseIterable, Identifiable {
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
            return "Aggregate live totals in the Summary card or open Explorer for sortable Tables, cover-art Galleries, Kanban Boards, and Swift Charts."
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
                ("Open Fields", "Open any collection and tap ⋯ → Fields to add, edit, or reorder fields."),
                ("Repeating Group Fields", "Add a Group field to capture either a fixed number of numbered slots or a dynamic '+ Add' list of any item type."),
                ("Conditional Field Visibility", "Enable 'Show Only When Conditions Match' on any field to dynamically show or hide fields based on visual rules or formulas."),
                ("Write Live Formulas", "Add a Formula field and tap field tokens like {Amount} to compute math, conditionals, or cross-link expressions."),
                ("Aggregate with Summary Fields", "Add a Summary field pointing to a Document, Documents, or Inverse Relationship field to calculate Count, Sum, Average, Min, or Max.")
            ]
        case .documentsAndLinks:
            return [
                ("Add & Edit Documents", "Tap + to create a new document, or tap Edit inside any document to update its fields."),
                ("Link Across Collections", "Add a Document (single link) or Documents (multi-link) field targeting another collection."),
                ("Automatic Two-Way Relationships", "Keep 'Add Inverse Relationship' enabled so the target collection automatically lists every back-linked document."),
                ("Auto-Fill & Barcode Scan", "Enable 'Auto fill from online catalog' on a collection to scan ISBN/EAN barcodes or search public catalogs.")
            ]
        case .summaryExplorerCharts:
            return [
                ("Configure Summary", "Tap ⋯ → Summary in a collection to show live document counts, Sums, Averages, Mins, or Maxes."),
                ("Open Explorer", "Tap ⋯ → Explorer to switch between Table, Gallery, Board, and Charts views."),
                ("Visualize with Swift Charts", "Choose Bar, Line, or Donut charts grouped by any category or numeric field.")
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
            return "⋯ → Explorer → Table • Gallery • Board • Charts"
        case .spreadsheetsImportExport:
            return "Matched columns on Paste/Sync: Short ID, Title, and Field Names"
        case .shortcutsAndDeepLinks:
            return "curio://add?collection=Subscriptions&title=Linear&Amount=10"
        }
    }
}

private struct QuickGuideSettingsPage: View {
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

private struct QuickGuideTopicDetailPage: View {
    let topic: MobileQuickGuideTopic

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
                            .foregroundStyle(Color(hex: topic.colorHex))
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
