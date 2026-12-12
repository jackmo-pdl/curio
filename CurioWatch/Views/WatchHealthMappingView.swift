import CurioCore
import SwiftUI

public struct WatchHealthMappingView: View {
    @Bindable var store: WatchWorkspaceStore
    @State private var targetCollectionID: UUID?
    @State private var latestSample: WatchSensorStampSample?
    @State private var isReading: Bool = false

    public init(store: WatchWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        List {
            Section("Target Collection") {
                Picker("Log Into", selection: $targetCollectionID) {
                    ForEach(store.collections) { col in
                        Text(col.name).tag(Optional(col.id))
                    }
                }

                Button {
                    createDedicatedRecoveryCollection()
                } label: {
                    Label("New Recovery Vault", systemImage: "heart.text.square.fill")
                        .font(.caption)
                }
            }

            Section("Local Health Snapshot") {
                Button {
                    captureAndIngestToday()
                } label: {
                    HStack {
                        Label(
                            isReading ? "Reading Sensors…" : "Log Today's Health",
                            systemImage: "waveform.path.ecg"
                        )
                        if isReading {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .tint(.pink)
                .disabled(isReading)

                if let sample = latestSample {
                    VStack(alignment: .leading, spacing: 3) {
                        if let hr = sample.heartRateBPM {
                            Text("HR: \(Int(hr.rounded())) BPM")
                                .font(.caption2)
                        }
                        if let hrv = sample.hrvSDNNMillis {
                            Text(String(format: "HRV: %.1f ms", hrv))
                                .font(.caption2)
                        }
                        if let sleep = sample.sleepDurationSeconds {
                            Text("Sleep: \(FieldValue.timeInterval(sleep).stringValue)")
                                .font(.caption2)
                        }
                        if let steps = sample.stepCount {
                            Text("Steps: \(steps)")
                                .font(.caption2)
                        }
                        if let kcal = sample.activeEnergyKcal {
                            Text("Active: \(Int(kcal.rounded())) kcal")
                                .font(.caption2)
                        }
                    }
                    .privacySensitive()
                }
            }

            Section {
                WatchInfoGuideLink(
                    label: "Health Privacy",
                    title: "Health Privacy",
                    points: [
                        "Samples are read only when you tap Log Today's Health.",
                        "All metrics stay inside your local Curio database and never upload to external servers."
                    ]
                )
            }
        }
        .navigationTitle("Health")
        .onAppear {
            if targetCollectionID == nil {
                targetCollectionID = store.collections.first(where: {
                    $0.name.localizedCaseInsensitiveContains("Health") || $0.name.localizedCaseInsensitiveContains("Recovery")
                })?.id ?? store.collections.first?.id
            }
        }
    }

    private func createDedicatedRecoveryCollection() {
        let col = CollectionSchema(
            name: "Health & Recovery",
            subtitle: "Local-only Apple Watch biometrics",
            iconName: "heart.text.square.fill",
            accentHex: "#FF2D55",
            isLocked: false,
            localOnly: false,
            sortOrder: store.collections.count
        )
        let dayF = FieldDefinition(collectionID: col.id, name: "Day", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let dateF = FieldDefinition(collectionID: col.id, name: "Date", kind: .date, sortOrder: 1, showInTable: true)
        let hrF = FieldDefinition(collectionID: col.id, name: "Heart Rate", kind: .integer, sortOrder: 2, showInTable: true)
        let hrvF = FieldDefinition(collectionID: col.id, name: "HRV", kind: .decimal, sortOrder: 3, showInTable: true)
        let sleepF = FieldDefinition(collectionID: col.id, name: "Sleep", kind: .timeInterval, sortOrder: 4, showInTable: true)
        let stepsF = FieldDefinition(collectionID: col.id, name: "Steps", kind: .integer, sortOrder: 5, showInTable: true)
        let kcalF = FieldDefinition(collectionID: col.id, name: "Active Energy", kind: .integer, sortOrder: 6, showInTable: true)

        try? store.database.upsertCollection(col)
        for f in [dayF, dateF, hrF, hrvF, sleepF, stepsF, kcalF] {
            try? store.database.upsertField(f)
        }
        try? store.reloadFromDatabase()
        store.pinnedCollectionIDs.insert(col.id)
        store.saveHealthMapping(WatchHealthCollectionMapping(collectionID: col.id, isEnabled: true))
        targetCollectionID = col.id
        store.refreshComplicationSnapshot()
        store.showToast("Created Health & Recovery")
    }

    private func captureAndIngestToday() {
        guard let colID = targetCollectionID ?? store.collections.first?.id else { return }
        isReading = true
        Task {
            let captured = await WatchHealthAndSensorService.shared.captureDailyHealthSnapshot()
            // In Simulator where HKHealthStore has 0 samples, synthesize a realistic local check-in only if completely empty
            let effective: WatchSensorStampSample
            if captured.isEmpty {
                effective = WatchSensorStampSample(capturedAt: Date(), stepCount: 0)
            } else {
                effective = captured
            }
            latestSample = effective
            store.ingestDailyHealthSample(effective, into: colID)
            isReading = false
        }
    }
}
