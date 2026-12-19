import AVFoundation
import CurioCore
import PhotosUI
import SwiftUI
import UIKit
import Vision
import VisionKit

// MARK: - Barcode Studio Generator Preset

fileprivate enum BarcodeStudioGeneratorPreset: String, CaseIterable, Identifiable {
    case textOrLink = "Text or Link"
    case wifi = "Wi-Fi"
    case assetSKU = "Asset Label"
    case aamvaID = "AAMVA / ID"
    case gs1UDI = "GS1 / UDI"
    case documentLink = "Document Link"

    var id: String { rawValue }
}

// MARK: - Full-Screen Native Dark Barcode Studio (`Scan` | `Create` | `Saved` | `Detail` — 1:1 `Edit field` Metrics)

public struct MobileBarcodeStudioSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let request: MobileBarcodeStudioRequest
    public var isInlineTutorialPreview: Bool = false
    public var onCloseOverride: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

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

    // Full-Screen Barcode Detail Editor State
    @State private var isNotesEditorPresented: Bool = false
    @State private var editorBarcodeID: UUID?
    @State private var editorTitle: String = ""
    @State private var editorPayload: String = ""
    @State private var editorNotes: String = ""
    @State private var editorSymbology: BarcodeSymbologyKind = .auto
    @State private var editorGenerationOptions: BarcodeGenerationOptions = .standard
    @State private var editorTimestamp: Date = Date()
    @State private var editorIsSavedInStudio: Bool = false

    // Generator (`Create`) State
    @State private var activePreset: BarcodeStudioGeneratorPreset = .textOrLink
    @State private var generatorTitle: String = ""
    @State private var generatorPayload: String
    @State private var generatorSymbology: BarcodeSymbologyKind
    @State private var generationOptions: BarcodeGenerationOptions = .standard
    @State private var wifiSSID: String = ""
    @State private var wifiPassword: String = ""
    @State private var skuPrefix: String = "ITEM"
    @State private var skuCounter: Int = 101
    @State private var aamvaDraft: AAMVACredentialDraft = AAMVACredentialDraft()
    @State private var gs1Preset: MobileGS1PresetState = MobileGS1PresetState()

    // Sheets, Alerts & Toasts
    @State private var showDocDeepLinkPickerSheet: Bool = false
    @State private var destinationPicker: MobileBarcodeDestinationKind?
    @State private var parsedDetailsRequest: MobileParsedBarcodeRequest?
    @State private var sharePayload: MobileSharePayload?
    @State private var pendingWebClipOfflineURL: (title: String, urlString: String, notes: String)?
    @State private var showWebClipOfflineAlert: Bool = false
    @State private var toastBannerText: String?
    @State private var isStudioKeyboardVisible: Bool = false

    public init(
        store: MobileWorkspaceStore,
        request: MobileBarcodeStudioRequest,
        isInlineTutorialPreview: Bool = false,
        onCloseOverride: (() -> Void)? = nil
    ) {
        self.store = store
        self.request = request
        self.isInlineTutorialPreview = isInlineTutorialPreview
        self.onCloseOverride = onCloseOverride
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
        selectedTab == .scan
            && !isInlineTutorialPreview
            && cameraAuthStatus == .authorized
            && !isNotesEditorPresented
            && capturedPhotoBackdrop == nil
            && AVCaptureDevice.default(for: .video) != nil
    }

    private var deviceHasTorch: Bool {
        guard selectedTab == .scan, !isInlineTutorialPreview,
              let device = AVCaptureDevice.default(for: .video) else { return false }
        return device.hasTorch
    }

    private var preferredUnlockedCollection: CollectionSchema? {
        guard let prefID = request.preferredCollectionID,
              let col = store.collections.first(where: { $0.id == prefID }),
              col.containerKind == .collection,
              store.isCollectionAccessible(col) else {
            return nil
        }
        return col
    }

    public var body: some View {
        ZStack {
            if isNotesEditorPresented {
                BarcodeStudioDetailEditorView(
                    store: store,
                    title: $editorTitle,
                    payload: $editorPayload,
                    notes: $editorNotes,
                    symbology: $editorSymbology,
                    generationOptions: $editorGenerationOptions,
                    timestamp: editorTimestamp,
                    isSavedInStudio: editorIsSavedInStudio,
                    targetLabel: request.targetLabel,
                    isFocusedPickerMode: request.onApplyPayload != nil,
                    isKeyboardVisible: isStudioKeyboardVisible,
                    preferredCollection: preferredUnlockedCollection,
                    onBack: {
                        CurioMobileKeyboardDismisser.dismiss()
                        withAnimation(.snappy(duration: 0.24, extraBounce: 0)) {
                            isNotesEditorPresented = false
                        }
                    },
                    onShare: { resolvedSym in
                        CurioMobileKeyboardDismisser.dismiss()
                        shareBarcodeAndNotes(
                            title: editorTitle,
                            payload: editorPayload,
                            notes: editorNotes,
                            symbology: resolvedSym,
                            options: editorGenerationOptions
                        )
                    },
                    onConfirmToolbar: { diag in
                        if isStudioKeyboardVisible {
                            CurioMobileKeyboardDismisser.dismiss()
                            if editorIsSavedInStudio {
                                persistEditorBarcodeToStudio()
                            }
                        } else if let onApply = request.onApplyPayload {
                            guard diag.isValid else { return }
                            CurioMobileKeyboardDismisser.dismiss()
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            onApply(diag.normalizedPayload, diag.resolvedSymbology)
                            closeStudio()
                        } else {
                            CurioMobileKeyboardDismisser.dismiss()
                            persistEditorBarcodeToStudio()
                            withAnimation(.snappy(duration: 0.24, extraBounce: 0)) {
                                isNotesEditorPresented = false
                            }
                        }
                    },
                    onOpenMatchedDocument: { matchedDoc in
                        navigateToWorkspaceDocument(matchedDoc)
                    },
                    onSaveToPreferredCollection: { col, resolvedSym in
                        createAutoFilledDocument(
                            in: col,
                            title: editorTitle,
                            payload: editorPayload,
                            notes: editorNotes,
                            symbology: resolvedSym
                        )
                    },
                    onSaveToStudio: {
                        persistEditorBarcodeToStudio()
                    },
                    onSaveToNote: { resolvedSym in
                        destinationPicker = .note(
                            title: editorTitle,
                            payload: editorPayload,
                            notes: editorNotes,
                            symbology: resolvedSym
                        )
                    },
                    onSaveToDocument: { resolvedSym in
                        destinationPicker = .document(
                            title: editorTitle,
                            payload: editorPayload,
                            notes: editorNotes,
                            symbology: resolvedSym
                        )
                    },
                    onSaveToWebClips: { urlStr in
                        requestSaveURLToWebClips(title: editorTitle, urlString: urlStr, notes: editorNotes)
                    },
                    onOpenExternalURL: { url in
                        openURL(url)
                    },
                    onOpenDecodedDetails: { resolvedSym in
                        parsedDetailsRequest = MobileParsedBarcodeRequest(
                            payload: editorPayload,
                            symbology: resolvedSym,
                            canInsertIntoActiveEditor: true
                        )
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(20)
            } else {
                mainStudioNavigationView
            }

            if let toastBannerText {
                VStack {
                    Text(toastBannerText)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                        .padding(.top, 96)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(40)
                .allowsHitTesting(false)
            }
        }
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isStudioKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isStudioKeyboardVisible = false
        }
        .onChange(of: selectedTab) { _, _ in
            CurioMobileKeyboardDismisser.dismiss()
        }
        .task(id: selectedTab) {
            if selectedTab == .scan && cameraAuthStatus == .notDetermined {
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                cameraAuthStatus = granted ? .authorized : .denied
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
        .alert("Offline Mode Is On", isPresented: $showWebClipOfflineAlert) {
            Button("Disable Offline Mode") {
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                if let pending = pendingWebClipOfflineURL {
                    pendingWebClipOfflineURL = nil
                    saveURLToWebClipsNow(title: pending.title, urlString: pending.urlString, notes: pending.notes)
                }
            }
            Button("Keep Offline", role: .cancel) {
                pendingWebClipOfflineURL = nil
            }
        } message: {
            Text("Web Clips require network access when Offline Mode is enabled. Disable Offline Mode to save this link to Web Clips?")
        }
        .sheet(isPresented: $showDocDeepLinkPickerSheet) {
            MobileBarcodeDocumentDeepLinkPickerSheet(store: store) { doc, title in
                generatorTitle = title
                generatorSymbology = .qr
                generatorPayload = BarcodeEngine.makeCurioDocumentDeepLink(
                    documentID: doc.id,
                    collectionID: doc.collectionID
                )
            }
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

    // MARK: - Main Studio NavigationStack (`Barcode Studio` + `Scan | Create | Saved`)

    private var mainStudioNavigationView: some View {
        let savedItems = store.coreStore.loadSavedBarcodes()
        let savedCount = savedItems.count
        let generatorDiag = BarcodeEngine.validate(payload: generatorPayload, symbology: generatorSymbology, options: generationOptions)
        let showsConfirmationCheckmark = (isStudioKeyboardVisible && selectedTab == .generate)
            || (request.onApplyPayload != nil && selectedTab == .generate && !isInlineTutorialPreview)

        return NavigationStack {
            Group {
                switch selectedTab {
                case .scan:
                    BarcodeStudioScanStageView(
                        store: store,
                        scannedCode: scannedCode,
                        scannedSymbology: scannedSymbology,
                        capturedPhotoBackdrop: capturedPhotoBackdrop,
                        canRunLiveCamera: canRunLiveCamera,
                        cameraAuthStatus: cameraAuthStatus,
                        didSaveCurrentScanToStudio: didSaveCurrentScanToStudio,
                        targetLabel: request.targetLabel,
                        preferredCollection: preferredUnlockedCollection,
                        onApplyPayload: request.onApplyPayload,
                        onRecognizedPayload: { code, sym in
                            presentScannedPayload(code, symbology: sym)
                        },
                        onPromptManualEntry: {
                            quickCodeInput = ""
                            showQuickCodeEntryAlert = true
                        },
                        onSwitchToCreate: {
                            withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                                selectedTab = .generate
                            }
                        },
                        onPickPhoto: {
                            showPhotoLibraryPicker = true
                        },
                        onShutterTap: {
                            if let clipImg = UIPasteboard.general.image,
                               let png = clipImg.pngData(),
                               !BarcodeEngine.detectBarcodes(in: png).isEmpty {
                                handleScannedImageData(png)
                            } else if !canRunLiveCamera {
                                showPhotoLibraryPicker = true
                            } else {
                                quickCodeInput = ""
                                showQuickCodeEntryAlert = true
                            }
                        },
                        onRescan: {
                            withAnimation(.snappy(duration: 0.24, extraBounce: 0)) {
                                scannedCode = ""
                                capturedPhotoBackdrop = nil
                                didSaveCurrentScanToStudio = false
                                activeSavedScanID = nil
                            }
                        },
                        onOpenDetails: {
                            openNotesEditorForCurrentScan()
                        },
                        onOpenMatchedDocument: { matchedDoc in
                            navigateToWorkspaceDocument(matchedDoc)
                        },
                        onSaveToPreferredCollection: { col, title, cleanCode, resolvedSym in
                            createAutoFilledDocument(
                                in: col,
                                title: title,
                                payload: cleanCode,
                                notes: "",
                                symbology: resolvedSym
                            )
                        },
                        onSaveToStudio: {
                            quickSaveCurrentScanToStudio()
                        },
                        onSaveToNote: { title, cleanCode, resolvedSym in
                            destinationPicker = .note(
                                title: title,
                                payload: cleanCode,
                                notes: "",
                                symbology: resolvedSym
                            )
                        },
                        onSaveToDocument: { title, cleanCode, resolvedSym in
                            destinationPicker = .document(
                                title: title,
                                payload: cleanCode,
                                notes: "",
                                symbology: resolvedSym
                            )
                        },
                        onSaveToWebClips: { title, urlStr in
                            requestSaveURLToWebClips(title: title, urlString: urlStr, notes: "")
                        },
                        onCloseAfterApply: {
                            closeStudio()
                        }
                    )

                case .generate:
                    BarcodeStudioCreateListView(
                        activePreset: Binding(
                            get: { activePreset },
                            set: { applyPresetSelection($0) }
                        ),
                        title: $generatorTitle,
                        payload: $generatorPayload,
                        symbology: $generatorSymbology,
                        generationOptions: $generationOptions,
                        wifiSSID: $wifiSSID,
                        wifiPassword: $wifiPassword,
                        skuPrefix: $skuPrefix,
                        aamvaDraft: $aamvaDraft,
                        gs1Preset: $gs1Preset,
                        isInlineTutorialPreview: isInlineTutorialPreview,
                        targetLabel: request.targetLabel,
                        isFocusedPickerMode: request.onApplyPayload != nil,
                        preferredCollection: preferredUnlockedCollection,
                        onSyncWiFi: {
                            syncWiFiGeneratorPayload()
                        },
                        onSyncAAMVA: {
                            syncAAMVAGeneratorPayload()
                        },
                        onSyncGS1: {
                            syncGS1GeneratorPayload()
                        },
                        onGenerateNextSKU: {
                            skuCounter &+= 1
                            generatorSymbology = .code128
                            generatorPayload = BarcodeEngine.generateSequentialSKU(prefix: skuPrefix, sequenceNumber: skuCounter)
                        },
                        onChooseDocumentLink: {
                            showDocDeepLinkPickerSheet = true
                        },
                        onApplyPayload: { diag in
                            guard diag.isValid, let onApply = request.onApplyPayload else { return }
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            onApply(diag.normalizedPayload, diag.resolvedSymbology)
                            closeStudio()
                        },
                        onSaveToPreferredCollection: { col, diag in
                            guard diag.isValid else { return }
                            createAutoFilledDocument(
                                in: col,
                                title: generatorTitle,
                                payload: diag.normalizedPayload,
                                notes: "",
                                symbology: diag.resolvedSymbology
                            )
                        },
                        onSaveToStudio: { diag in
                            guard diag.isValid else { return }
                            if let saved = try? store.coreStore.upsertSavedBarcode(
                                title: generatorTitle,
                                payload: diag.normalizedPayload,
                                symbology: diag.resolvedSymbology,
                                qrCorrectionLevel: generationOptions.qrCorrectionLevel,
                                generationOptions: generationOptions
                            ) {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                showStudioToast("Saved “\(saved.title)” in Studio")
                            }
                        },
                        onSaveToNote: { diag in
                            destinationPicker = .note(
                                title: generatorTitle,
                                payload: diag.isValid ? diag.normalizedPayload : generatorPayload,
                                notes: "",
                                symbology: diag.resolvedSymbology
                            )
                        },
                        onSaveToDocument: { diag in
                            destinationPicker = .document(
                                title: generatorTitle,
                                payload: diag.isValid ? diag.normalizedPayload : generatorPayload,
                                notes: "",
                                symbology: diag.resolvedSymbology
                            )
                        },
                        onSaveToWebClips: { urlStr in
                            requestSaveURLToWebClips(title: generatorTitle, urlString: urlStr, notes: "")
                        }
                    )

                case .saved:
                    BarcodeStudioSavedListView(
                        items: savedItems,
                        isFocusedPickerMode: request.onApplyPayload != nil,
                        onSelectItem: { item in
                            if let onApply = request.onApplyPayload {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                onApply(item.payload, item.symbology)
                                closeStudio()
                            } else {
                                openNotesEditor(
                                    id: item.id,
                                    title: item.title,
                                    payload: item.payload,
                                    notes: item.notesMarkdown,
                                    symbology: item.symbology,
                                    options: item.generationOptions,
                                    timestamp: item.updatedAt,
                                    isSaved: true
                                )
                            }
                        },
                        onEditItemInDetail: { item in
                            openNotesEditor(
                                id: item.id,
                                title: item.title,
                                payload: item.payload,
                                notes: item.notesMarkdown,
                                symbology: item.symbology,
                                options: item.generationOptions,
                                timestamp: item.updatedAt,
                                isSaved: true
                            )
                        },
                        onSwitchTab: { nextTab in
                            withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                                selectedTab = nextTab
                            }
                        },
                        onCopyImage: { item in
                            CurioBarcodeClipboardHelper.copyPNG(
                                payload: item.payload,
                                symbology: item.symbology,
                                qrCorrectionLevel: item.qrCorrectionLevel,
                                options: item.generationOptions
                            )
                            showStudioToast("Copied barcode image")
                        },
                        onSaveToNote: { item in
                            destinationPicker = .note(
                                title: item.title,
                                payload: item.payload,
                                notes: item.notesMarkdown,
                                symbology: item.symbology
                            )
                        },
                        onSaveToDocument: { item in
                            destinationPicker = .document(
                                title: item.title,
                                payload: item.payload,
                                notes: item.notesMarkdown,
                                symbology: item.symbology
                            )
                        },
                        onDelete: { item in
                            try? store.coreStore.deleteSavedBarcode(id: item.id)
                            showStudioToast("Removed saved barcode")
                        }
                    )
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                Picker("Barcode Studio Mode", selection: $selectedTab) {
                    Text("Scan").tag(MobileBarcodeStudioRequest.Tab.scan)
                    Text("Create").tag(MobileBarcodeStudioRequest.Tab.generate)
                    Text(savedCount > 0 ? "Saved (\(savedCount))" : "Saved")
                        .tag(MobileBarcodeStudioRequest.Tab.saved)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 8)
                .background {
                    if selectedTab != .scan {
                        Color(.systemGroupedBackground)
                    }
                }
            }
            .navigationTitle(request.targetLabel ?? "Barcode Studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(selectedTab == .scan ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        closeStudio()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Close Barcode Studio")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if selectedTab == .generate {
                        Button {
                            CurioMobileKeyboardDismisser.dismiss()
                            shareBarcodeAndNotes(
                                title: generatorTitle,
                                payload: generatorDiag.isValid ? generatorDiag.normalizedPayload : generatorPayload,
                                notes: "",
                                symbology: generatorDiag.resolvedSymbology,
                                options: generationOptions
                            )
                        } label: {
                            CurioAppleToolbarIcon("square.and.arrow.up")
                        }
                        .disabled(!generatorDiag.isValid)
                        .accessibilityLabel("Share Barcode")
                    }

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

                        if selectedTab == .scan && deviceHasTorch {
                            Divider()
                            Button {
                                setTorch(!isTorchOn)
                            } label: {
                                Label(
                                    isTorchOn ? "Turn Off Flashlight" : "Turn On Flashlight",
                                    systemImage: isTorchOn ? "flashlight.off.fill" : "flashlight.on.fill"
                                )
                            }
                        }
                    } label: {
                        CurioAppleToolbarIcon(isTorchOn ? "flashlight.on.fill" : "ellipsis")
                    }
                    .accessibilityLabel("Barcode Studio Options")
                }

                if showsConfirmationCheckmark {
                    if #available(iOS 26.0, *) {
                        ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    }

                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            if isStudioKeyboardVisible {
                                CurioMobileKeyboardDismisser.dismiss()
                            } else if let onApply = request.onApplyPayload, generatorDiag.isValid {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                onApply(generatorDiag.normalizedPayload, generatorDiag.resolvedSymbology)
                                closeStudio()
                            }
                        } label: {
                            CurioAppleToolbarIcon("checkmark")
                        }
                        .disabled(!isStudioKeyboardVisible && !generatorDiag.isValid)
                        .accessibilityLabel(isStudioKeyboardVisible ? "Done Editing" : "Use Barcode")
                    }
                }
            }
        }
    }

    // MARK: - Actions & Workspace Integration Helpers

    private func closeStudio() {
        CurioMobileKeyboardDismisser.dismiss()
        setTorch(false)
        if let onCloseOverride {
            onCloseOverride()
        } else {
            dismiss()
        }
    }

    private func navigateToWorkspaceDocument(_ doc: DocumentRecord) {
        CurioMobileKeyboardDismisser.dismiss()
        setTorch(false)
        store.selectedTab = 0
        store.selectedCollectionID = doc.collectionID
        store.selectedDocumentID = doc.id
        if horizontalSizeClass == .compact {
            store.collectionsNavPath = [.collection(doc.collectionID), .document(doc.id)]
        } else {
            store.collectionsNavPath = []
        }
        if let onCloseOverride {
            onCloseOverride()
        } else {
            dismiss()
        }
    }

    private func createAutoFilledDocument(
        in collection: CollectionSchema,
        title: String,
        payload: String,
        notes: String,
        symbology: BarcodeSymbologyKind
    ) {
        let parsed = BarcodePayloadParser.parse(payload, symbology: symbology)
        let instantCatalog: CatalogSearchItem? = {
            if let isbn = parsed.isbn13ForCatalogLookup {
                return store.coreStore.searchInstantCatalog(query: isbn, category: .books, limit: 1).first
            }
            if let retail = parsed.retailCodeForCatalogLookup {
                return store.coreStore.searchInstantCatalog(query: retail, category: .generalWiki, limit: 1).first
            }
            return nil
        }()

        if (parsed.isStructured || instantCatalog != nil),
           let created = try? store.coreStore.createDocumentFromParsedBarcode(
               in: collection.id,
               payload: payload,
               symbology: symbology,
               catalogItem: instantCatalog
           ) {
            let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanNotes.isEmpty {
                _ = try? store.coreStore.applyBarcodeToDocument(
                    documentID: created.id,
                    payload: payload,
                    symbology: symbology,
                    additionalNoteText: cleanNotes
                )
            }
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            let docTitle = created.primaryTitle(fields: store.fields(for: collection.id))
            showStudioToast("Added “\(docTitle)” to \(collection.name)")
            return
        }

        let fields = store.fields(for: collection.id)
        var values: [UUID: FieldValue] = [:]
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? SavedBarcodeItem.suggestedTitle(for: payload, symbology: symbology)
            : title
        if let titleField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text }) {
            values[titleField.id] = .text(cleanTitle)
        }
        if let created = try? store.coreStore.upsertDocument(
            DocumentRecord(collectionID: collection.id, values: values),
            editedFieldIDs: Set(values.keys)
        ) {
            _ = try? store.coreStore.applyBarcodeToDocument(
                documentID: created.id,
                payload: payload,
                symbology: symbology,
                additionalNoteText: notes
            )
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            showStudioToast("Added “\(cleanTitle)” to \(collection.name)")
        }
    }

    private func requestSaveURLToWebClips(title: String, urlString: String, notes: String) {
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            pendingWebClipOfflineURL = (title: title, urlString: urlString, notes: notes)
            showWebClipOfflineAlert = true
        } else {
            saveURLToWebClipsNow(title: title, urlString: urlString, notes: notes)
        }
    }

    private func saveURLToWebClipsNow(title: String, urlString: String, notes: String) {
        let resolvedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? WebClipDraftPayload.cleanDomain(from: urlString)
            : title
        let draft = WebClipDraftPayload(
            title: resolvedTitle.isEmpty ? urlString : resolvedTitle,
            urlString: urlString,
            note: notes
        )
        if (try? store.coreStore.ingestWebClipDraft(draft)) != nil {
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            showStudioToast("Saved to Web Clips")
        }
    }

    private func applyPresetSelection(_ preset: BarcodeStudioGeneratorPreset) {
        activePreset = preset
        switch preset {
        case .textOrLink:
            if generatorPayload.hasPrefix("WIFI:") || generatorPayload.hasPrefix("curio://") || BarcodeAAMVACodec.looksLikeAAMVA(generatorPayload) {
                generatorPayload = "https://curiodb.app"
            }
            generatorSymbology = .auto
        case .wifi:
            generatorSymbology = .qr
            syncWiFiGeneratorPayload()
        case .assetSKU:
            generatorSymbology = .code128
            generatorPayload = BarcodeEngine.generateSequentialSKU(prefix: skuPrefix, sequenceNumber: skuCounter)
        case .aamvaID:
            syncAAMVAGeneratorPayload()
        case .gs1UDI:
            syncGS1GeneratorPayload()
        case .documentLink:
            generatorSymbology = .qr
            showDocDeepLinkPickerSheet = true
        }
    }

    private func syncAAMVAGeneratorPayload() {
        generatorSymbology = .pdf417
        generationOptions.pdf417 = .aamvaDefault
        generatorPayload = BarcodeAAMVACodec.buildPayload(from: aamvaDraft)
    }

    private func syncGS1GeneratorPayload() {
        if gs1Preset.useDigitalLinkURL {
            if generatorSymbology != .dataMatrix { generatorSymbology = .qr }
        } else if generatorSymbology != .dataMatrix {
            generatorSymbology = .gs1_128
        }
        generatorPayload = BarcodeEngine.makeGS1PresetPayload(
            gtin: gs1Preset.gtin,
            expirationYYMMDD: gs1Preset.expirationYYMMDD,
            lotNumber: gs1Preset.lotNumber,
            serialNumber: gs1Preset.serialNumber,
            useDigitalLinkURL: gs1Preset.useDigitalLinkURL
        )
    }

    private func syncWiFiGeneratorPayload() {
        guard !wifiSSID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        generatorSymbology = .qr
        generatorPayload = BarcodeEngine.makeWiFiPayload(ssid: wifiSSID, password: wifiPassword)
        if generatorTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            generatorTitle = wifiSSID
        }
    }

    private func presentScannedPayload(_ raw: String, symbology: BarcodeSymbologyKind) {
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let resolved = symbology == .auto ? BarcodeEngine.inferSymbology(for: raw) : symbology
        let clean = BarcodeEngine.normalizePreservingControlStructureIfNeeded(raw, symbology: resolved, options: generationOptions)
        withAnimation(.snappy(duration: 0.26, extraBounce: 0)) {
            scannedCode = clean
            scannedSymbology = resolved
            didSaveCurrentScanToStudio = false
            activeSavedScanID = nil
        }
        generatorPayload = clean
        generatorSymbology = resolved
    }

    private func handleScannedImageData(_ data: Data) {
        if let uiImage = UIImage(data: data) {
            capturedPhotoBackdrop = uiImage
        }
        let detected = BarcodeEngine.detectBarcodes(in: data)
        if let first = detected.first {
            if let layout = first.pdf417Layout {
                generationOptions.pdf417 = layout.asPDF417Options
            }
            presentScannedPayload(first.payload, symbology: first.symbology)
        } else {
            capturedPhotoBackdrop = nil
            showStudioToast("No barcode found in photo")
        }
    }

    private func pasteFromClipboardAndScan() {
        if let img = UIPasteboard.general.image, let png = img.pngData() {
            handleScannedImageData(png)
        } else if let rawText = UIPasteboard.general.string, !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let sym = BarcodeEngine.inferSymbology(for: rawText)
            presentScannedPayload(rawText, symbology: sym)
        } else {
            showStudioToast("Clipboard is empty")
        }
    }

    private func quickSaveCurrentScanToStudio() {
        guard !scannedCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let clean = BarcodeEngine.normalizePreservingControlStructureIfNeeded(scannedCode, symbology: scannedSymbology, options: generationOptions)
        let title = SavedBarcodeItem.suggestedTitle(for: clean, symbology: scannedSymbology)
        let parsed = BarcodePayloadParser.parse(clean, symbology: scannedSymbology)
        let defaultNotes = parsed.isStructured ? parsed.formattedMarkdown(includeHeading: true) : ""
        if let saved = try? store.coreStore.upsertSavedBarcode(
            id: activeSavedScanID,
            title: title,
            payload: clean,
            notesMarkdown: defaultNotes,
            symbology: scannedSymbology,
            qrCorrectionLevel: generationOptions.qrCorrectionLevel,
            generationOptions: generationOptions
        ) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.snappy(duration: 0.18, extraBounce: 0)) {
                didSaveCurrentScanToStudio = true
                activeSavedScanID = saved.id
            }
            showStudioToast("Saved in Barcode Studio")
        }
    }

    private func openNotesEditorForCurrentScan() {
        guard !scannedCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let clean = BarcodeEngine.normalizePreservingControlStructureIfNeeded(scannedCode, symbology: scannedSymbology, options: generationOptions)
        let existing = activeSavedScanID.flatMap { id in
            store.coreStore.loadSavedBarcodes().first(where: { $0.id == id })
        }
        let suggested: String = {
            if let existingTitle = existing?.title, !existingTitle.isEmpty {
                return existingTitle
            }
            if let matchedDoc = store.coreStore.resolveBarcodeOrDeepLinkMatchingDocuments(clean).first {
                return matchedDoc.primaryTitle(fields: store.fields(for: matchedDoc.collectionID))
            }
            return SavedBarcodeItem.suggestedTitle(for: clean, symbology: scannedSymbology)
        }()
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
            options: existing?.generationOptions ?? generationOptions,
            isSaved: existing != nil
        )
    }

    private func openNotesEditor(
        id: UUID?,
        title: String,
        payload: String,
        notes: String,
        symbology: BarcodeSymbologyKind,
        options: BarcodeGenerationOptions,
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
        editorGenerationOptions = options
        editorTimestamp = timestamp
        editorIsSavedInStudio = isSaved
        withAnimation(.snappy(duration: 0.24, extraBounce: 0)) {
            isNotesEditorPresented = true
        }
    }

    private func persistEditorBarcodeToStudio() {
        guard !editorPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let cleanPayload = BarcodeEngine.normalizePreservingControlStructureIfNeeded(
            editorPayload,
            symbology: editorSymbology,
            options: editorGenerationOptions
        )
        if let saved = try? store.coreStore.upsertSavedBarcode(
            id: editorBarcodeID,
            title: editorTitle,
            payload: cleanPayload,
            notesMarkdown: editorNotes,
            symbology: editorSymbology,
            qrCorrectionLevel: editorGenerationOptions.qrCorrectionLevel,
            generationOptions: editorGenerationOptions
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
        options: BarcodeGenerationOptions
    ) {
        var items: [Any] = []
        if let png = BarcodeEngine.renderPNGData(
            payload: payload,
            symbology: symbology,
            qrCorrectionLevel: options.qrCorrectionLevel,
            options: options,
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
        guard enabled || isTorchOn else { return }
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
            isTorchOn = false
            return
        }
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

// MARK: - Subview 1: Full-Screen Camera Scan Stage + Slide-Up Scan Result Card

private struct BarcodeStudioScanStageView: View {
    @Bindable var store: MobileWorkspaceStore
    let scannedCode: String
    let scannedSymbology: BarcodeSymbologyKind
    let capturedPhotoBackdrop: UIImage?
    let canRunLiveCamera: Bool
    let cameraAuthStatus: AVAuthorizationStatus
    let didSaveCurrentScanToStudio: Bool
    let targetLabel: String?
    let preferredCollection: CollectionSchema?
    let onApplyPayload: ((String, BarcodeSymbologyKind) -> Void)?
    let onRecognizedPayload: (String, BarcodeSymbologyKind) -> Void
    let onPromptManualEntry: () -> Void
    let onSwitchToCreate: () -> Void
    let onPickPhoto: () -> Void
    let onShutterTap: () -> Void
    let onRescan: () -> Void
    let onOpenDetails: () -> Void
    let onOpenMatchedDocument: (DocumentRecord) -> Void
    let onSaveToPreferredCollection: (CollectionSchema, String, String, BarcodeSymbologyKind) -> Void
    let onSaveToStudio: () -> Void
    let onSaveToNote: (String, String, BarcodeSymbologyKind) -> Void
    let onSaveToDocument: (String, String, BarcodeSymbologyKind) -> Void
    let onSaveToWebClips: (String, String) -> Void
    let onCloseAfterApply: () -> Void

    var body: some View {
        let hasActiveScan = !scannedCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        ZStack {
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
                        isPaused: hasActiveScan,
                        onRecognized: onRecognizedPayload
                    )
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

            GeometryReader { geo in
                let reticleWidth = min(304, max(220, geo.size.width - 72))
                let reticleHeight = round(reticleWidth * 0.68)

                ZStack {
                    if !hasActiveScan {
                        VStack(spacing: 18) {
                            VisualIntelligenceCornerReticleShape(cornerRadius: 24, armLength: 36)
                                .stroke(
                                    Color(hex: "#FFD60A"),
                                    style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
                                )
                                .frame(width: reticleWidth, height: reticleHeight)
                                .shadow(color: .black.opacity(0.35), radius: 8, y: 2)

                            if cameraAuthStatus == .denied,
                               let url = URL(string: UIApplication.openSettingsURLString) {
                                Button {
                                    UIApplication.shared.open(url)
                                } label: {
                                    Label("Allow Camera in Settings", systemImage: "camera.fill")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(.ultraThinMaterial, in: Capsule())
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
                            BarcodeStudioScanResultCardView(
                                store: store,
                                scannedCode: scannedCode,
                                scannedSymbology: scannedSymbology,
                                didSaveToStudio: didSaveCurrentScanToStudio,
                                targetLabel: targetLabel,
                                preferredCollection: preferredCollection,
                                onApplyPayload: onApplyPayload,
                                onRescan: onRescan,
                                onOpenDetails: onOpenDetails,
                                onOpenMatchedDocument: onOpenMatchedDocument,
                                onSaveToPreferredCollection: onSaveToPreferredCollection,
                                onSaveToStudio: onSaveToStudio,
                                onSaveToNote: onSaveToNote,
                                onSaveToDocument: onSaveToDocument,
                                onSaveToWebClips: onSaveToWebClips,
                                onCloseAfterApply: onCloseAfterApply
                            )
                            .frame(maxWidth: 540)
                            .padding(.horizontal, 14)
                            .padding(.bottom, max(12, geo.safeAreaInsets.bottom > 0 ? 8 : 16))
                            .transition(.move(edge: .bottom).combined(with: .opacity))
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
            Button(action: onPromptManualEntry) {
                HStack(spacing: 7) {
                    Image(systemName: "barcode.viewfinder")
                        .font(.subheadline.weight(.semibold))
                    Text(canRunLiveCamera ? "Scan Barcode or QR Code" : "Enter or Scan Code")
                        .font(.subheadline.weight(.medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 40)
                .background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(.plain)

            HStack(spacing: 40) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onSwitchToCreate()
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(.ultraThinMaterial)
                                .frame(width: 48, height: 48)
                            Image(systemName: "qrcode")
                                .font(.body.weight(.medium))
                                .foregroundStyle(.white)
                        }
                        Text("Create")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .frame(width: 66)
                }
                .buttonStyle(.plain)

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onShutterTap()
                } label: {
                    ZStack {
                        Circle()
                            .strokeBorder(Color.white.opacity(0.88), lineWidth: 3.5)
                            .frame(width: 74, height: 74)
                        Circle()
                            .fill(Color(red: 0.96, green: 0.95, blue: 0.93))
                            .frame(width: 60, height: 60)
                    }
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Capture Barcode")

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onPickPhoto()
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(.ultraThinMaterial)
                                .frame(width: 48, height: 48)
                            Image(systemName: "photo.badge.magnifyingglass")
                                .font(.body.weight(.medium))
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
}

private struct BarcodeStudioScanResultCardView: View {
    @Bindable var store: MobileWorkspaceStore
    let scannedCode: String
    let scannedSymbology: BarcodeSymbologyKind
    let didSaveToStudio: Bool
    let targetLabel: String?
    let preferredCollection: CollectionSchema?
    let onApplyPayload: ((String, BarcodeSymbologyKind) -> Void)?
    let onRescan: () -> Void
    let onOpenDetails: () -> Void
    let onOpenMatchedDocument: (DocumentRecord) -> Void
    let onSaveToPreferredCollection: (CollectionSchema, String, String, BarcodeSymbologyKind) -> Void
    let onSaveToStudio: () -> Void
    let onSaveToNote: (String, String, BarcodeSymbologyKind) -> Void
    let onSaveToDocument: (String, String, BarcodeSymbologyKind) -> Void
    let onSaveToWebClips: (String, String) -> Void
    let onCloseAfterApply: () -> Void

    var body: some View {
        let cleanCode = scannedCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let diag = BarcodeEngine.validate(payload: cleanCode, symbology: scannedSymbology)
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
        let cardTitle: String = {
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
        let httpURLString = BarcodeStudioURLHelper.normalizedHTTPURLString(from: cleanCode)

        VStack(alignment: .leading, spacing: 12) {
            Capsule()
                .fill(Color.primary.opacity(0.18))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity, alignment: .center)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(cardTitle)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button("Rescan") {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onRescan()
                }
                .font(.body)
                .foregroundStyle(Color.blue)
                .buttonStyle(.plain)
            }

            Button(action: onOpenDetails) {
                HStack(spacing: 12) {
                    Image(systemName: "qrcode")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 24)
                    Text(cleanCode)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 6)
                    Text("Details")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    CurioAppleDisclosureChevron()
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
            }
            .buttonStyle(.plain)

            if let onApply = onApplyPayload {
                VStack(spacing: 0) {
                    cardActionRow(
                        icon: "checkmark.circle.fill",
                        title: targetLabel.map { "Use for \($0)" } ?? "Use Barcode",
                        tintBlue: true,
                        showsChevron: false
                    ) {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onApply(cleanCode, diag.resolvedSymbology)
                        onCloseAfterApply()
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
            } else {
                VStack(spacing: 0) {
                    if let matchedDoc {
                        cardActionRow(
                            icon: matchedCol?.iconName ?? "doc.text",
                            title: "Open “\(cardTitle)”",
                            tintBlue: true,
                            showsChevron: true
                        ) {
                            onOpenMatchedDocument(matchedDoc)
                        }
                        Divider().padding(.leading, 50)
                    } else if let prefCol = preferredCollection {
                        cardActionRow(
                            icon: "square.and.pencil",
                            title: "New Document in \(prefCol.name)",
                            tintBlue: true,
                            showsChevron: false
                        ) {
                            onSaveToPreferredCollection(prefCol, cardTitle, cleanCode, diag.resolvedSymbology)
                        }
                        Divider().padding(.leading, 50)
                    }

                    cardActionRow(
                        icon: didSaveToStudio ? "checkmark.circle.fill" : "barcode",
                        title: didSaveToStudio ? "Saved in Studio" : "Save to Barcode",
                        tintBlue: matchedDoc == nil && preferredCollection == nil,
                        showsChevron: false,
                        action: onSaveToStudio
                    )

                    Divider().padding(.leading, 50)

                    cardActionRow(
                        icon: "note.text",
                        title: "Save to Note",
                        tintBlue: false,
                        showsChevron: true
                    ) {
                        onSaveToNote(cardTitle, cleanCode, diag.resolvedSymbology)
                    }

                    Divider().padding(.leading, 50)

                    cardActionRow(
                        icon: "doc.text",
                        title: "Save to Document",
                        tintBlue: false,
                        showsChevron: true
                    ) {
                        onSaveToDocument(cardTitle, cleanCode, diag.resolvedSymbology)
                    }

                    if let httpURLString {
                        Divider().padding(.leading, 50)
                        cardActionRow(
                            icon: "globe",
                            title: "Save to Web Clips",
                            tintBlue: false,
                            showsChevron: false
                        ) {
                            onSaveToWebClips(cardTitle, httpURLString)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
    }

    private func cardActionRow(
        icon: String,
        title: String,
        tintBlue: Bool,
        showsChevron: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            CurioMobileSlideUpPickerRow(
                iconName: icon,
                title: title,
                tintBlue: tintBlue,
                showsChevron: showsChevron
            )
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Subview 2: Native Inset-Grouped `Create` View (1:1 `Edit field` Metrics)

private struct BarcodeStudioCreateListView: View {
    @Binding var activePreset: BarcodeStudioGeneratorPreset
    @Binding var title: String
    @Binding var payload: String
    @Binding var symbology: BarcodeSymbologyKind
    @Binding var generationOptions: BarcodeGenerationOptions
    @Binding var wifiSSID: String
    @Binding var wifiPassword: String
    @Binding var skuPrefix: String
    @Binding var aamvaDraft: AAMVACredentialDraft
    @Binding var gs1Preset: MobileGS1PresetState
    let isInlineTutorialPreview: Bool
    let targetLabel: String?
    let isFocusedPickerMode: Bool
    let preferredCollection: CollectionSchema?
    let onSyncWiFi: () -> Void
    let onSyncAAMVA: () -> Void
    let onSyncGS1: () -> Void
    let onGenerateNextSKU: () -> Void
    let onChooseDocumentLink: () -> Void
    let onApplyPayload: (BarcodeValidationDiagnosis) -> Void
    let onSaveToPreferredCollection: (CollectionSchema, BarcodeValidationDiagnosis) -> Void
    let onSaveToStudio: (BarcodeValidationDiagnosis) -> Void
    let onSaveToNote: (BarcodeValidationDiagnosis) -> Void
    let onSaveToDocument: (BarcodeValidationDiagnosis) -> Void
    let onSaveToWebClips: (String) -> Void

    @State private var isContentExpanded: Bool = false
    @FocusState private var isContentFocused: Bool

    var body: some View {
        let diag = BarcodeEngine.validate(payload: payload, symbology: symbology, options: generationOptions)
        let httpURLString = BarcodeStudioURLHelper.normalizedHTTPURLString(from: diag.isValid ? diag.normalizedPayload : payload)

        List {
            Section {
                CurioBarcodePreviewCard(
                    payload: payload,
                    symbology: symbology,
                    qrCorrectionLevel: generationOptions.qrCorrectionLevel,
                    generationOptions: generationOptions,
                    displaySize: isInlineTutorialPreview ? .compact : .standard,
                    showsActionRow: diag.isValid
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color(.secondarySystemGroupedBackground))
            }

            Section {
                HStack(spacing: 12) {
                    Text("Label")
                        .foregroundStyle(.primary)
                    Spacer(minLength: 12)
                    TextField("Optional", text: $title)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(.primary)
                }

                Picker("Type", selection: $activePreset) {
                    ForEach(BarcodeStudioGeneratorPreset.allCases) { preset in
                        Text(preset.rawValue).tag(preset)
                    }
                }

                Picker(selection: $symbology) {
                    ForEach(BarcodeSymbologyKind.allCases) { kind in
                        Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: kind)).tag(kind)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text("Format")
                        MobileInlineInfoButton(
                            title: CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology),
                            summary: CurioBarcodeFriendlyCopy.plainSubtitle(for: diag.resolvedSymbology)
                        )
                    }
                }

                MobileBarcodePrecisionOptionsRowsView(
                    resolvedSymbology: diag.resolvedSymbology,
                    options: $generationOptions
                )
            } header: {
                CurioMobileSectionHeader("Options")
            }
            .textCase(nil)

            Section {
                switch activePreset {
                case .wifi:
                    HStack(spacing: 12) {
                        Text("Network")
                            .foregroundStyle(.primary)
                        Spacer(minLength: 12)
                        TextField("SSID", text: $wifiSSID)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: wifiSSID) { _, _ in onSyncWiFi() }
                    }

                    HStack(spacing: 12) {
                        Text("Password")
                            .foregroundStyle(.primary)
                        Spacer(minLength: 12)
                        SecureField("Optional", text: $wifiPassword)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: wifiPassword) { _, _ in onSyncWiFi() }
                    }

                case .assetSKU:
                    HStack(spacing: 12) {
                        Text("Prefix")
                            .foregroundStyle(.primary)
                        Spacer(minLength: 12)
                        TextField("ITEM", text: $skuPrefix)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                    }

                    HStack(spacing: 12) {
                        Text("Code")
                            .foregroundStyle(.primary)
                        Spacer(minLength: 12)
                        TextField("Asset code", text: $payload)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onGenerateNextSKU()
                    } label: {
                        Text("Next Sequential Code")
                            .foregroundStyle(Color.blue)
                    }

                case .aamvaID:
                    MobileBarcodeAAMVAPresetRowsView(draft: $aamvaDraft, onChanged: onSyncAAMVA)

                case .gs1UDI:
                    MobileBarcodeGS1PresetRowsView(state: $gs1Preset, onChanged: onSyncGS1)

                case .documentLink:
                    Button(action: onChooseDocumentLink) {
                        HStack(spacing: 12) {
                            Text("Document")
                                .foregroundStyle(.primary)
                            Spacer(minLength: 8)
                            Text(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Choose…" : title)
                                .foregroundStyle(Color.blue)
                                .lineLimit(1)
                            CurioAppleDisclosureChevron()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                case .textOrLink:
                    ZStack(alignment: .topLeading) {
                        if payload.isEmpty {
                            Text("Enter link, code, or text…")
                                .font(.body)
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }

                        TextEditor(text: $payload)
                            .focused($isContentFocused)
                            .font(.body)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: isContentExpanded ? 220 : (isInlineTutorialPreview ? 72 : 104))
                            .onChange(of: payload) { _, next in
                                if next.contains("\n"), symbology != .auto, !symbology.isTwoDimensional {
                                    symbology = .qr
                                }
                            }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                HStack {
                    CurioMobileSectionHeader("Content")
                    Spacer()
                    if activePreset == .textOrLink {
                        HStack(spacing: 14) {
                            if !payload.isEmpty {
                                Button("Clear") {
                                    payload = ""
                                }
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .buttonStyle(.plain)
                            }

                            Button(isContentExpanded ? "Compact" : "Expand") {
                                withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                                    isContentExpanded.toggle()
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(Color.blue)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .textCase(nil)

            Section {
                if isFocusedPickerMode {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onApplyPayload(diag)
                    } label: {
                        CurioMobileSlideUpPickerRow(
                            iconName: "checkmark.circle.fill",
                            title: targetLabel.map { "Use for \($0)" } ?? "Use Barcode",
                            tintBlue: true
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!diag.isValid)
                } else {
                    if let prefCol = preferredCollection {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onSaveToPreferredCollection(prefCol, diag)
                        } label: {
                            CurioMobileSlideUpPickerRow(
                                iconName: "square.and.pencil",
                                title: "New Document in \(prefCol.name)",
                                tintBlue: true
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!diag.isValid)
                    }

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onSaveToStudio(diag)
                    } label: {
                        CurioMobileSlideUpPickerRow(
                            iconName: "barcode",
                            title: "Save to Barcode",
                            tintBlue: preferredCollection == nil
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!diag.isValid)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onSaveToNote(diag)
                    } label: {
                        CurioMobileSlideUpPickerRow(
                            iconName: "note.text",
                            title: "Save to Note",
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!diag.isValid)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onSaveToDocument(diag)
                    } label: {
                        CurioMobileSlideUpPickerRow(
                            iconName: "doc.text",
                            title: "Save to Document",
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!diag.isValid)

                    if let httpURLString {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onSaveToWebClips(httpURLString)
                        } label: {
                            CurioMobileSlideUpPickerRow(
                                iconName: "globe",
                                title: "Save to Web Clips"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            } footer: {
                if isFocusedPickerMode, let targetLabel {
                    Text("Tap ✓ or Use for \(targetLabel) to apply this barcode directly.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
        .curioMobileListEdgeBlur()
    }
}

// MARK: - Subview 3: Native Inset-Grouped `Saved` Library View

private struct BarcodeStudioSavedListView: View {
    let items: [SavedBarcodeItem]
    let isFocusedPickerMode: Bool
    let onSelectItem: (SavedBarcodeItem) -> Void
    let onEditItemInDetail: (SavedBarcodeItem) -> Void
    let onSwitchTab: (MobileBarcodeStudioRequest.Tab) -> Void
    let onCopyImage: (SavedBarcodeItem) -> Void
    let onSaveToNote: (SavedBarcodeItem) -> Void
    let onSaveToDocument: (SavedBarcodeItem) -> Void
    let onDelete: (SavedBarcodeItem) -> Void

    var body: some View {
        if items.isEmpty {
            ContentUnavailableView {
                Label("No Saved Barcodes", systemImage: "qrcode.viewfinder")
            } description: {
                Text("Scan or create a barcode and tap Save to Barcode to keep it handy here.")
            } actions: {
                HStack(spacing: 12) {
                    Button("Scan") {
                        onSwitchTab(.scan)
                    }
                    .buttonStyle(.bordered)

                    Button("Create") {
                        onSwitchTab(.generate)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground))
        } else {
            List {
                Section {
                    ForEach(items) { item in
                        BarcodeStudioSavedRowView(
                            item: item,
                            isFocusedPickerMode: isFocusedPickerMode,
                            onTap: {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onSelectItem(item)
                            }
                        )
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                onDelete(item)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            if isFocusedPickerMode {
                                Button {
                                    onSelectItem(item)
                                } label: {
                                    Label("Use Barcode", systemImage: "checkmark.circle")
                                }
                                Button {
                                    onEditItemInDetail(item)
                                } label: {
                                    Label("Edit Details…", systemImage: "slider.horizontal.3")
                                }
                            }
                            Button {
                                onCopyImage(item)
                            } label: {
                                Label("Copy Barcode Image", systemImage: "photo.on.rectangle")
                            }
                            if !isFocusedPickerMode {
                                Button {
                                    onSaveToNote(item)
                                } label: {
                                    Label("Save to Note…", systemImage: "note.text")
                                }
                                Button {
                                    onSaveToDocument(item)
                                } label: {
                                    Label("Save to Document…", systemImage: "doc.text")
                                }
                            }
                            Divider()
                            Button(role: .destructive) {
                                onDelete(item)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
        }
    }
}

private struct BarcodeStudioSavedRowView: View {
    let item: SavedBarcodeItem
    let isFocusedPickerMode: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                if let cg = BarcodeEngine.renderCGImage(
                    payload: item.payload,
                    symbology: item.symbology,
                    qrCorrectionLevel: item.qrCorrectionLevel,
                    options: item.generationOptions,
                    targetPixelWidth: 280
                ) {
                    Image(decorative: cg, scale: 1.0)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(5)
                        .frame(width: 46, height: 46)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text("\(CurioBarcodeFriendlyCopy.shortTitle(for: item.symbology)) · \(item.payload)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if isFocusedPickerMode {
                    Text("Use")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.blue)
                } else {
                    CurioAppleDisclosureChevron()
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Subview 4: Full-Screen Native Inset-Grouped Barcode Detail & Notes Editor (1:1 `Edit field` Layout)

private struct BarcodeStudioDetailEditorView: View {
    @Bindable var store: MobileWorkspaceStore
    @Binding var title: String
    @Binding var payload: String
    @Binding var notes: String
    @Binding var symbology: BarcodeSymbologyKind
    @Binding var generationOptions: BarcodeGenerationOptions
    let timestamp: Date
    let isSavedInStudio: Bool
    let targetLabel: String?
    let isFocusedPickerMode: Bool
    let isKeyboardVisible: Bool
    let preferredCollection: CollectionSchema?
    let onBack: () -> Void
    let onShare: (BarcodeSymbologyKind) -> Void
    let onConfirmToolbar: (BarcodeValidationDiagnosis) -> Void
    let onOpenMatchedDocument: (DocumentRecord) -> Void
    let onSaveToPreferredCollection: (CollectionSchema, BarcodeSymbologyKind) -> Void
    let onSaveToStudio: () -> Void
    let onSaveToNote: (BarcodeSymbologyKind) -> Void
    let onSaveToDocument: (BarcodeSymbologyKind) -> Void
    let onSaveToWebClips: (String) -> Void
    let onOpenExternalURL: (URL) -> Void
    let onOpenDecodedDetails: (BarcodeSymbologyKind) -> Void

    @State private var isPayloadExpanded: Bool = false
    @FocusState private var isPayloadFocused: Bool
    @FocusState private var isNotesFocused: Bool

    var body: some View {
        let trimmedPayload = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        let diag = BarcodeEngine.validate(payload: payload, symbology: symbology, options: generationOptions)
        let parsedDoc = BarcodePayloadParser.parse(payload, symbology: diag.resolvedSymbology)
        let dateStr = timestamp.formatted(date: .long, time: .shortened)
        let matchedDoc = trimmedPayload.isEmpty ? nil : store.coreStore.resolveBarcodeOrDeepLinkMatchingDocuments(trimmedPayload).first
        let matchedCol = matchedDoc.flatMap { d in store.collections.first(where: { $0.id == d.collectionID }) }
        let httpURLString = BarcodeStudioURLHelper.normalizedHTTPURLString(from: trimmedPayload)

        NavigationStack {
            List {
                if !trimmedPayload.isEmpty {
                    Section {
                        CurioBarcodePreviewCard(
                            payload: payload,
                            symbology: symbology,
                            qrCorrectionLevel: generationOptions.qrCorrectionLevel,
                            generationOptions: generationOptions,
                            displaySize: .compact,
                            showsActionRow: true
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color(.secondarySystemGroupedBackground))
                    } footer: {
                        Text(dateStr)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if !isFocusedPickerMode, let matchedDoc {
                    let matchedTitle = matchedDoc.primaryTitle(fields: store.fields(for: matchedDoc.collectionID))
                    Section {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onOpenMatchedDocument(matchedDoc)
                        } label: {
                            CurioMobileSlideUpPickerRow(
                                iconName: matchedCol?.iconName ?? "doc.text",
                                title: "Open “\(matchedTitle)”",
                                tintBlue: true,
                                showsChevron: true
                            )
                        }
                        .buttonStyle(.plain)
                    } header: {
                        CurioMobileSectionHeader(matchedCol.map { "Matched in \($0.name)" } ?? "Matched in Curio")
                    }
                    .textCase(nil)
                }

                Section {
                    HStack(spacing: 12) {
                        Text("Title")
                            .foregroundStyle(.primary)
                        Spacer(minLength: 12)
                        TextField("Barcode Title", text: $title)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(.primary)
                    }

                    Picker(selection: $symbology) {
                        ForEach(BarcodeSymbologyKind.allCases) { kind in
                            Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: kind)).tag(kind)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text("Format")
                            MobileInlineInfoButton(
                                title: CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology),
                                summary: CurioBarcodeFriendlyCopy.plainSubtitle(for: diag.resolvedSymbology)
                            )
                        }
                    }

                    MobileBarcodePrecisionOptionsRowsView(
                        resolvedSymbology: diag.resolvedSymbology,
                        options: $generationOptions
                    )
                }

                Section {
                    if isFocusedPickerMode {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onConfirmToolbar(diag)
                        } label: {
                            CurioMobileSlideUpPickerRow(
                                iconName: "checkmark.circle.fill",
                                title: targetLabel.map { "Use for \($0)" } ?? "Use Barcode",
                                tintBlue: true
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!diag.isValid)
                    } else {
                        if matchedDoc == nil, let prefCol = preferredCollection {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onSaveToPreferredCollection(prefCol, diag.resolvedSymbology)
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: "square.and.pencil",
                                    title: "New Document in \(prefCol.name)",
                                    tintBlue: true
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(trimmedPayload.isEmpty)
                        }

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onSaveToStudio()
                        } label: {
                            CurioMobileSlideUpPickerRow(
                                iconName: isSavedInStudio ? "checkmark.circle.fill" : "barcode",
                                title: isSavedInStudio ? "Saved in Studio" : "Save to Barcode",
                                tintBlue: true
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(trimmedPayload.isEmpty)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onSaveToNote(diag.resolvedSymbology)
                        } label: {
                            CurioMobileSlideUpPickerRow(
                                iconName: "note.text",
                                title: "Save to Note",
                                showsChevron: true
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(trimmedPayload.isEmpty)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onSaveToDocument(diag.resolvedSymbology)
                        } label: {
                            CurioMobileSlideUpPickerRow(
                                iconName: "doc.text",
                                title: "Save to Document",
                                showsChevron: true
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(trimmedPayload.isEmpty)

                        if let httpURLString {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onSaveToWebClips(httpURLString)
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: "globe",
                                    title: "Save to Web Clips"
                                )
                            }
                            .buttonStyle(.plain)

                            if let externalURL = URL(string: httpURLString) {
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    onOpenExternalURL(externalURL)
                                } label: {
                                    CurioMobileSlideUpPickerRow(
                                        iconName: "safari",
                                        title: "Open Link"
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if parsedDoc.isStructured {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onOpenDecodedDetails(diag.resolvedSymbology)
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: parsedDoc.kind.symbolName,
                                    title: "Decoded Details",
                                    trailingCount: parsedDoc.totalFieldCount,
                                    showsChevron: true
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section {
                    ZStack(alignment: .topLeading) {
                        if payload.isEmpty {
                            Text("Barcode data, link, or text…")
                                .font(.body)
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }

                        TextEditor(text: $payload)
                            .focused($isPayloadFocused)
                            .font(.body)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: isPayloadExpanded ? 200 : 88)
                            .onChange(of: payload) { _, next in
                                if next.contains("\n"), symbology != .auto, !symbology.isTwoDimensional {
                                    symbology = .qr
                                }
                            }
                    }
                    .padding(.vertical, 2)
                } header: {
                    HStack {
                        CurioMobileSectionHeader("Content")
                        Spacer()
                        Button(isPayloadExpanded ? "Compact" : "Expand") {
                            withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                                isPayloadExpanded.toggle()
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(Color.blue)
                        .buttonStyle(.plain)
                    }
                }
                .textCase(nil)

                Section {
                    ZStack(alignment: .topLeading) {
                        if notes.isEmpty {
                            Text("Add notes…")
                                .font(.body)
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }

                        TextEditor(text: $notes)
                            .focused($isNotesFocused)
                            .font(.body)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 148)
                    }
                    .padding(.vertical, 2)
                } header: {
                    CurioMobileSectionHeader("Notes")
                }
                .textCase(nil)
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
            .curioMobileListEdgeBlur()
            .navigationTitle(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onBack) {
                        CurioAppleToolbarIcon("chevron.backward")
                    }
                    .accessibilityLabel("Back")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onShare(diag.resolvedSymbology)
                    } label: {
                        CurioAppleToolbarIcon("square.and.arrow.up")
                    }
                    .disabled(trimmedPayload.isEmpty)
                    .accessibilityLabel("Share Barcode")
                }

                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onConfirmToolbar(diag)
                    } label: {
                        CurioAppleToolbarIcon("checkmark")
                    }
                    .disabled(!isKeyboardVisible && trimmedPayload.isEmpty)
                    .accessibilityLabel(
                        isKeyboardVisible
                            ? "Done Editing"
                            : (isFocusedPickerMode ? "Use Barcode" : "Save")
                    )
                }
            }
        }
    }
}

// MARK: - URL Normalization Helper

private enum BarcodeStudioURLHelper {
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
