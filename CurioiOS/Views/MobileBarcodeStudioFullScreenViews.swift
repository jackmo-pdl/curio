import AVFoundation
import CurioCore
import PhotosUI
import SwiftUI
import UIKit
import Vision
import VisionKit

// MARK: - Full-Screen Visual Intelligence Barcode Studio, Slide-Up Scan Card, Notes-Style Editor & Refined Generator

public struct MobileBarcodeStudioSheet: View {
    private enum GeneratorPreset: String, CaseIterable, Identifiable {
        case textOrLink = "Text or Link"
        case wifi = "Wi-Fi"
        case assetSKU = "Asset Label"
        case documentLink = "Document Link"

        var id: String { rawValue }

        var symbolName: String {
            switch self {
            case .textOrLink: return "link"
            case .wifi: return "wifi"
            case .assetSKU: return "number"
            case .documentLink: return "doc.badge.arrow.up"
            }
        }
    }

    fileprivate enum DestinationPickerKind: Identifiable {
        case note(title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind)
        case document(title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind)

        var id: String {
            switch self {
            case .note(_, let p, _, _): return "note-\(p)"
            case .document(_, let p, _, _): return "doc-\(p)"
            }
        }
    }

    @Bindable var store: MobileWorkspaceStore
    public let request: MobileBarcodeStudioRequest

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var topTabNamespace

    @State private var selectedTab: MobileBarcodeStudioRequest.Tab
    @State private var cameraAuthStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var isTorchOn: Bool = false

    // Live Scan & Slide-Up Card State
    @State private var scannedCode: String
    @State private var scannedSymbology: BarcodeSymbologyKind
    @State private var capturedPhotoBackdrop: UIImage?
    @State private var showPhotoLibraryPicker: Bool = false
    @State private var pickedPhotoItem: PhotosPickerItem?
    @State private var showQuickCodeEntryAlert: Bool = false
    @State private var quickCodeInput: String = ""
    @State private var didSaveCurrentScanToStudio: Bool = false
    @State private var activeSavedScanID: UUID?

    // Full-Screen Notes-Style Barcode Editor State
    @State private var isNotesEditorPresented: Bool = false
    @State private var editorBarcodeID: UUID?
    @State private var editorTitle: String = ""
    @State private var editorPayload: String = ""
    @State private var editorNotes: String = ""
    @State private var editorSymbology: BarcodeSymbologyKind = .auto
    @State private var editorQRCorrection: BarcodeQRCorrectionLevel = .medium
    @State private var editorTimestamp: Date = Date()
    @State private var editorIsSavedInStudio: Bool = false
    @State private var isEditorPayloadExpanded: Bool = false
    @FocusState private var isEditorPayloadFocused: Bool
    @FocusState private var isEditorNotesFocused: Bool

    // Refined Generator State
    @State private var activePreset: GeneratorPreset = .textOrLink
    @State private var generatorTitle: String = ""
    @State private var generatorPayload: String
    @State private var generatorSymbology: BarcodeSymbologyKind
    @State private var isGeneratorContentExpanded: Bool = false
    @FocusState private var isGeneratorContentFocused: Bool
    @State private var qrCorrection: BarcodeQRCorrectionLevel = .medium
    @State private var wifiSSID: String = ""
    @State private var wifiPassword: String = ""
    @State private var skuPrefix: String = "ITEM"
    @State private var skuCounter: Int = 101
    @State private var showFormatPickerSheet: Bool = false
    @State private var formatInfoPopoverKind: BarcodeSymbologyKind?
    @State private var showDocDeepLinkPickerSheet: Bool = false
    @State private var destinationPicker: DestinationPickerKind?
    @State private var parsedDetailsRequest: MobileParsedBarcodeRequest?
    @State private var sharePayload: MobileSharePayload?
    @State private var toastBannerText: String?

    public init(store: MobileWorkspaceStore, request: MobileBarcodeStudioRequest) {
        self.store = store
        self.request = request
        self._selectedTab = State(initialValue: request.initialTab)
        self._scannedCode = State(initialValue: request.initialPayload)
        self._scannedSymbology = State(
            initialValue: request.initialPayload.isEmpty
                ? .auto
                : (request.initialSymbology == .auto ? BarcodeEngine.inferSymbology(for: request.initialPayload) : request.initialSymbology)
        )
        self._generatorPayload = State(initialValue: request.initialPayload.isEmpty ? "https://curiodb.app" : request.initialPayload)
        self._generatorSymbology = State(initialValue: request.initialSymbology)
    }

    private var canRunLiveCamera: Bool {
        AVCaptureDevice.default(for: .video) != nil
            && cameraAuthStatus == .authorized
            && selectedTab == .scan
            && !isNotesEditorPresented
            && capturedPhotoBackdrop == nil
    }

    private var deviceHasTorch: Bool {
        guard let device = AVCaptureDevice.default(for: .video) else { return false }
        return device.hasTorch
    }

    public var body: some View {
        ZStack {
            if isNotesEditorPresented {
                fullScreenBarcodeNotesEditor
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .bottom).combined(with: .opacity)
                    ))
                    .zIndex(20)
            } else {
                ZStack(alignment: .top) {
                    switch selectedTab {
                    case .scan:
                        fullScreenCameraScanStage
                    case .generate:
                        refinedGeneratorStage
                    case .saved:
                        savedBarcodesStage
                    }

                    topFloatingStudioChrome
                        .zIndex(10)
                }
            }

            if let toastBannerText {
                VStack {
                    Text(toastBannerText)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color.black.opacity(0.78), in: Capsule())
                        .padding(.top, 64)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(40)
                .allowsHitTesting(false)
            }
        }
        .preferredColorScheme(selectedTab == .scan && !isNotesEditorPresented ? .dark : nil)
        .onAppear {
            if cameraAuthStatus == .notDetermined {
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    Task { @MainActor in
                        cameraAuthStatus = granted ? .authorized : .denied
                    }
                }
            }
        }
        .onDisappear {
            setTorch(false)
        }
        .photosPicker(isPresented: $showPhotoLibraryPicker, selection: $pickedPhotoItem, matching: .images)
        .onChange(of: pickedPhotoItem) { _, nextItem in
            guard let nextItem else { return }
            Task { @MainActor in
                if let data = try? await nextItem.loadTransferable(type: Data.self) {
                    handleScannedImageData(data)
                }
                pickedPhotoItem = nil
            }
        }
        .alert("Enter Barcode or Link", isPresented: $showQuickCodeEntryAlert) {
            TextField("Code, ISBN, UPC, or https://…", text: $quickCodeInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {
                quickCodeInput = ""
            }
            Button("Scan") {
                let clean = quickCodeInput.trimmingCharacters(in: .whitespacesAndNewlines)
                quickCodeInput = ""
                guard !clean.isEmpty else { return }
                presentScannedPayload(clean, symbology: BarcodeEngine.inferSymbology(for: clean))
            }
        }
        .sheet(isPresented: $showFormatPickerSheet) {
            generatorFormatPickerSheet
        }
        .sheet(isPresented: $showDocDeepLinkPickerSheet) {
            documentDeepLinkPickerSheet
        }
        .sheet(item: $destinationPicker) { dest in
            MobileBarcodeDestinationPickerSheet(
                store: store,
                destination: dest,
                onCompleted: { message in
                    showStudioToast(message)
                }
            )
        }
        .sheet(item: $parsedDetailsRequest) { req in
            MobileBarcodeParsedDetailsSheet(
                store: store,
                request: req,
                onInsertIntoEditor: { markdown in
                    let trimmedExisting = editorNotes.trimmingCharacters(in: .whitespacesAndNewlines)
                    editorNotes = trimmedExisting.isEmpty ? markdown : (trimmedExisting + "\n\n" + markdown)
                },
                onStatusMessage: { msg in
                    showStudioToast(msg)
                }
            )
        }
        .sheet(item: $sharePayload) { payload in
            MobileActivityShareSheet(payload: payload)
        }
    }

    // MARK: - Top Floating Liquid Glass Chrome (`✕` · `Scan | Create | Saved` · `Paste/Torch`)

    private var topFloatingStudioChrome: some View {
        let isCameraTab = (selectedTab == .scan)
        let savedCount = store.coreStore.loadSavedBarcodes().count

        return HStack(spacing: 10) {
            Button {
                CurioMobileKeyboardDismisser.dismiss()
                setTorch(false)
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isCameraTab ? .white : .primary)
                    .frame(width: 40, height: 40)
                    .background {
                        if isCameraTab {
                            Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                        } else {
                            Circle().fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06))
                        }
                    }
                    .overlay(
                        Circle().strokeBorder(isCameraTab ? Color.white.opacity(0.20) : Color.primary.opacity(0.08), lineWidth: 0.75)
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Barcode Studio")

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                ForEach(MobileBarcodeStudioRequest.Tab.allCases) { tab in
                    let isSelected = (selectedTab == tab)
                    let title: String = {
                        switch tab {
                        case .scan: return "Scan"
                        case .generate: return "Create"
                        case .saved: return savedCount > 0 ? "Saved (\(savedCount))" : "Saved"
                        }
                    }()
                    Button {
                        CurioMobileKeyboardDismisser.dismiss()
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                            selectedTab = tab
                        }
                    } label: {
                        Text(title)
                            .font(.footnote.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(
                                isCameraTab
                                    ? (isSelected ? Color.black : Color.white.opacity(0.90))
                                    : (isSelected ? Color.accentColor : Color.primary)
                            )
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(
                                            isCameraTab
                                                ? Color.white
                                                : Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.14)
                                        )
                                        .matchedGeometryEffect(id: "studioTopModePill", in: topTabNamespace)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3.5)
            .background {
                if isCameraTab {
                    Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                } else {
                    Capsule().fill(.ultraThinMaterial)
                }
            }
            .overlay(
                Capsule().strokeBorder(isCameraTab ? Color.white.opacity(0.18) : Color.primary.opacity(0.09), lineWidth: 0.75)
            )

            Spacer(minLength: 4)

            Menu {
                Button {
                    pasteFromClipboardAndScan()
                } label: {
                    Label("Paste Code or Image", systemImage: "doc.on.clipboard")
                }

                Button {
                    quickCodeInput = scannedCode
                    showQuickCodeEntryAlert = true
                } label: {
                    Label("Type Code Manually…", systemImage: "keyboard")
                }

                if deviceHasTorch && selectedTab == .scan {
                    Divider()
                    Button {
                        setTorch(!isTorchOn)
                    } label: {
                        Label(isTorchOn ? "Turn Off Flashlight" : "Turn On Flashlight", systemImage: isTorchOn ? "flashlight.off.fill" : "flashlight.on.fill")
                    }
                }
            } label: {
                Image(systemName: isTorchOn ? "flashlight.on.fill" : "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isTorchOn ? Color(hex: "#FFD60A") : (isCameraTab ? .white : .primary))
                    .frame(width: 40, height: 40)
                    .background {
                        if isCameraTab {
                            Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                        } else {
                            Circle().fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06))
                        }
                    }
                    .overlay(
                        Circle().strokeBorder(isCameraTab ? Color.white.opacity(0.20) : Color.primary.opacity(0.08), lineWidth: 0.75)
                    )
                    .contentShape(Circle())
            }
            .accessibilityLabel("Scanner Options")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - Mode 1: Full-Screen Visual Intelligence Camera View + Slide-Up Scan Result Card

    private var fullScreenCameraScanStage: some View {
        let hasActiveScan = !scannedCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return ZStack {
            // 1. True Full-Bleed Edge-to-Edge Camera or Photo Viewfinder Backdrop (Ignores ALL Safe Areas)
            Group {
                if let photo = capturedPhotoBackdrop {
                    GeometryReader { bgGeo in
                        Image(uiImage: photo)
                            .resizable()
                            .scaledToFill()
                            .frame(width: bgGeo.size.width, height: bgGeo.size.height)
                            .clipped()
                            .overlay(Color.black.opacity(hasActiveScan ? 0.28 : 0.12))
                    }
                } else if canRunLiveCamera {
                    CurioFullBleedLiveBarcodeCameraView(
                        symbologies: CurioFullBleedLiveBarcodeCameraView.allStudioSymbologies,
                        isPaused: hasActiveScan
                    ) { code, sym in
                        presentScannedPayload(code, symbology: sym)
                    }
                    .overlay(Color.black.opacity(hasActiveScan ? 0.24 : 0.04))
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.09, green: 0.095, blue: 0.12),
                            Color(red: 0.14, green: 0.13, blue: 0.15),
                            Color(red: 0.07, green: 0.075, blue: 0.095)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        RadialGradient(
                            colors: [Color(hex: "#FFD60A").opacity(0.10), Color.clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 260
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            // 2 & 3. Full-Frame Centered Reticle, Pin Badge, and Slide-Up Result Card / Camera Shutter Dock
            GeometryReader { geo in
                let reticleWidth = min(304, max(220, geo.size.width - 72))
                let reticleHeight = round(reticleWidth * 0.68)

                ZStack {
                    if hasActiveScan {
                        VStack {
                            Spacer()
                                .frame(height: max(108, geo.size.height * 0.22))

                            ZStack {
                                Circle()
                                    .fill(.ultraThinMaterial)
                                    .environment(\.colorScheme, .dark)
                                    .frame(width: 58, height: 58)
                                    .overlay(
                                        Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                                    )
                                    .shadow(color: .black.opacity(0.28), radius: 14, y: 6)

                                Image(systemName: "doc.text.viewfinder")
                                    .font(.system(size: 24, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            .onTapGesture {
                                openNotesEditorForCurrentScan()
                            }

                            Spacer()
                        }
                        .frame(maxWidth: .infinity)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                    } else {
                        VStack(spacing: 18) {
                            VisualIntelligenceCornerReticleShape(cornerRadius: 24, armLength: 36)
                                .stroke(
                                    Color(hex: "#FFD60A"),
                                    style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
                                )
                                .frame(width: reticleWidth, height: reticleHeight)
                                .shadow(color: .black.opacity(0.35), radius: 8, y: 2)

                            if cameraAuthStatus == .denied {
                                Button {
                                    if let url = URL(string: UIApplication.openSettingsURLString) {
                                        UIApplication.shared.open(url)
                                    }
                                } label: {
                                    Label("Allow Camera in Settings", systemImage: "camera.fill")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 9)
                                        .background(.ultraThinMaterial, in: Capsule())
                                        .environment(\.colorScheme, .dark)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .offset(y: -28)
                    }

                    VStack {
                        Spacer()

                        if hasActiveScan {
                            slideUpScannedResultCard
                                .frame(maxWidth: 540)
                                .padding(.horizontal, 14)
                                .padding(.bottom, max(12, geo.safeAreaInsets.bottom > 0 ? 8 : 16))
                                .transition(
                                    .asymmetric(
                                        insertion: .move(edge: .bottom).combined(with: .opacity),
                                        removal: .move(edge: .bottom).combined(with: .opacity)
                                    )
                                )
                        } else {
                            cameraBottomControlsDock
                                .padding(.bottom, max(18, geo.safeAreaInsets.bottom > 0 ? 10 : 22))
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var cameraBottomControlsDock: some View {
        VStack(spacing: 22) {
            // Floating Translucent Status Pill (`Scan Barcode or QR Code` — matching `Scan Food Label` pill)
            Button {
                quickCodeInput = ""
                showQuickCodeEntryAlert = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 15, weight: .semibold))
                    Text(canRunLiveCamera ? "Scan Barcode or QR Code" : "Tap to Enter or Scan Code")
                        .font(.subheadline.weight(.medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .environment(\.colorScheme, .dark)
                .overlay(
                    Capsule().strokeBorder(Color.white.opacity(0.26), lineWidth: 0.85)
                )
                .shadow(color: .black.opacity(0.24), radius: 10, y: 4)
            }
            .buttonStyle(.plain)

            // Symmetrical 3-Control Bottom Camera Dock (`Create` · `Shutter` · `Photos`)
            HStack(spacing: 40) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                        selectedTab = .generate
                    }
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(.ultraThinMaterial)
                                .environment(\.colorScheme, .dark)
                                .frame(width: 48, height: 48)
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8))
                            Image(systemName: "qrcode")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(.white)
                        }
                        Text("Create")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .frame(width: 66)
                }
                .buttonStyle(.plain)

                // Tactile Center Camera Shutter Button
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    if let clipImg = UIPasteboard.general.image, let png = clipImg.pngData(), !BarcodeEngine.detectBarcodes(in: png).isEmpty {
                        handleScannedImageData(png)
                    } else if !canRunLiveCamera {
                        showPhotoLibraryPicker = true
                    } else {
                        quickCodeInput = ""
                        showQuickCodeEntryAlert = true
                    }
                } label: {
                    ZStack {
                        Circle()
                            .strokeBorder(Color.white.opacity(0.88), lineWidth: 3.5)
                            .frame(width: 74, height: 74)
                        Circle()
                            .fill(Color(red: 0.96, green: 0.95, blue: 0.93))
                            .frame(width: 60, height: 60)
                            .shadow(color: .black.opacity(0.22), radius: 4, y: 1)
                    }
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Capture Barcode")

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showPhotoLibraryPicker = true
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(.ultraThinMaterial)
                                .environment(\.colorScheme, .dark)
                                .frame(width: 48, height: 48)
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8))
                            Image(systemName: "photo.badge.magnifyingglass")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(.white)
                        }
                        Text("Photos")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .frame(width: 66)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Slide-Up Frosted Scan Result Card (Modeled Directly After Right Screen of Example)

    private var slideUpScannedResultCard: some View {
        let cleanCode = scannedCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let diag = BarcodeEngine.validate(payload: cleanCode, symbology: scannedSymbology)
        let parsed = BarcodePayloadParser.parse(cleanCode, symbology: diag.resolvedSymbology)
        let matches = cleanCode.isEmpty ? [] : store.coreStore.findDocumentsMatchingBarcode(cleanCode)
        let matchedDoc = matches.first
        let cardTitle: String = {
            if let doc = matchedDoc {
                return doc.primaryTitle(fields: store.fields(for: doc.collectionID))
            }
            return SavedBarcodeItem.suggestedTitle(for: cleanCode, symbology: diag.resolvedSymbology)
        }()
        let subtitle: String = {
            if let doc = matchedDoc,
               let col = store.collections.first(where: { $0.id == doc.collectionID }) {
                return "Matched in \(col.name) · Tap card to edit"
            }
            if parsed.isStructured {
                return "\(parsed.kind.displayName) · Tap card to open editor"
            }
            return "\(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology)) · Tap card to open editor"
        }()

        return VStack(alignment: .leading, spacing: 14) {
            // Subtle top grabber bar indicating slide-up expansion
            Capsule()
                .fill(Color.primary.opacity(0.18))
                .frame(width: 38, height: 4.5)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, -2)

            // Header Row: Bold Title + Subtitle + `Scan Again` pill
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(cardTitle)
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                        scannedCode = ""
                        capturedPhotoBackdrop = nil
                        didSaveCurrentScanToStudio = false
                        activeSavedScanID = nil
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.bold))
                        Text("Rescan")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.86), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            // Inset Summary Bar (`Code` · Monospaced Payload)
            HStack(spacing: 8) {
                Text("Code:")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 6)

                Text(cleanCode)
                    .font(.system(.footnote, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(
                Capsule()
                    .fill(Color.white.opacity(colorScheme == .dark ? 0.10 : 0.72))
            )

            // Progressive-Disclosure Parsed Fields Row (AAMVA ID, ISBN, GS1, Boarding Pass, vCard, Wi-Fi, etc.)
            if parsed.isStructured {
                MobileParsedBarcodeDisclosureRow(parsed: parsed) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    parsedDetailsRequest = MobileParsedBarcodeRequest(
                        payload: cleanCode,
                        symbology: diag.resolvedSymbology,
                        canInsertIntoActiveEditor: false
                    )
                }
            }

            // 3 Vibrant Pill Badges (Matching the 3 colorful metric pills in the example)
            HStack(spacing: 9) {
                studioMetricPill(
                    caption: "Format",
                    value: CurioBarcodeFriendlyCopy.shortTitle(for: diag.resolvedSymbology),
                    colors: [Color(hex: "#FF5E7E"), Color(hex: "#FF2D55")]
                )

                studioMetricPill(
                    caption: "Type",
                    value: parsed.kind.shortBadgeTitle,
                    colors: [Color(hex: "#5AC8FA"), Color(hex: "#5856D6")]
                )

                studioMetricPill(
                    caption: "Workspace",
                    value: matches.isEmpty ? "New" : "\(matches.count) Found",
                    colors: [Color(hex: "#C76BFF"), Color(hex: "#AF52DE")]
                )
            }

            // 2 Large, Clear Bottom Capsule Buttons (`Open & Edit` + `Save Barcode` / `Use Barcode`)
            HStack(spacing: 10) {
                Button {
                    openNotesEditorForCurrentScan()
                } label: {
                    Text("Open & Edit")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(
                            Capsule()
                                .fill(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.92))
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                if let onApply = request.onApplyPayload {
                    Button {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onApply(cleanCode, diag.resolvedSymbology)
                        dismiss()
                    } label: {
                        Text("Use Barcode")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(Capsule().fill(Color(hex: "#007AFF")))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        quickSaveCurrentScanToStudio()
                    } label: {
                        HStack(spacing: 5) {
                            if didSaveCurrentScanToStudio {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                            }
                            Text(didSaveCurrentScanToStudio ? "Saved in Studio" : "Save Barcode")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(
                            Capsule().fill(didSaveCurrentScanToStudio ? Color(hex: "#34C759") : Color(hex: "#007AFF"))
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(.regularMaterial)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.18 : 0.65), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.26), radius: 22, y: 10)
        .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .onTapGesture {
            openNotesEditorForCurrentScan()
        }
        .gesture(
            DragGesture(minimumDistance: 18)
                .onEnded { value in
                    if value.translation.height < -24 {
                        openNotesEditorForCurrentScan()
                    } else if value.translation.height > 48 {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                            scannedCode = ""
                            capturedPhotoBackdrop = nil
                        }
                    }
                }
        )
    }

    private func studioMetricPill(caption: String, value: String, colors: [Color]) -> some View {
        VStack(spacing: 2) {
            Text(caption)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.white.opacity(0.86))
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(
            Capsule()
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
        )
    }

    // MARK: - Slide-Up Full-Screen Notes-Style Barcode Text Editor

    private var fullScreenBarcodeNotesEditor: some View {
        let diag = BarcodeEngine.validate(payload: editorPayload, symbology: editorSymbology)
        let parsedEditorDoc = BarcodePayloadParser.parse(editorPayload, symbology: diag.resolvedSymbology)
        let dateStr = editorTimestamp.formatted(date: .long, time: .shortened)
        let headerLine = "\(dateStr)  ·  \(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology))"

        return NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 14) {
                    // Apple Notes Centered Timestamp & Format Line
                    Text(headerLine)
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 6)

                    // Live Scannable Barcode Stage Card
                    if !editorPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        CurioBarcodePreviewCard(
                            payload: editorPayload,
                            symbology: editorSymbology,
                            qrCorrectionLevel: editorQRCorrection,
                            displaySize: .compact,
                            showsActionRow: true
                        )
                    }

                    // Apple Notes Large Seamless Title
                    TextField("Barcode Title", text: $editorTitle)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.primary)
                        .padding(.top, 4)

                    // Whole-Button Clickable Destination & Save Pills (Just Like Notes Attachment Pills)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            editorActionPill(
                                icon: editorIsSavedInStudio ? "checkmark.circle.fill" : "bookmark.fill",
                                title: editorIsSavedInStudio ? "Saved in Studio" : "Save to Studio",
                                tint: editorIsSavedInStudio ? Color(hex: "#34C759") : Color(hex: "#007AFF")
                            ) {
                                persistEditorBarcodeToStudio()
                            }

                            if parsedEditorDoc.isStructured {
                                editorActionPill(
                                    icon: parsedEditorDoc.kind.symbolName,
                                    title: "Parsed (\(parsedEditorDoc.totalFieldCount))",
                                    tint: Color(hex: "#0A84FF")
                                ) {
                                    parsedDetailsRequest = MobileParsedBarcodeRequest(
                                        payload: editorPayload,
                                        symbology: diag.resolvedSymbology,
                                        canInsertIntoActiveEditor: true
                                    )
                                }
                            }

                            editorActionPill(
                                icon: "note.text.badge.plus",
                                title: "Add to Note…",
                                tint: Color(hex: "#FF9500")
                            ) {
                                destinationPicker = .note(
                                    title: editorTitle,
                                    payload: editorPayload,
                                    notes: editorNotes,
                                    symbology: diag.resolvedSymbology
                                )
                            }

                            editorActionPill(
                                icon: "folder.badge.plus",
                                title: "Add to Document…",
                                tint: Color(hex: "#5856D6")
                            ) {
                                destinationPicker = .document(
                                    title: editorTitle,
                                    payload: editorPayload,
                                    notes: editorNotes,
                                    symbology: diag.resolvedSymbology
                                )
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .curioSmoothScrollFade(axes: .horizontal, fadeLength: 20)

                    // Clean Multi-Line Barcode Value Box
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text("BARCODE CONTENT")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)

                            Spacer(minLength: 6)

                            if !editorPayload.isEmpty {
                                Text(barcodeDocumentMetricsLabel(for: editorPayload))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                            }

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                    isEditorPayloadExpanded.toggle()
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: isEditorPayloadExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(isEditorPayloadExpanded ? "Compact" : "Larger")
                                        .font(.caption2.weight(.semibold))
                                }
                                .foregroundStyle(Color(hex: "#007AFF"))
                                .padding(.horizontal, 9)
                                .frame(height: 24)
                                .background(Color(hex: "#007AFF").opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .curioKeepKeyboardOpenRegion()
                        }

                        ZStack(alignment: .topLeading) {
                            if editorPayload.isEmpty {
                                Text("Type or paste barcode data, links, or multi-line text (Return adds a new line)…")
                                    .font(.system(.subheadline, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 13)
                                    .allowsHitTesting(false)
                            }

                            TextEditor(text: $editorPayload)
                                .focused($isEditorPayloadFocused)
                                .font(.system(.subheadline, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .scrollContentBackground(.hidden)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .frame(minHeight: isEditorPayloadExpanded ? 236 : 116)
                                .onChange(of: editorPayload) { _, next in
                                    if next.contains("\n"), editorSymbology != .auto, !editorSymbology.isTwoDimensional {
                                        editorSymbology = .qr
                                    }
                                }
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(
                                    isEditorPayloadFocused
                                        ? Color(hex: "#007AFF").opacity(0.45)
                                        : Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08),
                                    lineWidth: isEditorPayloadFocused ? 1.2 : 0.8
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .onTapGesture {
                            isEditorPayloadFocused = true
                        }
                        .curioKeepKeyboardOpenRegion()
                    }

                    Rectangle()
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09))
                        .frame(height: 1)
                        .padding(.vertical, 2)

                    // Seamless Apple Notes Writing Canvas for Notes & Context
                    VStack(alignment: .leading, spacing: 6) {
                        Text("NOTES")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)

                        ZStack(alignment: .topLeading) {
                            if editorNotes.isEmpty {
                                Text("Write notes, serial details, links, or checklists for this barcode…")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 13)
                                    .allowsHitTesting(false)
                            }

                            TextEditor(text: $editorNotes)
                                .focused($isEditorNotesFocused)
                                .font(.system(size: 16))
                                .scrollContentBackground(.hidden)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .frame(minHeight: 210)
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.03))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(
                                    isEditorNotesFocused
                                        ? Color(hex: "#007AFF").opacity(0.45)
                                        : Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07),
                                    lineWidth: isEditorNotesFocused ? 1.2 : 0.8
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .onTapGesture {
                            isEditorNotesFocused = true
                        }
                        .curioKeepKeyboardOpenRegion()
                    }

                    Spacer().frame(height: 72)
                }
                .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 20)
                .padding(.bottom, 48)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .curioDismissKeyboardOnTapOutside()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(
                Color(.systemBackground)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        CurioMobileKeyboardDismisser.dismiss()
                    }
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        CurioMobileKeyboardDismisser.dismiss()
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            isNotesEditorPresented = false
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.down")
                                .font(.subheadline.weight(.semibold))
                            Text("Scanner")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        CurioMobileKeyboardDismisser.dismiss()
                        shareBarcodeAndNotes(
                            title: editorTitle,
                            payload: editorPayload,
                            notes: editorNotes,
                            symbology: diag.resolvedSymbology,
                            qrCorrection: editorQRCorrection
                        )
                    } label: {
                        CurioAppleToolbarIcon("square.and.arrow.up")
                    }
                    .accessibilityLabel("Share Barcode")

                    Button {
                        CurioMobileKeyboardDismisser.dismiss()
                        persistEditorBarcodeToStudio()
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            isNotesEditorPresented = false
                        }
                    } label: {
                        Text("Save")
                            .fontWeight(.semibold)
                    }
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        CurioMobileKeyboardDismisser.dismiss()
                    } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Dismiss Keyboard")
                }
            }
        }
    }

    private func editorActionPill(icon: String, title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
            }
            .allowsHitTesting(false)
            .foregroundStyle(tint)
            .padding(.horizontal, 13)
            .frame(height: 34)
            .background(
                Capsule().fill(tint.opacity(colorScheme == .dark ? 0.18 : 0.11))
            )
            .overlay(
                Capsule().strokeBorder(tint.opacity(0.24), lineWidth: 0.85)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 17, showsHoverFill: false))
        .contentShape(Capsule())
    }

    // MARK: - Mode 2: Refined Card-Based Barcode Generator (`Create` — Inspired by Provided Example)

    private var refinedGeneratorStage: some View {
        let diag = BarcodeEngine.validate(payload: generatorPayload, symbology: generatorSymbology)
        let formatBadge: String = {
            if generatorSymbology == .auto {
                return "Auto · \(CurioBarcodeFriendlyCopy.shortTitle(for: diag.resolvedSymbology))"
            }
            return CurioBarcodeFriendlyCopy.shortTitle(for: generatorSymbology)
        }()

        return ZStack(alignment: .bottom) {
            Color(.systemGroupedBackground)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    CurioMobileKeyboardDismisser.dismiss()
                }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Spacer().frame(height: 54)

                    // Card 1: Hero Live Barcode Stage Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(generatorTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                     ? SavedBarcodeItem.suggestedTitle(for: generatorPayload, symbology: diag.resolvedSymbology)
                                     : generatorTitle)
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            Button {
                                showFormatPickerSheet = true
                            } label: {
                                HStack(spacing: 5) {
                                    Text(formatBadge)
                                        .font(.caption.weight(.semibold))
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(
                                    Capsule().fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06))
                                )
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        // Crisp Scannable Graphic Stage
                        ZStack {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Color.white)

                            if diag.isValid,
                               let cgImg = BarcodeEngine.renderCGImage(
                                   payload: diag.normalizedPayload,
                                   symbology: diag.resolvedSymbology,
                                   qrCorrectionLevel: qrCorrection,
                                   targetPixelWidth: 960
                               ) {
                                Image(decorative: cgImg, scale: 1.0)
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxHeight: diag.resolvedSymbology.isTwoDimensional ? 148 : 96)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 16)
                            } else if generatorPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                VStack(spacing: 6) {
                                    Image(systemName: "qrcode")
                                        .font(.system(size: 28, weight: .regular))
                                        .foregroundStyle(.gray.opacity(0.55))
                                    Text("Type content below to generate")
                                        .font(.footnote)
                                        .foregroundStyle(.gray)
                                }
                            } else {
                                VStack(spacing: 6) {
                                    Image(systemName: "info.circle")
                                        .font(.system(size: 22))
                                        .foregroundStyle(.orange)
                                    Text(CurioBarcodeFriendlyCopy.friendlyErrorMessage(for: diag))
                                        .font(.footnote)
                                        .foregroundStyle(.black.opacity(0.7))
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 18)
                                }
                            }
                        }
                        .frame(height: 174)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
                        )
                    }
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(colorScheme == .dark ? Color(.secondarySystemGroupedBackground) : Color.white)
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.05), radius: 14, y: 5)

                    // Card 2: Quick Presets & Clean Content Inputs
                    VStack(alignment: .leading, spacing: 14) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(GeneratorPreset.allCases) { preset in
                                    let active = (activePreset == preset)
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation(.snappy(duration: 0.18, extraBounce: 0)) {
                                            applyPresetSelection(preset)
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: preset.symbolName)
                                                .font(.caption.weight(.semibold))
                                            Text(preset.rawValue)
                                                .font(.footnote.weight(.semibold))
                                        }
                                        .foregroundStyle(active ? .white : .primary)
                                        .padding(.horizontal, 13)
                                        .frame(height: 34)
                                        .background(
                                            Capsule().fill(
                                                active
                                                    ? Color(hex: "#007AFF")
                                                    : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.055)
                                            )
                                        )
                                        .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 1)
                        }
                        .curioSmoothScrollFade(axes: .horizontal, fadeLength: 28)

                        // Optional Clean Label
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Label")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            TextField("Optional title (e.g. Studio Wi-Fi, Camera SKU)…", text: $generatorTitle)
                                .font(.body)
                                .padding(.horizontal, 13)
                                .frame(height: 42)
                                .background(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                                )
                                .curioKeepKeyboardOpenRegion()
                        }

                        switch activePreset {
                        case .wifi:
                            VStack(alignment: .leading, spacing: 10) {
                                TextField("Wi-Fi Network Name (SSID)", text: $wifiSSID)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .padding(.horizontal, 13)
                                    .frame(height: 42)
                                    .background(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                                    )
                                    .curioKeepKeyboardOpenRegion()
                                    .onChange(of: wifiSSID) { _, _ in syncWiFiGeneratorPayload() }

                                SecureField("Password (optional)", text: $wifiPassword)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .padding(.horizontal, 13)
                                    .frame(height: 42)
                                    .background(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                                    )
                                    .curioKeepKeyboardOpenRegion()
                                    .onChange(of: wifiPassword) { _, _ in syncWiFiGeneratorPayload() }
                            }

                        case .assetSKU:
                            HStack(spacing: 10) {
                                TextField("Prefix", text: $skuPrefix)
                                    .font(.system(.body, design: .monospaced))
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled()
                                    .padding(.horizontal, 13)
                                    .frame(width: 112, height: 42)
                                    .background(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                                    )
                                    .curioKeepKeyboardOpenRegion()

                                TextField("Asset code…", text: $generatorPayload)
                                    .font(.system(.body, design: .monospaced))
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .padding(.horizontal, 13)
                                    .frame(height: 42)
                                    .background(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                                    )
                                    .curioKeepKeyboardOpenRegion()

                                Button("Next") {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    skuCounter &+= 1
                                    generatorSymbology = .code128
                                    generatorPayload = BarcodeEngine.generateSequentialSKU(prefix: skuPrefix, sequenceNumber: skuCounter)
                                }
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 14)
                                .frame(height: 42)
                                .background(Color(hex: "#007AFF").opacity(0.14), in: Capsule())
                                .foregroundStyle(Color(hex: "#007AFF"))
                            }

                        case .documentLink:
                            HStack(spacing: 10) {
                                Text(generatorPayload)
                                    .font(.system(.footnote, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .padding(.horizontal, 13)
                                    .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                                    )

                                Button("Choose…") {
                                    showDocDeepLinkPickerSheet = true
                                }
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 14)
                                .frame(height: 42)
                                .background(Color(hex: "#007AFF").opacity(0.14), in: Capsule())
                                .foregroundStyle(Color(hex: "#007AFF"))
                            }

                        case .textOrLink:
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    Text("Content")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)

                                    Spacer(minLength: 6)

                                    if !generatorPayload.isEmpty {
                                        Text(barcodeDocumentMetricsLabel(for: generatorPayload))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.tertiary)
                                    }

                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                            isGeneratorContentExpanded.toggle()
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: isGeneratorContentExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                                .font(.system(size: 10, weight: .semibold))
                                            Text(isGeneratorContentExpanded ? "Compact" : "Larger")
                                                .font(.caption2.weight(.semibold))
                                        }
                                        .foregroundStyle(Color(hex: "#007AFF"))
                                        .padding(.horizontal, 10)
                                        .frame(height: 26)
                                        .background(Color(hex: "#007AFF").opacity(0.12), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .curioKeepKeyboardOpenRegion()

                                    if !generatorPayload.isEmpty {
                                        Button {
                                            generatorPayload = ""
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.subheadline)
                                                .foregroundStyle(.tertiary)
                                        }
                                        .buttonStyle(.plain)
                                        .curioKeepKeyboardOpenRegion()
                                        .accessibilityLabel("Clear Content")
                                    }
                                }

                                ZStack(alignment: .topLeading) {
                                    if generatorPayload.isEmpty {
                                        Text("Type or paste barcode data, links, or multiple lines (press Return for new lines)…")
                                            .font(.system(.body, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 14)
                                            .allowsHitTesting(false)
                                    }

                                    TextEditor(text: $generatorPayload)
                                        .focused($isGeneratorContentFocused)
                                        .font(.system(.body, design: .monospaced))
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .scrollContentBackground(.hidden)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .frame(minHeight: isGeneratorContentExpanded ? 310 : 160)
                                        .onChange(of: generatorPayload) { _, next in
                                            if next.contains("\n"), generatorSymbology != .auto, !generatorSymbology.isTwoDimensional {
                                                generatorSymbology = .qr
                                            }
                                        }
                                }
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(
                                            isGeneratorContentFocused
                                                ? Color(hex: "#007AFF").opacity(0.45)
                                                : Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08),
                                            lineWidth: isGeneratorContentFocused ? 1.2 : 0.8
                                        )
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .onTapGesture {
                                    isGeneratorContentFocused = true
                                }
                                .curioKeepKeyboardOpenRegion()
                            }
                        }
                    }
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(colorScheme == .dark ? Color(.secondarySystemGroupedBackground) : Color.white)
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.05), radius: 14, y: 5)

                    Spacer().frame(height: 84)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
                .curioDismissKeyboardOnTapOutside()
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        CurioMobileKeyboardDismisser.dismiss()
                    } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Dismiss Keyboard")
                }
            }

            // Bottom Floating 2-Button Action Dock (Matches Right Screen of Example: Clean Light Pill + Prominent Blue Pill)
            HStack(spacing: 12) {
                Menu {
                    Button {
                        openNotesEditor(
                            id: nil,
                            title: generatorTitle,
                            payload: diag.isValid ? diag.normalizedPayload : generatorPayload,
                            notes: "",
                            symbology: diag.resolvedSymbology,
                            qrLevel: qrCorrection,
                            isSaved: false
                        )
                    } label: {
                        Label("Open in Notes Editor…", systemImage: "note.text")
                    }

                    Button {
                        destinationPicker = .note(
                            title: generatorTitle,
                            payload: diag.isValid ? diag.normalizedPayload : generatorPayload,
                            notes: "",
                            symbology: diag.resolvedSymbology
                        )
                    } label: {
                        Label("Add to Note…", systemImage: "note.text.badge.plus")
                    }

                    Button {
                        destinationPicker = .document(
                            title: generatorTitle,
                            payload: diag.isValid ? diag.normalizedPayload : generatorPayload,
                            notes: "",
                            symbology: diag.resolvedSymbology
                        )
                    } label: {
                        Label("Add to Document…", systemImage: "folder.badge.plus")
                    }

                    Divider()

                    Button {
                        CurioBarcodeClipboardHelper.copyPNG(
                            payload: diag.normalizedPayload,
                            symbology: diag.resolvedSymbology,
                            qrCorrectionLevel: qrCorrection
                        )
                        showStudioToast("Copied barcode image")
                    } label: {
                        Label("Copy Barcode Image", systemImage: "photo.on.rectangle")
                    }

                    Button {
                        CurioBarcodeClipboardHelper.copyText(diag.normalizedPayload)
                        showStudioToast("Copied barcode text")
                    } label: {
                        Label("Copy Code Text", systemImage: "doc.on.doc")
                    }

                    Button {
                        shareBarcodeAndNotes(
                            title: generatorTitle,
                            payload: diag.normalizedPayload,
                            notes: "",
                            symbology: diag.resolvedSymbology,
                            qrCorrection: qrCorrection
                        )
                    } label: {
                        Label("Share Image…", systemImage: "square.and.arrow.up")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                        Text("Share & Send")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        Capsule()
                            .fill(colorScheme == .dark ? Color(.tertiarySystemGroupedBackground) : Color.white)
                    )
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
                    .contentShape(Capsule())
                }
                .disabled(!diag.isValid)

                if let onApply = request.onApplyPayload {
                    Button {
                        guard diag.isValid else { return }
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onApply(diag.normalizedPayload, diag.resolvedSymbology)
                        dismiss()
                    } label: {
                        Text("Use Barcode")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Capsule().fill(Color(hex: "#007AFF").opacity(diag.isValid ? 1 : 0.45)))
                            .shadow(color: Color(hex: "#007AFF").opacity(0.28), radius: 10, y: 4)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!diag.isValid)
                } else {
                    Button {
                        guard diag.isValid else { return }
                        if let saved = try? store.coreStore.upsertSavedBarcode(
                            title: generatorTitle,
                            payload: diag.normalizedPayload,
                            symbology: diag.resolvedSymbology,
                            qrCorrectionLevel: qrCorrection
                        ) {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            showStudioToast("Saved \"\(saved.title)\" in Studio")
                        }
                    } label: {
                        Text("Save Barcode")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Capsule().fill(Color(hex: "#007AFF").opacity(diag.isValid ? 1 : 0.45)))
                            .shadow(color: Color(hex: "#007AFF").opacity(0.28), radius: 10, y: 4)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!diag.isValid)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: 580)
        }
    }

    // MARK: - Mode 3: Saved Barcodes Library

    private var savedBarcodesStage: some View {
        let items = store.coreStore.loadSavedBarcodes()

        return ZStack {
            Color(.systemGroupedBackground)
                .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    Spacer().frame(height: 56)

                    if items.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "qrcode.viewfinder")
                                .font(.system(size: 42, weight: .light))
                                .foregroundStyle(.tertiary)
                            Text("No Saved Barcodes Yet")
                                .font(.headline)
                            Text("Scan any barcode or create a new code and tap Save Barcode to keep it handy here.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 28)

                            HStack(spacing: 10) {
                                Button("Scan Code") {
                                    withAnimation(.snappy(duration: 0.20, extraBounce: 0)) { selectedTab = .scan }
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)

                                Button("Create Code") {
                                    withAnimation(.snappy(duration: 0.20, extraBounce: 0)) { selectedTab = .generate }
                                }
                                .buttonStyle(.borderedProminent)
                                .buttonBorderShape(.capsule)
                            }
                            .padding(.top, 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 64)
                    } else {
                        ForEach(items) { item in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                openNotesEditor(
                                    id: item.id,
                                    title: item.title,
                                    payload: item.payload,
                                    notes: item.notesMarkdown,
                                    symbology: item.symbology,
                                    qrLevel: item.qrCorrectionLevel,
                                    timestamp: item.updatedAt,
                                    isSaved: true
                                )
                            } label: {
                                HStack(spacing: 14) {
                                    if let cg = BarcodeEngine.renderCGImage(
                                        payload: item.payload,
                                        symbology: item.symbology,
                                        qrCorrectionLevel: item.qrCorrectionLevel,
                                        targetPixelWidth: 320
                                    ) {
                                        Image(decorative: cg, scale: 1.0)
                                            .interpolation(.none)
                                            .resizable()
                                            .scaledToFit()
                                            .padding(6)
                                            .frame(width: 58, height: 58)
                                            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.75)
                                            )
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(item.title)
                                                .font(.body.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text(CurioBarcodeFriendlyCopy.shortTitle(for: item.symbology))
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(Color.accentColor)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                                        }

                                        Text(item.payload)
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)

                                        if !item.notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                            Text(item.notesMarkdown.replacingOccurrences(of: "\n", with: " "))
                                                .font(.caption)
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                        }
                                    }

                                    Spacer(minLength: 6)

                                    CurioAppleDisclosureChevron()
                                }
                                .allowsHitTesting(false)
                                .padding(14)
                                .background(
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .fill(colorScheme == .dark ? Color(.secondarySystemGroupedBackground) : Color.white)
                                )
                                .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.04), radius: 10, y: 3)
                                .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            }
                            .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 22, showsHoverFill: false))
                            .contextMenu {
                                if let onApply = request.onApplyPayload {
                                    Button {
                                        onApply(item.payload, item.symbology)
                                        dismiss()
                                    } label: {
                                        Label("Use Barcode", systemImage: "checkmark.circle")
                                    }
                                }
                                Button {
                                    CurioBarcodeClipboardHelper.copyPNG(
                                        payload: item.payload,
                                        symbology: item.symbology,
                                        qrCorrectionLevel: item.qrCorrectionLevel
                                    )
                                    showStudioToast("Copied barcode image")
                                } label: {
                                    Label("Copy Barcode Image", systemImage: "photo.on.rectangle")
                                }
                                Button {
                                    destinationPicker = .note(
                                        title: item.title,
                                        payload: item.payload,
                                        notes: item.notesMarkdown,
                                        symbology: item.symbology
                                    )
                                } label: {
                                    Label("Add to Note…", systemImage: "note.text.badge.plus")
                                }
                                Button {
                                    destinationPicker = .document(
                                        title: item.title,
                                        payload: item.payload,
                                        notes: item.notesMarkdown,
                                        symbology: item.symbology
                                    )
                                } label: {
                                    Label("Add to Document…", systemImage: "folder.badge.plus")
                                }
                                Divider()
                                Button(role: .destructive) {
                                    try? store.coreStore.deleteSavedBarcode(id: item.id)
                                    showStudioToast("Removed saved barcode")
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 36)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Format Picker & Document Deep-Link Sheets

    private var generatorFormatPickerSheet: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(BarcodeSymbologyKind.allCases) { kind in
                        HStack(spacing: 10) {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                generatorSymbology = kind
                                showFormatPickerSheet = false
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: kind.symbolName)
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 22)
                                    Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: kind))
                                        .foregroundStyle(.primary)
                                    Spacer(minLength: 8)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                formatInfoPopoverKind = (formatInfoPopoverKind == kind) ? nil : kind
                            } label: {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 30, height: 30)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Typical use for \(CurioBarcodeFriendlyCopy.friendlyTitle(for: kind))")
                            .popover(
                                isPresented: Binding(
                                    get: { formatInfoPopoverKind == kind },
                                    set: { if !$0 && formatInfoPopoverKind == kind { formatInfoPopoverKind = nil } }
                                ),
                                attachmentAnchor: .rect(.bounds)
                            ) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: kind))
                                        .font(.subheadline.weight(.semibold))
                                    Text(CurioBarcodeFriendlyCopy.plainSubtitle(for: kind))
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(14)
                                .frame(width: 260, alignment: .leading)
                                .presentationCompactAdaptation(.popover)
                            }

                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 18)
                                .opacity(generatorSymbology == kind ? 1 : 0)
                        }
                    }
                }

                Section("QR Scan Reliability") {
                    Picker("Error Recovery", selection: $qrCorrection) {
                        ForEach(BarcodeQRCorrectionLevel.allCases) { lvl in
                            Text(lvl.displayName).tag(lvl)
                        }
                    }
                }
            }
            .navigationTitle("Barcode Format")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showFormatPickerSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var documentDeepLinkPickerSheet: some View {
        let docs: [(doc: DocumentRecord, col: CollectionSchema, title: String)] = store.orderedDocumentIDs.prefix(60).compactMap { id in
            guard let d = store.documentsByID[id],
                  let c = store.collections.first(where: { $0.id == d.collectionID }),
                  c.containerKind == .collection,
                  store.coreStore.isCollectionUnlocked(c) else { return nil }
            return (d, c, d.primaryTitle(fields: store.fields(for: c.id)))
        }

        return NavigationStack {
            List(docs, id: \.doc.id) { item in
                Button {
                    generatorTitle = item.title
                    generatorSymbology = .qr
                    generatorPayload = BarcodeEngine.makeCurioDocumentDeepLink(
                        documentID: item.doc.id,
                        collectionID: item.doc.collectionID
                    )
                    showDocDeepLinkPickerSheet = false
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: item.col.iconName, colorHex: item.col.accentHex)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).foregroundStyle(.primary)
                            Text(item.col.name).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Choose Document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showDocDeepLinkPickerSheet = false }
                }
            }
        }
    }

    // MARK: - Actions & Helpers

    private func applyPresetSelection(_ preset: GeneratorPreset) {
        activePreset = preset
        switch preset {
        case .textOrLink:
            if generatorPayload.hasPrefix("WIFI:") || generatorPayload.hasPrefix("curio://") {
                generatorPayload = "https://curiodb.app"
            }
            generatorSymbology = .auto
        case .wifi:
            generatorSymbology = .qr
            syncWiFiGeneratorPayload()
        case .assetSKU:
            generatorSymbology = .code128
            generatorPayload = BarcodeEngine.generateSequentialSKU(prefix: skuPrefix, sequenceNumber: skuCounter)
        case .documentLink:
            generatorSymbology = .qr
            showDocDeepLinkPickerSheet = true
        }
    }

    private func syncWiFiGeneratorPayload() {
        guard !wifiSSID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        generatorSymbology = .qr
        generatorPayload = BarcodeEngine.makeWiFiPayload(ssid: wifiSSID, password: wifiPassword)
        if generatorTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            generatorTitle = wifiSSID
        }
    }

    private func barcodeDocumentMetricsLabel(for text: String) -> String {
        let lines = max(1, text.components(separatedBy: .newlines).count)
        if lines > 1 {
            return "\(lines) lines · \(text.count) chars"
        }
        return "\(text.count) chars"
    }

    private func presentScannedPayload(_ raw: String, symbology: BarcodeSymbologyKind) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let resolved = symbology == .auto ? BarcodeEngine.inferSymbology(for: clean) : symbology
        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
            scannedCode = clean
            scannedSymbology = resolved
            didSaveCurrentScanToStudio = false
            activeSavedScanID = nil
        }
        generatorPayload = clean
        generatorSymbology = .auto
    }

    private func handleScannedImageData(_ data: Data) {
        if let uiImage = UIImage(data: data) {
            capturedPhotoBackdrop = uiImage
        }
        let detected = BarcodeEngine.detectBarcodes(in: data)
        if let first = detected.first {
            presentScannedPayload(first.payload, symbology: first.symbology)
        } else {
            capturedPhotoBackdrop = nil
            showStudioToast("No barcode found in photo")
        }
    }

    private func pasteFromClipboardAndScan() {
        if let img = UIPasteboard.general.image, let png = img.pngData() {
            handleScannedImageData(png)
        } else if let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            presentScannedPayload(text, symbology: BarcodeEngine.inferSymbology(for: text))
        } else {
            showStudioToast("Clipboard is empty")
        }
    }

    private func quickSaveCurrentScanToStudio() {
        let clean = scannedCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let title = SavedBarcodeItem.suggestedTitle(for: clean, symbology: scannedSymbology)
        let parsed = BarcodePayloadParser.parse(clean, symbology: scannedSymbology)
        let defaultNotes = parsed.isStructured ? parsed.formattedMarkdown(includeHeading: true) : ""
        if let saved = try? store.coreStore.upsertSavedBarcode(
            id: activeSavedScanID,
            title: title,
            payload: clean,
            notesMarkdown: defaultNotes,
            symbology: scannedSymbology
        ) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.snappy(duration: 0.18, extraBounce: 0)) {
                didSaveCurrentScanToStudio = true
                activeSavedScanID = saved.id
            }
            showStudioToast("Saved to Barcode Studio")
        }
    }

    private func openNotesEditorForCurrentScan() {
        let clean = scannedCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let existing = activeSavedScanID.flatMap { id in
            store.coreStore.loadSavedBarcodes().first(where: { $0.id == id })
        }
        let suggested = existing?.title ?? SavedBarcodeItem.suggestedTitle(for: clean, symbology: scannedSymbology)
        let parsed = BarcodePayloadParser.parse(clean, symbology: scannedSymbology)
        let initialNotes: String = {
            if let savedNotes = existing?.notesMarkdown, !savedNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return savedNotes
            }
            return parsed.isStructured ? parsed.formattedMarkdown(includeHeading: true) : ""
        }()
        openNotesEditor(
            id: existing?.id,
            title: suggested,
            payload: clean,
            notes: initialNotes,
            symbology: scannedSymbology,
            qrLevel: .medium,
            isSaved: existing != nil
        )
    }

    private func openNotesEditor(
        id: UUID?,
        title: String,
        payload: String,
        notes: String,
        symbology: BarcodeSymbologyKind,
        qrLevel: BarcodeQRCorrectionLevel,
        timestamp: Date = Date(),
        isSaved: Bool
    ) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        editorBarcodeID = id
        editorTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? SavedBarcodeItem.suggestedTitle(for: payload, symbology: symbology)
            : title
        editorPayload = payload
        editorNotes = notes
        editorSymbology = symbology
        editorQRCorrection = qrLevel
        editorTimestamp = timestamp
        editorIsSavedInStudio = isSaved
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            isNotesEditorPresented = true
        }
    }

    private func persistEditorBarcodeToStudio() {
        let cleanPayload = editorPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPayload.isEmpty else { return }
        if let saved = try? store.coreStore.upsertSavedBarcode(
            id: editorBarcodeID,
            title: editorTitle,
            payload: cleanPayload,
            notesMarkdown: editorNotes,
            symbology: editorSymbology,
            qrCorrectionLevel: editorQRCorrection
        ) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            editorBarcodeID = saved.id
            editorIsSavedInStudio = true
            activeSavedScanID = saved.id
            didSaveCurrentScanToStudio = true
            scannedCode = saved.payload
            scannedSymbology = saved.symbology
            showStudioToast("Saved in Barcode Studio")
        }
    }

    private func shareBarcodeAndNotes(
        title: String,
        payload: String,
        notes: String,
        symbology: BarcodeSymbologyKind,
        qrCorrection: BarcodeQRCorrectionLevel
    ) {
        var items: [Any] = []
        if let png = BarcodeEngine.renderPNGData(
            payload: payload,
            symbology: symbology,
            qrCorrectionLevel: qrCorrection,
            targetPixelWidth: 1200
        ), let img = UIImage(data: png) {
            items.append(img)
        }
        let summary = [title, payload, notes]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        if !summary.isEmpty {
            items.append(summary)
        }
        if !items.isEmpty {
            sharePayload = MobileSharePayload(items: items)
        }
    }

    private func setTorch(_ enabled: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = enabled ? .on : .off
            device.unlockForConfiguration()
            isTorchOn = enabled
        } catch {
            isTorchOn = false
        }
    }

    private func showStudioToast(_ message: String) {
        withAnimation(.snappy(duration: 0.18, extraBounce: 0)) {
            toastBannerText = message
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_900_000_000)
            if toastBannerText == message {
                withAnimation(.easeOut(duration: 0.2)) {
                    toastBannerText = nil
                }
            }
        }
    }
}

// MARK: - Destination Picker Sheet (`Add to Note…` or `Add to Document…`)

private struct MobileBarcodeDestinationPickerSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let destination: MobileBarcodeStudioSheet.DestinationPickerKind
    var onCompleted: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""

    var body: some View {
        NavigationStack {
            switch destination {
            case .note(let title, let payload, let notes, let symbology):
                noteDestinationList(title: title, payload: payload, notes: notes, symbology: symbology)
                    .navigationTitle("Add to Note")
                    .navigationBarTitleDisplayMode(.inline)
                    .scrollDismissesKeyboard(.interactively)
                    .curioDismissKeyboardOnTapOutside()
                    .searchable(text: $searchText, prompt: "Search notes…")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                        }
                    }

            case .document(let title, let payload, let notes, let symbology):
                documentDestinationList(title: title, payload: payload, notes: notes, symbology: symbology)
                    .navigationTitle("Add to Document")
                    .navigationBarTitleDisplayMode(.inline)
                    .scrollDismissesKeyboard(.interactively)
                    .curioDismissKeyboardOnTapOutside()
                    .searchable(text: $searchText, prompt: "Search documents…")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                        }
                    }
            }
        }
    }

    private func noteDestinationList(title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind) -> some View {
        let unlockedNoteCols = store.coreStore.allNoteContainers.filter { store.coreStore.isCollectionUnlocked($0) }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let existingNotes: [(doc: DocumentRecord, col: CollectionSchema, noteTitle: String)] = unlockedNoteCols.flatMap { col in
            store.documents(in: col.id).compactMap { doc in
                let t = store.coreStore.readNotePayload(for: doc).title
                guard q.isEmpty || t.lowercased().contains(q) || col.name.lowercased().contains(q) else { return nil }
                return (doc, col, t)
            }
        }

        return List {
            Section("Create New Note") {
                Button {
                    let qn = try? store.coreStore.ensureQuickNotesInitialized(scheduleSync: false)
                    let embed = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(payload: payload, symbology: symbology)
                    let body = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? embed
                        : "\(embed)\n\n\(notes)"
                    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? SavedBarcodeItem.suggestedTitle(for: payload, symbology: symbology)
                        : title
                    if (try? store.coreStore.createNote(in: qn?.id, title: cleanTitle, bodyMarkdown: body)) != nil {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onCompleted("Saved as new Quick Note")
                        dismiss()
                    }
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "square.and.pencil", colorHex: "#FF9500")
                        Text("New Quick Note")
                            .foregroundStyle(.primary)
                    }
                }

                ForEach(store.userNotebooks.filter { store.coreStore.isCollectionUnlocked($0) }) { nb in
                    Button {
                        let embed = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(payload: payload, symbology: symbology)
                        let body = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? embed
                            : "\(embed)\n\n\(notes)"
                        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? SavedBarcodeItem.suggestedTitle(for: payload, symbology: symbology)
                            : title
                        if (try? store.coreStore.createNote(in: nb.id, title: cleanTitle, bodyMarkdown: body)) != nil {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            onCompleted("Created note in \(nb.name)")
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: nb.iconName, colorHex: nb.accentHex)
                            Text("New Note in \(nb.name)")
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }

            if !existingNotes.isEmpty {
                Section("Append to Existing Note") {
                    ForEach(existingNotes, id: \.doc.id) { item in
                        Button {
                            if (try? store.coreStore.appendBarcodeAndNotesToNote(
                                noteID: item.doc.id,
                                title: title,
                                payload: payload,
                                notesMarkdown: notes,
                                symbology: symbology
                            )) != nil {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                onCompleted("Added to \"\(item.noteTitle)\"")
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 12) {
                                CurioMobileBadgeIcon(systemName: "note.text", colorHex: item.col.accentHex)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.noteTitle)
                                        .foregroundStyle(.primary)
                                    Text(item.col.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func documentDestinationList(title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind) -> some View {
        let unlockedCols = store.collections.filter { $0.containerKind == .collection && store.coreStore.isCollectionUnlocked($0) }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let docs: [(doc: DocumentRecord, col: CollectionSchema, docTitle: String)] = store.orderedDocumentIDs.prefix(80).compactMap { id in
            guard let d = store.documentsByID[id],
                  let col = unlockedCols.first(where: { $0.id == d.collectionID }) else { return nil }
            let t = d.primaryTitle(fields: store.fields(for: col.id))
            guard q.isEmpty || t.lowercased().contains(q) || col.name.lowercased().contains(q) else { return nil }
            return (d, col, t)
        }

        return List {
            if !unlockedCols.isEmpty {
                Section("Create New Document") {
                    ForEach(unlockedCols) { col in
                        Button {
                            let fields = store.fields(for: col.id)
                            var values: [UUID: FieldValue] = [:]
                            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? SavedBarcodeItem.suggestedTitle(for: payload, symbology: symbology)
                                : title
                            if let titleField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text }) {
                                values[titleField.id] = .text(cleanTitle)
                            }
                            let created = try? store.coreStore.upsertDocument(
                                DocumentRecord(collectionID: col.id, values: values),
                                editedFieldIDs: Set(values.keys)
                            )
                            if let created {
                                _ = try? store.coreStore.applyBarcodeToDocument(
                                    documentID: created.id,
                                    payload: payload,
                                    symbology: symbology,
                                    additionalNoteText: notes
                                )
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                onCompleted("Created document in \(col.name)")
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 12) {
                                CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex)
                                Text("New Document in \(col.name)")
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }
            }

            if !docs.isEmpty {
                Section("Attach to Existing Document") {
                    ForEach(docs, id: \.doc.id) { item in
                        Button {
                            if (try? store.coreStore.applyBarcodeToDocument(
                                documentID: item.doc.id,
                                payload: payload,
                                symbology: symbology,
                                additionalNoteText: notes
                            )) != nil {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                onCompleted("Saved barcode to \"\(item.docTitle)\"")
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 12) {
                                CurioMobileBadgeIcon(systemName: item.col.iconName, colorHex: item.col.accentHex)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.docTitle)
                                        .foregroundStyle(.primary)
                                    Text(item.col.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Live Continuous Camera Scanner & Warm-Gold Visual Intelligence Corner Reticle

private struct VisualIntelligenceCornerReticleShape: Shape {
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
