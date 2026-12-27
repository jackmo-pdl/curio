@preconcurrency import AVFoundation
import AppKit
import CurioCore
import SwiftUI
import TipKit
import UniformTypeIdentifiers
import Vision

// MARK: - 1. Minimalistic Liquid Glass Field Editor Card (`EditDocumentSheet`)

public struct MacBarcodeFieldEditorCard: View {
    public let title: String
    public let configuredSymbology: BarcodeSymbologyKind
    @Binding public var rawText: String
    public var onOpenStudio: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        title: String,
        configuredSymbology: BarcodeSymbologyKind,
        rawText: Binding<String>,
        onOpenStudio: @escaping () -> Void
    ) {
        self.title = title
        self.configuredSymbology = configuredSymbology
        self._rawText = rawText
        self.onOpenStudio = onOpenStudio
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Text(title)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(.primary)
                    .frame(minWidth: 84, idealWidth: 112, maxWidth: 146, alignment: .leading)

                TextField(
                    "",
                    text: $rawText,
                    prompt: Text("Enter code or link…").foregroundStyle(.secondary.opacity(0.55))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))

                Button("Barcode Studio") {
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        onOpenStudio()
                    }
                }
                .curioPillButton(prominent: true)
            }

            if !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CurioBarcodePreviewCard(
                    payload: rawText,
                    symbology: configuredSymbology,
                    displaySize: .compact,
                    showsActionRow: false,
                    onOpenInStudio: onOpenStudio
                )
            }
        }
    }
}

// MARK: - 2. macOS Liquid Glass 27 Barcode Studio Modal (`MacBarcodeStudioSheet` — Matched 1:1 to `SettingsModalSheet`)

public struct MacBarcodeStudioSheet: View {
    @Bindable var store: WorkspaceStore
    public let request: MacBarcodeStudioRequest
    public var preferredWidth: CGFloat = 532
    public var preferredHeight: CGFloat = 642
    public var isInlineTutorialPreview: Bool = false
    public var onCloseOverride: (() -> Void)? = nil

    private enum Subpage: Equatable {
        case formatOptions
        case scanMoreActions
        case documentLinkPicker
        case parsedDetails(payload: String, symbology: BarcodeSymbologyKind)
    }

    private enum GeneratorPreset: String, CaseIterable, Identifiable {
        case textOrLink = "Text or Link"
        case wifi = "Wi-Fi"
        case assetSKU = "Asset Label"
        case aamvaID = "AAMVA / ID"
        case gs1UDI = "GS1 / UDI"
        case documentLink = "Document Link"

        var id: String { rawValue }

        var symbolName: String {
            switch self {
            case .textOrLink: return "link"
            case .wifi: return "wifi"
            case .assetSKU: return "number"
            case .aamvaID: return "person.text.rectangle"
            case .gs1UDI: return "shippingbox"
            case .documentLink: return "doc.badge.arrow.up"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabPillNamespace

    @State private var selectedTab: MacBarcodeStudioRequest.Tab
    @State private var subpage: Subpage?
    @State private var isNavigatingForward: Bool = true

    // Scan & Slide-Up Card state
    @State private var scanInputText: String
    @State private var scannedSymbology: BarcodeSymbologyKind
    @State private var capturedScanBackdrop: NSImage?
    @State private var wasLiveCameraScanning: Bool = false
    @State private var detectedResults: [DetectedBarcodeResult] = []
    @State private var scanStatusText: String?
    @State private var showImageImporter: Bool = false
    @State private var isLiveCameraActive: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var selectedTargetCollectionID: UUID?
    @State private var didSaveCurrentScanToStudio: Bool = false
    @State private var activeSavedScanID: UUID?

    // Slide-Up Notes-Style Barcode Editor state
    @State private var isNotesEditorPresented: Bool = false
    @State private var editorBackLabel: String = "Scanner"
    @State private var editorBarcodeID: UUID?
    @State private var editorTitle: String = ""
    @State private var editorPayload: String = ""
    @State private var editorNotes: String = ""
    @State private var editorSymbology: BarcodeSymbologyKind = .auto
    @State private var editorQRCorrection: BarcodeQRCorrectionLevel = .medium
    @State private var editorGenerationOptions: BarcodeGenerationOptions = .standard
    @State private var editorTimestamp: Date = Date()
    @State private var editorIsSavedInStudio: Bool = false

    // Refined Create (Generator) state
    @State private var activePreset: GeneratorPreset = .textOrLink
    @State private var generatorTitle: String = ""
    @State private var generatorPayload: String
    @State private var generatorSymbology: BarcodeSymbologyKind
    @State private var isGeneratorContentExpanded: Bool = false
    @FocusState private var isGeneratorContentFocused: Bool
    @State private var generationOptions: BarcodeGenerationOptions = .standard
    @State private var didSaveGeneratedToStudio: Bool = false
    @State private var skuPrefix: String = "ITEM"
    @State private var skuCounter: Int = 101
    @State private var wifiSSID: String = ""
    @State private var wifiPassword: String = ""
    @State private var isWiFiPasswordRevealed: Bool = false
    @State private var aamvaDraft: AAMVACredentialDraft = AAMVACredentialDraft()
    @State private var gs1GTIN: String = "09501101530003"
    @State private var gs1Expiry: String = "280229"
    @State private var gs1Lot: String = "LOT101"
    @State private var gs1Serial: String = ""
    @State private var gs1UseDigitalLink: Bool = false

    // Saved Library & Destination Picker state
    @State private var savedItemsRefreshToken: Int = 0
    @State private var destinationPicker: MacBarcodeDestinationKind?
    @State private var toastBannerText: String?

    public init(
        store: WorkspaceStore,
        request: MacBarcodeStudioRequest,
        preferredWidth: CGFloat = 532,
        preferredHeight: CGFloat = 642,
        isInlineTutorialPreview: Bool = false,
        onCloseOverride: (() -> Void)? = nil
    ) {
        self.store = store
        self.request = request
        self.preferredWidth = preferredWidth
        self.preferredHeight = preferredHeight
        self.isInlineTutorialPreview = isInlineTutorialPreview
        self.onCloseOverride = onCloseOverride
        self._selectedTab = State(initialValue: request.initialTab)
        self._scanInputText = State(initialValue: request.initialPayload)
        self._scannedSymbology = State(
            initialValue: request.initialPayload.isEmpty
                ? .auto
                : (request.initialSymbology == .auto
                    ? BarcodeEngine.inferSymbology(for: request.initialPayload)
                    : request.initialSymbology)
        )
        self._generatorTitle = State(initialValue: request.initialTitle)
        self._editorTitle = State(initialValue: request.initialTitle)
        self._generatorPayload = State(initialValue: request.initialPayload.isEmpty ? "https://curiodb.app" : request.initialPayload)
        self._generatorSymbology = State(initialValue: request.initialSymbology)
    }

    private var headerTitle: String {
        switch subpage {
        case .none:
            return "Barcode Studio"
        case .formatOptions:
            return "Barcode Format"
        case .scanMoreActions:
            return "More Actions"
        case .documentLinkPicker:
            return "Link to Document"
        case .parsedDetails:
            return "Parsed Barcode"
        }
    }

    private var savedBarcodes: [SavedBarcodeItem] {
        _ = savedItemsRefreshToken
        return store.coreStore.loadSavedBarcodes()
    }

    public var body: some View {
        ZStack {
            if let backdrop = capturedScanBackdrop,
               selectedTab == .scan,
               !scanInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Image(nsImage: backdrop)
                    .resizable()
                    .scaledToFill()
                    .frame(width: preferredWidth, height: preferredHeight)
                    .blur(radius: 24, opaque: true)
                    .clipped()
                    .overlay(Color.black.opacity(0.28))
                    .allowsHitTesting(false)
            }

            if isNotesEditorPresented {
                MacBarcodeNotesEditorView(
                    store: store,
                    title: $editorTitle,
                    payload: $editorPayload,
                    notes: $editorNotes,
                    symbology: $editorSymbology,
                    qrCorrection: $editorQRCorrection,
                    timestamp: editorTimestamp,
                    isSavedInStudio: editorIsSavedInStudio,
                    backLabel: editorBackLabel,
                    onClose: {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                            isNotesEditorPresented = false
                        }
                    },
                    onSaveToStudio: {
                        persistEditorBarcodeToStudio()
                    },
                    onChooseDestination: { dest in
                        destinationPicker = dest
                    },
                    onExportPNG: { diag in
                        exportBarcodePNG(diag: diag)
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(20)
            } else if let activeSubpage = subpage {
                subpageScrollView(activeSubpage)
                    .id(String(describing: activeSubpage))
                    .transition(.curioSubpagePush(isForward: isNavigatingForward, reduceMotion: reduceMotion))
            } else {
                rootScrollView
                    .transition(.curioSubpagePush(isForward: isNavigatingForward, reduceMotion: reduceMotion))
            }

            if let toastBannerText {
                VStack {
                    Text(toastBannerText)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7.5)
                        .background(Color.black.opacity(0.80), in: Capsule())
                        .padding(.top, 56)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(40)
                .allowsHitTesting(false)
            }
        }
        .frame(width: preferredWidth, height: preferredHeight)
        .clipped()
        .onDrop(of: [.image, .fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedProviders(providers)
        }
        .onAppear {
            if selectedTargetCollectionID == nil {
                selectedTargetCollectionID = store.activeCollection?.containerKind == .collection
                    ? store.activeCollection?.id
                    : store.rootCollections.first?.id
            }
            if !store.isOnboardingTutorialActive {
                CurioTipKitCoordinator.markBarcodeStudioUsed()
            }
        }
        .fileImporter(
            isPresented: $showImageImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                decodeImageData(data, sourceLabel: url.lastPathComponent)
            }
        }
        .sheet(item: $destinationPicker) { dest in
            MacBarcodeDestinationPickerSheet(
                store: store,
                destination: dest,
                onCompleted: { msg in
                    showStudioToast(msg)
                }
            )
        }
        .curioMacTutorialModalGuide(
            store: store,
            step: .generateBarcode,
            title: store.tourCoordinator.activeInterestBlueprint.barcodeModalTitle,
            instruction: "Click Use Barcode below."
        )
    }

    // MARK: - Unified 52pt Header Bar

    private var studioHeaderBar: some View {
        HStack(spacing: 10) {
            if let currentSub = subpage {
                Button {
                    navigateBack(from: currentSub)
                } label: {
                    CurioMacToolbarIcon("chevron.backward")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Back")
                .accessibilityLabel("Back")
            } else {
                Button {
                    isLiveCameraActive = false
                    if let onCloseOverride {
                        onCloseOverride()
                    } else {
                        dismiss()
                    }
                } label: {
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Close")
                .accessibilityLabel("Close Barcode Studio")
                .keyboardShortcut(.cancelAction)
            }

            Text(headerTitle)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)

            Spacer()

            if subpage == nil {
                compactHeaderModePill
            }

            CurioHeaderInfoButton(
                title: "Barcode Studio",
                summary: CurioBarcodeFriendlyCopy.infoGuideSummary,
                steps: CurioBarcodeFriendlyCopy.infoGuideSteps
            )
        }
        .padding(.horizontal, 20)
        .frame(height: 52)
    }

    private var compactHeaderModePill: some View {
        let count = savedBarcodes.count
        let tabs: [(tab: MacBarcodeStudioRequest.Tab, title: String)] = [
            (.scan, "Scan"),
            (.generate, "Create"),
            (.saved, count > 0 ? "Saved (\(count))" : "Saved")
        ]

        return HStack(spacing: 2) {
            ForEach(tabs, id: \.tab) { item in
                let isSelected = (selectedTab == item.tab)
                Button {
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        if item.tab != .scan {
                            isLiveCameraActive = false
                        }
                        selectedTab = item.tab
                    }
                } label: {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Color.accentColor : .primary.opacity(0.82))
                        .padding(.horizontal, 11)
                        .frame(height: 24)
                        .background {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.13))
                                    .matchedGeometryEffect(id: "macBarcodeModePill", in: tabPillNamespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .curioLiquidGlassCapsule(interactive: true)
    }

    // MARK: - Root Studio Scroll View

    private var rootScrollView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                switch selectedTab {
                case .scan:
                    scanRootContent
                case .generate:
                    createRootContent
                case .saved:
                    MacBarcodeSavedLibraryView(
                        store: store,
                        savedItems: savedBarcodes,
                        onSelectItem: { item in
                            openNotesEditor(for: item, backLabel: "Saved")
                        },
                        onDeleteItem: { id in
                            try? store.coreStore.deleteSavedBarcode(id: id)
                            savedItemsRefreshToken &+= 1
                            showStudioToast("Removed saved barcode.")
                        },
                        onStartScan: {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                selectedTab = .scan
                            }
                        },
                        onStartCreate: {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                selectedTab = .generate
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        NSApp.keyWindow?.makeFirstResponder(nil)
                    }
            )
        }
        .curioFluidScroll { studioHeaderBar }
    }

    // MARK: - Root Tab 1: Visual Intelligence Camera / Drop Stage + Slide-Up Scan Result Card

    private var scanRootContent: some View {
        let activeCode = scanInputText.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasActiveScan = !activeCode.isEmpty

        return VStack(alignment: .leading, spacing: 12) {
            ZStack {
                // 1. Live Camera, Blurred Captured Scan Frame, or Rich Dark Viewfinder Backdrop
                if let backdrop = capturedScanBackdrop, hasActiveScan {
                    Image(nsImage: backdrop)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .blur(radius: 22, opaque: true)
                        .clipped()
                        .overlay(Color.black.opacity(0.26))
                } else if isLiveCameraActive && !hasActiveScan {
                    MacLiveBarcodeCameraView { payload, sym, frame in
                        completeScanRecognition(payload: payload, symbology: sym, capturedImage: frame, fromLiveCamera: true)
                    }
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.08, green: 0.10, blue: 0.14),
                            Color(red: 0.13, green: 0.15, blue: 0.21),
                            Color(red: 0.07, green: 0.08, blue: 0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .blur(radius: hasActiveScan ? 18 : 0, opaque: true)
                }

                // 2. Center Reticle (When Waiting) OR Full-Stage Slide-Up Result Modal (When Scanned)
                if hasActiveScan {
                    macSlideUpScannedResultCard(activeCode: activeCode)
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    CurioBarcodeCornerBracketsShape(cornerRadius: 18, armLength: 28)
                        .stroke(
                            Color(hex: "#FFD60A"),
                            style: StrokeStyle(lineWidth: 3.0, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: 248, height: 136)
                        .shadow(color: .black.opacity(0.34), radius: 6, y: 2)
                        .offset(y: -26)
                        .allowsHitTesting(false)

                    VStack {
                        Spacer()
                        macCameraStageBottomDock
                            .padding(.bottom, 16)
                            .transition(.opacity)
                    }
                }
            }
            .frame(height: hasActiveScan ? 472 : 336)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? Color.accentColor : Color.primary.opacity(0.12),
                        lineWidth: isDropTargeted ? 2.0 : 0.85
                    )
            )

            // Quick Manual Barcode / Link Entry Card
            CurioFormCard {
                HStack(spacing: 12) {
                    CurioSettingsBadgeIcon(systemName: "barcode", colorHex: "#8E8E93")

                    TextField(
                        "",
                        text: $scanInputText,
                        prompt: Text("Or type a barcode, ISBN, UPC, or link…").foregroundStyle(.secondary.opacity(0.55))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .onChange(of: scanInputText) { _, nextVal in
                        let clean = nextVal.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !clean.isEmpty {
                            scannedSymbology = BarcodeEngine.inferSymbology(for: clean)
                            didSaveCurrentScanToStudio = false
                            activeSavedScanID = nil
                        }
                    }

                    if hasActiveScan {
                        Button("More…") {
                            pushSubpage(.scanMoreActions)
                        }
                        .curioPillButton(compact: true)

                        Button {
                            cancelCurrentMacScan()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(.tertiary)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear code")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .padding(.vertical, 7)
            }

            studioFooterCaption(
                scanStatusText ?? "Tip: Drag and drop a photo or screenshot directly onto the viewfinder."
            )
        }
    }

    private var macCameraStageBottomDock: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "barcode.viewfinder")
                    .font(.system(size: 13.5, weight: .semibold))
                Text(isLiveCameraActive ? "Point Camera at Barcode or QR Code" : "Drop Image or Choose Source Below")
                    .font(.system(size: 12.5, weight: .medium))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .environment(\.colorScheme, .dark)
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8))

            HStack(spacing: 10) {
                Button {
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        isLiveCameraActive.toggle()
                    }
                } label: {
                    Label(isLiveCameraActive ? "Stop Camera" : "Use Camera", systemImage: "camera.viewfinder")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(
                            Capsule().fill(isLiveCameraActive ? Color(hex: "#FF3B30") : Color(hex: "#007AFF"))
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    showImageImporter = true
                } label: {
                    Label("Choose Image", systemImage: "photo")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(.ultraThinMaterial, in: Capsule())
                        .environment(\.colorScheme, .dark)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    scanFromClipboard()
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(.ultraThinMaterial, in: Capsule())
                        .environment(\.colorScheme, .dark)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func macSlideUpScannedResultCard(activeCode: String) -> some View {
        let diag = BarcodeEngine.validate(payload: activeCode, symbology: scannedSymbology)
        let matches = store.coreStore.findDocumentsMatchingBarcode(activeCode)
        let matchedDoc = matches.first
        let cardTitle: String = {
            if let doc = matchedDoc {
                let fields = store.fieldsByCollection[doc.collectionID] ?? []
                return doc.primaryTitle(fields: fields)
            }
            return SavedBarcodeItem.suggestedTitle(for: activeCode, symbology: diag.resolvedSymbology)
        }()
        let parsed = BarcodePayloadParser.parse(activeCode, symbology: diag.resolvedSymbology)
        let subtitle: String? = {
            if let doc = matchedDoc,
               let col = store.collections.first(where: { $0.id == doc.collectionID }) {
                return "Matched in \(col.name)"
            }
            if parsed.isStructured {
                return parsed.kind.displayName
            }
            return nil
        }()

        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(cardTitle)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                Button {
                    cancelCurrentMacScan()
                } label: {
                    Text("Cancel")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 11)
                        .frame(height: 27)
                        .background(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.07), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            CurioBarcodePreviewCard(
                payload: activeCode,
                symbology: diag.resolvedSymbology,
                displaySize: .compact,
                showsActionRow: false,
                containerCornerRadius: 18,
                containerPadding: 8
            )

            Button {
                openNotesEditorForCurrentScan()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: diag.resolvedSymbology.isTwoDimensional ? "qrcode" : "barcode")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("Details & Content")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05))
                )
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            if let onApply = request.onApplyPayload {
                HStack(spacing: 10) {
                    Button {
                        openNotesEditorForCurrentScan()
                    } label: {
                        Text("Edit")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06))
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        onApply(activeCode, diag.resolvedSymbology)
                        dismiss()
                    } label: {
                        Text("Use Barcode")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.accentColor)
                            )
                    }
                    .buttonStyle(.plain)
                }
            } else {
                VStack(spacing: 0) {
                    macScanActionRow(
                        icon: didSaveCurrentScanToStudio ? "checkmark" : "barcode",
                        title: didSaveCurrentScanToStudio ? "Saved in Studio" : "Save to Barcode",
                        showsChevron: false
                    ) {
                        quickSaveCurrentScanToStudio()
                    }
                    Divider().padding(.leading, 36)
                    macScanActionRow(icon: "note.text", title: "Save to Note", showsChevron: true) {
                        destinationPicker = .note(
                            title: cardTitle,
                            payload: activeCode,
                            notes: "",
                            symbology: diag.resolvedSymbology
                        )
                    }
                    Divider().padding(.leading, 36)
                    macScanActionRow(icon: "doc.text", title: "Save to Document", showsChevron: true) {
                        destinationPicker = .document(
                            title: cardTitle,
                            payload: activeCode,
                            notes: "",
                            symbology: diag.resolvedSymbology
                        )
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.13 : 0.075), lineWidth: 0.75)
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.regularMaterial)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.09), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.20), radius: 16, y: 6)
    }

    private func macScanActionRow(
        icon: String,
        title: String,
        showsChevron: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Root Tab 2: Refined Card-Based Barcode Generator (`Create`)

    private var createRootContent: some View {
        let diag = BarcodeEngine.validate(payload: generatorPayload, symbology: generatorSymbology, options: generationOptions)
        let formatBadgeText = CurioBarcodeFriendlyCopy.friendlyTitle(for: generatorSymbology)
        let resolvedTitle = generatorTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? SavedBarcodeItem.suggestedTitle(for: generatorPayload, symbology: diag.resolvedSymbology)
            : generatorTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 14) {
            // Card 1: Hero Live Barcode Stage Card (only the barcode type underneath the image)
            CurioBarcodePreviewCard(
                payload: generatorPayload,
                symbology: generatorSymbology,
                qrCorrectionLevel: generationOptions.qrCorrectionLevel,
                generationOptions: generationOptions,
                displaySize: isInlineTutorialPreview ? .compact : .standard,
                showsActionRow: false,
                containerCornerRadius: 22,
                containerPadding: 14,
                rendersOuterCardChrome: true
            )

            // Card 2: Format Picker, Preset Pills & Clean Content Inputs
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    Text("FORMAT")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 8)

                    Button {
                        pushSubpage(.formatOptions)
                    } label: {
                        HStack(spacing: 5) {
                            Text(formatBadgeText)
                                .font(.system(size: 12, weight: .semibold))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(GeneratorPreset.allCases) { preset in
                            let isSelected = (activePreset == preset)
                            Button {
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    activePreset = preset
                                    didSaveGeneratedToStudio = false
                                    switch preset {
                                    case .textOrLink:
                                        if generatorPayload.hasPrefix("WIFI:") || generatorPayload.hasPrefix("curio://") || BarcodeAAMVACodec.looksLikeAAMVA(generatorPayload) {
                                            generatorPayload = "https://curiodb.app"
                                        }
                                        generatorSymbology = .auto
                                    case .wifi:
                                        generatorSymbology = .qr
                                        if !wifiSSID.isEmpty {
                                            generatorPayload = BarcodeEngine.makeWiFiPayload(ssid: wifiSSID, password: wifiPassword)
                                        }
                                    case .assetSKU:
                                        generatorSymbology = .code128
                                        generatorPayload = BarcodeEngine.generateSequentialSKU(prefix: skuPrefix, sequenceNumber: skuCounter, digitCount: 5)
                                    case .aamvaID:
                                        syncAAMVAPresetPayload()
                                    case .gs1UDI:
                                        syncGS1PresetPayload()
                                    case .documentLink:
                                        generatorSymbology = .qr
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: preset.symbolName)
                                        .font(.system(size: 11.5, weight: .semibold))
                                    Text(preset.rawValue)
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .foregroundStyle(isSelected ? .white : .primary)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? Color(hex: "#007AFF") : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.055))
                                )
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 1)
                }
                .curioSmoothScrollFade(axes: .horizontal, fadeLength: 26)

                // Optional Label / Title Row
                VStack(alignment: .leading, spacing: 4) {
                    Text("LABEL / TITLE")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextField(
                        "",
                        text: $generatorTitle,
                        prompt: Text("Name (e.g. Studio Wi-Fi, Shelf Tag)…").foregroundStyle(.secondary.opacity(0.55))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                    )
                }

                generatorPresetInputsView
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.05) : Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
            )

            // Bottom 2 Large, Clear Capsule Buttons (`Share & Export` + `Save Barcode` / `Use Barcode`)
            HStack(spacing: 10) {
                Menu {
                    Button {
                        guard diag.isValid else { return }
                        CurioBarcodeClipboardHelper.copyPNG(
                            payload: diag.normalizedPayload,
                            symbology: diag.resolvedSymbology,
                            qrCorrectionLevel: generationOptions.qrCorrectionLevel,
                            options: generationOptions
                        )
                        showStudioToast("Copied barcode image.")
                    } label: {
                        Label("Copy Barcode Image", systemImage: "doc.on.doc")
                    }
                    .disabled(!diag.isValid)

                    Button {
                        guard diag.isValid else { return }
                        CurioBarcodeClipboardHelper.copyText(diag.normalizedPayload)
                        showStudioToast("Copied code text.")
                    } label: {
                        Label("Copy Code Text", systemImage: "text.quote")
                    }
                    .disabled(!diag.isValid)

                    Button {
                        exportBarcodePNG(diag: diag)
                    } label: {
                        Label("Save PNG Image…", systemImage: "square.and.arrow.down")
                    }
                    .disabled(!diag.isValid)

                    Divider()

                    Button {
                        destinationPicker = .note(
                            title: resolvedTitle,
                            payload: diag.normalizedPayload,
                            notes: "",
                            symbology: diag.resolvedSymbology
                        )
                    } label: {
                        Label("Add to Note…", systemImage: "note.text.badge.plus")
                    }
                    .disabled(!diag.isValid)

                    Button {
                        destinationPicker = .document(
                            title: resolvedTitle,
                            payload: diag.normalizedPayload,
                            notes: "",
                            symbology: diag.resolvedSymbology
                        )
                    } label: {
                        Label("Add to Document…", systemImage: "folder.badge.plus")
                    }
                    .disabled(!diag.isValid)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Share & Send")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07))
                    )
                    .contentShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .disabled(!diag.isValid)

                if let onApply = request.onApplyPayload {
                    Button {
                        guard diag.isValid else { return }
                        onApply(diag.normalizedPayload, generatorSymbology)
                        dismiss()
                    } label: {
                        Text("Use Barcode")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                Capsule().fill(diag.isValid ? Color(hex: "#007AFF") : Color.gray.opacity(0.35))
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!diag.isValid)
                    .curioTutorialTarget(
                        store.isTutorialStepActive(.generateBarcode),
                        step: .generateBarcode,
                        id: "macUseBarcodeButton",
                        shape: .capsule,
                        priority: 52,
                        insetPadding: 3
                    )
                } else {
                    Button {
                        guard diag.isValid else { return }
                        if let saved = try? store.coreStore.upsertSavedBarcode(
                            title: resolvedTitle,
                            payload: diag.normalizedPayload,
                            notesMarkdown: "",
                            symbology: diag.resolvedSymbology,
                            qrCorrectionLevel: generationOptions.qrCorrectionLevel,
                            generationOptions: generationOptions
                        ) {
                            savedItemsRefreshToken &+= 1
                            didSaveGeneratedToStudio = true
                            openNotesEditor(for: saved, backLabel: "Create")
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: didSaveGeneratedToStudio ? "checkmark" : "bookmark.fill")
                                .font(.system(size: 12, weight: .bold))
                            Text(didSaveGeneratedToStudio ? "Saved in Studio" : "Save Barcode")
                                .font(.system(size: 13.5, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            Capsule().fill(
                                !diag.isValid
                                    ? Color.gray.opacity(0.35)
                                    : (didSaveGeneratedToStudio ? Color(hex: "#34C759") : Color(hex: "#007AFF"))
                            )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!diag.isValid)
                }
            }
        }
        .background(
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                }
        )
    }

    @ViewBuilder
    private var generatorPresetInputsView: some View {
        switch activePreset {
        case .textOrLink:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("BARCODE CONTENT")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 6)

                    if !generatorPayload.isEmpty {
                        let lineCount = max(1, generatorPayload.components(separatedBy: .newlines).count)
                        Text(lineCount > 1 ? "\(lineCount) lines, \(generatorPayload.count) chars" : "\(generatorPayload.count) chars")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }

                    Button {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            isGeneratorContentExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isGeneratorContentExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(isGeneratorContentExpanded ? "Compact" : "Larger")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(Color(hex: "#007AFF"))
                        .padding(.horizontal, 8)
                        .frame(height: 21)
                        .background(Color(hex: "#007AFF").opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    if !generatorPayload.isEmpty {
                        Button {
                            generatorPayload = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.tertiary)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Clear barcode content")
                        .accessibilityLabel("Clear barcode content")
                    }
                }

                ZStack(alignment: .topLeading) {
                    if generatorPayload.isEmpty {
                        Text("Type or paste barcode data, links, or multiple lines (press Return for new lines)…")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(.secondary.opacity(0.55))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 11)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $generatorPayload)
                        .focused($isGeneratorContentFocused)
                        .font(.system(size: 13, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .frame(minHeight: isGeneratorContentExpanded ? 220 : (isInlineTutorialPreview ? 72 : 116))
                        .onChange(of: generatorPayload) { _, next in
                            didSaveGeneratedToStudio = false
                            if next.contains("\n"), generatorSymbology != .auto, !generatorSymbology.isTwoDimensional {
                                generatorSymbology = .qr
                            }
                        }
                }
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(
                            isGeneratorContentFocused
                                ? Color(hex: "#007AFF").opacity(0.45)
                                : Color.primary.opacity(0.08),
                            lineWidth: isGeneratorContentFocused ? 1.15 : 0.75
                        )
                )
            }

        case .wifi:
            VStack(alignment: .leading, spacing: 8) {
                TextField("", text: $wifiSSID, prompt: Text("Wi-Fi Network Name (SSID)").foregroundStyle(.secondary.opacity(0.55)))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .accessibilityLabel("Wi-Fi Network Name")
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                    )
                    .onChange(of: wifiSSID) { _, nextSSID in
                        let trimmed = nextSSID.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        generatorSymbology = .qr
                        generatorPayload = BarcodeEngine.makeWiFiPayload(ssid: trimmed, password: wifiPassword)
                        if generatorTitle.isEmpty { generatorTitle = "Wi-Fi (\(trimmed))" }
                    }

                HStack(spacing: 8) {
                    Group {
                        if isWiFiPasswordRevealed {
                            TextField("", text: $wifiPassword, prompt: Text("Password").foregroundStyle(.secondary.opacity(0.55)))
                                .accessibilityLabel("Wi-Fi Password")
                        } else {
                            SecureField("", text: $wifiPassword, prompt: Text("Password").foregroundStyle(.secondary.opacity(0.55)))
                                .accessibilityLabel("Wi-Fi Password")
                        }
                    }
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .onChange(of: wifiPassword) { _, nextPass in
                        let trimmed = wifiSSID.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        generatorSymbology = .qr
                        generatorPayload = BarcodeEngine.makeWiFiPayload(ssid: trimmed, password: nextPass)
                    }

                    Button {
                        withAnimation(CurioSymbolMicroMotion.revealSpring) {
                            isWiFiPasswordRevealed.toggle()
                        }
                    } label: {
                        Image(systemName: isWiFiPasswordRevealed ? "eye.slash" : "eye")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .curioEyeRevealTransition()
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isWiFiPasswordRevealed ? "Hide Wi-Fi password" : "Show Wi-Fi password")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                )
            }

        case .assetSKU:
            HStack(spacing: 10) {
                TextField("", text: $skuPrefix, prompt: Text("Prefix (ITEM)").foregroundStyle(.secondary.opacity(0.55)))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, design: .monospaced))
                    .accessibilityLabel("SKU Prefix")
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                    )
                    .onChange(of: skuPrefix) { _, nextPrefix in
                        generatorSymbology = .code128
                        generatorPayload = BarcodeEngine.generateSequentialSKU(prefix: nextPrefix, sequenceNumber: skuCounter, digitCount: 5)
                    }

                Button("Next #\(skuCounter + 1)") {
                    skuCounter &+= 1
                    generatorSymbology = .code128
                    generatorPayload = BarcodeEngine.generateSequentialSKU(prefix: skuPrefix, sequenceNumber: skuCounter, digitCount: 5)
                    didSaveGeneratedToStudio = false
                }
                .curioPillButton(prominent: true)
            }

        case .aamvaID:
            MacBarcodeAAMVAPresetInputsView(draft: $aamvaDraft) {
                syncAAMVAPresetPayload()
            }

        case .gs1UDI:
            MacBarcodeGS1PresetInputsView(
                gtin: $gs1GTIN,
                expirationYYMMDD: $gs1Expiry,
                lotNumber: $gs1Lot,
                serialNumber: $gs1Serial,
                useDigitalLinkURL: $gs1UseDigitalLink
            ) {
                syncGS1PresetPayload()
            }

        case .documentLink:
            Button {
                pushSubpage(.documentLinkPicker)
            } label: {
                HStack {
                    Image(systemName: "doc.badge.arrow.up")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    Text("Choose Collection Document…")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9.5)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                )
                .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Progressive-Disclosure Subpages

    private func subpageScrollView(_ activeSubpage: Subpage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                switch activeSubpage {
                case .formatOptions:
                    formatOptionsSubpage
                case .scanMoreActions:
                    scanMoreActionsSubpage
                case .documentLinkPicker:
                    documentLinkPickerSubpage
                case .parsedDetails(let payload, let sym):
                    MacBarcodeParsedDetailsContentView(
                        store: store,
                        payload: payload,
                        symbology: sym,
                        onStatusMessage: { msg in
                            showStudioToast(msg)
                        },
                        onCompletedDismiss: {
                            popToRoot()
                        }
                    )
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        NSApp.keyWindow?.makeFirstResponder(nil)
                    }
            )
        }
        .curioFluidScroll { studioHeaderBar }
    }

    private var formatOptionsSubpage: some View {
        MacBarcodeFormatOptionsSubpageView(
            payload: generatorPayload,
            symbology: $generatorSymbology,
            options: $generationOptions
        )
    }

    private func syncAAMVAPresetPayload() {
        didSaveGeneratedToStudio = false
        generatorSymbology = .pdf417
        generationOptions.pdf417 = .aamvaDefault
        generatorPayload = BarcodeAAMVACodec.buildPayload(from: aamvaDraft)
    }

    private func syncGS1PresetPayload() {
        didSaveGeneratedToStudio = false
        if gs1UseDigitalLink {
            if generatorSymbology != .dataMatrix {
                generatorSymbology = .qr
            }
        } else if generatorSymbology != .dataMatrix {
            generatorSymbology = .gs1_128
        }
        generatorPayload = BarcodeEngine.makeGS1PresetPayload(
            gtin: gs1GTIN,
            expirationYYMMDD: gs1Expiry,
            lotNumber: gs1Lot,
            serialNumber: gs1Serial,
            useDigitalLinkURL: gs1UseDigitalLink
        )
    }

    private var documentLinkPickerSubpage: some View {
        let docs: [(doc: DocumentRecord, title: String, col: CollectionSchema)] = store.orderedDocumentIDs.prefix(40).compactMap { id in
            guard let doc = store.documentsByID[id],
                  let col = store.collections.first(where: { $0.id == doc.collectionID }),
                  col.containerKind == .collection,
                  store.isCollectionUnlocked(col) else { return nil }
            let fields = store.fieldsByCollection[col.id] ?? []
            return (doc, doc.primaryTitle(fields: fields), col)
        }

        return VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader("Choose a Document")
            CurioFormCard {
                if docs.isEmpty {
                    Text("No unlocked documents available.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .padding(14)
                } else {
                    ForEach(Array(docs.enumerated()), id: \.element.doc.id) { idx, item in
                        studioNavigationRow(
                            icon: item.col.iconName,
                            hex: item.col.accentHex,
                            title: item.title,
                            trailingValue: item.col.name
                        ) {
                            store.coreStore.syncDocumentBarcodesToSavedStudio(documentID: item.doc.id)
                            savedItemsRefreshToken &+= 1
                            generatorSymbology = .qr
                            generatorTitle = item.title
                            generatorPayload = BarcodeEngine.makeCurioDocumentDeepLink(
                                documentID: item.doc.id,
                                collectionID: item.doc.collectionID
                            )
                            popToRoot()
                        }
                        if idx < docs.count - 1 {
                            Divider().padding(.leading, 54)
                        }
                    }
                }
            }
        }
    }

    private var scanMoreActionsSubpage: some View {
        let activeCode = scanInputText.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetCols = store.collections.filter { $0.containerKind == .collection && store.isCollectionUnlocked($0) }

        return VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
            if !targetCols.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Save to Collection")
                    CurioFormCard {
                        CurioFormControlRow("Collection") {
                            Picker("Collection", selection: $selectedTargetCollectionID) {
                                ForEach(targetCols) { col in
                                    Text(col.name).tag(Optional(col.id))
                                }
                            }
                            .labelsHidden()
                        }
                        CurioFormDivider()
                        studioActionControlRow(
                            icon: "plus.circle.fill",
                            hex: "#007AFF",
                            title: "Create New Document",
                            buttonTitle: "Create",
                            prominent: true
                        ) {
                            createNewDocumentFromBarcode(activeCode)
                        }
                    }
                }
            }

            CurioFormCard {
                studioNavigationRow(
                    icon: "qrcode",
                    hex: "#5856D6",
                    title: "Open in Create Mode"
                ) {
                    generatorPayload = activeCode
                    generatorSymbology = BarcodeEngine.inferSymbology(for: activeCode)
                    selectedTab = .generate
                    popToRoot()
                }

                Divider().padding(.leading, 54)

                studioActionControlRow(
                    icon: "note.text.badge.plus",
                    hex: "#FF9500",
                    title: "Add to Note…",
                    buttonTitle: "Choose"
                ) {
                    let sym = BarcodeEngine.inferSymbology(for: activeCode)
                    destinationPicker = .note(
                        title: SavedBarcodeItem.suggestedTitle(for: activeCode, symbology: sym),
                        payload: activeCode,
                        notes: "",
                        symbology: sym
                    )
                }

                Divider().padding(.leading, 54)

                studioActionControlRow(
                    icon: "doc.on.doc.fill",
                    hex: "#34C759",
                    title: "Copy Code Text",
                    buttonTitle: "Copy"
                ) {
                    CurioBarcodeClipboardHelper.copyText(activeCode)
                    showStudioToast("Copied \(activeCode).")
                    popToRoot()
                }
            }

            if detectedResults.count > 1 {
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Codes Found in Image")
                    CurioFormCard {
                        ForEach(Array(detectedResults.enumerated()), id: \.element.id) { idx, det in
                            CurioFormCheckmarkRow(
                                det.payload,
                                subtitle: CurioBarcodeFriendlyCopy.friendlyTitle(for: det.symbology),
                                iconName: det.symbology.symbolName,
                                isSelected: scanInputText == det.payload
                            ) {
                                scanInputText = det.payload
                                scannedSymbology = det.symbology
                                generatorPayload = det.payload
                                generatorSymbology = det.symbology
                                popToRoot()
                            }
                            if idx < detectedResults.count - 1 {
                                CurioFormDivider(leadingInset: 48)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Settings-Matched Row Builders & Navigation

    private func studioNavigationRow(
        icon: String,
        hex: String,
        title: String,
        trailingValue: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: icon, colorHex: hex)
                Text(title)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let trailingValue, !trailingValue.isEmpty {
                    Text(trailingValue)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .curioInteractiveRowStyle()
    }

    private func studioActionControlRow(
        icon: String,
        hex: String,
        title: String,
        buttonTitle: String,
        prominent: Bool = false,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            CurioSettingsBadgeIcon(systemName: icon, colorHex: hex)
            Text(title)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Button(buttonTitle, action: action)
                .curioPillButton(prominent: prominent)
                .disabled(disabled)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
    }

    private func studioFooterCaption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .padding(.top, -4)
    }

    private func pushSubpage(_ next: Subpage) {
        isNavigatingForward = true
        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
            subpage = next
        }
    }

    private func popToRoot() {
        isNavigatingForward = false
        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
            subpage = nil
        }
    }

    private func navigateBack(from current: Subpage) {
        _ = current
        popToRoot()
    }

    // MARK: - Slide-Up Notes Editor & Studio Persistence Helpers

    private func openNotesEditorForCurrentScan() {
        guard !scanInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let savedID = activeSavedScanID,
           let existing = savedBarcodes.first(where: { $0.id == savedID }) {
            openNotesEditor(for: existing, backLabel: "Scanner")
            return
        }
        let resolvedSym = scannedSymbology == .auto ? BarcodeEngine.inferSymbology(for: scanInputText) : scannedSymbology
        let clean = BarcodeEngine.normalizePreservingControlStructureIfNeeded(scanInputText, symbology: resolvedSym, options: generationOptions)
        let parsed = BarcodePayloadParser.parse(clean, symbology: resolvedSym)
        editorBarcodeID = nil
        editorTitle = SavedBarcodeItem.suggestedTitle(for: clean, symbology: resolvedSym)
        editorPayload = clean
        editorNotes = parsed.isStructured ? parsed.formattedMarkdown(includeHeading: true) : ""
        editorSymbology = resolvedSym
        editorQRCorrection = generationOptions.qrCorrectionLevel
        editorGenerationOptions = generationOptions
        editorTimestamp = Date()
        editorIsSavedInStudio = false
        editorBackLabel = "Scanner"
        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
            isNotesEditorPresented = true
        }
    }

    private func openNotesEditor(for item: SavedBarcodeItem, backLabel: String) {
        editorBarcodeID = item.id
        editorTitle = item.title
        editorPayload = item.payload
        editorNotes = item.notesMarkdown
        editorSymbology = item.symbology
        editorQRCorrection = item.qrCorrectionLevel
        editorGenerationOptions = item.generationOptions
        editorTimestamp = item.updatedAt
        editorIsSavedInStudio = true
        editorBackLabel = backLabel
        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
            isNotesEditorPresented = true
        }
    }

    private func quickSaveCurrentScanToStudio() {
        guard !scanInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let sym = scannedSymbology == .auto ? BarcodeEngine.inferSymbology(for: scanInputText) : scannedSymbology
        let clean = BarcodeEngine.normalizePreservingControlStructureIfNeeded(scanInputText, symbology: sym, options: generationOptions)
        let parsed = BarcodePayloadParser.parse(clean, symbology: sym)
        if let saved = try? store.coreStore.upsertSavedBarcode(
            id: activeSavedScanID,
            title: SavedBarcodeItem.suggestedTitle(for: clean, symbology: sym),
            payload: clean,
            notesMarkdown: parsed.isStructured ? parsed.formattedMarkdown(includeHeading: true) : "",
            symbology: sym,
            qrCorrectionLevel: generationOptions.qrCorrectionLevel,
            generationOptions: generationOptions
        ) {
            activeSavedScanID = saved.id
            didSaveCurrentScanToStudio = true
            savedItemsRefreshToken &+= 1
            showStudioToast("Saved to Barcode Studio.")
        }
    }

    private func persistEditorBarcodeToStudio() {
        guard !editorPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let sym = editorSymbology == .auto ? BarcodeEngine.inferSymbology(for: editorPayload) : editorSymbology
        var opts = editorGenerationOptions
        opts.qrCorrectionLevel = editorQRCorrection
        let clean = BarcodeEngine.normalizePreservingControlStructureIfNeeded(editorPayload, symbology: sym, options: opts)
        if let saved = try? store.coreStore.upsertSavedBarcode(
            id: editorBarcodeID,
            title: editorTitle,
            payload: clean,
            notesMarkdown: editorNotes,
            symbology: sym,
            qrCorrectionLevel: editorQRCorrection,
            generationOptions: opts
        ) {
            editorBarcodeID = saved.id
            editorTitle = saved.title
            editorTimestamp = saved.updatedAt
            editorIsSavedInStudio = true
            if scanInputText.trimmingCharacters(in: .whitespacesAndNewlines) == clean.trimmingCharacters(in: .whitespacesAndNewlines) {
                activeSavedScanID = saved.id
                didSaveCurrentScanToStudio = true
            }
            savedItemsRefreshToken &+= 1
            showStudioToast("Saved in Barcode Studio.")
        }
    }

    private func showStudioToast(_ message: String) {
        withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
            toastBannerText = message
        }
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ]
        )
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_900_000_000)
            if toastBannerText == message {
                withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                    toastBannerText = nil
                }
            }
        }
    }

    // MARK: - Decode, Export & Workspace Helpers

    private func cancelCurrentMacScan() {
        let shouldResumeCamera = wasLiveCameraScanning
        withAnimation(.spring(duration: 0.34, bounce: 0.0)) {
            scanInputText = ""
            scanStatusText = nil
            capturedScanBackdrop = nil
            wasLiveCameraScanning = false
            didSaveCurrentScanToStudio = false
            activeSavedScanID = nil
            if shouldResumeCamera {
                isLiveCameraActive = true
            }
        }
    }

    private func completeScanRecognition(
        payload: String,
        symbology: BarcodeSymbologyKind,
        capturedImage: NSImage? = nil,
        fromLiveCamera: Bool = false
    ) {
        let statusAnnouncement = "Scanned \(CurioBarcodeFriendlyCopy.shortTitle(for: symbology)): \(payload)"
        withAnimation(.spring(duration: 0.36, bounce: 0.0)) {
            scanInputText = payload
            scannedSymbology = symbology
            generatorPayload = payload
            generatorSymbology = symbology
            if let capturedImage {
                capturedScanBackdrop = capturedImage
            }
            wasLiveCameraScanning = fromLiveCamera
            isLiveCameraActive = false
            didSaveCurrentScanToStudio = false
            activeSavedScanID = nil
            scanStatusText = statusAnnouncement
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: statusAnnouncement,
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ]
        )
    }

    private func decodeImageData(_ data: Data, sourceLabel: String) {
        let photo = NSImage(data: data)
        let found = BarcodeEngine.detectBarcodes(in: data)
        detectedResults = found
        if let first = found.first {
            if let layout = first.pdf417Layout {
                generationOptions.pdf417 = layout.asPDF417Options
            }
            completeScanRecognition(payload: first.payload, symbology: first.symbology, capturedImage: photo, fromLiveCamera: false)
            if found.count > 1 {
                scanStatusText = "Found \(found.count) codes in \(sourceLabel) — click More… to switch."
            }
        } else {
            capturedScanBackdrop = nil
            scanStatusText = "No barcode found in \(sourceLabel)."
        }
    }

    private func scanFromClipboard() {
        let pb = NSPasteboard.general
        if let imgData = pb.data(forType: .png) ?? pb.data(forType: .tiff) {
            decodeImageData(imgData, sourceLabel: "clipboard image")
            return
        }
        if let rawStr = pb.string(forType: .string), !rawStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let sym = BarcodeEngine.inferSymbology(for: rawStr)
            let str = BarcodeEngine.normalizePreservingControlStructureIfNeeded(rawStr, symbology: sym)
            completeScanRecognition(payload: str, symbology: sym)
            scanStatusText = "Pasted from clipboard."
            return
        }
        scanStatusText = "Copy an image or barcode text first."
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        guard let first = providers.first else { return false }
        if first.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            first.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data else { return }
                Task { @MainActor in
                    self.selectedTab = .scan
                    self.decodeImageData(data, sourceLabel: "dropped image")
                }
            }
            return true
        }
        if first.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            first.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let resolvedURL: URL? = {
                    if let url = item as? URL { return url }
                    if let data = item as? Data { return URL(dataRepresentation: data, relativeTo: nil) }
                    return nil
                }()
                guard let url = resolvedURL, let imgData = try? Data(contentsOf: url) else { return }
                Task { @MainActor in
                    self.selectedTab = .scan
                    self.decodeImageData(imgData, sourceLabel: url.lastPathComponent)
                }
            }
            return true
        }
        return false
    }

    private func createNewDocumentFromBarcode(_ code: String) {
        guard let colID = selectedTargetCollectionID ?? store.rootCollections.first?.id,
              let col = store.collections.first(where: { $0.id == colID }) else {
            return
        }
        isLiveCameraActive = false
        dismiss()
        store.selectCollection(col.id)
        store.beginNewDocumentSheet(in: col.id)
        if var session = store.documentEditorSession {
            let fields = store.fieldsByCollection[col.id] ?? []
            if let barcodeField = fields.first(where: { $0.kind == .barcode })
                ?? fields.first(where: {
                    let lower = $0.name.lowercased()
                    return lower.contains("barcode") || lower.contains("isbn") || lower.contains("upc") || lower.contains("sku")
                }) {
                session.draftDocument.values[barcodeField.id] = .text(code)
            } else if let titleField = fields.first(where: \.isPrimaryTitle) {
                session.draftDocument.values[titleField.id] = .text(code)
            }
            store.documentEditorSession = session
        }
    }

    private func exportBarcodePNG(diag: BarcodeValidationDiagnosis) {
        guard diag.isValid,
              let pngData = BarcodeEngine.renderPNGData(
                  payload: diag.normalizedPayload,
                  symbology: diag.resolvedSymbology,
                  qrCorrectionLevel: generationOptions.qrCorrectionLevel,
                  options: generationOptions,
                  targetPixelWidth: 1400
              ) else {
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        let safeStem = diag.normalizedPayload
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
            .prefix(32)
        panel.nameFieldStringValue = "curio-\(diag.resolvedSymbology.rawValue)-\(safeStem.isEmpty ? "barcode" : String(safeStem)).png"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try pngData.write(to: url, options: .atomic)
                store.alertBannerMessage = "Saved \(url.lastPathComponent)."
            } catch {
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - 3. Live Mac AVCapture + Vision Frame Barcode Scanner

private struct MacLiveBarcodeCameraView: NSViewRepresentable {
    var onRecognized: (String, BarcodeSymbologyKind, NSImage?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onRecognized: onRecognized)
    }

    func makeNSView(context: Context) -> CameraHostNSView {
        let view = CameraHostNSView()
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: CameraHostNSView, context: Context) {}

    static func dismantleNSView(_ nsView: CameraHostNSView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class CameraHostNSView: NSView {
        let previewLayer = AVCaptureVideoPreviewLayer()
        let statusLabel = NSTextField(labelWithString: "Starting camera…")

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer?.backgroundColor = NSColor.black.cgColor
            previewLayer.videoGravity = .resizeAspectFill
            layer?.addSublayer(previewLayer)

            statusLabel.textColor = .white
            statusLabel.alignment = .center
            statusLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
            statusLabel.translatesAutoresizingMaskIntoConstraints = false
            addSubview(statusLabel)
            NSLayoutConstraint.activate([
                statusLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
                statusLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
                statusLabel.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -24)
            ])
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layout() {
            super.layout()
            previewLayer.frame = bounds
        }
    }

    final class Coordinator: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
        private let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "com.curiodb.mac.barcodescanner")
        private let consensusTracker = BarcodeMultiFrameConsensusTracker()
        private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
        private let onRecognized: (String, BarcodeSymbologyKind, NSImage?) -> Void
        private var didDeliver = false
        private var missedFrames = 0

        init(onRecognized: @escaping (String, BarcodeSymbologyKind, NSImage?) -> Void) {
            self.onRecognized = onRecognized
        }

        @MainActor
        func attach(to view: CameraHostNSView) {
            view.previewLayer.session = session
            let auth = AVCaptureDevice.authorizationStatus(for: .video)
            switch auth {
            case .authorized:
                startCapture(on: view)
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    Task { @MainActor in
                        if granted {
                            self.startCapture(on: view)
                        } else {
                            view.statusLabel.stringValue = "Camera permission off — drop or choose an image instead."
                        }
                    }
                }
            default:
                view.statusLabel.stringValue = "Enable camera access in System Settings → Privacy & Security."
            }
        }

        @MainActor
        private func startCapture(on view: CameraHostNSView) {
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                view.statusLabel.stringValue = "No camera found — drop or choose an image instead."
                return
            }
            view.statusLabel.isHidden = true
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            session.beginConfiguration()
            if session.canSetSessionPreset(.hd1920x1080) {
                session.sessionPreset = .hd1920x1080
            }
            if session.canAddInput(input) { session.addInput(input) }
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
            queue.async { [session] in
                session.startRunning()
            }
        }

        func stop() {
            queue.async { [session] in
                if session.isRunning {
                    session.stopRunning()
                }
            }
        }

        func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
            guard !didDeliver, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let runStage2 = (missedFrames >= 5 && missedFrames % 5 == 0)
            let hits = BarcodeVisionDetector.detectBarcodes(
                in: pixelBuffer,
                runStage2PreDetectorOnMiss: runStage2
            )
            guard !hits.isEmpty else {
                missedFrames &+= 1
                return
            }
            guard let confirmed = consensusTracker.ingestFrameObservations(hits) else { return }
            didDeliver = true
            let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
            let capturedNSImage: NSImage? = {
                guard let cg = ciContext.createCGImage(ciImage, from: ciImage.extent) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }()
            session.stopRunning()
            let recognizedPayload = confirmed.payload
            let recognizedSymbology = confirmed.symbology
            Task { @MainActor in
                self.onRecognized(recognizedPayload, recognizedSymbology, capturedNSImage)
            }
        }
    }
}

// MARK: - 4. Liquid Glass 27 Mac Notebook Create / Edit Sheet & Document Linked Notes Card

public struct MacNotebookEditorSheet: View {
    @Bindable var store: WorkspaceStore
    public let existingNotebook: CollectionSchema?

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var subtitle: String
    @State private var iconName: String
    @State private var accentHex: String
    @State private var isLocked: Bool

    private static let iconChoices: [String] = [
        "book.pages", "note.text", "checklist", "lightbulb",
        "bookmark", "graduationcap", "terminal", "archivebox"
    ]
    private static let colorChoices: [String] = [
        "#FF9500", "#007AFF", "#34C759", "#AF52DE", "#FF2D55", "#5856D6", "#00C7BE"
    ]

    public init(store: WorkspaceStore, existingNotebook: CollectionSchema? = nil) {
        self.store = store
        self.existingNotebook = existingNotebook
        self._name = State(initialValue: existingNotebook?.name ?? "")
        self._subtitle = State(initialValue: existingNotebook?.subtitle ?? "")
        self._iconName = State(initialValue: existingNotebook?.iconName ?? "book.pages")
        self._accentHex = State(initialValue: existingNotebook?.accentHex ?? "#007AFF")
        self._isLocked = State(initialValue: existingNotebook?.isLocked ?? false)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    CurioFormLabeledTextFieldRow("Name", text: $name, prompt: "Field Notes, Research…", isRequired: true)
                    CurioFormDivider()
                    CurioFormLabeledTextFieldRow("Subtitle", text: $subtitle, prompt: "Description")
                }

                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Appearance")
                    CurioFormCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                ForEach(Self.iconChoices, id: \.self) { sym in
                                    Button {
                                        iconName = sym
                                    } label: {
                                        Image(systemName: sym)
                                            .font(.system(size: 14, weight: .semibold))
                                            .frame(width: 32, height: 32)
                                            .background(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .fill(iconName == sym ? Color(hex: accentHex).opacity(0.2) : Color.primary.opacity(0.05))
                                            )
                                            .foregroundStyle(iconName == sym ? Color(hex: accentHex) : .primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            HStack(spacing: 10) {
                                ForEach(Self.colorChoices, id: \.self) { hex in
                                    Button {
                                        accentHex = hex
                                    } label: {
                                        Circle()
                                            .fill(Color(hex: hex))
                                            .frame(width: 22, height: 22)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(Color.white, lineWidth: accentHex == hex ? 2.5 : 0)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                    }
                }

                if existingNotebook == nil {
                    CurioFormCard {
                        CurioFormToggleRow(
                            "Protect with Touch ID & Encryption",
                            isOn: $isLocked,
                            iconName: "lock.shield.fill",
                            iconColor: Color(hex: "#007AFF"),
                            subtitle: "Encrypts note bodies until unlocked."
                        )
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            HStack(spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .keyboardShortcut(.cancelAction)

                Text(existingNotebook == nil ? "New Notebook" : "Edit Notebook")
                    .font(CurioTypography.sheetTitle)

                Spacer()

                Button(existingNotebook == nil ? "Create" : "Save") {
                    commitNotebook()
                }
                .curioPillButton(prominent: true)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
        .curioFlexibleSheetFrame(idealWidth: 456, idealHeight: 420)
    }

    private func commitNotebook() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if var existing = existingNotebook {
            existing.name = trimmed
            existing.subtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.iconName = iconName
            existing.accentHex = accentHex
            existing.updatedAt = Date()
            try? store.coreStore.updateCollection(existing)
            store.invalidateCachedSidebarDocumentSnapshots()
            dismiss()
        } else {
            if let created = try? store.coreStore.createNotebook(
                name: trimmed,
                subtitle: subtitle,
                iconName: iconName,
                accentHex: accentHex,
                isLocked: isLocked
            ) {
                store.invalidateCachedSidebarDocumentSnapshots()
                store.selectCollection(created.id)
            }
            dismiss()
        }
    }
}

public struct MacDocumentLinkedNotesCard: View {
    @Bindable var store: WorkspaceStore
    public let document: DocumentRecord

    public init(store: WorkspaceStore, document: DocumentRecord) {
        self.store = store
        self.document = document
    }

    public var body: some View {
        let linkedNotes = store.coreStore.notesMentioningDocument(document.id)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(
                    linkedNotes.isEmpty ? "Notes" : "Mentioned in Notes (\(linkedNotes.count))",
                    systemImage: "note.text"
                )
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)

                Spacer()

                Button("New Linked Note") {
                    store.createLinkedNote(for: document)
                }
                .curioPillButton(compact: true)
                .curioTutorialTarget(
                    store.isTutorialStepActive(.addLinkedNote),
                    step: .addLinkedNote,
                    id: "macNewLinkedNoteButton",
                    shape: .capsule,
                    priority: 45,
                    insetPadding: 3
                )
            }

            if !linkedNotes.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(linkedNotes.enumerated()), id: \.element.id) { idx, note in
                        let payload = store.coreStore.readNotePayload(for: note)
                        let snippet = CurioNoteMarkdownEngine.cleanPreviewSnippet(from: payload.bodyMarkdown, maxLength: 88)
                        let containerName = store.collections.first(where: { $0.id == note.collectionID })?.name ?? "Notes"

                        Button {
                            store.navigateToDocument(id: note.id)
                        } label: {
                            HStack(spacing: 12) {
                                CurioSettingsBadgeIcon(systemName: "note.text", colorHex: "#FF9500")
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(payload.title)
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(snippet.isEmpty ? containerName : "\(containerName) — \(snippet)")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.forward")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .curioInteractiveRowStyle()

                        if idx < linkedNotes.count - 1 {
                            Divider().padding(.leading, 54)
                        }
                    }
                }
                .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
            }
        }
    }
}

/// Dedicated whole-pill clickable button for linked documents in Note headers:
/// avoids `.buttonStyle(.plain)` + nested interactive `_NSGlassEffectView` hit-test dead zones so clicking
/// ANYWHERE inside the capsule (padding, borders, icon, text, gaps, or arrow) triggers navigation immediately.
struct MacNoteLinkedDocumentPillButton: View {
    let iconName: String
    let displayTitle: String
    let collectionName: String?
    let helpText: String
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                Text(displayTitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)

                if let collectionName, !collectionName.isEmpty {
                    Text(collectionName)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.accentColor.opacity(0.85))
            }
            .allowsHitTesting(false)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        Color.accentColor.opacity(
                            isHovered
                                ? (colorScheme == .dark ? 0.22 : 0.145)
                                : (colorScheme == .dark ? 0.145 : 0.088)
                        )
                    )
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        Color.accentColor.opacity(isHovered ? 0.34 : 0.20),
                        lineWidth: 0.85
                    )
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
        .contentShape(Capsule(style: .continuous))
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}
