import AppIntents
import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import CurioCore
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 13. Formulas 2.0 Interactive Guide & Function Reference Sheet

public struct FormulaReferenceGuideSheet: View {
    public let siblingFields: [FieldDefinition]
    public let onInsertSnippet: (FormulaFunctionSpec) -> Void
    public let onUseExample: (FormulaFunctionSpec) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""
    @State private var selectedCategory: FormulaCategory?

    public init(
        siblingFields: [FieldDefinition],
        onInsertSnippet: @escaping (FormulaFunctionSpec) -> Void,
        onUseExample: @escaping (FormulaFunctionSpec) -> Void
    ) {
        self.siblingFields = siblingFields
        self.onInsertSnippet = onInsertSnippet
        self.onUseExample = onUseExample
    }

    private var visibleSpecs: [FormulaFunctionSpec] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            return FormulaAndSummaryEngine.searchFunctions(q)
        }
        if let cat = selectedCategory {
            return FormulaAndSummaryEngine.functions(in: cat)
        }
        return FormulaAndSummaryEngine.functionCatalog
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close Formula Guide")
                    Spacer()
                    CurioHeaderInfoButton(
                        title: "Formula Syntax",
                        summary: "Wrap field names in curly braces and combine math, text, date, or conditional functions.",
                        steps: [
                            ("Field References", "Use `{Amount} * 12` or cross-collection dot lookups like `{Publisher.Country}`."),
                            ("Operators", "Supports `+`, `-`, `*`, `/`, `%`, `&` (text join), `==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, and `||`."),
                            ("Cursor Insertion", "Clicking Insert places the function directly at your cursor inside the formula editor.")
                        ],
                        example: "MONTHLY_COST({Amount}, {Duration})"
                    )
                }
                Text("Functions & Examples")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    TextField(
                        "",
                        text: $searchText,
                        prompt: Text("Search functions or examples…")
                            .foregroundStyle(.secondary.opacity(0.6))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        categoryChip(label: "All", symbol: "square.grid.2x2", isSelected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(FormulaCategory.allCases) { cat in
                            categoryChip(label: cat.rawValue, symbol: cat.symbolName, isSelected: selectedCategory == cat) {
                                selectedCategory = cat
                            }
                        }
                    }
                }
                .curioFluidScroll(axes: .horizontal, edgeBlurLength: 18)
            }
            .padding(.horizontal, 20)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(visibleSpecs) { spec in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(spec.signature)
                                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.primary)
                                    .textSelection(.enabled)

                                Text(spec.category.rawValue)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.06), in: Capsule())

                                Spacer()

                                Button("Insert") {
                                    onInsertSnippet(spec)
                                    dismiss()
                                }
                                .curioPillButton(prominent: true, compact: true)

                                Button("Use Example") {
                                    onUseExample(spec)
                                    dismiss()
                                }
                                .curioPillButton(compact: true)
                            }

                            Text(spec.summary)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            HStack(spacing: 6) {
                                Text(spec.example)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .textSelection(.enabled)
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                Text(spec.exampleOutput)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .padding(12)
                        .curioGroupedCard(cornerRadius: 11)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }
            .curioFluidScroll(edgeBlurLength: 22)
        }
        .curioFlexibleSheetFrame(idealWidth: 610, idealHeight: 560)
    }

    private func categoryChip(label: String, symbol: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(label)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 14. Per-Field Web Image & Brand Logo Discovery Sheets

public struct WebImageOfflineConsentSheet: View {
    public let onKeepOffline: () -> Void
    public let onTurnOffOfflineAndSearch: () -> Void

    public init(
        onKeepOffline: @escaping () -> Void,
        onTurnOffOfflineAndSearch: @escaping () -> Void
    ) {
        self.onKeepOffline = onKeepOffline
        self.onTurnOffOfflineAndSearch = onTurnOffOfflineAndSearch
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "wifi.slash")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Offline Mode Is Enabled")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Web Image & Logo Search requires outbound HTTPS access.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            Text("Turn off Offline Mode to search App Store icons, company logos, book/IMDb covers, and general web images through Curio's SSRF-guarded network boundary. Selected images are stripped of EXIF/GPS metadata and saved locally into your workspace.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Spacer()
                Button("Keep Offline") {
                    onKeepOffline()
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Disable Offline Mode") {
                    onTurnOffOfflineAndSearch()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 430)
    }
}

private actor RemoteImageThumbnailDecodeGate {
    static let shared = RemoteImageThumbnailDecodeGate()
    private let maxConcurrent = 4
    private var active = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    private func acquire() async {
        while active >= maxConcurrent {
            await withCheckedContinuation { cont in
                waiters.append(cont)
            }
        }
        active += 1
    }

    private func release() {
        active = max(0, active - 1)
        if !waiters.isEmpty {
            waiters.removeFirst().resume()
        }
    }

    func decodeBoundedThumbnail(from data: Data, maxPixelSize: Int) async -> NSImage? {
        guard !data.isEmpty else { return nil }
        await acquire()
        defer { release() }
        guard !Task.isCancelled else { return nil }

        return await Task.detached(priority: .utility) { () -> NSImage? in
            let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
            guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary),
                  CGImageSourceGetCount(source) > 0 else {
                return nil
            }
            if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, sourceOptions as CFDictionary) as? [CFString: Any] {
                let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
                let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
                if w > 12_000 || h > 12_000 || Int64(w) * Int64(h) > 100_000_000 {
                    return nil
                }
            }
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: max(64, maxPixelSize)
            ]
            guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
                return nil
            }
            return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        }.value
    }
}

@MainActor
final class WebImagePreviewCache {
    static let shared = WebImagePreviewCache()
    private var entries: [URL: NSImage] = [:]
    private var insertionOrder: [URL] = []
    private let capacity = 128

    func image(for url: URL) -> NSImage? {
        entries[url]
    }

    func store(_ image: NSImage, for url: URL) {
        if entries[url] == nil {
            insertionOrder.append(url)
            if insertionOrder.count > capacity, let oldest = insertionOrder.first {
                insertionOrder.removeFirst()
                entries.removeValue(forKey: oldest)
            }
        }
        entries[url] = image
    }
}

struct GuardedRemoteImageThumb: View {
    let url: URL
    var placeholderURL: URL? = nil
    var cornerRadius: CGFloat = 10
    var insetPadding: CGFloat = 10
    var fillFrame: Bool = false

    @State private var loadedImage: NSImage?
    @State private var placeholderImage: NSImage?
    @State private var didFail = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.primary.opacity(0.045))

            if let loadedImage {
                if fillFrame {
                    Image(nsImage: loadedImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                } else {
                    Image(nsImage: loadedImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: max(4, cornerRadius - 3), style: .continuous))
                        .padding(insetPadding)
                }
            } else if let placeholderImage {
                Image(nsImage: placeholderImage)
                    .resizable()
                    .scaledToFit()
                    .blur(radius: 6)
                    .opacity(0.85)
                    .clipShape(RoundedRectangle(cornerRadius: max(4, cornerRadius - 3), style: .continuous))
                    .padding(insetPadding)
            } else if didFail {
                Image(systemName: "photo")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(.tertiary)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .task(id: placeholderURL) {
            guard loadedImage == nil, let pURL = placeholderURL else { return }
            if let cached = WebImagePreviewCache.shared.image(for: pURL) {
                placeholderImage = cached
                return
            }
            var req = URLRequest(url: pURL)
            req.timeoutInterval = 4
            if let (data, resp) = try? await NetworkBoundaryGuard.secureFetch(request: req, timeoutInterval: 4),
               (200..<300).contains(resp.statusCode),
               let img = await RemoteImageThumbnailDecodeGate.shared.decodeBoundedThumbnail(from: data, maxPixelSize: 160),
               !Task.isCancelled {
                WebImagePreviewCache.shared.store(img, for: pURL)
                if loadedImage == nil {
                    placeholderImage = img
                }
            }
        }
        .task(id: url) {
            if let cached = WebImagePreviewCache.shared.image(for: url) {
                loadedImage = cached
                didFail = false
                return
            }
            loadedImage = nil
            placeholderImage = placeholderURL.flatMap { WebImagePreviewCache.shared.image(for: $0) }
            didFail = false
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 8
            req.setValue("Curio/2.8 (https://curiodb.app; macOS Collection Organizer)", forHTTPHeaderField: "User-Agent")
            req.setValue("image/png,image/jpeg,image/webp,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
            do {
                let (data, response) = try await NetworkBoundaryGuard.secureFetch(request: req, timeoutInterval: 8)
                guard (200..<300).contains(response.statusCode),
                      let img = await RemoteImageThumbnailDecodeGate.shared.decodeBoundedThumbnail(from: data, maxPixelSize: 360) else {
                    if !Task.isCancelled {
                        didFail = true
                    }
                    return
                }
                guard !Task.isCancelled else { return }
                WebImagePreviewCache.shared.store(img, for: url)
                loadedImage = img
            } catch {
                if !Task.isCancelled {
                    didFail = true
                }
            }
        }
    }
}

public struct WebImageDiscoverySheet: View {
    @Bindable var store: WorkspaceStore
    public let initialQuery: String
    public let initialScope: WebImageSearchScope?
    public let collectionIsLocked: Bool
    public let onSelectMedia: (MediaReference) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isQueryFocused: Bool
    @State private var queryText: String
    @State private var selectedScope: WebImageSearchScope?
    @State private var candidates: [WebImageCandidate] = []
    @State private var isSearching: Bool = false
    @State private var ingestingID: String?
    @State private var errorMessage: String?
    @State private var showScopePromptPopover: Bool = false
    @State private var activeSearchTask: Task<Void, Never>?
    @State private var activeIngestTask: Task<Void, Never>?
    @State private var searchGeneration: Int = 0

    public init(
        store: WorkspaceStore,
        initialQuery: String = "",
        initialScope: WebImageSearchScope? = nil,
        collectionIsLocked: Bool,
        onSelectMedia: @escaping (MediaReference) -> Void
    ) {
        self.store = store
        self.initialQuery = initialQuery
        self.initialScope = initialScope
        self.collectionIsLocked = collectionIsLocked
        self.onSelectMedia = onSelectMedia
        self._queryText = State(initialValue: initialQuery)
        self._selectedScope = State(initialValue: initialScope)
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)
    }

    private var searchPlaceholder: String {
        selectedScope?.placeholderPrompt ?? "Enter a search term, then choose which search to use below…"
    }

    public var body: some View {
        Group {
            if !candidates.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if let errorMessage {
                            errorBanner(errorMessage)
                        }

                        LazyVGrid(
                            columns: gridColumns,
                            spacing: 12
                        ) {
                            ForEach(candidates) { candidate in
                                candidateCard(candidate)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                    .padding(.bottom, 20)
                }
                .curioFluidScroll(edgeBlurLength: 22) {
                    topHeaderStack
                }
            } else {
                VStack(spacing: 0) {
                    topHeaderStack

                    if let errorMessage {
                        errorBanner(errorMessage)
                            .padding(.horizontal, 20)
                            .padding(.top, 4)
                    }

                    if isSearching {
                        VStack(spacing: 10) {
                            Spacer()
                            ProgressView()
                            Text("Searching \(selectedScope?.pickerLabel ?? "image") catalog…")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let activeScope = selectedScope {
                        VStack(spacing: 8) {
                            Spacer()
                            Image(systemName: activeScope.symbolName)
                                .font(.system(size: 28, weight: .regular))
                                .foregroundStyle(.tertiary)
                            Text(queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                 ? activeScope.placeholderPrompt
                                 : "No matches in \(activeScope.pickerLabel) — switch tabs above or try a broader search")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 36)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        scopeSelectionPromptView
                    }
                }
            }
        }
        .curioFlexibleSheetFrame(idealWidth: 604, idealHeight: 530)
        .onAppear {
            if queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                isQueryFocused = true
            }
        }
        .task {
            if selectedScope != nil,
               !queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               candidates.isEmpty {
                runSearch()
            }
        }
        .onDisappear {
            activeSearchTask?.cancel()
            activeSearchTask = nil
            activeIngestTask?.cancel()
            activeIngestTask = nil
        }
        .onChange(of: colorScheme) { _, _ in
            if selectedScope == .logos && !queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                runSearch()
            }
        }
    }

    private var scopeSelectionPromptView: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 5) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.bottom, 2)

                    Text("Which search would you like to use?")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .padding(.top, 18)

                LazyVGrid(columns: gridColumns, spacing: 10) {
                    ForEach(WebImageSearchScope.allCases) { scope in
                        Button {
                            chooseScopeAndSearch(scope)
                        } label: {
                            HStack(alignment: .center, spacing: 8) {
                                Image(systemName: scope.symbolName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 24, height: 24)
                                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                                Text(scope.pickerLabel)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.primary)

                                Spacer(minLength: 0)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .curioGroupedCard(cornerRadius: 12)
                            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
        .curioSmoothScrollFade(axes: .vertical, fadeLength: 24)
    }

    private var topHeaderStack: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Close Web Image Search")

                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField(
                        "",
                        text: $queryText,
                        prompt: Text(searchPlaceholder)
                            .foregroundStyle(.secondary.opacity(0.62))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .focused($isQueryFocused)
                    .onSubmit {
                        handleSearchTrigger()
                    }

                    if !queryText.isEmpty {
                        Button {
                            activeSearchTask?.cancel()
                            activeSearchTask = nil
                            searchGeneration &+= 1
                            isSearching = false
                            queryText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear query")
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: CurioTopBarMetrics.controlHeight)
                .frame(maxWidth: .infinity)
                .curioLiquidGlassCapsule(interactive: true)

                Button {
                    handleSearchTrigger()
                } label: {
                    Group {
                        if isSearching {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            CurioMacToolbarIcon("magnifyingglass")
                        }
                    }
                    .frame(width: 24, height: 24)
                }
                .curioGlassButton(prominent: true, shape: .circle)
                .disabled(queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Search")
                .accessibilityLabel("Search")
                .popover(isPresented: $showScopePromptPopover, arrowEdge: .bottom) {
                    CurioFluidPopoverContainer(anchor: .top) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Which search would you like to use?")
                                .font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.top, 4)

                            ForEach(WebImageSearchScope.allCases) { scope in
                                Button {
                                    showScopePromptPopover = false
                                    chooseScopeAndSearch(scope)
                                } label: {
                                    HStack(alignment: .center, spacing: 8) {
                                        Image(systemName: scope.symbolName)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(Color.accentColor)
                                            .frame(width: 18)
                                        Text(scope.pickerLabel)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(.primary)
                                        Spacer(minLength: 8)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }
                                .curioInteractiveRowStyle(cornerRadius: 7)
                            }
                        }
                        .padding(8)
                        .frame(width: 250)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 11)

            // Segmented Category Tabs: Music · Film · Books · Logos · Apps · Web (no default selected initially)
            HStack(spacing: 5) {
                ForEach(WebImageSearchScope.allCases) { scope in
                    let isSelected = selectedScope == scope
                    Button {
                        chooseScopeAndSearch(scope)
                    } label: {
                        HStack(spacing: 4.5) {
                            Image(systemName: scope.symbolName)
                                .font(.system(size: 11, weight: .semibold))
                            Text(scope.pickerLabel)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        }
                        .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.84))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.055))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 6)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    private func candidateCard(_ candidate: WebImageCandidate) -> some View {
        let thumbRadius: CGFloat = 10

        return Button {
            ingest(candidate)
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                ZStack(alignment: .topTrailing) {
                    GuardedRemoteImageThumb(
                        url: candidate.previewURL,
                        placeholderURL: candidate.placeholderURL,
                        cornerRadius: thumbRadius,
                        insetPadding: candidate.isLogo ? 14 : 5,
                        fillFrame: false
                    )
                    .frame(height: 132)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: thumbRadius, style: .continuous))

                    if let badge = candidate.badgeLabel, !badge.isEmpty {
                        Text(badge)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.62), in: Capsule())
                            .padding(6)
                    }

                    if ingestingID == candidate.id {
                        RoundedRectangle(cornerRadius: thumbRadius, style: .continuous)
                            .fill(.ultraThinMaterial)
                            .frame(height: 132)
                            .overlay {
                                ProgressView()
                                    .controlSize(.small)
                            }
                    }
                }

                Text(candidate.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(candidate.subtitle.isEmpty ? candidate.sourceName : "\(candidate.sourceName) — \(candidate.subtitle)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(10)
            .curioGroupedCard(cornerRadius: 13)
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(ingestingID != nil)
    }

    private func chooseScopeAndSearch(_ scope: WebImageSearchScope) {
        activeSearchTask?.cancel()
        activeSearchTask = nil
        searchGeneration &+= 1
        isSearching = false
        withAnimation(CurioMotion.microSpring) {
            selectedScope = scope
        }
        candidates = []
        errorMessage = nil
        if !queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            runSearch()
        } else {
            isQueryFocused = true
        }
    }

    private func handleSearchTrigger() {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isQueryFocused = true
            return
        }
        if selectedScope == nil {
            showScopePromptPopover = true
        } else {
            runSearch()
        }
    }

    private func runSearch() {
        activeSearchTask?.cancel()
        searchGeneration &+= 1
        let generation = searchGeneration
        activeSearchTask = Task { @MainActor in
            await performSearchAsync(generation: generation)
        }
    }

    @MainActor
    private func performSearchAsync(generation: Int) async {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let activeScope = selectedScope else {
            showScopePromptPopover = true
            return
        }
        let prefersDark = colorScheme == .dark
        isSearching = true
        errorMessage = nil
        defer {
            if generation == searchGeneration {
                isSearching = false
            }
        }
        do {
            let service = WebImageDiscoveryService(cipher: store.cipher)
            let outcome = try await service.searchImagesDetailed(
                query: trimmed,
                scope: activeScope,
                prefersDarkTheme: prefersDark
            )
            guard !Task.isCancelled, generation == searchGeneration else { return }
            candidates = outcome.candidates
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, generation == searchGeneration else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func ingest(_ candidate: WebImageCandidate) {
        guard ingestingID == nil else { return }
        ingestingID = candidate.id
        errorMessage = nil
        activeIngestTask?.cancel()
        activeIngestTask = Task { @MainActor in
            defer { ingestingID = nil }
            do {
                let encKey: SymmetricKey? = collectionIsLocked
                    ? try store.vaultKeyManager.resolveOrCreateActiveKey()
                    : nil
                let service = WebImageDiscoveryService(cipher: store.cipher)
                let ref = try await service.downloadAndIngest(
                    candidate,
                    into: store.mediaVault,
                    encryptionKey: encKey
                )
                guard !Task.isCancelled else { return }
                onSelectMedia(ref)
                dismiss()
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }
}

public struct WebImageFieldRequestHostSheet: View {
    @Bindable var store: WorkspaceStore
    public let request: WebImageFieldSearchRequest

    @State private var needsOfflineConsent: Bool = CurioPrivacyPolicy.shared.isOfflineModeEnabled

    public init(store: WorkspaceStore, request: WebImageFieldSearchRequest) {
        self.store = store
        self.request = request
    }

    public var body: some View {
        let colIsLocked: Bool = {
            guard let doc = store.documentsByID[request.docID],
                  let col = store.collections.first(where: { $0.id == doc.collectionID }) else {
                return false
            }
            return col.isLocked
        }()

        if needsOfflineConsent {
            WebImageOfflineConsentSheet(
                onKeepOffline: {
                    store.webImageSearchRequest = nil
                },
                onTurnOffOfflineAndSearch: {
                    CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                    store.privacyRefreshRevision &+= 1
                    needsOfflineConsent = false
                }
            )
        } else {
            WebImageDiscoverySheet(
                store: store,
                initialQuery: request.initialQuery,
                initialScope: request.initialScope,
                collectionIsLocked: colIsLocked,
                onSelectMedia: { mediaRef in
                    if request.fieldID == DocumentRecord.coverBannerEncryptionContextID {
                        store.setDocumentCoverBanner(mediaRef, for: request.docID)
                    } else {
                        store.updateDocumentValue(
                            docID: request.docID,
                            fieldID: request.fieldID,
                            value: .media(mediaRef)
                        )
                    }
                    store.webImageSearchRequest = nil
                }
            )
        }
    }
}

// MARK: - 15. Built-In 100% Local On-Device Quick Recipes Sheet (`QuickRecipeEngine`)

public struct QuickRecipesSheet: View {
    @Bindable var store: WorkspaceStore

    @Environment(\.dismiss) private var dismiss
    @State private var selectedRecipe: QuickRecipeKind
    @State private var subscriptionInput: String = ""
    @State private var urlInput: String = ""
    @State private var clipboardInput: String = ""
    @State private var sourceDocumentID: UUID?
    @State private var clearPrimaryTitle: Bool = false
    @State private var resetDatesToToday: Bool = true

    public init(store: WorkspaceStore) {
        self.store = store
        self._selectedRecipe = State(initialValue: store.quickRecipesInitialKind)
        self._sourceDocumentID = State(initialValue: store.quickRecipesSourceDocumentID)
    }

    private var resolvedCollection: CollectionSchema? {
        if let srcID = store.quickRecipesSourceDocumentID,
           let srcDoc = store.documentsByID[srcID],
           let srcCol = store.collections.first(where: { $0.id == srcDoc.collectionID }),
           store.isCollectionUnlocked(srcCol) {
            return srcCol
        }
        if let active = store.activeCollection, store.isCollectionUnlocked(active) {
            return active
        }
        return nil
    }

    private var documentsInResolvedCollection: [DocumentRecord] {
        guard let col = resolvedCollection else { return [] }
        return store.orderedDocumentIDs.compactMap { id in
            guard let d = store.documentsByID[id], d.collectionID == col.id else { return nil }
            return d
        }
    }

    private static func isSubscriptionStyleCollection(_ col: CollectionSchema, fields: [FieldDefinition]) -> Bool {
        let lowerName = col.name.lowercased()
        if lowerName.contains("subscrip") || lowerName.contains("recurring") || lowerName.contains("bill") || lowerName.contains("expense") {
            return true
        }
        let hasMoneyField = fields.contains { f in
            f.kind == .currency || f.name.lowercased().contains("amount") || f.name.lowercased().contains("price") || f.name.lowercased().contains("cost")
        }
        let hasCycleField = fields.contains { f in
            let n = f.name.lowercased()
            return n.contains("cycle") || n.contains("duration") || n.contains("frequency") || n.contains("billing") || n.contains("period")
        }
        return hasMoneyField && hasCycleField
    }

    private func availableRecipeKinds(for col: CollectionSchema) -> [QuickRecipeKind] {
        let fields = store.fieldsByCollection[col.id] ?? []
        var kinds: [QuickRecipeKind] = [.structuredClipboard]
        if fields.contains(where: { $0.kind == .url }) {
            kinds.append(.urlBookmark)
        }
        if Self.isSubscriptionStyleCollection(col, fields: fields) {
            kinds.insert(.subscriptionQuickAdd, at: 0)
        }
        return kinds
    }

    private func sampleKeyValuePlaceholder(for fields: [FieldDefinition]) -> String {
        let editable = fields.filter {
            !$0.kind.isComputed && $0.kind != .image && $0.kind != .secret && $0.kind != .group
        }.prefix(3)
        if editable.isEmpty {
            return "Title: Example Item\nNotes: Add details here"
        }
        return editable.map { f in
            switch f.kind {
            case .currency, .decimal: return "\(f.name): 19.99"
            case .integer, .rating: return "\(f.name): 5"
            case .checkbox: return "\(f.name): Yes"
            case .url: return "\(f.name): https://example.com"
            case .address: return "\(f.name): 450 Sansome St, San Francisco, CA"
            default: return "\(f.name): Example"
            }
        }.joined(separator: "\n")
    }

    public var body: some View {
        let activeCol = resolvedCollection
        let availableKinds = activeCol.map { availableRecipeKinds(for: $0) } ?? [.structuredClipboard]

        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .help("Close")
                    .accessibilityLabel("Close Quick Recipes")
                    .keyboardShortcut(.cancelAction)
                    Spacer()
                    CurioHeaderInfoButton(
                        title: "Quick Recipes",
                        summary: "Create documents in the current collection from pasted text, links, or spreadsheet rows — 100% locally on your Mac.",
                        steps: [
                            ("Paste Text / Rows", "Paste Key: Value lines, copied spreadsheet rows (CSV/TSV), JSON, or a list of titles to create one or multiple documents at once."),
                            ("From Link / URL", "Paste any webpage link to extract a clean title, domain, and URL automatically.")
                        ]
                    )
                }
                Text(activeCol.map { "Quick Recipes — \($0.name)" } ?? "Quick Recipes")
                    .font(CurioTypography.sheetTitle)
                    .lineLimit(1)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)

            if let col = activeCol {
                Text("Quickly add documents to \(col.name) by pasting text, links, or spreadsheet rows.")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, CurioSpacing.lg)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(availableKinds) { kind in
                            let isSelected = (selectedRecipe == kind)
                            Button {
                                selectedRecipe = kind
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: kind.symbolName)
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(shortTabLabel(for: kind))
                                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                }
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, CurioSpacing.lg)
                }
                .curioFluidScroll(axes: .horizontal, edgeBlurLength: 18)

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        recipeFormBody(for: col)
                    }
                    .padding(.horizontal, CurioSpacing.lg)
                    .padding(.bottom, CurioSpacing.md)
                }
                .curioFluidScroll(edgeBlurLength: 20)
            } else {
                Spacer()
                Text("Open an unlocked collection first to use Quick Recipes.")
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            }

            HStack(spacing: 8) {
                Spacer()

                Button(primaryActionTitle) {
                    executeSelectedRecipe()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(!canExecuteSelectedRecipe)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .padding(.bottom, CurioSpacing.md)
        }
        .curioFlexibleSheetFrame(idealWidth: 520, idealHeight: 450)
        .onAppear {
            if let col = resolvedCollection {
                let allowed = availableRecipeKinds(for: col)
                if !allowed.contains(selectedRecipe) {
                    selectedRecipe = allowed.first ?? .structuredClipboard
                }
                if let selDoc = store.primarySelectedDocument, selDoc.collectionID == col.id {
                    sourceDocumentID = selDoc.id
                } else {
                    sourceDocumentID = documentsInResolvedCollection.first?.id
                }
            }
        }
    }

    private func shortTabLabel(for kind: QuickRecipeKind) -> String {
        switch kind {
        case .subscriptionQuickAdd: return "Subscription Shorthand"
        case .urlBookmark: return "From Link / URL"
        case .structuredClipboard: return "Paste Text / Rows"
        case .cloneCleanTemplate: return "Clean Template"
        }
    }

    @ViewBuilder
    private func recipeFormBody(for col: CollectionSchema) -> some View {
        switch selectedRecipe {
        case .subscriptionQuickAdd:
            let trimmed = subscriptionInput.trimmingCharacters(in: .whitespacesAndNewlines)
            let parsed = QuickRecipeEngine.parseSubscriptionQuickAdd(trimmed.isEmpty ? "Netflix $15.49/mo" : trimmed)

            CurioFormCard {
                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $subscriptionInput,
                        prompt: Text("e.g. Netflix $15.49/mo, Apple Developer $99 yearly")
                            .foregroundStyle(.secondary.opacity(0.6))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .onSubmit {
                        if canExecuteSelectedRecipe { executeSelectedRecipe() }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)
            }

            CurioFormCard {
                CurioFormControlRow("Service", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    Text(parsed.serviceName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(trimmed.isEmpty ? .secondary : .primary)
                }
                CurioFormDivider()
                CurioFormControlRow("Amount & Currency", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    Text(parsed.amount.map { String(format: "%.2f %@", $0, parsed.currencyCode) } ?? "—")
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                CurioFormDivider()
                CurioFormControlRow("Billing Cycle", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    Text(parsed.billingCycle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

        case .urlBookmark:
            let trimmed = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
            let parsed = QuickRecipeEngine.parseURLBookmark(trimmed)

            CurioFormCard {
                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $urlInput,
                        prompt: Text("https://example.com — Title")
                            .foregroundStyle(.secondary.opacity(0.6))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .onSubmit {
                        if canExecuteSelectedRecipe { executeSelectedRecipe() }
                    }

                    Button("Paste") {
                        if let str = NSPasteboard.general.string(forType: .string) {
                            urlInput = str.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    }
                    .curioPillButton(compact: true)
                    .help("Paste from Clipboard")
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)
            }

            if let parsed {
                CurioFormCard {
                    CurioFormControlRow("Suggested Title", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(parsed.suggestedTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    CurioFormDivider()
                    CurioFormControlRow("Domain", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(parsed.hostDomain)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }

        case .structuredClipboard:
            let targetFields = store.fieldsByCollection[col.id] ?? []
            let batch = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard(clipboardInput, targetFields: targetFields)
            let placeholderText = sampleKeyValuePlaceholder(for: targetFields)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Paste `Field: Value` lines, spreadsheet rows (CSV/TSV), or one title per line:")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Paste Clipboard") {
                        if let str = NSPasteboard.general.string(forType: .string) {
                            clipboardInput = str
                        }
                    }
                    .curioPillButton(compact: true)
                    .help("Paste Clipboard")
                }

                ZStack(alignment: .topLeading) {
                    if clipboardInput.isEmpty {
                        Text(placeholderText)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $clipboardInput)
                        .font(.system(size: 12, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                }
                .frame(height: 132)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )

                if !batch.records.isEmpty {
                    let modeLabel: String = {
                        switch batch.mode {
                        case .keyValueRecord: return "Field: Value Document"
                        case .tabularRows: return "Spreadsheet / JSON Rows"
                        case .plainLines: return "Title List"
                        }
                    }()
                    Text("Ready to create \(batch.records.count) document\(batch.records.count == 1 ? "" : "s") in \(col.name) (\(modeLabel)).")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 4)
                }
            }

        case .cloneCleanTemplate:
            let docs = documentsInResolvedCollection
            let fields = store.fieldsByCollection[col.id] ?? []

            CurioFormCard {
                CurioFormControlRow("Template Document", trailingInset: CurioFormMetrics.switchTrailingPadding) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { sourceDocumentID ?? docs.first?.id },
                            set: { sourceDocumentID = $0 }
                        )
                    ) {
                        if docs.isEmpty {
                            Text("No Documents in \(col.name)").tag(UUID?.none)
                        } else {
                            ForEach(docs) { d in
                                Text(d.primaryTitle(fields: fields)).tag(UUID?.some(d.id))
                            }
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 230)
                }

                CurioFormDivider()

                CurioFormToggleRow(
                    "Clear Primary Title",
                    isOn: $clearPrimaryTitle,
                    helpMessage: "Leaves the new document's primary title blank instead of appending ' (Template)'."
                )

                CurioFormDivider()

                CurioFormToggleRow(
                    "Reset Dates to Today",
                    isOn: $resetDatesToToday,
                    helpMessage: "Updates date fields to today while clearing passwords and serial/ISBN numbers."
                )
            }
        }
    }

    private var primaryActionTitle: String {
        switch selectedRecipe {
        case .subscriptionQuickAdd: return "Add Document"
        case .urlBookmark: return "Create from Link"
        case .structuredClipboard: return "Create Documents"
        case .cloneCleanTemplate: return "Create Clean Copy"
        }
    }

    private var canExecuteSelectedRecipe: Bool {
        guard resolvedCollection != nil else { return false }
        switch selectedRecipe {
        case .subscriptionQuickAdd:
            return !subscriptionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .urlBookmark:
            return QuickRecipeEngine.parseURLBookmark(urlInput) != nil
        case .structuredClipboard:
            return !clipboardInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .cloneCleanTemplate:
            return (sourceDocumentID ?? documentsInResolvedCollection.first?.id) != nil
        }
    }

    private func executeSelectedRecipe() {
        guard let col = resolvedCollection else { return }
        switch selectedRecipe {
        case .subscriptionQuickAdd:
            if store.applySubscriptionQuickRecipe(subscriptionInput, in: col.id) != nil {
                dismiss()
            }
        case .urlBookmark:
            if store.applyURLBookmarkQuickRecipe(urlInput, in: col.id) != nil {
                dismiss()
            }
        case .structuredClipboard:
            if store.applyClipboardBatchQuickRecipe(clipboardInput, in: col.id) > 0 {
                dismiss()
            }
        case .cloneCleanTemplate:
            if let docID = sourceDocumentID ?? documentsInResolvedCollection.first?.id,
               store.applyCleanTemplateCloneRecipe(
                   from: docID,
                   clearPrimaryTitle: clearPrimaryTitle,
                   resetDatesToToday: resetDatesToToday
               ) != nil {
                dismiss()
            }
        }
    }
}

// MARK: - Craft-Style Monospaced Code Block Editor Card (macOS)

struct CurioCodeBlockEditorCard: View {
    let title: String
    let configuredLanguage: String?
    let showLineNumbers: Bool
    @Binding var rawText: String

    @Environment(\.colorScheme) private var colorScheme
    @State private var isPreviewingHighlight: Bool = false

    var body: some View {
        let parsed = CodeBlockParsedContent.parse(raw: rawText, configuredLanguage: configuredLanguage)
        let activeOverride = parsed.explicitFenceLanguage
        let displayLang = parsed.resolvedLanguage
        let langColor = Color(hex: displayLang.accentHex)
        let lines = parsed.lines
        let charCount = parsed.code.count
        let cardSurface = colorScheme == .dark
            ? Color(red: 0.11, green: 0.12, blue: 0.145)
            : Color(red: 0.962, green: 0.967, blue: 0.978)

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Label(title, systemImage: "curlybraces")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 0) {
                // Top Craft-style Code Block Bar: Language Selector Pill + Edit/Preview + Paste
                HStack(spacing: 8) {
                    Menu {
                        Button {
                            rawText = CodeBlockParsedContent.encode(code: parsed.code, overrideLanguage: nil)
                        } label: {
                            HStack {
                                Text("Auto-Detect")
                                if activeOverride == nil { Image(systemName: "checkmark") }
                            }
                        }
                        Divider()
                        ForEach(CodeBlockLanguage.allCases.filter { $0 != .auto }) { lang in
                            Button {
                                rawText = CodeBlockParsedContent.encode(code: parsed.code, overrideLanguage: lang)
                            } label: {
                                HStack {
                                    Text(lang.displayName)
                                    if activeOverride == lang { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "curlybraces")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(langColor)
                            Text(displayLang.displayName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.primary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(langColor.opacity(colorScheme == .dark ? 0.20 : 0.12), in: Capsule())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    Spacer(minLength: 6)

                    Button {
                        isPreviewingHighlight.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isPreviewingHighlight ? "pencil" : "sparkles")
                                .font(.system(size: 10, weight: .semibold))
                            Text(isPreviewingHighlight ? "Edit" : "Highlight")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(isPreviewingHighlight ? Color.accentColor : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color.primary.opacity(0.055), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(isPreviewingHighlight ? "Edit Code" : "Preview Syntax Highlighting")

                    Button {
                        if let clip = NSPasteboard.general.string(forType: .string), !clip.isEmpty {
                            rawText = CodeBlockParsedContent.encode(code: clip, overrideLanguage: activeOverride)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Paste")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color.primary.opacity(0.055), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Paste Code")
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.025))

                Divider().opacity(0.55)

                if isPreviewingHighlight && !parsed.code.isEmpty {
                    CurioCodeBlockCardView(
                        rawValue: rawText,
                        configuredLanguage: configuredLanguage,
                        showLineNumbers: showLineNumbers
                    )
                    .padding(8)
                } else {
                    let monoFont = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
                    let exactLineHeight = ceil(monoFont.ascender - monoFont.descender + monoFont.leading)
                    ScrollView(.vertical, showsIndicators: true) {
                        HStack(alignment: .top, spacing: 0) {
                            if showLineNumbers {
                                VStack(alignment: .trailing, spacing: 0) {
                                    ForEach(1...max(1, lines.count), id: \.self) { num in
                                        Text("\(num)")
                                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                            .frame(height: exactLineHeight, alignment: .trailing)
                                    }
                                }
                                .padding(.leading, 9)
                                .padding(.trailing, 8)
                                .padding(.vertical, 10)
                                .fixedSize(horizontal: true, vertical: false)
                                .background(Color.primary.opacity(colorScheme == .dark ? 0.025 : 0.018))

                                Rectangle()
                                    .fill(Color.primary.opacity(0.06))
                                    .frame(width: 1)
                            }

                            ScrollView(.horizontal, showsIndicators: true) {
                                TextField(
                                    "",
                                    text: Binding(
                                        get: { parsed.code },
                                        set: { updatedBody in
                                            rawText = CodeBlockParsedContent.encode(code: updatedBody, overrideLanguage: activeOverride)
                                        }
                                    ),
                                    prompt: Text("// Enter code, cURL command, SQL query, or design tokens…")
                                        .foregroundStyle(.secondary.opacity(0.6)),
                                    axis: .vertical
                                )
                                .lineLimit(5...500)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                                .autocorrectionDisabled(true)
                                .fixedSize(horizontal: true, vertical: true)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 10)
                                .frame(minWidth: 220, maxWidth: .infinity, alignment: .leading)
                            }
                            .curioSmoothScrollFade(axes: .horizontal, fadeLength: 16)
                        }
                    }
                    .curioSmoothScrollFade(axes: .vertical, fadeLength: 18)
                    .frame(minHeight: 112, maxHeight: 288)
                }

                Divider().opacity(0.45)

                HStack {
                    Text("SF Mono, \(lines.count) \(lines.count == 1 ? "line" : "lines")")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Text("\(charCount) chars")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.02 : 0.015))
            }
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.15 : 0.09), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
    }
}
