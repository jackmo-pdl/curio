import CurioCore
import SwiftUI

public struct WatchCollectionDetailView: View {
    @Bindable var store: WatchWorkspaceStore
    public let collection: CollectionSchema

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @State private var selectedPage: Int = 0
    @State private var showQuickCaptureSheet: Bool = false
    @State private var toggleHapticTick: Int = 0

    public init(store: WatchWorkspaceStore, collection: CollectionSchema) {
        self.store = store
        self.collection = collection
    }

    public var body: some View {
        let unlocked = store.isCollectionUnlocked(collection) && !isLuminanceReduced

        Group {
            if collection.isLocked && !unlocked {
                lockedVaultView
            } else {
                #if os(watchOS)
                TabView(selection: $selectedPage) {
                    summaryAndQuickActionsPage
                        .tag(0)
                    documentsListPage
                        .tag(1)
                }
                .tabViewStyle(.verticalPage)
                #else
                TabView(selection: $selectedPage) {
                    summaryAndQuickActionsPage
                        .tag(0)
                    documentsListPage
                        .tag(1)
                }
                #endif
            }
        }
        .navigationTitle(collection.isLocked && !unlocked ? "Locked Vault" : collection.name)
        .sensoryFeedback(.selection, trigger: toggleHapticTick)
        .sheet(isPresented: $showQuickCaptureSheet) {
            WatchQuickCaptureSheet(store: store, collection: collection)
        }
    }

    private var lockedVaultView: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .font(.title2)
                        .foregroundStyle(Color(watchHex: collection.accentHex))
                    Text(collection.shortcutsDisplayTitle(useBlindAlias: CurioPrivacyPolicy.shared.useBlindShortcutAliases))
                        .font(.headline)
                        .privacySensitive()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)

                Button {
                    Task {
                        _ = await store.unlockCollection(collection)
                    }
                } label: {
                    Label("Unlock Vault", systemImage: "key.fill")
                }
                .tint(Color(watchHex: collection.accentHex))
            }

            Section {
                WatchInfoGuideLink(
                    label: "Vault Security",
                    title: "Vault Security",
                    points: [
                        "Protected collections encrypt field values on disk.",
                        "Unlocking requires your Watch passcode and re-locks automatically when inactive or dimmed."
                    ]
                )
            }
        }
    }

    private var summaryAndQuickActionsPage: some View {
        let colFields = store.fields(for: collection.id)
        let colDocs = store.documents(in: collection.id)
        let accent = Color(watchHex: collection.accentHex)
        let card = WatchComplicationSnapshot.build(
            collections: [collection],
            fieldsByCollection: [collection.id: colFields],
            documentsByCollection: [collection.id: colDocs],
            formulaContext: store.makeFormulaContext(),
            unlockedCollectionIDs: store.unlockedCollectionIDs
        ).cards.first

        return ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    if let progress = card?.gaugeProgress {
                        Gauge(value: progress) {
                            Image(systemName: collection.iconName)
                                .font(.caption2)
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(accent)
                    } else {
                        Image(systemName: collection.iconName)
                            .font(.title2)
                            .foregroundStyle(accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(card?.primaryRollupValue ?? "\(colDocs.count)")
                            .font(.title3.weight(.bold))
                            .privacySensitive(collection.isLocked)
                        Text(card?.primaryRollupLabel ?? collection.resolvedItemPluralCapitalized)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(10)
                .background(accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                let quickLogButton = Button {
                    showQuickCaptureSheet = true
                } label: {
                    Label("Quick Log \(collection.resolvedItemSingularCapitalized)", systemImage: "plus.circle.fill")
                }
                .tint(accent)

                #if os(watchOS)
                quickLogButton.handGestureShortcut(.primaryAction)
                #else
                quickLogButton
                #endif

                Button {
                    store.startStopwatch(in: collection)
                } label: {
                    Label("Start Stopwatch", systemImage: "stopwatch.fill")
                }

                Button {
                    selectedPage = 1
                } label: {
                    HStack {
                        Text(collection.formattedItemCount(colDocs.count))
                            .font(.footnote)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var documentsListPage: some View {
        let colFields = store.fields(for: collection.id)
        let colDocs = store.documents(in: collection.id)
        let primaryCheckbox = colFields.first { $0.kind == .checkbox }
        let subtitleField = colFields.first { !$0.isPrimaryTitle && $0.kind != .secret && $0.kind != .image }

        return List {
            if colDocs.isEmpty {
                Button {
                    showQuickCaptureSheet = true
                } label: {
                    Label("Add First \(collection.resolvedItemSingularCapitalized)", systemImage: "plus")
                }
            } else {
                ForEach(colDocs) { doc in
                    NavigationLink {
                        WatchDocumentDetailView(store: store, collection: collection, documentID: doc.id)
                    } label: {
                        HStack(spacing: 8) {
                            if let checkField = primaryCheckbox {
                                let isChecked: Bool = {
                                    if case .boolean(true) = doc.values[checkField.id] { return true }
                                    return false
                                }()
                                Button {
                                    toggleHapticTick &+= 1
                                    store.updateDocumentField(
                                        docID: doc.id,
                                        field: checkField,
                                        newValue: .boolean(!isChecked)
                                    )
                                } label: {
                                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isChecked ? Color.green : Color.secondary)
                                }
                                .buttonStyle(.plain)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(doc.primaryTitle(fields: colFields))
                                    .font(.footnote.weight(.medium))
                                    .lineLimit(1)
                                    .privacySensitive(collection.isLocked)
                                if let subF = subtitleField {
                                    let subText = store.shortcutsDisplayString(for: subF, on: doc)
                                    if !subText.isEmpty {
                                        Text("\(subF.name): \(subText)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .privacySensitive(collection.isLocked)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct WatchQuickCaptureSheet: View {
    @Bindable var store: WatchWorkspaceStore
    let collection: CollectionSchema
    @Environment(\.dismiss) private var dismiss

    @State private var itemTitle: String = ""
    @State private var stampSensors: Bool = false
    @State private var isSaving: Bool = false

    var body: some View {
        List {
            TextField("Dictate or type \(collection.resolvedItemSingular)…", text: $itemTitle)

            Toggle("Stamp HR & Elevation", isOn: $stampSensors)
                .font(.caption)

            Button(isSaving ? "Saving…" : "Save") {
                let clean = itemTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                let resolved = clean.isEmpty ? "\(collection.resolvedItemSingularCapitalized) \(Date().formatted(date: .omitted, time: .shortened))" : clean
                isSaving = true
                Task {
                    let sample = stampSensors
                        ? await WatchHealthAndSensorService.shared.captureLiveContextualSample()
                        : nil
                    _ = store.quickCreateDocument(in: collection, title: resolved, sensorSample: sample)
                    isSaving = false
                    dismiss()
                }
            }
            .disabled(isSaving)
            .tint(Color(watchHex: collection.accentHex))
        }
        .navigationTitle("Quick Log")
    }
}
