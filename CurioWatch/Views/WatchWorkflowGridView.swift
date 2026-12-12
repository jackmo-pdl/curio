import CurioCore
import SwiftUI

public struct WatchWorkflowGridView: View {
    @Bindable var store: WatchWorkspaceStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var triggerCount: Int = 0
    @State private var showNewPresetSheet: Bool = false

    public init(store: WatchWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let sorted = store.workflows.sorted { $0.sortOrder < $1.sortOrder }
        let useSingleCol = dynamicTypeSize.isAccessibilitySize
        let columns = useSingleCol
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

        ScrollView {
            VStack(spacing: 10) {
                if let stopwatch = store.activeStopwatch {
                    Button {
                        store.selectedDestination = .activeStopwatch
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "stopwatch.fill")
                                .foregroundStyle(.orange)
                            if stopwatch.isRunning {
                                Text(
                                    timerInterval: stopwatch.liveTimerAnchorDate()...Date.distantFuture,
                                    countsDown: false
                                )
                                .font(.system(.caption, design: .monospaced).weight(.bold))
                            } else {
                                Text(FieldValue.timeInterval(stopwatch.elapsedSeconds()).stringValue)
                                    .font(.system(.caption, design: .monospaced).weight(.bold))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.orange.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(Array(sorted.enumerated()), id: \.element.id) { index, preset in
                        let accent = Color(watchHex: preset.accentHex)
                        let tileButton = Button {
                            runPreset(preset)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Image(systemName: preset.iconName)
                                    .font(.title3)
                                    .foregroundStyle(accent)
                                Spacer(minLength: 2)
                                Text(preset.title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(10)
                            .frame(minHeight: 68)
                            .background(accent.opacity(0.2), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        #if os(watchOS)
                        if index == 0 {
                            tileButton.handGestureShortcut(.primaryAction)
                        } else {
                            tileButton
                        }
                        #else
                        tileButton
                        #endif
                    }
                }

                Button {
                    showNewPresetSheet = true
                } label: {
                    Label("Add Wrist Button", systemImage: "plus.circle")
                        .font(.caption)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Workflows")
        .sensoryFeedback(.impact, trigger: triggerCount)
        .sheet(isPresented: $showNewPresetSheet) {
            WatchNewWorkflowSheet(store: store)
        }
    }

    private func runPreset(_ preset: WatchWorkflowPreset) {
        triggerCount &+= 1
        if preset.stampSensorsOnExecute {
            Task {
                let sample = await WatchHealthAndSensorService.shared.captureLiveContextualSample()
                store.triggerWorkflow(preset, sensorSample: sample)
            }
        } else {
            store.triggerWorkflow(preset)
        }
    }
}

private struct WatchNewWorkflowSheet: View {
    @Bindable var store: WatchWorkspaceStore
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var actionKind: WatchWorkflowActionKind = .createDocument
    @State private var collectionID: UUID?

    var body: some View {
        List {
            TextField("Button Label", text: $title)

            Picker("Action", selection: $actionKind) {
                ForEach(WatchWorkflowActionKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }

            Picker("Collection", selection: $collectionID) {
                ForEach(store.collections) { col in
                    Text(col.name).tag(Optional(col.id))
                }
            }

            Button("Save Button") {
                guard let targetColID = collectionID ?? store.collections.first?.id else { return }
                let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                let created = WatchWorkflowPreset(
                    title: clean.isEmpty ? actionKind.displayName : clean,
                    actionKind: actionKind,
                    collectionID: targetColID,
                    sortOrder: store.workflows.count
                )
                store.workflows.append(created)
                store.persistCompanionState()
                store.refreshComplicationSnapshot()
                dismiss()
            }
            .tint(.blue)
        }
        .navigationTitle("New Button")
        .onAppear {
            if collectionID == nil {
                collectionID = store.collections.first?.id
            }
        }
    }
}
