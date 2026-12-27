import CurioCore
import SwiftUI
import UIKit

// MARK: - 1. iOS / iPadOS Format-Specific Precision Rows (1:1 `Edit field` Metrics, `#007AFF` Switches & `'i'` Buttons)

struct MobileBarcodePrecisionOptionsRowsView: View {
    let resolvedSymbology: BarcodeSymbologyKind
    @Binding var options: BarcodeGenerationOptions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var columnsText: String = ""
    @State private var rowsText: String = ""

    var body: some View {
        Group {
            switch resolvedSymbology {
            case .qr:
                Picker(selection: $options.qrCorrectionLevel) {
                    ForEach(BarcodeQRCorrectionLevel.allCases) { lvl in
                        Text(lvl.displayName).tag(lvl)
                    }
                } label: {
                    labelWithInfo(
                        "Error Recovery",
                        infoTitle: "QR Error Recovery",
                        summary: "Higher levels keep a QR code readable even if a printed sticker is scuffed or partially covered."
                    )
                }

            case .pdf417:
                pdf417Rows

            case .dataMatrix:
                Toggle(isOn: $options.dataMatrixPreferRectangular) {
                    labelWithInfo(
                        "Rectangular Symbol",
                        infoTitle: "Rectangular DataMatrix",
                        summary: "Uses compact rectangular ECC 200 layouts (8×18 through 16×48) for narrow medical vials and components."
                    )
                }
                .tint(Color(hex: "#007AFF"))

            case .itf14:
                Toggle(isOn: $options.itf14IncludeBearerBars) {
                    labelWithInfo(
                        "Bearer Frame Bars",
                        infoTitle: "ITF-14 Bearer Bars",
                        summary: "Adds top and bottom horizontal guard bars recommended by GS1 for corrugated shipping cartons."
                    )
                }
                .tint(Color(hex: "#007AFF"))

            case .code39:
                Toggle(isOn: $options.code39IncludeMod43Checksum) {
                    labelWithInfo(
                        "Mod-43 Checksum",
                        infoTitle: "Code 39 Mod-43 Check Character",
                        summary: "Appends an ISO/IEC 16388 Mod-43 check character for industrial and healthcare scanners."
                    )
                }
                .tint(Color(hex: "#007AFF"))

            case .codabar:
                Picker(selection: $options.codabarStartGuard) {
                    ForEach(["A", "B", "C", "D"], id: \.self) { g in Text(g).tag(g) }
                } label: {
                    labelWithInfo(
                        "Start Guard",
                        infoTitle: "Codabar Start Character",
                        summary: "Codabar frames data between A, B, C, or D start/stop symbols."
                    )
                }

                Picker(selection: $options.codabarStopGuard) {
                    ForEach(["A", "B", "C", "D"], id: \.self) { g in Text(g).tag(g) }
                } label: {
                    labelWithInfo(
                        "Stop Guard",
                        infoTitle: "Codabar Stop Character",
                        summary: "Selects the trailing A, B, C, or D stop character when not typed manually."
                    )
                }

            default:
                EmptyView()
            }
        }
        .onAppear {
            columnsText = options.pdf417.dataColumns.map(String.init) ?? ""
            rowsText = options.pdf417.rows.map(String.init) ?? ""
        }
    }

    @ViewBuilder
    private var pdf417Rows: some View {
        let eccBinding = Binding<Int>(
            get: { options.pdf417.errorCorrectionLevel ?? -1 },
            set: { next in options.pdf417.errorCorrectionLevel = (next < 0) ? nil : next }
        )

        Picker(selection: $options.pdf417.compactionMode) {
            ForEach(BarcodePDF417CompactionMode.allCases) { mode in
                Text(mode.displayName).tag(mode)
            }
        } label: {
            labelWithInfo(
                "Compaction",
                infoTitle: "PDF417 Compaction Mode",
                summary: "Automatic switches optimally between Text, Byte, and Numeric modes while preserving AAMVA control delimiters."
            )
        }

        Picker(selection: eccBinding) {
            Text("Automatic").tag(-1)
            ForEach(0...8, id: \.self) { lvl in
                Text("Level \(lvl)").tag(lvl)
            }
        } label: {
            labelWithInfo(
                "Error Recovery",
                infoTitle: "PDF417 Error Correction (0–8)",
                summary: "Controls Mod-929 Reed-Solomon recovery codewords (2 to 512). Automatic uses Level 5 for AAMVA IDs."
            )
        }

        adaptiveNumberFieldRow(
            title: "Columns",
            infoTitle: "PDF417 Data Columns (1–30)",
            summary: "Leave blank for Automatic (13 columns for AAMVA IDs), or enter an exact column count from 1 to 30.",
            prompt: "Auto (1–30)",
            text: $columnsText
        ) { next in
            let digits = next.filter(\.isWholeNumber)
            if digits != next { columnsText = digits }
            if let val = Int(digits), val > 0 {
                options.pdf417.dataColumns = min(30, max(1, val))
            } else {
                options.pdf417.dataColumns = nil
            }
        }

        adaptiveNumberFieldRow(
            title: "Rows",
            infoTitle: "PDF417 Rows (3–90)",
            summary: "Leave blank to size rows automatically from your content and error recovery level, or enter 3 to 90.",
            prompt: "Auto (3–90)",
            text: $rowsText
        ) { next in
            let digits = next.filter(\.isWholeNumber)
            if digits != next { rowsText = digits }
            if let val = Int(digits), val >= 3 {
                options.pdf417.rows = min(90, val)
            } else {
                options.pdf417.rows = nil
            }
        }

        Toggle(isOn: $options.pdf417.isCompact) {
            labelWithInfo(
                "Compact PDF417",
                infoTitle: "Compact (Truncated) PDF417",
                summary: "Omits the right-side row indicator and full stop pattern for narrow label surfaces."
            )
        }
        .tint(Color(hex: "#007AFF"))

        Toggle(isOn: $options.pdf417.preserveRawControlCharacters) {
            labelWithInfo(
                "Preserve Control Bytes",
                infoTitle: "Preserve Raw Control Characters",
                summary: "Keeps exact CR, LF, RS (0x1E), FS (0x1C), and fixed-width trailing spaces intact for AAMVA credentials."
            )
        }
        .tint(Color(hex: "#007AFF"))
    }

    @ViewBuilder
    private func adaptiveNumberFieldRow(
        title: String,
        infoTitle: String,
        summary: String,
        prompt: String,
        text: Binding<String>,
        onChanged: @escaping (String) -> Void
    ) -> some View {
        let field = TextField(prompt, text: text)
            .keyboardType(.numberPad)
            .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
            .foregroundStyle(.primary)
            .accessibilityLabel(title)
            .onChange(of: text.wrappedValue) { _, next in onChanged(next) }

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                labelWithInfo(title, infoTitle: infoTitle, summary: summary)
                field
            }
            .padding(.vertical, 2)
        } else {
            HStack(spacing: 12) {
                labelWithInfo(title, infoTitle: infoTitle, summary: summary)
                Spacer(minLength: 12)
                field
            }
        }
    }

    private func labelWithInfo(_ title: String, infoTitle: String, summary: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .foregroundStyle(.primary)
            MobileInlineInfoButton(title: infoTitle, summary: summary)
        }
    }
}

// MARK: - 2. iOS / iPadOS AAMVA / ID & GS1 / UDI Preset Content Rows (1:1 `Edit field` Inset-Grouped Rows)

struct MobileBarcodeAAMVAPresetRowsView: View {
    @Binding var draft: AAMVACredentialDraft
    var onChanged: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        labeledRow("First Name", prompt: "JANE", text: $draft.firstName, caps: .characters)
        labeledRow("Last Name", prompt: "APPLESEED", text: $draft.lastName, caps: .characters)
        labeledRow("ID Number", prompt: "D1234567", text: $draft.licenseNumber, caps: .characters)
        labeledRow("State / Province", prompt: "CA", text: $draft.stateCode, caps: .characters)
        labeledRow("Birth Date", prompt: "YYYY-MM-DD", text: $draft.dateOfBirthISO, caps: .never)
        labeledRow("Expires", prompt: "YYYY-MM-DD", text: $draft.expirationDateISO, caps: .never)
        labeledRow("Street", prompt: "1 INFINITE LOOP", text: $draft.streetAddress, caps: .characters)
        labeledRow("City", prompt: "CUPERTINO", text: $draft.city, caps: .characters)
        labeledRow("Postal Code", prompt: "950140000", text: $draft.postalCode, caps: .characters)

        Toggle(isOn: $draft.isRealIDCompliant) {
            HStack(spacing: 6) {
                Text("REAL ID Compliant")
                    .foregroundStyle(.primary)
                MobileInlineInfoButton(
                    title: "AAMVA REAL ID Indicator",
                    summary: "Encodes DDA compliance ('F' REAL ID compliant, 'N' non-compliant) inside a byte-accurate AAMVA CDS v10 PDF417 subfile."
                )
            }
        }
        .tint(Color(hex: "#007AFF"))
        .onChange(of: draft.isRealIDCompliant) { _, _ in onChanged() }
    }

    @ViewBuilder
    private func labeledRow(
        _ label: String,
        prompt: String,
        text: Binding<String>,
        caps: TextInputAutocapitalization
    ) -> some View {
        let field = TextField(prompt, text: text)
            .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
            .textInputAutocapitalization(caps)
            .autocorrectionDisabled()
            .accessibilityLabel(label)
            .onChange(of: text.wrappedValue) { _, _ in onChanged() }

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .foregroundStyle(.primary)
                field
            }
            .padding(.vertical, 2)
        } else {
            HStack(spacing: 12) {
                Text(label)
                    .foregroundStyle(.primary)
                Spacer(minLength: 12)
                field
            }
        }
    }
}

struct MobileGS1PresetState: Hashable, Sendable {
    var gtin: String = "09501101530003"
    var expirationYYMMDD: String = "280229"
    var lotNumber: String = "LOT101"
    var serialNumber: String = ""
    var useDigitalLinkURL: Bool = false
}

struct MobileBarcodeGS1PresetRowsView: View {
    @Binding var state: MobileGS1PresetState
    var onChanged: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        row("GTIN-14", prompt: "09501101530003", text: $state.gtin)
        row("Expiry (YYMMDD)", prompt: "280229", text: $state.expirationYYMMDD)
        row("Batch / Lot", prompt: "LOT101", text: $state.lotNumber)
        row("Serial Number", prompt: "Serial Number", text: $state.serialNumber)

        Toggle(isOn: $state.useDigitalLinkURL) {
            HStack(spacing: 6) {
                Text("GS1 Digital Link URL")
                    .foregroundStyle(.primary)
                MobileInlineInfoButton(
                    title: "GS1 Digital Link vs. GS1-128",
                    summary: "Turn on to encode a web-resolvable https://id.gs1.org/01/... QR or DataMatrix URI; leave off for an FNC1 GS1-128 logistics barcode."
                )
            }
        }
        .tint(Color(hex: "#007AFF"))
        .onChange(of: state.useDigitalLinkURL) { _, _ in onChanged() }
    }

    @ViewBuilder
    private func row(_ label: String, prompt: String, text: Binding<String>) -> some View {
        let field = TextField(prompt, text: text)
            .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityLabel(label)
            .onChange(of: text.wrappedValue) { _, _ in onChanged() }

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .foregroundStyle(.primary)
                field
            }
            .padding(.vertical, 2)
        } else {
            HStack(spacing: 12) {
                Text(label)
                    .foregroundStyle(.primary)
                Spacer(minLength: 12)
                field
            }
        }
    }
}

// MARK: - 3. Shared Barcode Studio Support Views (Document Deep-Link Picker & Viewfinder Corner Reticle)

struct MobileBarcodeDocumentDeepLinkPickerSheet: View {
    @Bindable var store: MobileWorkspaceStore
    var onSelectDocument: (DocumentRecord, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""

    var body: some View {
        let unlockedCols = store.collections.filter {
            $0.containerKind == .collection && store.coreStore.isCollectionUnlocked($0)
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        NavigationStack {
            List {
                ForEach(unlockedCols) { col in
                    let fields = store.fields(for: col.id)
                    let colDocs: [(doc: DocumentRecord, title: String)] = store.documents(in: col.id).compactMap { d in
                        let t = d.primaryTitle(fields: fields)
                        guard q.isEmpty || t.lowercased().contains(q) || col.name.lowercased().contains(q) else { return nil }
                        return (d, t)
                    }

                    if !colDocs.isEmpty {
                        Section {
                            ForEach(colDocs, id: \.doc.id) { item in
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    onSelectDocument(item.doc, item.title)
                                    dismiss()
                                } label: {
                                    CurioMobileSlideUpPickerRow(
                                        iconName: col.iconName,
                                        title: item.title
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        } header: {
                            CurioMobileSectionHeader(col.name)
                        }
                        .textCase(nil)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $searchText, prompt: "Search documents…")
            .navigationTitle("Choose Document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct VisualIntelligenceCornerReticleShape: Shape {
    var cornerRadius: CGFloat = 22
    var armLength: CGFloat = 34

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = min(cornerRadius, min(rect.width, rect.height) * 0.25)
        let arm = min(armLength, min(rect.width, rect.height) * 0.35)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))

        path.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))

        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))

        path.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))

        return path
    }
}
