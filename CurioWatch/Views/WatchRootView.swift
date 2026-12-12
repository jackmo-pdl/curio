import CurioCore
import SwiftUI

// MARK: - Pure SwiftUI Hex Color Helper for watchOS

public extension Color {
    init(watchHex rawHex: String) {
        let cleaned = rawHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var intVal: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&intVal)
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((intVal >> 16) & 0xFF) / 255.0
            g = Double((intVal >> 8) & 0xFF) / 255.0
            b = Double(intVal & 0xFF) / 255.0
        default:
            r = 0.0
            g = 0.48
            b = 1.0
        }
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - Progressive-Disclosure Info Link (`ⓘ` / `>` to Next Page)

public struct WatchInfoGuideLink: View {
    public let label: String
    public let title: String
    public let points: [String]

    public init(label: String = "More Info", title: String, points: [String]) {
        self.label = label
        self.title = title
        self.points = points
    }

    public var body: some View {
        NavigationLink {
            WatchInfoGuidePage(title: title, points: points)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
                Text(label)
                    .font(.footnote)
            }
        }
    }
}

public struct WatchInfoGuidePage: View {
    public let title: String
    public let points: [String]

    public var body: some View {
        List {
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                Text(point)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(title)
    }
}

// MARK: - Root HIG NavigationSplitView (`WatchRootView`)

public struct WatchRootView: View {
    @Bindable var store: WatchWorkspaceStore

    public init(store: WatchWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        NavigationSplitView {
            List(selection: $store.selectedDestination) {
                if let stopwatch = store.activeStopwatch {
                    Section {
                        NavigationLink(value: WatchRootDestination.activeStopwatch) {
                            HStack(spacing: 8) {
                                Image(systemName: stopwatch.isRunning ? "stopwatch.fill" : "pause.circle.fill")
                                    .foregroundStyle(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(stopwatch.sessionTitle)
                                        .font(.footnote.weight(.semibold))
                                        .lineLimit(1)
                                    if stopwatch.isRunning {
                                        Text(
                                            timerInterval: stopwatch.liveTimerAnchorDate()...Date.distantFuture,
                                            countsDown: false
                                        )
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(.orange)
                                    } else {
                                        Text(FieldValue.timeInterval(stopwatch.elapsedSeconds()).stringValue)
                                            .font(.system(.caption2, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .listItemTint(.orange.opacity(0.22))
                    }
                }

                Section {
                    NavigationLink(value: WatchRootDestination.workflows) {
                        Label {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Workflows")
                                    .font(.footnote.weight(.semibold))
                                Text("\(store.workflows.count) buttons")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "bolt.circle.fill")
                                .foregroundStyle(.cyan)
                        }
                    }
                }

                Section("Collections") {
                    ForEach(store.watchVisibleCollections) { col in
                        let unlocked = store.isCollectionUnlocked(col)
                        NavigationLink(value: WatchRootDestination.collection(col.id)) {
                            HStack(spacing: 8) {
                                Image(systemName: col.isLocked && !unlocked ? "lock.fill" : col.iconName)
                                    .foregroundStyle(Color(watchHex: col.accentHex))
                                    .frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    if col.isLocked {
                                        Text(unlocked ? col.name : col.shortcutsDisplayTitle(useBlindAlias: CurioPrivacyPolicy.shared.useBlindShortcutAliases))
                                            .font(.footnote.weight(.medium))
                                            .lineLimit(1)
                                            .privacySensitive()
                                    } else {
                                        Text(col.name)
                                            .font(.footnote.weight(.medium))
                                            .lineLimit(1)
                                    }
                                    Text(unlocked ? col.formattedItemCount(store.documents(in: col.id).count) : "Locked Vault")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Section("System") {
                    NavigationLink(value: WatchRootDestination.healthSync) {
                        Label("Health & Sensors", systemImage: "heart.text.square.fill")
                            .symbolRenderingMode(.multicolor)
                    }

                    NavigationLink(value: WatchRootDestination.syncAndVault) {
                        Label {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Sync & Vault")
                                Text(store.syncStatusSummary)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        } icon: {
                            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                                .foregroundStyle(.blue)
                        }
                    }
                }
            }
            .navigationTitle("Curio")
        } detail: {
            switch store.selectedDestination ?? .workflows {
            case .workflows:
                WatchWorkflowGridView(store: store)
            case .activeStopwatch:
                WatchStopwatchView(store: store)
            case .collection(let colID):
                if let col = store.collections.first(where: { $0.id == colID }) {
                    WatchCollectionDetailView(store: store, collection: col)
                } else {
                    ContentUnavailableView("Collection Unavailable", systemImage: "folder")
                }
            case .healthSync:
                WatchHealthMappingView(store: store)
            case .syncAndVault:
                WatchPairingAndSyncView(store: store)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toastMessage {
                Text(toast)
                    .font(.caption2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.25), value: store.toastMessage)
    }
}
