import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 1. macOS Natural-Language Schema Generator Card (#3.4)

public struct MacAISchemaGeneratorCard: View {
    public let store: WorkspaceStore
    public let onCreated: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var prompt: String = ""
    @State private var isGenerating: Bool = false
    @State private var previewBlueprint: CurioSchemaGenerationBlueprint?
    @State private var errorMessage: String?

    public init(store: WorkspaceStore, onCreated: @escaping () -> Void) {
        self.store = store
        self.onCreated = onCreated
    }

    public var body: some View {
        CurioFormCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "apple.intelligence")
                        .font(CurioTypography.rowTitle)
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Describe Collection with On-Device AI")
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(.primary)
                        Text("Generates fields, select options, date alerts, and formulas 100% locally — zero cloud telemetry.")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(CurioSchemaIntelligenceGenerator.isFoundationModelAvailable ? "Apple Intelligence" : "Local Engine")
                        .font(CurioTypography.badge)
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }

                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $prompt,
                        prompt: Text("e.g. “Home appliances with purchase receipt, warranty expiry date, serial number, and room”…")
                            .foregroundStyle(.secondary.opacity(0.6))
                    )
                    .textFieldStyle(.plain)
                    .font(CurioTypography.rowTitle)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        Color(nsColor: .textBackgroundColor),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                    )
                    .onSubmit {
                        runPreviewGeneration()
                    }

                    Button {
                        runPreviewGeneration()
                    } label: {
                        if isGenerating {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Design Fields", systemImage: "sparkles")
                                .font(CurioTypography.rowTitleSelected)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGenerating)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.red)
                }

                if let bp = previewBlueprint {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: bp.iconName)
                                .foregroundStyle(Color.curioSystemIconColor(hex: bp.accentHex, colorScheme: colorScheme))
                            Text(bp.collectionName)
                                .font(CurioTypography.rowTitle.weight(.semibold))
                            Text("(\(bp.fields.count) fields)")
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                previewBlueprint = nil
                                errorMessage = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Dismiss preview")

                            Button("Create AI Collection") {
                                commitBlueprint(bp)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(bp.fields) { field in
                                    HStack(spacing: 4) {
                                        Text(field.name)
                                            .font(CurioTypography.secondaryMetaMedium)
                                        Text(field.kind.displayName)
                                            .font(CurioTypography.badge)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                            }
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    private func runPreviewGeneration() {
        let q = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isGenerating = true
        errorMessage = nil
        Task { @MainActor in
            let generated = await CurioSchemaIntelligenceGenerator.generateSchema(fromPrompt: q)
            previewBlueprint = generated
            isGenerating = false
        }
    }

    private func commitBlueprint(_ bp: CurioSchemaGenerationBlueprint) {
        do {
            let created = try CurioSchemaIntelligenceGenerator.materializeCollection(
                from: bp,
                in: store.coreStore
            )
            store.selectCollection(created.id)
            store.handleOnboardingWorkspaceEvent(.collectionCreated(collectionID: created.id, name: created.name))
            onCreated()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 2. macOS Natural-Language Formula Assistant Card (#3.4)

public struct MacAIFormulaAssistantCard: View {
    public let siblingFields: [FieldDefinition]
    public let onApplyExpression: (String) -> Void

    @State private var prompt: String = ""
    @State private var suggestion: CurioFormulaSuggestionResult?
    @State private var isGenerating: Bool = false

    public init(siblingFields: [FieldDefinition], onApplyExpression: @escaping (String) -> Void) {
        self.siblingFields = siblingFields
        self.onApplyExpression = onApplyExpression
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "apple.intelligence")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(Color.accentColor)
                Text("Natural-Language Formula Assistant")
                    .font(CurioTypography.secondaryMeta.weight(.semibold))
                Spacer()
                Text("On-Device AST Verified")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                TextField(
                    "",
                    text: $prompt,
                    prompt: Text("Describe calculation (e.g. “price with 8.25% tax” or “days until warranty expires”)…")
                        .foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(CurioTypography.rowTitle)
                .onSubmit {
                    synthesize()
                }

                Button {
                    synthesize()
                } label: {
                    if isGenerating {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text("Generate")
                            .font(CurioTypography.secondaryMetaMedium)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGenerating)
            }

            if let res = suggestion {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(res.expression)
                            .font(CurioTypography.codeValue)
                            .foregroundStyle(.primary)
                        Text(res.explanation)
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        suggestion = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Dismiss formula suggestion")

                    Button("Use Formula") {
                        onApplyExpression(res.expression)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.top, 4)
            }
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func synthesize() {
        let q = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isGenerating = true
        Task { @MainActor in
            suggestion = await CurioFormulaIntelligenceAssistant.generateFormula(
                prompt: q,
                fields: siblingFields
            )
            isGenerating = false
        }
    }
}

// MARK: - 3. macOS Vision + On-Device AI Receipt, Label & Shelf Extractor Card (#3.4)

public struct MacAIReceiptShelfScanCard: View {
    public let fields: [FieldDefinition]
    public let onApplyValues: ([CurioExtractedFieldCandidate], String) -> Void

    @State private var showImporter: Bool = false
    @State private var isScanning: Bool = false
    @State private var scanResult: CurioReceiptShelfScanResult?
    @State private var appendOCRToNotes: Bool = false
    @State private var statusMessage: String?

    public init(
        fields: [FieldDefinition],
        onApplyValues: @escaping ([CurioExtractedFieldCandidate], String) -> Void
    ) {
        self.fields = fields
        self.onApplyValues = onApplyValues
    }

    public var body: some View {
        CurioFormCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "doc.viewfinder")
                        .font(CurioTypography.rowTitle)
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Scan Receipt, Label or Shelf Photo")
                            .font(CurioTypography.rowTitleSelected)
                        Text("On-device Vision OCR & Apple Intelligence auto-fills totals, dates, titles, and serials.")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        CurioTipKitCoordinator.markSpatialStorageOrReceiptScanUsed()
                        showImporter = true
                    } label: {
                        if isScanning {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Choose Image / PDF…", systemImage: "sparkles")
                                .font(CurioTypography.secondaryMetaMedium)
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isScanning)
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                }

                if let res = scanResult, !res.candidates.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(res.candidates) { cand in
                            HStack(spacing: 8) {
                                Text(cand.fieldName)
                                    .font(CurioTypography.secondaryMeta.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(cand.displayPreview)
                                    .font(CurioTypography.secondaryMeta)
                                    .lineLimit(1)
                                Spacer()
                            }
                        }
                        HStack {
                            Toggle("Append OCR text to Page Notes", isOn: $appendOCRToNotes)
                                .font(CurioTypography.secondaryMeta)
                            Spacer()
                            Button("Dismiss") {
                                scanResult = nil
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button("Apply \(res.candidates.count) Fields") {
                                onApplyValues(res.candidates, appendOCRToNotes ? res.recognizedText : "")
                                statusMessage = "Applied \(res.candidates.count) extracted field(s)."
                                scanResult = nil
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
            .padding(.vertical, 10)
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.image, .pdf],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            runExtraction(from: url)
        }
    }

    private func runExtraction(from url: URL) {
        isScanning = true
        statusMessage = nil
        let ext = url.pathExtension
        Task {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                await MainActor.run {
                    isScanning = false
                    statusMessage = "Could not read selected file."
                }
                return
            }
            let extracted = await CurioReceiptAndShelfExtractor.extractFromAttachmentData(
                data,
                fileExtension: ext,
                fields: fields
            )
            await MainActor.run {
                scanResult = extracted
                isScanning = false
                if extracted.candidates.isEmpty {
                    statusMessage = extracted.recognizedText.isEmpty
                        ? "No readable text recognized in image."
                        : "Recognized text, but no matching schema fields were detected."
                }
            }
        }
    }
}

extension DocumentEditorSession {
    public mutating func applyExtractedReceiptCandidates(
        _ candidates: [CurioExtractedFieldCandidate],
        ocrNotes: String,
        clearingNumericDrafts numericDrafts: inout [UUID: String]
    ) {
        for cand in candidates {
            draftDocument.values[cand.fieldID] = cand.value
            numericDrafts.removeValue(forKey: cand.fieldID)
        }
        if !ocrNotes.isEmpty {
            let cur = (draftDocument.pageBodyMarkdown ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            draftDocument.pageBodyMarkdown = cur.isEmpty ? ocrNotes : cur + "\n\n---\n" + ocrNotes
        }
    }
}
