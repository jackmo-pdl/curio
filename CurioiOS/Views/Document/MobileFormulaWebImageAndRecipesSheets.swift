import Accessibility
import Charts
import CryptoKit
import CurioCore
import PhotosUI
import SwiftUI
import UIKit

// MARK: - 7. Formulas 2.0 Cursor-Aware Editor & Categorized Explainers Subpage

public struct MobileCursorFormulaTextView: UIViewRepresentable {
    @Binding public var text: String
    @Binding public var selectedRange: NSRange
    @Binding public var focusTrigger: Int

    public init(
        text: Binding<String>,
        selectedRange: Binding<NSRange>,
        focusTrigger: Binding<Int>
    ) {
        self._text = text
        self._selectedRange = selectedRange
        self._focusTrigger = focusTrigger
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.delegate = context.coordinator
        tv.font = UIFont.monospacedSystemFont(ofSize: 15, weight: .regular)
        tv.textColor = .label
        tv.backgroundColor = .clear
        tv.textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        tv.textContainer.lineFragmentPadding = 4
        tv.autocapitalizationType = .none
        tv.autocorrectionType = .no
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.smartInsertDeleteType = .no
        tv.spellCheckingType = .no
        tv.keyboardType = .asciiCapable
        tv.isScrollEnabled = true
        tv.text = text
        let safeRange = Self.clampedRange(selectedRange, in: text)
        tv.selectedRange = safeRange
        return tv
    }

    public func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        let safeRange = Self.clampedRange(selectedRange, in: text)

        if uiView.text != text {
            context.coordinator.isProgrammaticUpdate = true
            uiView.text = text
            uiView.selectedRange = safeRange
            context.coordinator.isProgrammaticUpdate = false
        } else if uiView.selectedRange != safeRange && context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.isProgrammaticUpdate = true
            uiView.selectedRange = safeRange
            context.coordinator.isProgrammaticUpdate = false
        }

        if context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            if !uiView.isFirstResponder {
                uiView.becomeFirstResponder()
            }
            context.coordinator.isProgrammaticUpdate = true
            uiView.selectedRange = safeRange
            context.coordinator.isProgrammaticUpdate = false
        }
    }

    private static func clampedRange(_ range: NSRange, in string: String) -> NSRange {
        let utf16Len = (string as NSString).length
        let loc = min(max(0, range.location), utf16Len)
        let len = min(max(0, range.length), utf16Len - loc)
        return NSRange(location: loc, length: len)
    }

    public final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MobileCursorFormulaTextView
        var isProgrammaticUpdate = false
        var lastFocusTrigger = 0

        init(_ parent: MobileCursorFormulaTextView) {
            self.parent = parent
        }

        public func textViewDidChange(_ textView: UITextView) {
            guard !isProgrammaticUpdate else { return }
            let updatedText = textView.text ?? ""
            let updatedRange = textView.selectedRange
            parent.text = updatedText
            parent.selectedRange = updatedRange
        }

        public func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isProgrammaticUpdate else { return }
            let updatedRange = textView.selectedRange
            if parent.selectedRange != updatedRange {
                parent.selectedRange = updatedRange
            }
        }
    }
}

public struct MobileFormulaGuidePage: View {
    public let collectionFields: [FieldDefinition]
    public let fieldsByCollection: [UUID: [FieldDefinition]]
    public let currentExpression: String
    public var onInsertSnippet: (FormulaFunctionSpec) -> Void
    public var onUseExample: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""
    @State private var selectedCategory: FormulaCategory?

    public init(
        collectionFields: [FieldDefinition],
        fieldsByCollection: [UUID: [FieldDefinition]],
        currentExpression: String,
        onInsertSnippet: @escaping (FormulaFunctionSpec) -> Void,
        onUseExample: @escaping (String) -> Void
    ) {
        self.collectionFields = collectionFields
        self.fieldsByCollection = fieldsByCollection
        self.currentExpression = currentExpression
        self.onInsertSnippet = onInsertSnippet
        self.onUseExample = onUseExample
    }

    private var displayedCategories: [FormulaCategory] {
        if let selectedCategory {
            return [selectedCategory]
        }
        return FormulaCategory.allCases
    }

    public var body: some View {
        let matched = FormulaAndSummaryEngine.searchFunctions(searchText)
        let trimmedCurrent = currentExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        let currentDiag = trimmedCurrent.isEmpty ? nil : FormulaAndSummaryEngine.validateExpression(
            currentExpression,
            collectionFields: collectionFields,
            fieldsByCollection: fieldsByCollection
        )

        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            selectedCategory = nil
                        } label: {
                            Text("All")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    selectedCategory == nil ? Color.accentColor : Color(.tertiarySystemGroupedBackground),
                                    in: Capsule()
                                )
                                .foregroundStyle(selectedCategory == nil ? .white : .primary)
                        }
                        .buttonStyle(.plain)

                        ForEach(FormulaCategory.allCases) { cat in
                            let isSelected = selectedCategory == cat
                            Button {
                                selectedCategory = isSelected ? nil : cat
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: cat.symbolName)
                                        .font(.caption2)
                                    Text(cat.rawValue)
                                        .font(.caption.weight(.semibold))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected ? Color.accentColor : Color(.tertiarySystemGroupedBackground),
                                    in: Capsule()
                                )
                                .foregroundStyle(isSelected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 18)

                if !trimmedCurrent.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(currentExpression)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                        if let currentDiag {
                            Label(currentDiag, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        } else {
                            Label("Current syntax is valid", systemImage: "checkmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(.green)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            ForEach(displayedCategories) { category in
                let specs = matched.filter { $0.category == category }
                if !specs.isEmpty {
                    Section {
                        ForEach(specs) { spec in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(spec.signature)
                                    .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                    .foregroundStyle(.primary)

                                Text(spec.summary)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)

                                HStack(spacing: 6) {
                                    Text(spec.example)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Image(systemName: "arrow.right")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                    Text(spec.exampleOutput)
                                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                HStack(spacing: 10) {
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        onInsertSnippet(spec)
                                        dismiss()
                                    } label: {
                                        Label("Insert", systemImage: "plus.circle.fill")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)

                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        onUseExample(spec.example)
                                        dismiss()
                                    } label: {
                                        Text("Use Example")
                                            .font(.caption.weight(.medium))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                                .padding(.top, 2)
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        CurioMobileSectionHeader(category.rawValue)
                    }
                    .textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Functions & Examples")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search functions or examples")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Formula Syntax",
                    summary: "Wrap field names in curly braces and combine math, text, date, or conditional functions.",
                    steps: [
                        ("Field References", "Use `{Amount} * 12` or cross-collection dot lookups like `{Publisher.Country}`."),
                        ("Operators", "Supports `+`, `-`, `*`, `/`, `%`, `&` (text join), `==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, and `||`."),
                        ("Cursor Insertion", "Tapping Insert places the function directly at your cursor inside the formula editor.")
                    ],
                    example: "MONTHLY_COST({Amount}, {Duration})"
                )
            }
        }
    }
}

// MARK: - 8. Per-Field In-App Web Image & Brand Logo Search Sheet (`WebImageDiscoveryService`)

@MainActor
enum MobileRemoteThumbnailCache {
    static let shared: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 96
        return cache
    }()
}

struct MobileSecureRemoteThumbnailView: View {
    let url: URL
    var placeholderURL: URL? = nil
    var fillFrame: Bool = false
    var insetPadding: CGFloat = 12

    @State private var loadedImage: UIImage?
    @State private var placeholderImage: UIImage?
    @State private var didFail: Bool = false

    var body: some View {
        ZStack {
            Color(.tertiarySystemGroupedBackground)
            if let loadedImage {
                if fillFrame {
                    Image(uiImage: loadedImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(uiImage: loadedImage)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .padding(insetPadding)
                }
            } else if let placeholderImage {
                Image(uiImage: placeholderImage)
                    .resizable()
                    .scaledToFit()
                    .blur(radius: 6)
                    .opacity(0.85)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(insetPadding)
            } else if didFail {
                Image(systemName: "photo")
                    .font(.title3)
                    .foregroundStyle(.tertiary)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .task(id: placeholderURL) {
            guard loadedImage == nil, let pURL = placeholderURL else { return }
            if let cached = MobileRemoteThumbnailCache.shared.object(forKey: pURL as NSURL) {
                placeholderImage = cached
                return
            }
            var req = URLRequest(url: pURL)
            req.timeoutInterval = 4
            if let (data, http) = try? await NetworkBoundaryGuard.secureFetch(request: req, timeoutInterval: 4),
               (200..<300).contains(http.statusCode),
               let img = UIImage(data: data) {
                MobileRemoteThumbnailCache.shared.setObject(img, forKey: pURL as NSURL)
                if loadedImage == nil {
                    placeholderImage = img
                }
            }
        }
        .task(id: url) {
            if let cached = MobileRemoteThumbnailCache.shared.object(forKey: url as NSURL) {
                loadedImage = cached
                return
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            req.setValue("Curio/2.8 (https://curiodb.app; Apple Native Collection Database)", forHTTPHeaderField: "User-Agent")
            req.setValue("image/png,image/jpeg,image/webp,image/*;q=0.9", forHTTPHeaderField: "Accept")
            do {
                let (data, http) = try await NetworkBoundaryGuard.secureFetch(request: req, timeoutInterval: 8)
                if (200..<300).contains(http.statusCode), let img = UIImage(data: data) {
                    MobileRemoteThumbnailCache.shared.setObject(img, forKey: url as NSURL)
                    loadedImage = img
                } else {
                    didFail = true
                }
            } catch {
                didFail = true
            }
        }
    }
}

public struct MobileWebImageSearchSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    public var onSelectedMedia: (MediaReference) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var query: String
    @State private var selectedScope: WebImageSearchScope?
    @State private var candidates: [WebImageCandidate] = []
    @State private var isSearching: Bool = false
    @State private var ingestingCandidateID: String?
    @State private var errorMessage: String?
    @State private var showScopePromptDialog: Bool = false

    private let columns = [
        GridItem(.adaptive(minimum: 140, maximum: 204), spacing: 12)
    ]

    public init(
        store: MobileWorkspaceStore,
        collectionID: UUID,
        initialQuery: String = "",
        initialScope: WebImageSearchScope? = nil,
        onSelectedMedia: @escaping (MediaReference) -> Void
    ) {
        self.store = store
        self.collectionID = collectionID
        self.onSelectedMedia = onSelectedMedia
        self._query = State(initialValue: initialQuery)
        self._selectedScope = State(initialValue: initialScope)
    }

    private var searchPlaceholder: String {
        selectedScope?.placeholderPrompt ?? "Enter search term, then choose a search source…"
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(.secondary)
                            TextField(searchPlaceholder, text: $query)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                                .submitLabel(.search)
                                .onSubmit { handleSearchTrigger() }
                            if !query.isEmpty {
                                Button {
                                    query = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.tertiary)
                                        .frame(minWidth: 36, minHeight: 36)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Clear search")
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Button("Search") {
                            handleSearchTrigger()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    // Segmented Category Bar: Music · Film · Books · Logos · Apps · Web (no default selected initially)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(WebImageSearchScope.allCases) { scope in
                                let isSelected = selectedScope == scope
                                Button {
                                    chooseScopeAndSearch(scope)
                                } label: {
                                    Label(scope.pickerLabel, systemImage: scope.symbolName)
                                        .font(.caption.weight(isSelected ? .semibold : .medium))
                                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6.5)
                                        .background(
                                            isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground),
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(.systemGroupedBackground))

                Divider()

                if isSearching && candidates.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Searching \(selectedScope?.pickerLabel ?? "image") catalog…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage, candidates.isEmpty {
                    ContentUnavailableView {
                        Label("Search Unavailable", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(errorMessage)
                    }
                } else if selectedScope == nil {
                    mobileScopeSelectionPromptView
                } else if let activeScope = selectedScope, candidates.isEmpty {
                    ContentUnavailableView(
                        activeScope.pickerLabel,
                        systemImage: activeScope.symbolName,
                        description: Text(activeScope.placeholderPrompt)
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(candidates) { candidate in
                                let thumbRadius: CGFloat = 12
                                Button {
                                    selectCandidate(candidate)
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ZStack(alignment: .topTrailing) {
                                            MobileSecureRemoteThumbnailView(
                                                url: candidate.previewURL,
                                                placeholderURL: candidate.placeholderURL,
                                                fillFrame: false,
                                                insetPadding: candidate.isLogo ? 12 : 4
                                            )
                                            .frame(height: 108)
                                            .frame(maxWidth: .infinity)
                                            .clipShape(RoundedRectangle(cornerRadius: thumbRadius, style: .continuous))

                                            if let badge = candidate.badgeLabel, !badge.isEmpty {
                                                Text(badge)
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 5.5)
                                                    .padding(.vertical, 2)
                                                    .background(Color.black.opacity(0.62), in: Capsule())
                                                    .padding(5)
                                            }

                                            if ingestingCandidateID == candidate.id {
                                                RoundedRectangle(cornerRadius: thumbRadius, style: .continuous)
                                                    .fill(.ultraThinMaterial)
                                                    .frame(height: 108)
                                                    .overlay(ProgressView())
                                            }
                                        }

                                        Text(candidate.title)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        Text(candidate.sourceName)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    .padding(8)
                                    .background(
                                        Color(.secondarySystemGroupedBackground),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(ingestingCandidateID != nil)
                            }
                        }
                        .padding(16)
                    }
                    .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Find Artwork")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Cancel")
                }
            }
            .confirmationDialog(
                "Which search would you like to use?",
                isPresented: $showScopePromptDialog,
                titleVisibility: .visible
            ) {
                ForEach(WebImageSearchScope.allCases) { scope in
                    Button(scope.pickerLabel) {
                        chooseScopeAndSearch(scope)
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .onAppear {
                if selectedScope != nil,
                   !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   candidates.isEmpty {
                    performSearch()
                }
            }
            .onChange(of: colorScheme) { _, _ in
                if selectedScope == .logos && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    performSearch()
                }
            }
        }
    }

    private var mobileScopeSelectionPromptView: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.title.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                    Text("Which search would you like to use?")
                        .font(.headline)
                }
                .padding(.top, 20)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(WebImageSearchScope.allCases) { scope in
                        Button {
                            chooseScopeAndSearch(scope)
                        } label: {
                            HStack(alignment: .center, spacing: 8) {
                                Image(systemName: scope.symbolName)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 26, height: 26)
                                    .background(
                                        Color.accentColor.opacity(0.12),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                Text(scope.pickerLabel)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Spacer(minLength: 0)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
    }

    private func chooseScopeAndSearch(_ scope: WebImageSearchScope) {
        selectedScope = scope
        candidates = []
        errorMessage = nil
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            performSearch()
        }
    }

    private func handleSearchTrigger() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if selectedScope == nil {
            showScopePromptDialog = true
        } else {
            performSearch()
        }
    }

    private func performSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let activeScope = selectedScope else {
            showScopePromptDialog = true
            return
        }
        isSearching = true
        errorMessage = nil
        Task {
            do {
                let outcome = try await WebImageDiscoveryService(cipher: store.cipher).searchImagesDetailed(
                    query: trimmed,
                    scope: activeScope,
                    prefersDarkTheme: colorScheme == .dark
                )
                candidates = outcome.candidates
                if outcome.candidates.isEmpty {
                    errorMessage = "No matching images found in \(activeScope.pickerLabel) for \"\(trimmed)\"."
                }
            } catch {
                errorMessage = error.localizedDescription
                candidates = []
            }
            isSearching = false
        }
    }

    private func selectCandidate(_ candidate: WebImageCandidate) {
        ingestingCandidateID = candidate.id
        let isLocked = store.collections.first(where: { $0.id == collectionID })?.isLocked ?? false
        Task {
            do {
                let key = isLocked ? (try? store.vaultKeyManager.resolveOrCreateActiveKey()) : nil
                let ref = try await WebImageDiscoveryService(cipher: store.cipher).downloadAndIngest(
                    candidate,
                    into: store.mediaVault,
                    encryptionKey: key
                )
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onSelectedMedia(ref)
                dismiss()
            } catch {
                store.showToast(error.localizedDescription)
                ingestingCandidateID = nil
            }
        }
    }
}

// MARK: - 9. Built-In Zero-iCloud On-Device `Quick Recipes` Sheet (`QuickRecipeEngine`)

public struct MobileQuickRecipesSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let initialCollectionID: UUID?
    public let initialSourceDocumentID: UUID?

    @Environment(\.dismiss) private var dismiss

    public init(
        store: MobileWorkspaceStore,
        initialCollectionID: UUID? = nil,
        initialSourceDocumentID: UUID? = nil
    ) {
        self.store = store
        self.initialCollectionID = initialCollectionID
        self.initialSourceDocumentID = initialSourceDocumentID
    }

    private var resolvedCollection: CollectionSchema? {
        let unlocked = store.unlockedCollections
        if let initID = initialCollectionID, let hit = unlocked.first(where: { $0.id == initID }) {
            return hit
        }
        if let active = store.activeCollection, store.isCollectionAccessible(active) {
            return active
        }
        return nil
    }

    private static func isSubscriptionStyleCollection(_ col: CollectionSchema, fields: [FieldDefinition]) -> Bool {
        let lowerName = col.name.lowercased()
        if lowerName.contains("subscrip") || lowerName.contains("recurring") || lowerName.contains("bill") || lowerName.contains("expense") {
            return true
        }
        let hasMoneyField = fields.contains {
            $0.kind == .currency || $0.name.lowercased().contains("amount") || $0.name.lowercased().contains("price")
        }
        let hasCycleField = fields.contains {
            let n = $0.name.lowercased()
            return n.contains("cycle") || n.contains("duration") || n.contains("frequency") || n.contains("billing")
        }
        return hasMoneyField && hasCycleField
    }

    public var body: some View {
        let activeCol = resolvedCollection

        NavigationStack {
            List {
                if let col = activeCol {
                    let cFields = store.fields(for: col.id)
                    let hasURLField = cFields.contains(where: { $0.kind == .url })
                    let isSubCol = Self.isSubscriptionStyleCollection(col, fields: cFields)

                    Section {
                        if isSubCol {
                            NavigationLink {
                                MobileSubscriptionQuickRecipePage(store: store, collection: col) {
                                    dismiss()
                                }
                            } label: {
                                recipeRow(
                                    symbol: "creditcard.and.123",
                                    hex: "#007AFF",
                                    title: "Subscription Shorthand",
                                    subtitle: "Parse \"Netflix $15.49/mo\" into Service, Amount & Cycle"
                                )
                            }
                        }

                        NavigationLink {
                            MobileClipboardQuickRecipePage(store: store, collection: col) {
                                dismiss()
                            }
                        } label: {
                            recipeRow(
                                symbol: "doc.on.clipboard",
                                hex: "#00C7BE",
                                title: "Paste Text / Rows",
                                subtitle: "Create documents in \(col.name) from Field: Value lines, spreadsheet rows, or titles"
                            )
                        }

                        if hasURLField {
                            NavigationLink {
                                MobileURLBookmarkQuickRecipePage(store: store, collection: col) {
                                    dismiss()
                                }
                            } label: {
                                recipeRow(
                                    symbol: "safari",
                                    hex: "#34C759",
                                    title: "From Link / URL",
                                    subtitle: "Extract title, domain & URL from any pasted link"
                                )
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Create Documents in \(col.name)")
                    } footer: {
                        Text("Quickly create documents in \(col.name) from pasted text, links, or spreadsheet rows.")
                    }
                    .textCase(nil)
                } else {
                    ContentUnavailableView(
                        "Collection Unavailable",
                        systemImage: "lock.fill",
                        description: Text("Open an unlocked collection first to run Quick Recipes.")
                    )
                }
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
            .navigationTitle(activeCol.map { "Quick Recipes — \($0.name)" } ?? "Quick Recipes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    MobileInfoGuideButton(
                        title: "Quick Recipes",
                        summary: "Quick Recipes run 100% locally inside Curio with zero iCloud sync or external automation setup.",
                        steps: [
                            ("Subscription Quick-Add", "Type natural shorthand like 'Apple Developer $99 yearly' to populate Service, Amount, Billing Cycle, and Start Date."),
                            ("Webpage / URL Capture", "Paste any URL or Markdown link to populate Title, Website URL, and Domain."),
                            ("Paste Key-Value / Rows", "Paste Key: Value lines, JSON objects, or copied spreadsheet cells directly into structured fields.")
                        ]
                    )
                }
            }
        }
    }

    private func recipeRow(symbol: String, hex: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            CurioMobileBadgeIcon(systemName: symbol, colorHex: hex, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

struct MobileSubscriptionQuickRecipePage: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var onCompleted: () -> Void

    @State private var input: String = ""

    var body: some View {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = QuickRecipeEngine.parseSubscriptionQuickAdd(trimmed)

        Form {
            Section {
                TextField("Netflix $15.49/mo or Raycast $96 yearly", text: $input)
                    .textInputAutocapitalization(.words)

                Button {
                    if let clip = UIPasteboard.general.string {
                        input = clip
                    }
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }
            } header: {
                CurioMobileSectionHeader("Shorthand Input")
            }
            .textCase(nil)

            if !trimmed.isEmpty {
                Section {
                    LabeledContent("Service", value: parsed.serviceName)
                    LabeledContent("Amount", value: parsed.amount.map { String(format: "%.2f %@", $0, parsed.currencyCode) } ?? "—")
                    LabeledContent("Cycle", value: parsed.billingCycle)
                    LabeledContent("Start Date", value: parsed.startDate.formatted(date: .abbreviated, time: .omitted))
                } header: {
                    CurioMobileSectionHeader("Parsed Preview")
                }
                .textCase(nil)
            }

            Section {
                Button {
                    if let created = store.runSubscriptionQuickAddRecipe(trimmed, in: collection.id) {
                        store.openDocumentInUI(created.id)
                        onCompleted()
                    }
                } label: {
                    Text("Add to \(collection.name)")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .disabled(trimmed.isEmpty)
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Subscription Quick-Add")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MobileURLBookmarkQuickRecipePage: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var onCompleted: () -> Void

    @State private var input: String = ""

    var body: some View {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = QuickRecipeEngine.parseURLBookmark(trimmed)

        Form {
            Section {
                TextField("https://curiodb.app/docs — Curio Guide", text: $input)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button {
                    if let url = UIPasteboard.general.url {
                        input = url.absoluteString
                    } else if let clip = UIPasteboard.general.string {
                        input = clip
                    }
                } label: {
                    Label("Paste Link from Clipboard", systemImage: "doc.on.clipboard")
                }
            } header: {
                CurioMobileSectionHeader("Webpage or Markdown Link")
            }
            .textCase(nil)

            if let parsed {
                Section {
                    LabeledContent("Title", value: parsed.suggestedTitle)
                    LabeledContent("Domain", value: parsed.hostDomain)
                    LabeledContent("URL", value: parsed.urlString)
                } header: {
                    CurioMobileSectionHeader("Parsed Preview")
                }
                .textCase(nil)
            }

            Section {
                Button {
                    if let created = store.runURLBookmarkRecipe(trimmed, in: collection.id) {
                        store.openDocumentInUI(created.id)
                        onCompleted()
                    }
                } label: {
                    Text("Save Bookmark in \(collection.name)")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .disabled(parsed == nil)
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Webpage / URL Capture")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MobileClipboardQuickRecipePage: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var onCompleted: () -> Void

    @State private var input: String = ""

    var body: some View {
        let cFields = store.fields(for: collection.id)
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let batch = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard(trimmed, targetFields: cFields)
        let previewDocs = batch.buildDocuments(in: collection.id, fields: cFields, context: store.formulaContext)

        Form {
            Section {
                ZStack(alignment: .topLeading) {
                    if input.isEmpty {
                        Text("Title: Dune\nAuthor: Frank Herbert\nRating: 5")
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 4)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $input)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(minHeight: 120)
                }

                Button {
                    if let clip = UIPasteboard.general.string {
                        input = clip
                    }
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }
            } header: {
                CurioMobileSectionHeader("Key-Value Lines, JSON, or TSV Rows")
            }
            .textCase(nil)

            if !trimmed.isEmpty {
                let modeLabel: String = {
                    switch batch.mode {
                    case .keyValueRecord: return "Key-Value Document"
                    case .tabularRows: return "Spreadsheet Rows"
                    case .plainLines: return "Title List"
                    }
                }()
                Section {
                    LabeledContent("Detected Format", value: modeLabel)
                    LabeledContent("Documents Ready", value: "\(previewDocs.count)")
                } header: {
                    CurioMobileSectionHeader("Import Summary")
                }
                .textCase(nil)
            }

            Section {
                Button {
                    let created = store.runStructuredClipboardRecipe(trimmed, into: collection.id)
                    if let first = created.first {
                        store.openDocumentInUI(first.id)
                        onCompleted()
                    }
                } label: {
                    Text("Import into \(collection.name)")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .disabled(previewDocs.isEmpty)
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Paste Key-Value / Rows")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MobileCleanTemplateQuickRecipePage: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let initialSourceDocumentID: UUID?
    var onCompleted: () -> Void

    @State private var selectedDocID: UUID?
    @State private var clearPrimaryTitle: Bool = false
    @State private var resetDatesToToday: Bool = true

    var body: some View {
        let docs = store.documents(in: collection.id)
        let cFields = store.fields(for: collection.id)
        let resolvedDocID = selectedDocID ?? initialSourceDocumentID ?? docs.first?.id

        Form {
            if docs.isEmpty {
                Section {
                    Text("Add at least one document to \(collection.name) first.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    Picker("Source Document", selection: Binding<UUID?>(
                        get: { resolvedDocID },
                        set: { selectedDocID = $0 }
                    )) {
                        ForEach(docs) { doc in
                            Text(doc.primaryTitle(fields: cFields)).tag(UUID?.some(doc.id))
                        }
                    }

                    Toggle("Clear Primary Title", isOn: $clearPrimaryTitle)
                    Toggle("Reset Dates to Today", isOn: $resetDatesToToday)
                } header: {
                    CurioMobileSectionHeader("Template Options")
                }
                .textCase(nil)

                Section {
                    Button {
                        guard let sourceID = resolvedDocID else { return }
                        if let cloned = store.runCloneCleanTemplateRecipe(
                            sourceDocumentID: sourceID,
                            clearPrimaryTitle: clearPrimaryTitle,
                            resetDatesToToday: resetDatesToToday
                        ) {
                            store.openDocumentInUI(cloned.id)
                            onCompleted()
                        }
                    } label: {
                        Text("Create Clean Template Copy")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Duplicate as Clean Template")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            selectedDocID = initialSourceDocumentID ?? docs.first?.id
        }
    }
}

// MARK: - Craft-Style Monospaced Code Block Editor (iOS / iPadOS)

struct MobileCodeBlockEditorCard: View {
    let title: String
    let configuredLanguage: String?
    let showLineNumbers: Bool
    @Binding var rawText: String

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .footnote) private var scaledCodeLineHeight: CGFloat = ceil(UIFont.monospacedSystemFont(ofSize: 13, weight: .regular).lineHeight)
    @State private var isPreviewingHighlight: Bool = false

    var body: some View {
        let parsed = CodeBlockParsedContent.parse(raw: rawText, configuredLanguage: configuredLanguage)
        let activeOverride = parsed.explicitFenceLanguage
        let displayLang = parsed.resolvedLanguage
        let langColor = Color(hex: displayLang.accentHex)
        let lines = parsed.lines
        let charCount = parsed.code.count
        let cardSurface = colorScheme == .dark
            ? Color(red: 0.10, green: 0.11, blue: 0.135)
            : Color(red: 0.958, green: 0.964, blue: 0.976)

        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: "curlybraces")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Menu {
                        Button {
                            rawText = CodeBlockParsedContent.encode(code: parsed.code, overrideLanguage: nil)
                        } label: {
                            if activeOverride == nil {
                                Label("Auto-Detect", systemImage: "checkmark")
                            } else {
                                Text("Auto-Detect")
                            }
                        }
                        Divider()
                        ForEach(CodeBlockLanguage.allCases.filter { $0 != .auto }) { lang in
                            Button {
                                rawText = CodeBlockParsedContent.encode(code: parsed.code, overrideLanguage: lang)
                            } label: {
                                if activeOverride == lang {
                                    Label(lang.displayName, systemImage: "checkmark")
                                } else {
                                    Text(lang.displayName)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "curlybraces")
                                .font(.system(.caption2, design: .monospaced).weight(.bold))
                                .foregroundStyle(langColor)
                            Text(displayLang.displayName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(langColor.opacity(colorScheme == .dark ? 0.20 : 0.12), in: Capsule())
                    }

                    Spacer(minLength: 6)

                    Button {
                        isPreviewingHighlight.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isPreviewingHighlight ? "pencil" : "sparkles")
                                .font(.caption2.weight(.semibold))
                            Text(isPreviewingHighlight ? "Edit" : "Highlight")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(isPreviewingHighlight ? Color.accentColor : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        if let clip = UIPasteboard.general.string, !clip.isEmpty {
                            rawText = CodeBlockParsedContent.encode(code: clip, overrideLanguage: activeOverride)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.caption2.weight(.semibold))
                            Text("Paste")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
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
                    let exactLineHeight = ceil(scaledCodeLineHeight)
                    ScrollView(.vertical, showsIndicators: true) {
                        HStack(alignment: .top, spacing: 0) {
                            if showLineNumbers {
                                VStack(alignment: .trailing, spacing: 0) {
                                    ForEach(1...max(1, lines.count), id: \.self) { num in
                                        Text("\(num)")
                                            .font(.system(.caption, design: .monospaced))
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
                                    "// Enter code, cURL command, SQL query, or tokens…",
                                    text: Binding(
                                        get: { parsed.code },
                                        set: { updatedBody in
                                            rawText = CodeBlockParsedContent.encode(code: updatedBody, overrideLanguage: activeOverride)
                                        }
                                    ),
                                    axis: .vertical
                                )
                                .lineLimit(5...500)
                                .font(.system(.footnote, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                                .fixedSize(horizontal: true, vertical: true)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 10)
                                .frame(minWidth: 200, maxWidth: .infinity, alignment: .leading)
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
                        .font(.system(.caption2, design: .monospaced).weight(.medium))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Text("\(charCount) chars")
                        .font(.system(.caption2, design: .monospaced).weight(.medium))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.02 : 0.015))
            }
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.15 : 0.09), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}
