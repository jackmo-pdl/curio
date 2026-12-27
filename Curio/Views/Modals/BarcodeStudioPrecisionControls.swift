import AppKit
import CurioCore
import SwiftUI

// MARK: - 1. macOS Format & Full PDF417 / 1D / 2D Precision Options Subpage (1:1 CurioFormCard & 'i' Tooltip Parity)

struct MacBarcodeFormatOptionsSubpageView: View {
    let payload: String
    @Binding var symbology: BarcodeSymbologyKind
    @Binding var options: BarcodeGenerationOptions

    @State private var columnsText: String = ""
    @State private var rowsText: String = ""

    private var diagnosis: BarcodeValidationDiagnosis {
        BarcodeEngine.validate(payload: payload, symbology: symbology, options: options)
    }

    var body: some View {
        let resolved = diagnosis.resolvedSymbology

        VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
            // Automatic Detection
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("Automatic")
                CurioFormCard {
                    formatCheckRow(.auto)
                }
            }

            // 2D Matrix & Stacked Barcodes
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("2D Matrix & Stacked")
                CurioFormCard {
                    let twoD = BarcodeSymbologyKind.twoDimensionalCases
                    ForEach(Array(twoD.enumerated()), id: \.element.id) { idx, kind in
                        formatCheckRow(kind)
                        if idx < twoD.count - 1 {
                            CurioFormDivider(leadingInset: 48)
                        }
                    }
                }
            }

            // 1D Linear, Logistics & Retail Barcodes
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("1D Linear & Retail")
                CurioFormCard {
                    let linear = BarcodeSymbologyKind.linearCases
                    ForEach(Array(linear.enumerated()), id: \.element.id) { idx, kind in
                        formatCheckRow(kind)
                        if idx < linear.count - 1 {
                            CurioFormDivider(leadingInset: 48)
                        }
                    }
                }
            }

            // Format-Specific Precision Controls (Progressive Disclosure — Shown Only for Active Format)
            switch resolved {
            case .qr:
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("QR Options")
                    CurioFormCard {
                        CurioFormControlRow(
                            "Error Recovery",
                            helpTitle: "QR Error Recovery",
                            helpMessage: "Higher levels keep a QR code readable even if a printed sticker is scuffed or partially covered."
                        ) {
                            Picker("Error Recovery", selection: $options.qrCorrectionLevel) {
                                ForEach(BarcodeQRCorrectionLevel.allCases) { lvl in
                                    Text(lvl.displayName).tag(lvl)
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                            .accessibilityLabel("Error Recovery")
                        }
                    }
                }

            case .pdf417:
                pdf417PrecisionCard

            case .dataMatrix:
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("DataMatrix Options")
                    CurioFormCard {
                        CurioFormToggleRow(
                            "Rectangular Symbol",
                            isOn: $options.dataMatrixPreferRectangular,
                            helpTitle: "Rectangular DataMatrix",
                            helpMessage: "Uses compact rectangular ECC 200 layouts (such as 8×18 through 16×48) for narrow medical vials and electronics."
                        )
                        .tint(Color(hex: "#007AFF"))
                    }
                }

            case .itf14:
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("ITF-14 Options")
                    CurioFormCard {
                        CurioFormToggleRow(
                            "Bearer Frame Bars",
                            isOn: $options.itf14IncludeBearerBars,
                            helpTitle: "ITF-14 Bearer Bars",
                            helpMessage: "Adds top and bottom horizontal guard bars recommended by GS1 for corrugated shipping cartons."
                        )
                        .tint(Color(hex: "#007AFF"))
                    }
                }

            case .code39:
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Code 39 Options")
                    CurioFormCard {
                        CurioFormToggleRow(
                            "Mod-43 Check Character",
                            isOn: $options.code39IncludeMod43Checksum,
                            helpTitle: "Code 39 Mod-43 Checksum",
                            helpMessage: "Appends an ISO/IEC 16388 Mod-43 check character for industrial and healthcare scanners that verify Code 39 integrity."
                        )
                        .tint(Color(hex: "#007AFF"))
                    }
                }

            case .codabar:
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Codabar Options")
                    CurioFormCard {
                        CurioFormControlRow(
                            "Start Guard",
                            helpTitle: "Codabar Start Character",
                            helpMessage: "Codabar frames data between A, B, C, or D start/stop symbols (libraries typically use A; blood banks often use D)."
                        ) {
                            guardPicker(label: "Start Guard", selection: $options.codabarStartGuard)
                        }
                        CurioFormDivider()
                        CurioFormControlRow(
                            "Stop Guard",
                            helpTitle: "Codabar Stop Character",
                            helpMessage: "Selects the trailing A, B, C, or D stop symbol when your input does not already specify start/stop letters."
                        ) {
                            guardPicker(label: "Stop Guard", selection: $options.codabarStopGuard)
                        }
                    }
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

    private func formatCheckRow(_ kind: BarcodeSymbologyKind) -> some View {
        CurioFormCheckmarkRow(
            CurioBarcodeFriendlyCopy.friendlyTitle(for: kind),
            iconName: kind.symbolName,
            helpTitle: CurioBarcodeFriendlyCopy.friendlyTitle(for: kind),
            helpMessage: CurioBarcodeFriendlyCopy.plainSubtitle(for: kind),
            isSelected: symbology == kind
        ) {
            symbology = kind
        }
    }

    private func guardPicker(label: String, selection: Binding<String>) -> some View {
        Picker(label, selection: selection) {
            ForEach(["A", "B", "C", "D"], id: \.self) { g in
                Text(g).tag(g)
            }
        }
        .labelsHidden()
        .fixedSize()
        .accessibilityLabel(label)
    }

    private var pdf417PrecisionCard: some View {
        let eccBinding = Binding<Int>(
            get: { options.pdf417.errorCorrectionLevel ?? -1 },
            set: { next in options.pdf417.errorCorrectionLevel = (next < 0) ? nil : next }
        )

        return VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader("PDF417 Options")
            CurioFormCard {
                CurioFormControlRow(
                    "Compaction",
                    helpTitle: "PDF417 Compaction Mode",
                    helpMessage: "Automatic switches optimally between Text, Byte, and Numeric modes (and uses single-byte shifts for AAMVA control delimiters)."
                ) {
                    Picker("Compaction", selection: $options.pdf417.compactionMode) {
                        ForEach(BarcodePDF417CompactionMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityLabel("Compaction")
                }

                CurioFormDivider()

                CurioFormControlRow(
                    "Error Recovery",
                    helpTitle: "PDF417 Error Correction (0–8)",
                    helpMessage: "Controls the number of Mod-929 Reed-Solomon recovery codewords (2 to 512). Automatic selects Level 5 for AAMVA IDs."
                ) {
                    Picker("Error Recovery", selection: eccBinding) {
                        Text("Automatic").tag(-1)
                        ForEach(0...8, id: \.self) { lvl in
                            Text("Level \(lvl)").tag(lvl)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityLabel("Error Recovery")
                }

                CurioFormDivider()

                CurioFormControlRow(
                    "Data Columns",
                    helpTitle: "PDF417 Data Columns (1–30)",
                    helpMessage: "Leave blank for Automatic (13 columns for AAMVA credentials, ~3.4:1 aspect ratio for general text), or enter 1 to 30.",
                    trailingInset: CurioFormMetrics.rowTrailingPadding
                ) {
                    TextField(
                        "",
                        text: $columnsText,
                        prompt: Text("Auto (1–30)").foregroundStyle(.secondary.opacity(0.55))
                    )
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 13.5))
                    .frame(width: 112)
                    .accessibilityLabel("Data Columns")
                    .onChange(of: columnsText) { _, next in
                        let digits = next.filter(\.isWholeNumber)
                        if digits != next { columnsText = digits }
                        if let val = Int(digits), val > 0 {
                            options.pdf417.dataColumns = min(30, max(1, val))
                        } else {
                            options.pdf417.dataColumns = nil
                        }
                    }
                }

                CurioFormDivider()

                CurioFormControlRow(
                    "Rows",
                    helpTitle: "PDF417 Rows (3–90)",
                    helpMessage: "Leave blank to size rows automatically from your content and error recovery level, or enter 3 to 90.",
                    trailingInset: CurioFormMetrics.rowTrailingPadding
                ) {
                    TextField(
                        "",
                        text: $rowsText,
                        prompt: Text("Auto (3–90)").foregroundStyle(.secondary.opacity(0.55))
                    )
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 13.5))
                    .frame(width: 112)
                    .accessibilityLabel("Rows")
                    .onChange(of: rowsText) { _, next in
                        let digits = next.filter(\.isWholeNumber)
                        if digits != next { rowsText = digits }
                        if let val = Int(digits), val >= 3 {
                            options.pdf417.rows = min(90, val)
                        } else {
                            options.pdf417.rows = nil
                        }
                    }
                }

                CurioFormDivider()

                CurioFormToggleRow(
                    "Compact PDF417",
                    isOn: $options.pdf417.isCompact,
                    helpTitle: "Compact (Truncated) PDF417",
                    helpMessage: "Omits the right-side row indicator and full stop pattern for narrow, clean label surfaces."
                )
                .tint(Color(hex: "#007AFF"))

                CurioFormDivider()

                CurioFormToggleRow(
                    "Preserve Control Characters",
                    isOn: $options.pdf417.preserveRawControlCharacters,
                    helpTitle: "Preserve Raw Control Characters",
                    helpMessage: "Keeps exact CR, LF, RS (0x1E), FS (0x1C), and fixed-width trailing spaces intact for AAMVA IDs and structured manifests."
                )
                .tint(Color(hex: "#007AFF"))
            }
        }
    }
}

// MARK: - 2. macOS AAMVA / PDF417 & GS1 / UDI Preset Inputs (Same Font, Blue Switches & Rounded Text Inputs)

struct MacBarcodeAAMVAPresetInputsView: View {
    @Binding var draft: AAMVACredentialDraft
    var onChanged: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                presetTextField("First Name", text: $draft.firstName)
                presetTextField("Last Name", text: $draft.lastName)
            }

            HStack(spacing: 8) {
                presetTextField("License / ID Number", text: $draft.licenseNumber, monospaced: true)
                presetTextField("State (CA)", text: $draft.stateCode, monospaced: true)
                    .frame(width: 96)
            }

            HStack(spacing: 8) {
                presetTextField("Birth (YYYY-MM-DD)", text: $draft.dateOfBirthISO, monospaced: true)
                presetTextField("Expires (YYYY-MM-DD)", text: $draft.expirationDateISO, monospaced: true)
            }

            presetTextField("Street Address", text: $draft.streetAddress)

            HStack(spacing: 8) {
                presetTextField("City", text: $draft.city)
                presetTextField("Postal Code", text: $draft.postalCode, monospaced: true)
                    .frame(width: 124)
            }

            HStack(spacing: 12) {
                Text("REAL ID Compliant")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.primary)
                CurioInfoTooltipButton(
                    title: "AAMVA REAL ID Indicator",
                    message: "Encodes DDA compliance ('F' for REAL ID compliant, 'N' for non-compliant) inside a byte-accurate AAMVA CDS v10 PDF417 subfile."
                )
                Spacer()
                Toggle("REAL ID Compliant", isOn: $draft.isRealIDCompliant)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(Color(hex: "#007AFF"))
                    .accessibilityLabel("REAL ID Compliant")
                    .onChange(of: draft.isRealIDCompliant) { _, _ in onChanged() }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
            )
        }
    }

    private func presetTextField(_ prompt: String, text: Binding<String>, monospaced: Bool = false) -> some View {
        TextField(
            "",
            text: text,
            prompt: Text(prompt).foregroundStyle(.secondary.opacity(0.55))
        )
        .textFieldStyle(.plain)
        .font(.system(size: 13.5, design: monospaced ? .monospaced : .default))
        .accessibilityLabel(prompt)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
        )
        .onChange(of: text.wrappedValue) { _, _ in onChanged() }
    }
}

struct MacBarcodeGS1PresetInputsView: View {
    @Binding var gtin: String
    @Binding var expirationYYMMDD: String
    @Binding var lotNumber: String
    @Binding var serialNumber: String
    @Binding var useDigitalLinkURL: Bool
    var onChanged: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            presetField("GTIN-14 (e.g. 09501101530003)", text: $gtin)

            HStack(spacing: 8) {
                presetField("Expiry YYMMDD", text: $expirationYYMMDD)
                presetField("Batch / Lot", text: $lotNumber)
            }

            presetField("Serial Number", text: $serialNumber)

            HStack(spacing: 12) {
                Text("GS1 Digital Link URL")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.primary)
                CurioInfoTooltipButton(
                    title: "GS1 Digital Link vs. GS1-128",
                    message: "Turn on to encode a web-resolvable https://id.gs1.org/01/... QR or DataMatrix URI; leave off for an FNC1 GS1-128 logistics barcode."
                )
                Spacer()
                Toggle("GS1 Digital Link URL", isOn: $useDigitalLinkURL)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(Color(hex: "#007AFF"))
                    .accessibilityLabel("GS1 Digital Link URL")
                    .onChange(of: useDigitalLinkURL) { _, _ in onChanged() }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
            )
        }
    }

    private func presetField(_ prompt: String, text: Binding<String>) -> some View {
        TextField(
            "",
            text: text,
            prompt: Text(prompt).foregroundStyle(.secondary.opacity(0.55))
        )
        .textFieldStyle(.plain)
        .font(.system(size: 13.5, design: .monospaced))
        .accessibilityLabel(prompt)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
        )
        .onChange(of: text.wrappedValue) { _, _ in onChanged() }
    }
}
