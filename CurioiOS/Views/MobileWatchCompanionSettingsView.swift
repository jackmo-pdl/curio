import CurioCore
import SwiftUI

public struct MobileWatchCompanionSettingsView: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var bridge = IOSWatchSessionBridge.shared
    @State private var showAddWorkflowSheet: Bool = false

    public init(store: MobileWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let watchPeers = store.syncKeyring.trustedPeers.filter { $0.platform.lowercased().contains("watch") }

        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "applewatch.radiowaves.left.and.right")
                        .font(.title3)
                        .foregroundStyle(watchPeers.isEmpty ? Color.secondary : Color.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(watchPeers.first?.deviceName ?? (bridge.isPairedWatchDetected ? "Paired Apple Watch Ready" : "Apple Watch Companion"))
                            .font(.subheadline.weight(.semibold))
                        Text(watchPeers.isEmpty
                             ? "On Apple Watch, open Curio → Sync & Vault → Link with Paired iPhone."
                             : "End-to-end encrypted via post-quantum sync keyring")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let sas = bridge.latestPairingSafetyCode {
                    HStack {
                        Text("Recent 6-Digit Safety Code")
                            .font(.subheadline)
                        Spacer()
                        Text(sas)
                            .font(.system(.subheadline, design: .monospaced).weight(.bold))
                            .foregroundStyle(.tint)
                    }
                }

                if !watchPeers.isEmpty {
                    Button {
                        bridge.saveCompanionConfig()
                        store.showToast("Queued encrypted Watch sync")
                    } label: {
                        Label("Push Workflows & Deltas to Watch", systemImage: "arrow.up.right.circle.fill")
                    }
                }
            } header: {
                Text("Watch Connection")
            }

            Section {
                if bridge.watchWorkflows.isEmpty {
                    Text("No custom wrist buttons yet. Add 1-tap workflows to log items, adjust counters, toggle habits, or start timers from your Apple Watch.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(bridge.watchWorkflows) { preset in
                        HStack(spacing: 12) {
                            Image(systemName: preset.iconName)
                                .foregroundStyle(.tint)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.title)
                                    .font(.subheadline.weight(.medium))
                                Text(preset.actionKind.displayName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                    .onDelete { offsets in
                        bridge.watchWorkflows.remove(atOffsets: offsets)
                        bridge.saveCompanionConfig()
                    }
                }

                Button {
                    showAddWorkflowSheet = true
                } label: {
                    Label("Add Wrist Workflow Button", systemImage: "plus.circle.fill")
                }
            } header: {
                Text("1-Tap Wrist Workflows")
            }

            Section {
                ForEach(store.collections.filter { !$0.localOnly }) { col in
                    let isPinned = bridge.watchPinnedCollectionIDs.contains(col.id)
                    Button {
                        if isPinned {
                            bridge.watchPinnedCollectionIDs.remove(col.id)
                        } else {
                            bridge.watchPinnedCollectionIDs.insert(col.id)
                        }
                        bridge.saveCompanionConfig()
                    } label: {
                        HStack {
                            Image(systemName: col.iconName)
                                .foregroundStyle(.secondary)
                                .frame(width: 22)
                            Text(col.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            if col.isLocked {
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Image(systemName: isPinned ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isPinned ? Color.accentColor : Color.secondary)
                        }
                    }
                }
            } header: {
                Text("Pinned Collections on Watch")
            } footer: {
                Text("Pinned collections appear at the top of Curio on Apple Watch and power Watch Face Complications.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Apple Watch")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAddWorkflowSheet) {
            AddWatchWorkflowPresetSheet(store: store) { created in
                var next = created
                next.sortOrder = bridge.watchWorkflows.count
                bridge.watchWorkflows.append(next)
                bridge.saveCompanionConfig()
            }
        }
    }
}

private struct AddWatchWorkflowPresetSheet: View {
    let store: MobileWorkspaceStore
    let onSave: (WatchWorkflowPreset) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var actionKind: WatchWorkflowActionKind = .createDocument
    @State private var selectedCollectionID: UUID?
    @State private var targetFieldName: String = ""
    @State private var numericDelta: Double = 1
    @State private var stampSensors: Bool = false

    var body: some View {
        let availableCols = store.collections.filter { !$0.localOnly }
        NavigationStack {
            Form {
                Section("Button Appearance") {
                    TextField("Button Title (e.g. +1 Espresso)", text: $title)
                    Picker("Action", selection: $actionKind) {
                        ForEach(WatchWorkflowActionKind.allCases) { kind in
                            Text(kind.displayName).tag(kind)
                        }
                    }
                }

                Section("Target Collection") {
                    Picker("Collection", selection: $selectedCollectionID) {
                        ForEach(availableCols) { col in
                            Text(col.name).tag(Optional(col.id))
                        }
                    }
                }

                if actionKind == .incrementNumericField || actionKind == .toggleCheckboxField {
                    Section("Target Field") {
                        TextField("Field Name (optional)", text: $targetFieldName)
                        if actionKind == .incrementNumericField {
                            Stepper("Step: \(Int(numericDelta))", value: $numericDelta, in: -100...100, step: 1)
                        }
                    }
                }

                if actionKind == .createDocument || actionKind == .incrementNumericField {
                    Section("Apple Watch Sensors") {
                        Toggle("Stamp Live Heart Rate & Elevation", isOn: $stampSensors)
                    }
                }
            }
            .navigationTitle("New Wrist Workflow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard let colID = selectedCollectionID ?? availableCols.first?.id else { return }
                        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        let preset = WatchWorkflowPreset(
                            title: cleanTitle.isEmpty ? actionKind.displayName : cleanTitle,
                            actionKind: actionKind,
                            collectionID: colID,
                            targetFieldName: targetFieldName.isEmpty ? nil : targetFieldName,
                            numericDelta: numericDelta,
                            stampSensorsOnExecute: stampSensors
                        )
                        onSave(preset)
                        dismiss()
                    }
                }
            }
            .onAppear {
                if selectedCollectionID == nil {
                    selectedCollectionID = availableCols.first?.id
                }
            }
        }
    }
}
