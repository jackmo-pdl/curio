import CurioCore
import SwiftUI

public struct WatchPairingAndSyncView: View {
    @Bindable var store: WatchWorkspaceStore
    @State private var manualTokenInput: String = ""
    @State private var recoveryKeyInput: String = ""

    public init(store: WatchWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let _ = store.syncRevision
        let peers = store.syncKeyring.trustedPeers

        List {
            // 1. Pending 6-Digit SAS Confirmation Card
            if let offer = store.pendingPairingOffer, let sas = store.pendingSafetyCode {
                Section("Verify Safety Code") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(offer.hostDevice.deviceName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(sas)
                            .font(.system(.title3, design: .monospaced).weight(.bold))
                            .foregroundStyle(.tint)
                    }
                    .padding(.vertical, 2)

                    Button {
                        WatchSessionClient.shared.confirmPairingOfferAndJoin()
                    } label: {
                        Label("Confirm & Link Watch", systemImage: "checkmark.shield.fill")
                    }
                    .tint(.green)

                    Button("Cancel", role: .cancel) {
                        store.pendingPairingOffer = nil
                        store.pendingSafetyCode = nil
                    }
                }
            }

            // 2. Primary Pairing & Sync Actions
            Section("Sync & Link") {
                Button {
                    Task { await store.syncNow() }
                } label: {
                    HStack {
                        Label(store.isSyncing ? "Syncing…" : "Sync Now", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if store.isSyncing {
                            ProgressView()
                        }
                    }
                }
                .disabled(store.isSyncing || peers.isEmpty)

                Button {
                    WatchSessionClient.shared.requestPairingOfferFromPairedPhone()
                } label: {
                    Label("Link with Paired iPhone", systemImage: "iphone.radiowaves.left.and.right")
                }

                NavigationLink {
                    standaloneTokenPairingView
                } label: {
                    Label("Link via Code or Key", systemImage: "key.horizontal.fill")
                }
            }

            // 3. Linked Trusted Devices & 60-Digit / 6-Digit Safety Numbers
            Section("Linked Devices") {
                if peers.isEmpty {
                    WatchInfoGuideLink(
                        label: "How to Link",
                        title: "Link Watch",
                        points: [
                            "Open Curio on your paired iPhone and tap Sync, then tap Link with Paired iPhone here.",
                            "Away from iPhone, use Link via Code or Key with Encrypted iCloud Relay."
                        ]
                    )
                } else {
                    ForEach(peers) { peer in
                        NavigationLink {
                            WatchPeerSafetyView(store: store, peer: peer)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(peer.deviceName)
                                    .font(.footnote.weight(.semibold))
                                    .lineLimit(1)
                                Text(ShortSafetyCodeGenerator.sixDigitCode(
                                    between: store.syncKeyring.localDeviceDescriptor,
                                    and: peer
                                ))
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            // 4. Privacy & Standalone CloudKit Relay Controls
            Section("Privacy & Transport") {
                Toggle(
                    "Offline Air-Gap",
                    isOn: Binding(
                        get: { CurioPrivacyPolicy.shared.isOfflineModeEnabled },
                        set: { newVal in
                            CurioPrivacyPolicy.shared.isOfflineModeEnabled = newVal
                            store.syncRevision &+= 1
                        }
                    )
                )

                Toggle(
                    "Encrypted iCloud Relay",
                    isOn: Binding(
                        get: { CurioSyncSettings.shared.isEncryptediCloudRelayEnabled },
                        set: { newVal in
                            CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = newVal
                            if newVal {
                                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                            }
                            store.syncRevision &+= 1
                        }
                    )
                )

                Button(role: .destructive) {
                    store.lockAllProtectedCollections()
                    store.refreshComplicationSnapshot()
                    store.showToast("Vaults locked")
                } label: {
                    Label("Lock Protected Vaults", systemImage: "lock.fill")
                }
            }
        }
        .navigationTitle("Sync & Vault")
    }

    private var standaloneTokenPairingView: some View {
        List {
            Section("Standalone Cloud Pairing") {
                TextField("curio-pair://v1?…", text: $manualTokenInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button("Link via Cloud Relay") {
                    let trimmed = manualTokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    Task {
                        do {
                            let desc = try QRPairingSessionDescriptor.parse(qrURI: trimmed)
                            CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                            CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = true
                            try await store.iCloudRelay.depositPairingRequest(
                                descriptor: desc,
                                using: store.syncCoordinator
                            )
                            var granted = false
                            for _ in 0..<12 {
                                if try await store.iCloudRelay.pollPairingGrant(
                                    descriptor: desc,
                                    using: store.syncCoordinator
                                ) {
                                    granted = true
                                    break
                                }
                                try await Task.sleep(for: .seconds(1.2))
                            }
                            if granted {
                                _ = try? await store.iCloudRelay.synchronize(using: store.syncCoordinator)
                                try? store.reloadFromDatabase()
                                store.updateSyncSummaryLabel()
                                store.refreshComplicationSnapshot()
                                manualTokenInput = ""
                                store.showToast("Linked via Encrypted Relay")
                            } else {
                                store.showToast("Keep pairing code open on Mac/iPhone")
                            }
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    }
                }
                .disabled(manualTokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Section("28-Char Vault Key") {
                TextField("XXXX-XXXX-…", text: $recoveryKeyInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()

                Button("Import Decryption Key") {
                    let trimmed = recoveryKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    do {
                        _ = try store.vaultKeyManager.importRecoveryKey(trimmed)
                        try? store.reloadFromDatabase()
                        recoveryKeyInput = ""
                        store.showToast("Vault key imported")
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                }
                .disabled(recoveryKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .navigationTitle("Code / Key")
    }
}

private struct WatchPeerSafetyView: View {
    @Bindable var store: WatchWorkspaceStore
    let peer: TrustedPeerDevice
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section("6-Digit Wrist Code") {
                Text(ShortSafetyCodeGenerator.sixDigitCode(
                    between: store.syncKeyring.localDeviceDescriptor,
                    and: peer
                ))
                .font(.system(.title3, design: .monospaced).weight(.bold))
            }

            Section("60-Digit Safety Number") {
                Text(store.syncKeyring.safetyNumber(with: peer))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .privacySensitive()
            }

            Section {
                Button("Unlink Device", role: .destructive) {
                    _ = try? store.syncKeyring.unlinkPeerDevice(peer.deviceID)
                    store.updateSyncSummaryLabel()
                    store.syncRevision &+= 1
                    dismiss()
                }
            }
        }
        .navigationTitle(peer.deviceName)
    }
}
