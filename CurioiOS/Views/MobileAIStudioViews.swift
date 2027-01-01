import CurioCore
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - 1. iOS/iPadOS Natural-Language Schema Generator Section (#3.4)

public struct MobileAISchemaGeneratorSection: View {
    public let store: MobileWorkspaceStore
    public let onCreated: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var prompt: String = ""
    @State private var isGenerating: Bool = false
    @State private var previewBlueprint: CurioSchemaGenerationBlueprint?
    @State private var errorMessage: String?

    public init(store: MobileWorkspaceStore, onCreated: @escaping () -> Void) {
        self.store = store
        self.onCreated = onCreated
    }

    public var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "apple.intelligence")
                        .foregroundStyle(Color.accentColor)
                    Text("Describe Collection with On-Device AI")
                        .font(CurioTypography.rowTitleSelected)
                    Spacer()
                    Text(CurioSchemaIntelligenceGenerator.isFoundationModelAvailable ? "Apple Intelligence" : "Local")
                        .font(CurioTypography.badge)
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }

                TextField(
                    "e.g. Home appliances with purchase receipt, warranty expiry, serial number, and room…",
                    text: $prompt,
                    axis: .vertical
                )
                .lineLimit(2...4)
                .font(CurioTypography.rowTitle)

                HStack {
                    Spacer()
                    Button {
                        runGeneration()
                    } label: {
                        if isGenerating {
                            ProgressView()
                        } else {
                            Label("Design Fields", systemImage: "sparkles")
                                .font(CurioTypography.rowTitleSelected)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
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
                        HStack {
                            Image(systemName: bp.iconName)
                                .foregroundStyle(Color.curioSystemIconColor(hex: bp.accentHex, colorScheme: colorScheme))
                            Text(bp.collectionName)
                                .font(CurioTypography.rowTitleSelected)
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
                            .accessibilityLabel("Dismiss preview")
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(bp.fields) { f in
                                    Text("\(f.name) · \(f.kind.displayName)")
                                        .font(CurioTypography.secondaryMeta)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.primary.opacity(0.08), in: Capsule())
                                }
                            }
                        }

                        Button {
                            commitBlueprint(bp)
                        } label: {
                            Text("Create AI Collection")
                                .font(CurioTypography.rowTitleSelected)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding(.vertical, 4)
        } footer: {
            Text("Runs 100% on-device with zero cloud requests or telemetry.")
        }
    }

    private func runGeneration() {
        let q = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isGenerating = true
        errorMessage = nil
        Task { @MainActor in
            previewBlueprint = await CurioSchemaIntelligenceGenerator.generateSchema(fromPrompt: q)
            isGenerating = false
        }
    }

    private func commitBlueprint(_ bp: CurioSchemaGenerationBlueprint) {
        do {
            let created = try CurioSchemaIntelligenceGenerator.materializeCollection(
                from: bp,
                in: store.coreStore
            )
            store.selectedCollectionID = created.id
            store.handleOnboardingWorkspaceEvent(.collectionCreated(collectionID: created.id, name: created.name))
            onCreated()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 2. iOS/iPadOS Natural-Language Formula Assistant Section (#3.4)

public struct MobileAIFormulaAssistantSection: View {
    public let collectionFields: [FieldDefinition]
    public let onApplyExpression: (String) -> Void

    @State private var prompt: String = ""
    @State private var suggestion: CurioFormulaSuggestionResult?
    @State private var isGenerating: Bool = false

    public init(collectionFields: [FieldDefinition], onApplyExpression: @escaping (String) -> Void) {
        self.collectionFields = collectionFields
        self.onApplyExpression = onApplyExpression
    }

    public var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                TextField(
                    "Describe calculation (e.g. price with 8.25% tax, days until warranty expires)…",
                    text: $prompt,
                    axis: .vertical
                )
                .lineLimit(1...3)
                .font(CurioTypography.rowTitle)

                Button {
                    synthesize()
                } label: {
                    if isGenerating {
                        ProgressView()
                    } else {
                        Label("Generate Formula", systemImage: "apple.intelligence")
                            .font(CurioTypography.rowTitleSelected)
                    }
                }
                .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGenerating)

                if let res = suggestion {
                    Divider()
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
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
                        .accessibilityLabel("Dismiss formula suggestion")
                    }
                    Button("Use Generated Formula") {
                        onApplyExpression(res.expression)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Natural-Language Formula Assistant")
        }
    }

    private func synthesize() {
        let q = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isGenerating = true
        Task { @MainActor in
            suggestion = await CurioFormulaIntelligenceAssistant.generateFormula(
                prompt: q,
                fields: collectionFields
            )
            isGenerating = false
        }
    }
}

// MARK: - 3. iOS/iPadOS Vision + On-Device AI Receipt, Label & Shelf Extractor Section (#3.4)

public struct MobileAIReceiptShelfScanSection: View {
    public let fields: [FieldDefinition]
    public let onApplyValues: ([CurioExtractedFieldCandidate], String) -> Void

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showCameraScanner: Bool = false
    @State private var showPDFImporter: Bool = false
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
        Section {
            HStack(spacing: 10) {
                if MobileDocumentCameraScannerSheet.isCameraScannerAvailable {
                    Button {
                        CurioTipKitCoordinator.markSpatialStorageOrReceiptScanUsed()
                        showCameraScanner = true
                    } label: {
                        Label("Camera", systemImage: "camera.viewfinder")
                            .font(CurioTypography.secondaryMeta.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(isScanning)
                }

                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("Photo", systemImage: "doc.viewfinder")
                        .font(CurioTypography.secondaryMetaMedium)
                }
                .disabled(isScanning)

                Spacer()

                Button {
                    CurioTipKitCoordinator.markSpatialStorageOrReceiptScanUsed()
                    showPDFImporter = true
                } label: {
                    Label("PDF", systemImage: "doc.text.magnifyingglass")
                        .font(CurioTypography.secondaryMeta.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isScanning)
            }

            if isScanning {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Extracting structured fields on-device…")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                }
            } else if let statusMessage {
                Text(statusMessage)
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)
            }

            if let res = scanResult, !res.candidates.isEmpty {
                ForEach(res.candidates) { cand in
                    HStack {
                        Text(cand.fieldName)
                            .font(CurioTypography.secondaryMeta.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(cand.displayPreview)
                            .font(CurioTypography.rowTitle)
                            .lineLimit(1)
                    }
                }
                Toggle("Append OCR text to Page Notes", isOn: $appendOCRToNotes)
                    .font(CurioTypography.secondaryMeta)
                HStack(spacing: 10) {
                    Button("Dismiss") {
                        scanResult = nil
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        onApplyValues(res.candidates, appendOCRToNotes ? res.recognizedText : "")
                        statusMessage = "Applied \(res.candidates.count) extracted field(s)."
                        scanResult = nil
                    } label: {
                        Text("Apply \(res.candidates.count) Extracted Fields")
                            .font(CurioTypography.rowTitleSelected)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        } header: {
            Text("Vision Receipt & Shelf Field Scan")
        }
        .fullScreenCover(isPresented: $showCameraScanner) {
            MobileDocumentCameraScannerSheet(
                onCompleteScan: { capturedPages in
                    showCameraScanner = false
                    guard let firstPage = capturedPages.first,
                          let jpegData = firstPage.jpegData(compressionQuality: 0.88) else {
                        return
                    }
                    isScanning = true
                    statusMessage = nil
                    Task {
                        let extracted = await CurioReceiptAndShelfExtractor.extractFromAttachmentData(
                            jpegData,
                            fileExtension: "jpg",
                            fields: fields
                        )
                        await MainActor.run {
                            scanResult = extracted
                            isScanning = false
                            if extracted.candidates.isEmpty {
                                statusMessage = extracted.recognizedText.isEmpty
                                    ? "No readable text recognized in camera scan."
                                    : "Recognized text, but no matching schema fields were found."
                            }
                        }
                    }
                },
                onCancel: {
                    showCameraScanner = false
                },
                onError: { _ in
                    showCameraScanner = false
                    statusMessage = "Camera scan canceled or unavailable."
                }
            )
            .ignoresSafeArea()
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            CurioTipKitCoordinator.markSpatialStorageOrReceiptScanUsed()
            isScanning = true
            statusMessage = nil
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    let extracted = await CurioReceiptAndShelfExtractor.extractFromAttachmentData(
                        data,
                        fileExtension: "jpg",
                        fields: fields
                    )
                    await MainActor.run {
                        scanResult = extracted
                        isScanning = false
                        selectedPhotoItem = nil
                        if extracted.candidates.isEmpty {
                            statusMessage = extracted.recognizedText.isEmpty
                                ? "No readable text recognized in photo."
                                : "Recognized text, but no matching schema fields were found."
                        }
                    }
                } else {
                    await MainActor.run {
                        isScanning = false
                        selectedPhotoItem = nil
                        statusMessage = "Could not load photo data."
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showPDFImporter,
            allowedContentTypes: [.pdf, .image],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            isScanning = true
            statusMessage = nil
            let ext = url.pathExtension
            Task {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else {
                    await MainActor.run {
                        isScanning = false
                        statusMessage = "Could not read selected document."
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
                        statusMessage = "No matching schema fields detected in PDF."
                    }
                }
            }
        }
    }
}
