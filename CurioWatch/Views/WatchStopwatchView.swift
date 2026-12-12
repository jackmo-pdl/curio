import CurioCore
import SwiftUI

public struct WatchStopwatchView: View {
    @Bindable var store: WatchWorkspaceStore
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    @State private var selectedCollectionID: UUID?
    @State private var commitMode: WatchStopwatchCommitMode = .createSessionDocument
    @State private var stampSensorsOnFinish: Bool = false
    @State private var hapticTick: Int = 0

    public init(store: WatchWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        Group {
            if let session = store.activeStopwatch {
                activeSessionView(session)
            } else {
                idleLauncherView
            }
        }
        .navigationTitle("Stopwatch")
        .sensoryFeedback(.impact, trigger: hapticTick)
        .onAppear {
            if selectedCollectionID == nil {
                selectedCollectionID = store.watchVisibleCollections.first(where: { !$0.isLocked })?.id
                    ?? store.collections.first?.id
            }
        }
    }

    private func activeSessionView(_ session: WatchStopwatchSession) -> some View {
        let colName = store.collections.first(where: { $0.id == session.collectionID })?.name ?? "Session"

        let pauseResumeButton = Button {
            hapticTick &+= 1
            store.togglePauseActiveStopwatch()
        } label: {
            Label(
                session.isRunning ? "Pause" : "Resume",
                systemImage: session.isRunning ? "pause.fill" : "play.fill"
            )
            .frame(maxWidth: .infinity)
        }
        .tint(session.isRunning ? .orange : .green)

        return ScrollView {
            VStack(spacing: 8) {
                Text(colName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                    .lineLimit(1)

                Text(session.sessionTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if session.isRunning {
                    Text(
                        timerInterval: session.liveTimerAnchorDate()...Date.distantFuture,
                        countsDown: false
                    )
                    .font(.system(.title2, design: .monospaced).weight(.bold))
                    .foregroundStyle(isLuminanceReduced ? Color.secondary : Color.primary)
                } else {
                    Text(formatElapsedClock(session.elapsedSeconds()))
                        .font(.system(.title2, design: .monospaced).weight(.bold))
                        .foregroundStyle(.secondary)
                }

                if !isLuminanceReduced {
                    #if os(watchOS)
                    pauseResumeButton.handGestureShortcut(.primaryAction)
                    #else
                    pauseResumeButton
                    #endif

                    HStack(spacing: 8) {
                        Button {
                            hapticTick &+= 1
                            store.recordStopwatchLap()
                        } label: {
                            Image(systemName: "flag.fill")
                        }

                        Button {
                            hapticTick &+= 1
                            Task {
                                let sample = stampSensorsOnFinish
                                    ? await WatchHealthAndSensorService.shared.captureLiveContextualSample()
                                    : nil
                                store.finishAndSaveStopwatch(sensorSample: sample)
                            }
                        } label: {
                            Label("Save", systemImage: "checkmark")
                        }
                        .tint(.blue)
                    }

                    Toggle("Stamp HR", isOn: $stampSensorsOnFinish)
                        .font(.caption2)

                    if !session.laps.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(session.laps.enumerated().reversed()), id: \.offset) { idx, lapSec in
                                HStack {
                                    Text("Lap \(idx + 1)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text(formatElapsedClock(lapSec))
                                        .font(.system(.caption2, design: .monospaced))
                                }
                            }
                        }
                        .padding(.top, 4)
                    }

                    Button("Discard", role: .destructive) {
                        store.discardActiveStopwatch()
                    }
                    .font(.caption2)
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 6)
        }
    }

    private var idleLauncherView: some View {
        List {
            Section("Target Collection") {
                Picker("Collection", selection: $selectedCollectionID) {
                    ForEach(store.watchVisibleCollections) { col in
                        Text(col.name).tag(Optional(col.id))
                    }
                }

                Picker("On Save", selection: $commitMode) {
                    ForEach(WatchStopwatchCommitMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            }

            Section {
                let startBtn = Button {
                    guard let colID = selectedCollectionID ?? store.collections.first?.id,
                          let col = store.collections.first(where: { $0.id == colID }) else { return }
                    hapticTick &+= 1
                    let targetDoc = (commitMode == .accumulateOnDocument) ? store.documents(in: col.id).first : nil
                    store.startStopwatch(in: col, targetDocument: targetDoc, mode: commitMode)
                } label: {
                    Label("Start Stopwatch", systemImage: "play.fill")
                }
                .tint(.orange)

                #if os(watchOS)
                startBtn.handGestureShortcut(.primaryAction)
                #else
                startBtn
                #endif
            }
        }
    }

    private func formatElapsedClock(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds.rounded()))
        let hrs = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }
}
