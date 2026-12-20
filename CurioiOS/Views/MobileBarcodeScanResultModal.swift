import CurioCore
import SwiftUI
import UIKit

// MARK: - Full-Screen Slide-Up Scan Result Modal Over Blurred Captured Camera Backdrop

struct MobileBarcodeScanResultModalView: View {
    @Bindable var store: MobileWorkspaceStore
    @Binding var isShowingDetails: Bool
    @Binding var editorTitle: String
    @Binding var editorPayload: String
    @Binding var editorNotes: String
    @Binding var editorSymbology: BarcodeSymbologyKind
    @Binding var editorGenerationOptions: BarcodeGenerationOptions
    let editorTimestamp: Date
    let didSaveToStudio: Bool
    let targetLabel: String?
    let isKeyboardVisible: Bool
    let preferredCollection: CollectionSchema?
    let onApplyPayload: ((String, BarcodeSymbologyKind) -> Void)?
    let onCancelScan: () -> Void
    let onShare: (BarcodeSymbologyKind) -> Void
    let onConfirmDetailsToolbar: (BarcodeValidationDiagnosis) -> Void
    let onOpenMatchedDocument: (DocumentRecord) -> Void
    let onSaveToPreferredCollection: (CollectionSchema, String, String, BarcodeSymbologyKind) -> Void
    let onSaveToStudio: () -> Void
    let onSaveToNote: (String, String, BarcodeSymbologyKind) -> Void
    let onSaveToDocument: (String, String, BarcodeSymbologyKind) -> Void
    let onSaveToWebClips: (String, String) -> Void
    let onOpenExternalURL: (URL) -> Void
    let onOpenDecodedDetails: (BarcodeSymbologyKind) -> Void
    let onCloseAfterApply: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var didCopyScannedPayload: Bool = false

    var body: some View {
        let cleanCode = editorPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        let diag = BarcodeEngine.validate(
            payload: cleanCode,
            symbology: editorSymbology,
            options: editorGenerationOptions
        )
        let parsed = BarcodePayloadParser.parse(cleanCode, symbology: diag.resolvedSymbology)
        let matchedDoc = cleanCode.isEmpty ? nil : store.coreStore.resolveBarcodeOrDeepLinkMatchingDocuments(cleanCode).first
        let matchedCol = matchedDoc.flatMap { d in store.collections.first(where: { $0.id == d.collectionID }) }
        let instantCatalog: CatalogSearchItem? = {
            if let isbn = parsed.isbn13ForCatalogLookup {
                return store.coreStore.searchInstantCatalog(query: isbn, category: .books, limit: 1).first
            }
            if let retail = parsed.retailCodeForCatalogLookup {
                return store.coreStore.searchInstantCatalog(query: retail, category: .generalWiki, limit: 1).first
            }
            return nil
        }()
        let displayTitle: String = {
            let trimmedManual = editorTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedManual.isEmpty {
                return trimmedManual
            }
            if let doc = matchedDoc {
                return doc.primaryTitle(fields: store.fields(for: doc.collectionID))
            }
            if let match = instantCatalog {
                return match.title
            }
            return SavedBarcodeItem.suggestedTitle(for: cleanCode, symbology: diag.resolvedSymbology)
        }()
        let subtitle: String = {
            let formatName = CurioBarcodeFriendlyCopy.shortTitle(for: diag.resolvedSymbology)
            if let col = matchedCol {
                return "\(formatName) · Matched in \(col.name)"
            }
            if let match = instantCatalog, !match.creator.isEmpty {
                return "\(formatName) · \(match.creator)"
            }
            if parsed.isStructured {
                return "\(formatName) · \(parsed.kind.displayName)"
            }
            return formatName
        }()
        let httpURLString = MobileBarcodeScanURLHelper.normalizedHTTPURLString(from: cleanCode)

        VStack(spacing: 0) {
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.28))
                .frame(width: 38, height: 4.5)
                .padding(.top, 8)
                .padding(.bottom, 2)

            NavigationStack {
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 0) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(displayTitle)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)

                                Text(subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 14)
                            .padding(.top, 14)
                            .padding(.bottom, 2)

                            CurioBarcodePreviewCard(
                                payload: cleanCode,
                                symbology: editorSymbology,
                                qrCorrectionLevel: editorGenerationOptions.qrCorrectionLevel,
                                generationOptions: editorGenerationOptions,
                                displaySize: .standard,
                                showsActionRow: true,
                                containerCornerRadius: 26,
                                containerPadding: 12,
                                rendersOuterCardChrome: false
                            )
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color(.secondarySystemGroupedBackground).opacity(0.84))
                    }

                    Section {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            isShowingDetails = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: diag.resolvedSymbology.isTwoDimensional ? "qrcode" : "barcode")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24)

                                Text(cleanCode)
                                    .font(.subheadline.monospaced())
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                Spacer(minLength: 8)

                                Text("Details")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)

                                CurioAppleDisclosureChevron()
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            CurioBarcodeClipboardHelper.copyText(cleanCode)
                            CurioSymbolMicroMotion.fireLightImpact()
                            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : CurioSymbolMicroMotion.quickSpring) {
                                didCopyScannedPayload = true
                            }
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 1_200_000_000)
                                withAnimation(.easeOut(duration: 0.2)) {
                                    didCopyScannedPayload = false
                                }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: didCopyScannedPayload ? "checkmark" : "doc.on.doc")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(didCopyScannedPayload ? CurioSymbolMicroMotion.confirmGreen : .primary)
                                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
                                    .frame(width: 24)

                                Text(didCopyScannedPayload ? "Copied" : "Copy Barcode")
                                    .font(.body)
                                    .foregroundStyle(didCopyScannedPayload ? CurioSymbolMicroMotion.confirmGreen : .primary)
                                    .lineLimit(1)

                                Spacer(minLength: 8)
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if parsed.isStructured {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onOpenDecodedDetails(diag.resolvedSymbology)
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: parsed.kind.symbolName,
                                    title: "Decoded Details",
                                    trailingCount: parsed.totalFieldCount,
                                    showsChevron: true
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowBackground(Color(.secondarySystemGroupedBackground).opacity(0.84))

                    Section {
                        if let onApply = onApplyPayload {
                            Button {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                onApply(cleanCode, diag.resolvedSymbology)
                                onCloseAfterApply()
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: "checkmark.circle.fill",
                                    title: targetLabel.map { "Use for \($0)" } ?? "Use Barcode",
                                    tintBlue: true
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            if let matchedDoc {
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    onOpenMatchedDocument(matchedDoc)
                                } label: {
                                    CurioMobileSlideUpPickerRow(
                                        iconName: matchedCol?.iconName ?? "doc.text",
                                        title: "Open “\(displayTitle)”",
                                        tintBlue: true,
                                        showsChevron: true
                                    )
                                }
                                .buttonStyle(.plain)
                            } else if let prefCol = preferredCollection {
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    onSaveToPreferredCollection(prefCol, displayTitle, cleanCode, diag.resolvedSymbology)
                                } label: {
                                    CurioMobileSlideUpPickerRow(
                                        iconName: "square.and.pencil",
                                        title: "New Document in \(prefCol.name)",
                                        tintBlue: true
                                    )
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onSaveToStudio()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: didSaveToStudio ? "checkmark.circle.fill" : "barcode")
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(
                                            (matchedDoc == nil && preferredCollection == nil) ? Color.blue : Color.primary
                                        )
                                        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                                        .frame(width: 24)

                                    Text(didSaveToStudio ? "Saved in Studio" : "Save to Barcode")
                                        .font(.body)
                                        .foregroundStyle(
                                            (matchedDoc == nil && preferredCollection == nil) ? Color.blue : Color.primary
                                        )
                                        .lineLimit(1)

                                    Spacer(minLength: 8)
                                }
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onSaveToNote(displayTitle, cleanCode, diag.resolvedSymbology)
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: "note.text",
                                    title: "Save to Note",
                                    showsChevron: true
                                )
                            }
                            .buttonStyle(.plain)

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onSaveToDocument(displayTitle, cleanCode, diag.resolvedSymbology)
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: "doc.text",
                                    title: "Save to Document",
                                    showsChevron: true
                                )
                            }
                            .buttonStyle(.plain)

                            if let httpURLString {
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    onSaveToWebClips(displayTitle, httpURLString)
                                } label: {
                                    CurioMobileSlideUpPickerRow(
                                        iconName: "globe",
                                        title: "Save to Web Clips"
                                    )
                                }
                                .buttonStyle(.plain)

                                if let url = URL(string: httpURLString) {
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        onOpenExternalURL(url)
                                    } label: {
                                        CurioMobileSlideUpPickerRow(
                                            iconName: "safari",
                                            title: "Open Link"
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .listRowBackground(Color(.secondarySystemGroupedBackground).opacity(0.84))
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .navigationTitle("Scanned Barcode")
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onCancelScan()
                        }
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            onShare(diag.resolvedSymbology)
                        } label: {
                            CurioAppleToolbarIcon("square.and.arrow.up")
                        }
                        .disabled(cleanCode.isEmpty)
                        .accessibilityLabel("Share Barcode")
                    }
                }
                .navigationDestination(isPresented: $isShowingDetails) {
                    BarcodeStudioDetailEditorContentView(
                        store: store,
                        title: $editorTitle,
                        payload: $editorPayload,
                        notes: $editorNotes,
                        symbology: $editorSymbology,
                        generationOptions: $editorGenerationOptions,
                        timestamp: editorTimestamp,
                        isSavedInStudio: didSaveToStudio,
                        targetLabel: targetLabel,
                        isFocusedPickerMode: onApplyPayload != nil,
                        isKeyboardVisible: isKeyboardVisible,
                        preferredCollection: preferredCollection,
                        rendersOverBlurredBackdrop: true,
                        onShare: onShare,
                        onConfirmToolbar: onConfirmDetailsToolbar,
                        onOpenMatchedDocument: onOpenMatchedDocument,
                        onSaveToPreferredCollection: { col, resolvedSym in
                            onSaveToPreferredCollection(col, editorTitle, editorPayload, resolvedSym)
                        },
                        onSaveToStudio: onSaveToStudio,
                        onSaveToNote: { resolvedSym in
                            onSaveToNote(editorTitle, editorPayload, resolvedSym)
                        },
                        onSaveToDocument: { resolvedSym in
                            onSaveToDocument(editorTitle, editorPayload, resolvedSym)
                        },
                        onSaveToWebClips: { urlStr in
                            onSaveToWebClips(editorTitle, urlStr)
                        },
                        onOpenExternalURL: onOpenExternalURL,
                        onOpenDecodedDetails: onOpenDecodedDetails
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            UnevenRoundedRectangle(
                topLeadingRadius: 28,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 28,
                style: .continuous
            )
            .fill(.ultraThinMaterial)
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: 28,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 28,
                    style: .continuous
                )
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

enum MobileBarcodeScanURLHelper {
    static func normalizedHTTPURLString(from rawPayload: String) -> String? {
        let trimmed = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let comps = URLComponents(string: trimmed),
              let scheme = comps.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = comps.host,
              !host.isEmpty else {
            return nil
        }
        return trimmed
    }
}
