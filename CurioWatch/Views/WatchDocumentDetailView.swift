import CurioCore
import SwiftUI

public struct WatchDocumentDetailView: View {
    @Bindable var store: WatchWorkspaceStore
    public let collection: CollectionSchema
    public let documentID: UUID

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @State private var editingField: FieldDefinition?
    @State private var revealedSecretsByFieldID: [UUID: String] = [:]

    public init(store: WatchWorkspaceStore, collection: CollectionSchema, documentID: UUID) {
        self.store = store
        self.collection = collection
        self.documentID = documentID
    }

    public var body: some View {
        let colFields = store.fields(for: collection.id)
        let doc = store.documentsByID[documentID]

        Group {
            if let doc {
                List {
                    Section {
                        Button {
                            store.startStopwatch(
                                in: collection,
                                targetDocument: doc,
                                sessionTitle: doc.primaryTitle(fields: colFields),
                                mode: .accumulateOnDocument
                            )
                        } label: {
                            Label("Time This \(collection.resolvedItemSingularCapitalized)", systemImage: "stopwatch.fill")
                        }
                        .tint(.orange)
                    }

                    Section("Fields") {
                        ForEach(colFields.filter { $0.kind != .image }) { field in
                            fieldRow(field: field, doc: doc)
                        }
                    }

                    if collection.isLocked || colFields.contains(where: { $0.kind == .secret }) {
                        Section {
                            WatchInfoGuideLink(
                                label: "Security Details",
                                title: "Security",
                                points: [
                                    "Secret fields stay masked until unlocked with your Watch passcode.",
                                    "Revealed values automatically hide when Always-On Display dims or you leave this screen."
                                ]
                            )
                        }
                    }
                }
                .navigationTitle(doc.primaryTitle(fields: colFields))
                .sheet(item: $editingField) { field in
                    WatchFieldTrackerSheet(
                        store: store,
                        collection: collection,
                        document: doc,
                        field: field
                    )
                }
                .onChange(of: isLuminanceReduced) { _, reduced in
                    if reduced {
                        // Immediately wipe revealed plaintext secrets when Always-On Display dims!
                        revealedSecretsByFieldID.removeAll()
                    }
                }
                .onDisappear {
                    revealedSecretsByFieldID.removeAll()
                }
            } else {
                ContentUnavailableView("Item Not Found", systemImage: "doc")
            }
        }
    }

    @ViewBuilder
    private func fieldRow(field: FieldDefinition, doc: DocumentRecord) -> some View {
        if field.kind == .secret {
            VStack(alignment: .leading, spacing: 4) {
                Text(field.name)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                if let clear = revealedSecretsByFieldID[field.id], !isLuminanceReduced {
                    Text(clear)
                        .font(.system(.footnote, design: .monospaced).weight(.semibold))
                        .privacySensitive()

                    Button("Hide") {
                        revealedSecretsByFieldID.removeValue(forKey: field.id)
                    }
                    .font(.caption2)
                } else if case .secret(let envelope) = doc.values[field.id] {
                    HStack {
                        Text("••••••••")
                            .font(.footnote)
                            .privacySensitive()
                        Spacer()
                        Button {
                            Task {
                                if let decrypted = await store.revealSecretValue(
                                    envelope,
                                    in: collection,
                                    fieldID: field.id
                                ) {
                                    revealedSecretsByFieldID[field.id] = decrypted
                                }
                            }
                        } label: {
                            Image(systemName: "key.fill")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Text("Empty")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        } else if field.kind == .checkbox {
            let isChecked: Bool = {
                if case .boolean(true) = doc.values[field.id] { return true }
                return false
            }()
            Button {
                store.updateDocumentField(docID: doc.id, field: field, newValue: .boolean(!isChecked))
            } label: {
                HStack {
                    Text(field.name)
                        .font(.footnote)
                    Spacer()
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isChecked ? Color.green : Color.secondary)
                }
            }
        } else if field.kind == .codeBlock {
            let rawCode = doc.values[field.id]?.stringValue ?? ""
            let parsed = CodeBlockParsedContent.parse(raw: rawCode, configuredLanguage: field.configuration.codeLanguage)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(field.name)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(parsed.resolvedLanguage.badgeLabel.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(watchHex: parsed.resolvedLanguage.accentHex))
                }
                Text(parsed.code.isEmpty ? "—" : parsed.code)
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(parsed.code.isEmpty ? .tertiary : .primary)
                    .lineLimit(6)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .privacySensitive(collection.isLocked)
            }
        } else {
            let displayVal = store.shortcutsDisplayString(for: field, on: doc)
            let isEditableOnWrist = [.integer, .decimal, .currency, .rating, .select, .text, .multilineText, .codeBlock, .timeInterval].contains(field.kind)

            Button {
                if isEditableOnWrist {
                    editingField = field
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(field.name)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if isEditableOnWrist {
                            Spacer()
                            Image(systemName: "pencil")
                                .font(.system(size: 9))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    Text(displayVal.isEmpty ? "—" : displayVal)
                        .font(.footnote.weight(.medium))
                        .privacySensitive(collection.isLocked)
                }
            }
            .disabled(!isEditableOnWrist)
        }
    }
}

// MARK: - Digital Crown Numeric, Rating, Select & Text Tracker Sheet (`WatchFieldTrackerSheet`)

public struct WatchFieldTrackerSheet: View {
    @Bindable var store: WatchWorkspaceStore
    public let collection: CollectionSchema
    public let document: DocumentRecord
    public let field: FieldDefinition

    @Environment(\.dismiss) private var dismiss
    @State private var crownValue: Double = 0
    @State private var textInput: String = ""
    @State private var crownDetentTick: Int = 0

    public var body: some View {
        VStack(spacing: 8) {
            switch field.kind {
            case .integer, .decimal, .currency, .rating:
                crownNumericEditor
            case .select:
                selectOptionsEditor
            case .timeInterval:
                durationEditor
            default:
                textDictationEditor
            }
        }
        .navigationTitle(field.name)
        .onAppear {
            let existing = document.values[field.id] ?? .empty
            crownValue = existing.numericValue ?? 0
            textInput = existing.stringValue
        }
    }

    private var crownNumericEditor: some View {
        let step: Double = (field.kind == .decimal || field.kind == .currency) ? 0.5 : 1.0
        let minBound: Double = field.kind == .rating ? 0 : -1_000_000
        let maxBound: Double = field.kind == .rating ? 5 : 1_000_000

        let formattedLive: String = {
            switch field.kind {
            case .rating:
                let stars = max(0, min(5, Int(crownValue.rounded())))
                return String(repeating: "★", count: stars) + String(repeating: "☆", count: 5 - stars)
            case .integer:
                return "\(Int64(crownValue.rounded()))"
            case .currency:
                let code = field.configuration.currencyCode ?? "USD"
                return crownValue.formatted(.currency(code: code))
            default:
                return String(format: "%.2f", crownValue)
            }
        }()

        let saveButton = Button("Save") {
            let savedVal: FieldValue
            switch field.kind {
            case .integer, .rating:
                savedVal = .integer(Int64(crownValue.rounded()))
            default:
                savedVal = .decimal(crownValue)
            }
            store.updateDocumentField(docID: document.id, field: field, newValue: savedVal)
            dismiss()
        }
        .buttonStyle(.borderedProminent)
        .tint(Color(watchHex: collection.accentHex))

        return VStack(spacing: 8) {
            Text(formattedLive)
                .font(.title3.weight(.bold))
                .focusable()
                #if os(watchOS)
                .digitalCrownRotation(
                    $crownValue,
                    from: minBound,
                    through: maxBound,
                    by: step,
                    sensitivity: .medium,
                    isContinuous: false,
                    isHapticFeedbackEnabled: true
                )
                #endif
                .onChange(of: Int(crownValue.rounded())) { _, _ in
                    crownDetentTick &+= 1
                }

            HStack(spacing: 12) {
                Button {
                    crownValue = max(minBound, crownValue - step)
                } label: {
                    Image(systemName: "minus")
                }

                Button {
                    crownValue = min(maxBound, crownValue + step)
                } label: {
                    Image(systemName: "plus")
                }
            }

            #if os(watchOS)
            saveButton.handGestureShortcut(.primaryAction)
            #else
            saveButton
            #endif
        }
        .padding(.horizontal, 6)
        .sensoryFeedback(.selection, trigger: crownDetentTick)
    }

    private var selectOptionsEditor: some View {
        let sharedOptions = field.configuration.sharedPicklistID.flatMap { id in
            store.picklists.first(where: { $0.id == id })?.options
        }
        let options = (sharedOptions ?? field.configuration.inlineOptions).sorted { $0.sortOrder < $1.sortOrder }

        return List {
            ForEach(options) { opt in
                Button {
                    store.updateDocumentField(docID: document.id, field: field, newValue: .select(opt.name))
                    dismiss()
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color(watchHex: opt.colorHex))
                            .frame(width: 8, height: 8)
                        Text(opt.name)
                            .font(.footnote)
                    }
                }
            }
        }
    }

    private var durationEditor: some View {
        VStack(spacing: 10) {
            Text(FieldValue.timeInterval(crownValue).stringValue)
                .font(.headline)

            Button {
                let colFields = store.fields(for: collection.id)
                store.startStopwatch(
                    in: collection,
                    targetDocument: document,
                    sessionTitle: document.primaryTitle(fields: colFields),
                    mode: .accumulateOnDocument
                )
                dismiss()
            } label: {
                Label("Add Stopwatch Time", systemImage: "stopwatch.fill")
            }
            .tint(.orange)
        }
        .padding()
    }

    private var textDictationEditor: some View {
        List {
            TextField("Dictate or type…", text: $textInput)

            Button("Save") {
                store.updateDocumentField(docID: document.id, field: field, newValue: .text(textInput))
                dismiss()
            }
            .tint(Color(watchHex: collection.accentHex))
        }
    }
}
