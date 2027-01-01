import CurioCore
import Foundation
import Observation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

// MARK: - 1. Unified Share Capture Mode & ViewModel (Notes, Web Clips & Spreadsheets)

enum ShareCaptureMode: String, CaseIterable, Identifiable {
    case note = "Note"
    case webClip = "Web Clip"
    case spreadsheetImport = "Spreadsheet"

    var id: String { rawValue }
}

enum ShareNoteSaveAction: String, CaseIterable, Identifiable {
    case newNote = "New Note"
    case existingNote = "Existing Note"

    var id: String { rawValue }
}

@MainActor
@Observable
final class WebClipShareViewModel {
    var isOfflineMode: Bool
    var isLoadingMetadata: Bool = false
    var isSaving: Bool = false
    var errorMessage: String?

    var captureMode: ShareCaptureMode = .note
    var availableModes: [ShareCaptureMode] = [.note]

    // Shared webpage / attachment metadata
    var title: String = ""
    var urlString: String = ""
    var siteName: String = ""
    var excerpt: String = ""
    var note: String = ""
    var noteBodyText: String = ""
    var previewImageData: Data?
    var sharedImageDatas: [Data] = []
    var sharedFileSummary: String = ""
    var sharedFileIconName: String = "doc.fill"

    // Spreadsheet (.csv / .tsv) import state — the only share flow that creates a new Collection
    var sharedCSVData: Data?
    var spreadsheetCollectionName: String = ""
    var spreadsheetRowSummary: String = ""

    // Note destination state (`New Note` vs `Existing Note`)
    var noteSaveAction: ShareNoteSaveAction = .newNote
    var noteContainers: [ShareTargetNoteContainerDescriptor] = []
    var selectedNoteContainerID: UUID = NotesCollectionSpec.quickNotesCollectionID
    var existingNotes: [ShareTargetExistingNoteDescriptor] = []
    var selectedExistingNoteID: UUID?
    var existingNoteSearchQuery: String = ""
    var webClipsAtFreeTierCap: Bool = false

    private let spoolQueue: WebClipSpoolQueue
    private var loadTask: Task<Void, Never>?

    private static let fallbackQuickNotesDescriptor = ShareTargetNoteContainerDescriptor(
        id: NotesCollectionSpec.quickNotesCollectionID,
        name: "Quick Notes",
        iconName: "note.text",
        accentHex: "#007AFF",
        isQuickNotesInbox: true,
        sortOrder: -1000
    )

    init(spoolQueue: WebClipSpoolQueue = .shared) {
        self.spoolQueue = spoolQueue
        self.isOfflineMode = spoolQueue.isOfflineModeEnabledInSharedContainer()
        reloadNoteTargetsFromCatalog()
    }

    private func reloadNoteTargetsFromCatalog() {
        let catalog = spoolQueue.loadShareTargetCatalog()
        self.webClipsAtFreeTierCap = catalog?.isWebClipsAtFreeTierCap ?? false
        let containers = catalog?.noteContainers ?? []
        self.noteContainers = containers.isEmpty ? [Self.fallbackQuickNotesDescriptor] : containers
        if !self.noteContainers.contains(where: { $0.id == selectedNoteContainerID }) {
            self.selectedNoteContainerID = self.noteContainers.first?.id ?? NotesCollectionSpec.quickNotesCollectionID
        }

        let notes = catalog?.existingNotes ?? []
        self.existingNotes = notes
        if let currentID = selectedExistingNoteID, notes.contains(where: { $0.id == currentID }) {
            // Keep selection
        } else {
            self.selectedExistingNoteID = notes.first?.id
        }
        if notes.isEmpty && noteSaveAction == .existingNote {
            noteSaveAction = .newNote
        }
    }

    var selectedNoteContainer: ShareTargetNoteContainerDescriptor {
        noteContainers.first(where: { $0.id == selectedNoteContainerID })
            ?? noteContainers.first
            ?? Self.fallbackQuickNotesDescriptor
    }

    var selectedExistingNote: ShareTargetExistingNoteDescriptor? {
        guard let selectedExistingNoteID else { return existingNotes.first }
        return existingNotes.first(where: { $0.id == selectedExistingNoteID }) ?? existingNotes.first
    }

    var filteredExistingNotes: [ShareTargetExistingNoteDescriptor] {
        let q = existingNoteSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return existingNotes }
        return existingNotes.filter { item in
            item.title.lowercased().contains(q)
                || item.previewSnippet.lowercased().contains(q)
                || item.containerName.lowercased().contains(q)
        }
    }

    var displayDomain: String {
        let trimmedSite = siteName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSite.isEmpty {
            return trimmedSite
        }
        let cleaned = WebClipDraftPayload.cleanDomain(from: urlString)
        return cleaned.isEmpty ? "Web Clip" : cleaned
    }

    var displayURLSubtitle: String {
        urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasPreviewHeaderContext: Bool {
        switch captureMode {
        case .webClip, .spreadsheetImport:
            return true
        case .note:
            return previewImageData != nil
                || !sharedImageDatas.isEmpty
                || !displayURLSubtitle.isEmpty
                || !sharedFileSummary.isEmpty
        }
    }

    var navigationHeaderTitle: String {
        switch captureMode {
        case .note:
            return noteSaveAction == .existingNote ? "Add to Note" : "New Note"
        case .webClip:
            return "Web Clip"
        case .spreadsheetImport:
            return "Import Spreadsheet"
        }
    }

    var canSave: Bool {
        guard !isSaving else { return false }
        switch captureMode {
        case .note:
            let hasContent = !noteBodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !sharedImageDatas.isEmpty
                || previewImageData != nil
            guard hasContent else { return false }
            if noteSaveAction == .existingNote {
                return selectedExistingNote != nil
            }
            return true

        case .webClip:
            guard !isOfflineMode else { return false }
            let hasURL = !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasExcerpt = !excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasNote = !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return hasURL || hasTitle || hasExcerpt || hasNote

        case .spreadsheetImport:
            return sharedCSVData != nil
                && !spreadsheetCollectionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    func loadFromExtensionItems(_ inputItems: [NSExtensionItem]) {
        isOfflineMode = spoolQueue.isOfflineModeEnabledInSharedContainer()
        reloadNoteTargetsFromCatalog()

        loadTask?.cancel()
        isLoadingMetadata = true
        loadTask = Task { [weak self] in
            guard let self else { return }
            let extracted = await Self.extractIncomingAttachments(from: inputItems)
            guard !Task.isCancelled else { return }

            if !extracted.title.isEmpty {
                self.title = extracted.title
            } else if !extracted.fallbackFileTitle.isEmpty {
                self.title = extracted.fallbackFileTitle
            }

            if !extracted.urlString.isEmpty {
                self.urlString = extracted.urlString
            }
            if !extracted.siteName.isEmpty {
                self.siteName = extracted.siteName
            }

            self.sharedImageDatas = extracted.imageDatas
            if let firstImg = extracted.imageDatas.first ?? extracted.previewImageData {
                self.previewImageData = firstImg
            }
            self.sharedFileSummary = extracted.fileSummary
            self.sharedFileIconName = extracted.fileIconName

            if let csvBytes = extracted.csvData {
                self.sharedCSVData = csvBytes
                let baseName = extracted.fallbackFileTitle.isEmpty ? "Imported Spreadsheet" : extracted.fallbackFileTitle
                self.spreadsheetCollectionName = baseName
                self.spreadsheetRowSummary = extracted.csvSummary
            }

            let resolvedExcerpt: String = {
                if !extracted.selectedText.isEmpty {
                    return extracted.selectedText
                }
                let plain = extracted.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !plain.isEmpty,
                   plain != self.title,
                   plain != extracted.urlString {
                    return plain
                }
                return ""
            }()
            if !resolvedExcerpt.isEmpty {
                self.excerpt = resolvedExcerpt
            }

            let hasWebsiteURL = !self.urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !extracted.hasStandaloneFileOrImage

            self.noteBodyText = Self.buildInitialNoteBody(from: extracted, hasWebsiteURL: hasWebsiteURL)

            // Routing rule:
            // 1. Spreadsheet (.csv / .tsv) -> Spreadsheet (new collection) or Note
            // 2. Website URL -> Web Clip or Note (defaulting to Note if multi-line note text was shared, or if Offline Mode is on)
            // 3. Everything else (notes from Apple Notes / Google Keep / Craft / Word, text, images, files) -> Note ONLY
            if self.sharedCSVData != nil {
                self.availableModes = [.spreadsheetImport, .note]
                self.captureMode = .spreadsheetImport
            } else if hasWebsiteURL {
                let isLongNoteWithEmbeddedURL = !extracted.hasWebPagePreprocessing
                    && extracted.plainText.contains(where: \.isNewline)
                if self.isOfflineMode {
                    self.availableModes = [.note, .webClip]
                    self.captureMode = .note
                } else if isLongNoteWithEmbeddedURL {
                    self.availableModes = [.note, .webClip]
                    self.captureMode = .note
                } else {
                    self.availableModes = [.webClip, .note]
                    self.captureMode = .webClip
                }
            } else {
                self.availableModes = [.note]
                self.captureMode = .note
            }

            // Remote OpenGraph / preview enrichment runs strictly for genuine web URLs when Offline Mode is OFF
            if hasWebsiteURL && !self.spoolQueue.isOfflineModeEnabledInSharedContainer() {
                // SEC-24: Use an isolated ephemeral suite rather than mutating shared App Group UserDefaults (`isOfflineModeEnabled`),
                // and flush any recorded outbound network audit entries inside `defer` even if the user taps Save/Cancel early.
                let ephemeralSuiteName = "com.curiodb.shareext.ephemeral.\(UUID().uuidString)"
                let ephemeralDefaults = UserDefaults(suiteName: ephemeralSuiteName) ?? UserDefaults()
                let onlinePolicy = CurioPrivacyPolicy(defaults: ephemeralDefaults)
                onlinePolicy.isOfflineModeEnabled = false
                let spool = self.spoolQueue
                defer {
                    let outboundEntries = onlinePolicy.recentOutboundRequests
                    if !outboundEntries.isEmpty {
                        spool.recordShareExtensionAuditEntries(outboundEntries)
                    }
                    ephemeralDefaults.removePersistentDomain(forName: ephemeralSuiteName)
                }

                let enrichmentResult = await Self.runBoundedMetadataEnrichment(
                    currentTitle: self.title,
                    currentSiteName: self.siteName,
                    currentPreviewData: self.previewImageData,
                    urlString: self.urlString,
                    extractedPreviewURL: extracted.previewImageURL,
                    policy: onlinePolicy,
                    spoolQueue: spool
                )

                if !Task.isCancelled && !self.spoolQueue.isOfflineModeEnabledInSharedContainer() {
                    if self.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       let fetchedTitle = enrichmentResult.fetchedTitle, !fetchedTitle.isEmpty {
                        self.title = fetchedTitle
                    }
                    if self.siteName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       let fetchedSite = enrichmentResult.fetchedSiteName, !fetchedSite.isEmpty {
                        self.siteName = fetchedSite
                    }
                    if self.previewImageData == nil, let fetchedImg = enrichmentResult.fetchedPreviewData {
                        self.previewImageData = fetchedImg
                    }
                }
            }

            if hasWebsiteURL && self.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let domain = WebClipDraftPayload.cleanDomain(from: self.urlString)
                if !domain.isEmpty {
                    self.title = domain
                }
            }

            self.isLoadingMetadata = false
        }
    }

    private static func buildInitialNoteBody(
        from extracted: ExtractedShareContent,
        hasWebsiteURL: Bool
    ) -> String {
        let cleanTitle = extracted.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPlain = extracted.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSelected = extracted.selectedText.trimmingCharacters(in: .whitespacesAndNewlines)

        if hasWebsiteURL {
            var blocks: [String] = []
            if !cleanSelected.isEmpty {
                let quoted = cleanSelected
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .map { "> \($0)" }
                    .joined(separator: "\n")
                if !quoted.isEmpty {
                    blocks.append(quoted)
                }
            }
            if !cleanPlain.isEmpty
                && cleanPlain != extracted.urlString
                && cleanPlain != cleanSelected
                && cleanPlain != cleanTitle {
                blocks.append(cleanPlain)
            }
            return blocks.joined(separator: "\n\n")
        }

        // Non-URL share (Apple Notes, Google Keep, Craft, Pages, Word, Markdown/text files, images)
        let primaryBody = !cleanPlain.isEmpty ? cleanPlain : cleanSelected
        if !primaryBody.isEmpty {
            if !cleanTitle.isEmpty {
                let lowerBody = primaryBody.lowercased()
                let lowerTitle = cleanTitle.lowercased()
                let alreadyStartsWithTitle = lowerBody == lowerTitle
                    || lowerBody.hasPrefix(lowerTitle + "\n")
                    || lowerBody.hasPrefix("# " + lowerTitle)
                    || lowerBody.hasPrefix("## " + lowerTitle)
                if !alreadyStartsWithTitle {
                    return cleanTitle + "\n\n" + primaryBody
                }
            }
            return primaryBody
        }

        if !cleanTitle.isEmpty {
            return cleanTitle
        }
        if !extracted.fileSummary.isEmpty && extracted.imageDatas.isEmpty {
            return extracted.fileSummary
        }
        return ""
    }

    func save(onComplete: @escaping () -> Void) {
        guard canSave else { return }
        switch captureMode {
        case .note:
            saveNoteDraft(onComplete: onComplete)
        case .webClip:
            saveWebClip(onComplete: onComplete)
        case .spreadsheetImport:
            saveSpreadsheetImport(onComplete: onComplete)
        }
    }

    private func saveNoteDraft(onComplete: @escaping () -> Void) {
        isSaving = true
        errorMessage = nil
        loadTask?.cancel()

        let destination: ShareNoteTargetDestination
        if noteSaveAction == .existingNote, let target = selectedExistingNote {
            destination = .existingNote(noteID: target.id)
        } else {
            destination = .newNote(containerID: selectedNoteContainer.id)
        }

        let imagesToAttach: [Data] = {
            if !sharedImageDatas.isEmpty {
                return sharedImageDatas
            }
            // Only attach `previewImageData` when it came from a direct shared image/PDF, not an OpenGraph webpage thumbnail.
            if urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let previewImageData {
                return [previewImageData]
            }
            return []
        }()

        let userExtraNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var finalBody = noteBodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !userExtraNote.isEmpty && !finalBody.contains(userExtraNote) {
            finalBody = finalBody.isEmpty ? userExtraNote : (finalBody + "\n\n" + userExtraNote)
        }

        let draft = ShareNoteDraftPayload(
            destination: destination,
            bodyMarkdown: finalBody,
            sourceURLString: urlString.trimmingCharacters(in: .whitespacesAndNewlines),
            sourceTitle: title.trimmingCharacters(in: .whitespacesAndNewlines),
            imageDatas: imagesToAttach
        )

        do {
            try spoolQueue.enqueueNoteDraft(draft)
            onComplete()
        } catch {
            isSaving = false
            errorMessage = error.localizedDescription
        }
    }

    private func saveWebClip(onComplete: @escaping () -> Void) {
        if spoolQueue.isOfflineModeEnabledInSharedContainer() {
            isOfflineMode = true
            return
        }
        isSaving = true
        errorMessage = nil
        loadTask?.cancel()

        let trimmedExcerpt = excerpt.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle: String = {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
            let cleanHost = WebClipDraftPayload.cleanDomain(from: urlString)
            if !cleanHost.isEmpty { return cleanHost }
            if !trimmedExcerpt.isEmpty { return String(trimmedExcerpt.prefix(64)) }
            return "Web Clip"
        }()

        let draft = WebClipDraftPayload(
            title: resolvedTitle,
            urlString: urlString.trimmingCharacters(in: .whitespacesAndNewlines),
            siteName: WebClipDraftPayload.cleanDomain(from: urlString).isEmpty ? siteName : displayDomain,
            selectedText: trimmedExcerpt,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            previewImageData: previewImageData,
            clippedAt: Date()
        )

        do {
            try spoolQueue.enqueue(draft, enforceSharedOfflineFlag: true)
            onComplete()
        } catch {
            isSaving = false
            errorMessage = error.localizedDescription
        }
    }

    private func saveSpreadsheetImport(onComplete: @escaping () -> Void) {
        guard let csvData = sharedCSVData else { return }
        isSaving = true
        errorMessage = nil
        loadTask?.cancel()

        let cleanName = spreadsheetCollectionName.trimmingCharacters(in: .whitespacesAndNewlines)
        let draft = ShareCSVImportDraftPayload(
            suggestedName: cleanName.isEmpty ? "Imported Spreadsheet" : cleanName,
            csvData: csvData
        )
        do {
            try spoolQueue.enqueueCSVImportDraft(draft)
            onComplete()
        } catch {
            isSaving = false
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Attachment Extraction (Notes, Rich Text, Markdown, Files, Images, CSVs & Safari URLs)

    private struct ExtractedShareContent: Sendable {
        var title: String = ""
        var fallbackFileTitle: String = ""
        var urlString: String = ""
        var siteName: String = ""
        var selectedText: String = ""
        var plainText: String = ""
        var previewImageURL: URL?
        var previewImageData: Data?
        var imageDatas: [Data] = []
        var hasWebPagePreprocessing: Bool = false
        var hasStandaloneFileOrImage: Bool = false
        var fileSummary: String = ""
        var fileIconName: String = "doc.fill"
        var csvData: Data?
        var csvSummary: String = ""
    }

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "webp", "gif", "tiff", "tif", "bmp"
    ]

    private static let textFileExtensions: Set<String> = [
        "txt", "md", "markdown", "rtf", "json", "yaml", "yml", "xml", "log"
    ]

    private static let markdownTypeIdentifiers: [String] = [
        "net.daringfireball.markdown",
        "public.markdown"
    ]

    nonisolated private static let maxSharedImageAttachments = 8
    nonisolated private static let maxSharedNoteTextBytes = 256_000

    private struct EnrichmentSnapshot: Sendable {
        var fetchedTitle: String?
        var fetchedSiteName: String?
        var fetchedPreviewData: Data?
    }

    nonisolated private static func runBoundedMetadataEnrichment(
        currentTitle: String,
        currentSiteName: String,
        currentPreviewData: Data?,
        urlString: String,
        extractedPreviewURL: URL?,
        policy: CurioPrivacyPolicy,
        spoolQueue: WebClipSpoolQueue
    ) async -> EnrichmentSnapshot {
        await withTaskGroup(of: EnrichmentSnapshot?.self) { group in
            group.addTask {
                guard !spoolQueue.isOfflineModeEnabledInSharedContainer() else {
                    return EnrichmentSnapshot()
                }
                if currentPreviewData == nil,
                   let imageURL = extractedPreviewURL,
                   (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(imageURL, resolveDNS: false)) != nil {
                    let thumb = try? await WebClipMetadataParser.fetchDownsampledPreviewImage(
                        from: imageURL,
                        policy: policy
                    )
                    return EnrichmentSnapshot(fetchedPreviewData: thumb)
                }
                let needsTitle = currentTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let needsSite = currentSiteName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let needsPreview = (currentPreviewData == nil)
                guard (needsTitle || needsSite || needsPreview),
                      let pageURL = URL(string: urlString),
                      (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(pageURL, resolveDNS: false)) != nil else {
                    return EnrichmentSnapshot()
                }
                guard let fetched = try? await WebClipMetadataParser.fetchMetadata(
                    for: pageURL,
                    includePreviewImage: needsPreview && !spoolQueue.isOfflineModeEnabledInSharedContainer(),
                    policy: policy
                ) else {
                    return EnrichmentSnapshot()
                }
                return EnrichmentSnapshot(
                    fetchedTitle: fetched.title,
                    fetchedSiteName: fetched.siteName,
                    fetchedPreviewData: fetched.previewImageData
                )
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? EnrichmentSnapshot()
        }
    }

    private static func cleanStemName(from fileName: String) -> String {
        let trimmed = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let stem = (trimmed as NSString).deletingPathExtension
        return stem.isEmpty ? trimmed : stem
    }

    private static func extractIncomingAttachments(from items: [NSExtensionItem]) async -> ExtractedShareContent {
        var result = ExtractedShareContent()

        for item in items {
            let attributedTitle = item.attributedTitle?.string.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let attributedBody = item.attributedContentText?.string.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if result.title.isEmpty && !attributedTitle.isEmpty {
                result.title = attributedTitle
            }

            let providers = item.attachments ?? []
            for provider in providers {
                let suggested = provider.suggestedName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

                // 1. Safari webpage JavaScript preprocessing payload
                if provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier),
                   let jsResults = await loadPreprocessingStrings(from: provider) {
                    result.hasWebPagePreprocessing = true
                    if let t = jsResults["title"], !t.isEmpty { result.title = t }
                    if let u = jsResults["url"], !u.isEmpty { result.urlString = u }
                    if let s = jsResults["siteName"], !s.isEmpty { result.siteName = s }
                    if let sel = jsResults["selectedText"], !sel.isEmpty { result.selectedText = sel }
                    if let img = jsResults["imageURL"], !img.isEmpty, let imgURL = URL(string: img) {
                        result.previewImageURL = imgURL
                    }
                    continue
                }

                let isFileURLProvider = provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
                let isImageProvider = provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                let isCSVProvider = provider.hasItemConformingToTypeIdentifier(UTType.commaSeparatedText.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.tabSeparatedText.identifier)
                let isPDFProvider = provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier)
                let isMediaAssetProvider = provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.audio.identifier)

                let isPureWebURLOrTextOnly: Bool = {
                    if isFileURLProvider || isImageProvider || isCSVProvider || isPDFProvider || isMediaAssetProvider {
                        return false
                    }
                    let types = provider.registeredTypeIdentifiers
                    let hasNonWebFileUTI = types.contains { rawID in
                        if Self.markdownTypeIdentifiers.contains(rawID) {
                            return false
                        }
                        guard let ut = UTType(rawID) else { return false }
                        if ut == .url || ut == .plainText || ut == .utf8PlainText || ut == .utf16PlainText
                            || ut == .rtf || ut == .rtfd || ut == .flatRTFD || ut == .html || ut.conforms(to: .text) {
                            return false
                        }
                        return ut.conforms(to: .fileURL)
                            || ut.conforms(to: .image)
                            || ut.conforms(to: .pdf)
                            || ut.conforms(to: .spreadsheet)
                            || ut.conforms(to: .commaSeparatedText)
                            || ut.conforms(to: .archive)
                            || ut.conforms(to: .audiovisualContent)
                    }
                    return !hasNonWebFileUTI
                }()

                // 2. Direct Image attachment (`public.image`), capped below App Extension memory budget
                if isImageProvider {
                    if result.imageDatas.count >= maxSharedImageAttachments {
                        continue
                    }
                    if let imgPayload = await loadSanitizedImagePayload(from: provider) {
                        result.imageDatas.append(imgPayload.data)
                        if result.previewImageData == nil {
                            result.previewImageData = imgPayload.data
                        }
                        if !result.hasWebPagePreprocessing {
                            result.hasStandaloneFileOrImage = true
                        }
                        let candidateName = !imgPayload.fileName.isEmpty ? imgPayload.fileName : suggested
                        if result.fallbackFileTitle.isEmpty && !candidateName.isEmpty {
                            result.fallbackFileTitle = cleanStemName(from: candidateName)
                        }
                        continue
                    }
                }

                // 3. Shared File (`file://`, CSV/TSV, PDF, `.md`/`.txt`/`.rtf`, or arbitrary document/file data)
                if !isPureWebURLOrTextOnly,
                   let filePayload = await loadSharedFilePayload(
                       from: provider,
                       isFileURLProvider: isFileURLProvider,
                       isCSVProvider: isCSVProvider,
                       isPDFProvider: isPDFProvider,
                       suggestedName: suggested
                   ) {
                    result.hasStandaloneFileOrImage = true
                    if result.fallbackFileTitle.isEmpty && !filePayload.fileName.isEmpty {
                        result.fallbackFileTitle = cleanStemName(from: filePayload.fileName)
                    }

                    let lowerExt = filePayload.fileExtension.lowercased()
                    if Self.imageExtensions.contains(lowerExt),
                       result.imageDatas.count < maxSharedImageAttachments,
                       let raw = filePayload.data,
                       let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(raw) {
                        result.imageDatas.append(sanitized)
                        if result.previewImageData == nil {
                            result.previewImageData = sanitized
                        }
                    } else if isCSVProvider || lowerExt == "csv" || lowerExt == "tsv",
                              let raw = filePayload.data, !raw.isEmpty {
                        result.csvData = raw
                        result.fileIconName = "tablecells.fill"
                        if let rows = try? CSVAndJSONCodec.parseCSVRows(raw), let header = rows.first {
                            let rowCount = max(0, rows.count - 1)
                            result.csvSummary = "\(rowCount) \(rowCount == 1 ? "row" : "rows"), \(header.count) \(header.count == 1 ? "column" : "columns")"
                        } else {
                            result.csvSummary = filePayload.formattedSizeSummary
                        }
                        result.fileSummary = "\(filePayload.fileName) (\(result.csvSummary))"
                    } else if isPDFProvider || lowerExt == "pdf" {
                        result.fileIconName = "doc.richtext.fill"
                        if let raw = filePayload.data,
                           let pdfThumb = renderFirstPDFPageThumbnail(from: raw) {
                            result.imageDatas.append(pdfThumb)
                            if result.previewImageData == nil {
                                result.previewImageData = pdfThumb
                            }
                        }
                        result.fileSummary = filePayload.summaryLine
                    } else if Self.textFileExtensions.contains(lowerExt),
                              let raw = filePayload.data,
                              raw.count <= maxSharedNoteTextBytes,
                              let decodedText = decodeNoteFileText(raw, fileExtension: lowerExt),
                              !decodedText.isEmpty {
                        result.fileIconName = "note.text"
                        appendExtractedNoteText(decodedText, into: &result.plainText)
                    } else {
                        result.fileIconName = "doc.fill"
                        result.fileSummary = filePayload.summaryLine
                    }
                    continue
                }

                // 4. Genuine Website URL (`http://` or `https://` only — never `file://`)
                if result.urlString.isEmpty,
                   isPureWebURLOrTextOnly,
                   provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let sharedURL = await loadURL(from: provider),
                   !sharedURL.isFileURL,
                   let scheme = sharedURL.scheme?.lowercased(),
                   (scheme == "https" || scheme == "http") {
                    result.urlString = sharedURL.absoluteString
                }

                // 5. Markdown, Plain Text, or Rich Text (`public.rtf` / `com.apple.flat-rtfd`) from note & word processor apps
                if let rawText = await loadBestTextRepresentation(from: provider) {
                    let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !result.hasStandaloneFileOrImage,
                       let detectedURL = URL(string: trimmed),
                       let scheme = detectedURL.scheme?.lowercased(),
                       (scheme == "https" || scheme == "http"),
                       !trimmed.contains(where: \.isWhitespace) {
                        if result.urlString.isEmpty {
                            result.urlString = trimmed
                        }
                    } else if !trimmed.isEmpty && trimmed != result.selectedText {
                        appendExtractedNoteText(trimmed, into: &result.plainText)
                    }
                }
            }

            if !attributedBody.isEmpty,
               attributedBody != result.urlString,
               attributedBody != result.selectedText,
               result.plainText.isEmpty {
                result.plainText = attributedBody
            }
        }

        if result.siteName.isEmpty && !result.urlString.isEmpty {
            result.siteName = WebClipDraftPayload.cleanDomain(from: result.urlString)
        }
        return result
    }

    private static func appendExtractedNoteText(_ addition: String, into existing: inout String) {
        let clamped = addition.count > 64_000 ? String(addition.prefix(64_000)) : addition
        if existing.isEmpty {
            existing = clamped
        } else if !existing.contains(clamped) {
            existing += "\n\n" + clamped
        }
    }

    private static func decodeNoteFileText(_ data: Data, fileExtension: String) -> String? {
        if fileExtension == "rtf" {
            if let attr = try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            ) {
                let text = attr.string.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { return text }
            }
        }
        for enc: String.Encoding in [.utf8, .utf16, .isoLatin1] {
            if let decoded = String(data: data, encoding: enc)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !decoded.isEmpty {
                return decoded
            }
        }
        return nil
    }

    private static func loadBestTextRepresentation(from provider: NSItemProvider) async -> String? {
        // 1. Prefer Markdown when shared by Craft, Bear, Obsidian, Ulysses, or iA Writer
        for mdUTI in markdownTypeIdentifiers where provider.hasItemConformingToTypeIdentifier(mdUTI) {
            if let md = await loadTextItem(from: provider, typeIdentifier: mdUTI), !md.isEmpty {
                return md
            }
        }

        // 2. Standard plain text (Apple Notes, Google Keep, Safari, Drafts, Notion)
        if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
           let plain = await loadTextItem(from: provider, typeIdentifier: UTType.plainText.identifier),
           !plain.isEmpty {
            return plain
        }

        // 3. Rich Text (`public.rtf` / `com.apple.flat-rtfd`) from Pages, Word, TextEdit
        for rtfType in [UTType.rtf, UTType.flatRTFD, UTType.rtfd] where provider.hasItemConformingToTypeIdentifier(rtfType.identifier) {
            if let rtfText = await loadRTFTextItem(from: provider, typeIdentifier: rtfType.identifier), !rtfText.isEmpty {
                return rtfText
            }
        }

        return nil
    }

    private static func loadTextItem(from provider: NSItemProvider, typeIdentifier: String) async -> String? {
        if let direct: String = await withCheckedContinuation({ continuation in
            provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, _ in
                if let str = item as? String {
                    continuation.resume(returning: str)
                } else if let attr = item as? NSAttributedString {
                    continuation.resume(returning: attr.string)
                } else if let data = item as? Data, data.count <= maxSharedNoteTextBytes {
                    let decoded = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
                    continuation.resume(returning: decoded)
                } else if let url = item as? URL, url.isFileURL {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url), data.count <= maxSharedNoteTextBytes {
                        continuation.resume(returning: String(data: data, encoding: .utf8))
                    } else {
                        continuation.resume(returning: nil)
                    }
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }), !direct.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return direct
        }

        return await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, _ in
                guard let data, data.count <= maxSharedNoteTextBytes else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16))
            }
        }
    }

    private static func loadRTFTextItem(from provider: NSItemProvider, typeIdentifier: String) async -> String? {
        let rawData: Data? = await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, _ in
                guard let data, data.count <= maxSharedNoteTextBytes else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: data)
            }
        }
        guard let rawData else { return nil }
        for docType: NSAttributedString.DocumentType in [.rtf, .rtfd] {
            if let attr = try? NSAttributedString(
                data: rawData,
                options: [.documentType: docType],
                documentAttributes: nil
            ) {
                let text = attr.string.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { return text }
            }
        }
        return nil
    }

    private struct LoadedFilePayload: Sendable {
        var fileName: String
        var fileExtension: String
        var byteCount: Int
        var data: Data?

        var formattedSizeSummary: String {
            ByteCountFormatter.string(fromByteCount: Int64(max(0, byteCount)), countStyle: .file)
        }

        var summaryLine: String {
            if fileName.isEmpty {
                return "Shared file (\(formattedSizeSummary))"
            }
            return byteCount > 0 ? "\(fileName) (\(formattedSizeSummary))" : fileName
        }
    }

    nonisolated private static let maxLoadedShareFileBytes = 20 * 1_048_576

    private static func loadSharedFilePayload(
        from provider: NSItemProvider,
        isFileURLProvider: Bool,
        isCSVProvider: Bool,
        isPDFProvider: Bool,
        suggestedName: String
    ) async -> LoadedFilePayload? {
        let preferredTypeID: String = {
            if isCSVProvider {
                if provider.hasItemConformingToTypeIdentifier(UTType.commaSeparatedText.identifier) {
                    return UTType.commaSeparatedText.identifier
                }
                return UTType.tabSeparatedText.identifier
            }
            if isPDFProvider {
                return UTType.pdf.identifier
            }
            if isFileURLProvider {
                return UTType.fileURL.identifier
            }
            return provider.registeredTypeIdentifiers.first(where: { rawID in
                guard let ut = UTType(rawID) else { return false }
                return ut != .url && ut != .plainText && ut.conforms(to: .item)
            }) ?? UTType.data.identifier
        }()

        if isFileURLProvider,
           let fileURL = await loadFileURL(from: provider, typeIdentifier: UTType.fileURL.identifier) {
            let accessed = fileURL.startAccessingSecurityScopedResource()
            defer { if accessed { fileURL.stopAccessingSecurityScopedResource() } }
            let name = fileURL.lastPathComponent
            let ext = fileURL.pathExtension
            let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let fileData: Data? = (size <= maxLoadedShareFileBytes) ? (try? Data(contentsOf: fileURL)) : nil
            return LoadedFilePayload(
                fileName: name.isEmpty ? suggestedName : name,
                fileExtension: ext,
                byteCount: fileData?.count ?? size,
                data: fileData
            )
        }

        if let copied = await loadFileRepresentationCopy(from: provider, typeIdentifier: preferredTypeID, fallbackSuggestedName: suggestedName) {
            return copied
        }

        if let rawBytes: Data = await withCheckedContinuation({ continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: preferredTypeID) { data, _ in
                continuation.resume(returning: data)
            }
        }), rawBytes.count <= maxLoadedShareFileBytes {
            let defaultExt = UTType(preferredTypeID)?.preferredFilenameExtension ?? ""
            let resolvedName: String = {
                if !suggestedName.isEmpty {
                    if (suggestedName as NSString).pathExtension.isEmpty && !defaultExt.isEmpty {
                        return "\(suggestedName).\(defaultExt)"
                    }
                    return suggestedName
                }
                return defaultExt.isEmpty ? "Attachment" : "Attachment.\(defaultExt)"
            }()
            return LoadedFilePayload(
                fileName: resolvedName,
                fileExtension: (resolvedName as NSString).pathExtension,
                byteCount: rawBytes.count,
                data: rawBytes
            )
        }

        return nil
    }

    private static func loadFileURL(from provider: NSItemProvider, typeIdentifier: String) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, _ in
                if let url = item as? URL, url.isFileURL {
                    continuation.resume(returning: url)
                } else if let data = item as? Data,
                          let url = URL(dataRepresentation: data, relativeTo: nil),
                          url.isFileURL {
                    continuation.resume(returning: url)
                } else if let str = item as? String,
                          let url = URL(string: str),
                          url.isFileURL {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private static func loadFileRepresentationCopy(
        from provider: NSItemProvider,
        typeIdentifier: String,
        fallbackSuggestedName: String
    ) async -> LoadedFilePayload? {
        await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { tempURL, _ in
                guard let tempURL else {
                    continuation.resume(returning: nil)
                    return
                }
                let name = tempURL.lastPathComponent.isEmpty ? fallbackSuggestedName : tempURL.lastPathComponent
                let ext = tempURL.pathExtension
                let size = (try? tempURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                let bytes: Data? = (size <= maxLoadedShareFileBytes) ? (try? Data(contentsOf: tempURL)) : nil
                continuation.resume(
                    returning: LoadedFilePayload(
                        fileName: name,
                        fileExtension: ext,
                        byteCount: bytes?.count ?? size,
                        data: bytes
                    )
                )
            }
        }
    }

    private static func renderFirstPDFPageThumbnail(from pdfData: Data) -> Data? {
        guard let doc = PDFDocument(data: pdfData),
              let page = doc.page(at: 0) else { return nil }
        let thumbSize = CGSize(width: 640, height: 640)
        #if canImport(UIKit)
        let img = page.thumbnail(of: thumbSize, for: .cropBox)
        guard let jpeg = img.jpegData(compressionQuality: 0.86) else { return nil }
        return WebClipMetadataParser.downsampleAndSanitizeImage(jpeg)
        #elseif canImport(AppKit)
        let img = page.thumbnail(of: thumbSize, for: .cropBox)
        guard let tiff = img.tiffRepresentation else { return nil }
        return WebClipMetadataParser.downsampleAndSanitizeImage(tiff)
        #else
        return nil
        #endif
    }

    private static func loadPreprocessingStrings(from provider: NSItemProvider) async -> [String: String]? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier, options: nil) { item, _ in
                let rawDict: [String: Any]?
                if let dict = item as? [String: Any] {
                    rawDict = dict
                } else if let nsDict = item as? NSDictionary {
                    rawDict = nsDict as? [String: Any]
                } else {
                    rawDict = nil
                }
                guard let jsResults = rawDict?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any] else {
                    continuation.resume(returning: nil)
                    return
                }
                var sendableMap: [String: String] = [:]
                for key in ["title", "url", "siteName", "selectedText", "imageURL"] {
                    if let val = jsResults[key] as? String, !val.isEmpty {
                        sendableMap[key] = val
                    }
                }
                continuation.resume(returning: sendableMap)
            }
        }
    }

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                if let url = item as? URL {
                    continuation.resume(returning: url)
                } else if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    continuation.resume(returning: url)
                } else if let str = item as? String, let url = URL(string: str) {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private static func loadSanitizedImagePayload(from provider: NSItemProvider) async -> (data: Data, fileName: String)? {
        if let copied = await loadFileRepresentationCopy(
            from: provider,
            typeIdentifier: UTType.image.identifier,
            fallbackSuggestedName: provider.suggestedName ?? ""
        ), let raw = copied.data,
           raw.count <= maxLoadedShareFileBytes,
           let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(raw) {
            return (sanitized, copied.fileName)
        }

        if let rawBytes: Data = await withCheckedContinuation({ continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }), rawBytes.count <= maxLoadedShareFileBytes,
           let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(rawBytes) {
            return (sanitized, provider.suggestedName ?? "")
        }

        return await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil) { item, _ in
                if let url = item as? URL {
                    // Strictly reject remote http(s) URLs so public.image providers never bypass Offline Mode or NetworkBoundaryGuard!
                    guard url.isFileURL else {
                        continuation.resume(returning: nil)
                        return
                    }
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    guard fileSize >= 0,
                          fileSize <= maxLoadedShareFileBytes,
                          let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                          !data.isEmpty,
                          data.count <= maxLoadedShareFileBytes,
                          let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(data) else {
                        continuation.resume(returning: nil)
                        return
                    }
                    continuation.resume(returning: (sanitized, url.lastPathComponent))
                } else if let data = item as? Data,
                          data.count <= maxLoadedShareFileBytes,
                          let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(data) {
                    continuation.resume(returning: (sanitized, ""))
                } else {
                    #if canImport(UIKit)
                    if let uiImage = item as? UIImage {
                        let pxW = Int(uiImage.size.width * uiImage.scale)
                        let pxH = Int(uiImage.size.height * uiImage.scale)
                        if pxW > 0, pxH > 0,
                           pxW <= MediaVault.maxDimensionPixels,
                           pxH <= MediaVault.maxDimensionPixels,
                           Int64(pxW) * Int64(pxH) <= MediaVault.maxSingleFramePixels,
                           let jpeg = uiImage.jpegData(compressionQuality: 0.88),
                           jpeg.count <= maxLoadedShareFileBytes,
                           let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(jpeg) {
                            continuation.resume(returning: (sanitized, ""))
                            return
                        }
                    }
                    #elseif canImport(AppKit)
                    if let nsImage = item as? NSImage {
                        // SEC-23: Verify pixel dimensions across all NSImageRep backing representations BEFORE calling
                        // `nsImage.tiffRepresentation` so decompression-bomb images cannot expand into a 576 MB RGBA buffer.
                        let reps = nsImage.representations
                        let maxRepW = reps.map(\.pixelsWide).max() ?? Int(ceil(nsImage.size.width))
                        let maxRepH = reps.map(\.pixelsHigh).max() ?? Int(ceil(nsImage.size.height))
                        let repsWithinBounds = reps.allSatisfy { rep in
                            let w = rep.pixelsWide > 0 ? rep.pixelsWide : Int(ceil(rep.size.width))
                            let h = rep.pixelsHigh > 0 ? rep.pixelsHigh : Int(ceil(rep.size.height))
                            return w > 0 && h > 0
                                && w <= MediaVault.maxDimensionPixels
                                && h <= MediaVault.maxDimensionPixels
                                && Int64(w) * Int64(h) <= MediaVault.maxSingleFramePixels
                        }
                        if maxRepW > 0, maxRepH > 0,
                           maxRepW <= MediaVault.maxDimensionPixels,
                           maxRepH <= MediaVault.maxDimensionPixels,
                           Int64(maxRepW) * Int64(maxRepH) <= MediaVault.maxSingleFramePixels,
                           repsWithinBounds,
                           let tiff = nsImage.tiffRepresentation,
                           tiff.count <= maxLoadedShareFileBytes,
                           let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(tiff) {
                            continuation.resume(returning: (sanitized, ""))
                            return
                        }
                    }
                    #endif
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

// MARK: - 2. Adaptive Share Sheet View (Notes, Web Clips & Spreadsheets)

struct WebClipShareSheetView: View {
    @Bindable var model: WebClipShareViewModel
    let onCancel: () -> Void
    let onSaved: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        #if canImport(UIKit)
        iosShareSheetBody
        #else
        macShareSheetBody
        #endif
    }

    // MARK: - iOS & iPadOS Native Grouped Form

    #if canImport(UIKit)
    private var iosShareSheetBody: some View {
        NavigationStack {
            Group {
                if model.captureMode == .webClip && model.isOfflineMode {
                    offlineUnavailableView
                } else {
                    Form {
                        if model.availableModes.count > 1 {
                            Section {
                                Picker("Save As", selection: $model.captureMode) {
                                    ForEach(model.availableModes) { mode in
                                        Text(mode.rawValue).tag(mode)
                                    }
                                }
                                .pickerStyle(.segmented)
                            }
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        }

                        if model.hasPreviewHeaderContext {
                            Section {
                                previewHeaderRow
                            }
                        }

                        switch model.captureMode {
                        case .note:
                            iosNoteDestinationSection
                            iosNoteContentSection

                        case .webClip:
                            Section {
                                TextField("Page title", text: $model.title, axis: .vertical)
                                    .font(.body)
                                    .lineLimit(1...4)
                            } header: {
                                sectionHeader("Title")
                            }
                            .textCase(nil)

                            if !model.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                excerptSection
                            }

                            webClipNoteSection

                        case .spreadsheetImport:
                            Section {
                                TextField("Collection name", text: $model.spreadsheetCollectionName)
                            } header: {
                                sectionHeader("New Collection Name")
                            } footer: {
                                Text("Imports all rows into a new Curio collection with the first 3 fields shown in the list by default.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .textCase(nil)
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .navigationTitle(model.navigationHeaderTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Cancel")
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        model.save(onComplete: onSaved)
                    } label: {
                        if model.isSaving {
                            ProgressView()
                        } else {
                            Image(systemName: "checkmark")
                        }
                    }
                    .disabled(!model.canSave)
                    .accessibilityLabel("Save")
                }
            }
        }
    }

    @ViewBuilder
    private var iosNoteDestinationSection: some View {
        Section {
            if !model.existingNotes.isEmpty {
                Picker("Save To", selection: $model.noteSaveAction) {
                    ForEach(ShareNoteSaveAction.allCases) { action in
                        Text(action.rawValue).tag(action)
                    }
                }
                .pickerStyle(.segmented)
            }

            if model.noteSaveAction == .existingNote, !model.existingNotes.isEmpty {
                NavigationLink {
                    iOSExistingNotePickerView(model: model)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "note.text")
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.selectedExistingNote?.title ?? "Choose Note")
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if let selected = model.selectedExistingNote {
                                Text(selected.containerName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            } else if model.noteContainers.count > 1 {
                Picker("Notebook", selection: $model.selectedNoteContainerID) {
                    ForEach(model.noteContainers) { container in
                        Label(
                            container.isAtFreeTierCap ? "\(container.name) (100/100 Free Limit)" : container.name,
                            systemImage: container.iconName
                        )
                        .tag(container.id)
                    }
                }
            } else {
                HStack {
                    Text("Notebook")
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(
                        model.selectedNoteContainer.isAtFreeTierCap
                            ? "\(model.selectedNoteContainer.name) (100/100)"
                            : model.selectedNoteContainer.name
                    )
                    .foregroundStyle(model.selectedNoteContainer.isAtFreeTierCap ? .orange : .secondary)
                }
            }
        }
        .textCase(nil)
    }

    private var iosNoteContentSection: some View {
        Section {
            TextField("Write a note…", text: $model.noteBodyText, axis: .vertical)
                .font(.body)
                .lineLimit(6...16)
        } footer: {
            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else {
                Text(noteFooterDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .textCase(nil)
    }

    private var excerptSection: some View {
        Section {
            HStack(alignment: .top, spacing: 10) {
                Capsule(style: .continuous)
                    .fill(Color.accentColor.opacity(0.75))
                    .frame(width: 3)
                    .padding(.vertical, 2)

                TextField("Excerpt", text: $model.excerpt, axis: .vertical)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2...6)
            }
        } header: {
            HStack {
                sectionHeader("Excerpt")
                Spacer()
                Button("Clear") {
                    if reduceMotion {
                        model.excerpt = ""
                    } else {
                        withAnimation(.snappy(duration: 0.18, extraBounce: 0)) {
                            model.excerpt = ""
                        }
                    }
                }
                .font(.footnote.weight(.medium))
            }
        }
        .textCase(nil)
    }

    private var webClipNoteSection: some View {
        Section {
            TextField("Add a note…", text: $model.note, axis: .vertical)
                .font(.body)
                .lineLimit(3...7)
        } header: {
            sectionHeader("Note")
        } footer: {
            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else {
                Text("Saves directly to Web Clips in Curio.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .textCase(nil)
    }
    #endif

    // MARK: - macOS Native Sheet

    #if canImport(AppKit)
    private static let macHeaderHeight: CGFloat = 52
    private static let macControlDiameter: CGFloat = 36

    private var macShareSheetBody: some View {
        VStack(spacing: 0) {
            macHeaderBar
            Divider().opacity(0.45)

            if model.captureMode == .webClip && model.isOfflineMode {
                offlineUnavailableView
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if model.availableModes.count > 1 {
                            Picker("Save As", selection: $model.captureMode) {
                                ForEach(model.availableModes) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        if model.hasPreviewHeaderContext {
                            macGroupedCard {
                                previewHeaderRow
                                    .padding(12)
                            }
                        }

                        switch model.captureMode {
                        case .note:
                            macNoteDestinationCard
                            macGroupedCard {
                                TextField("Write a note…", text: $model.noteBodyText, axis: .vertical)
                                    .textFieldStyle(.plain)
                                    .font(CurioTypography.fieldValue)
                                    .lineLimit(6...13)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                            }

                        case .webClip:
                            macGroupedCard {
                                VStack(alignment: .leading, spacing: 0) {
                                    TextField("Page title", text: $model.title, axis: .vertical)
                                        .textFieldStyle(.plain)
                                        .font(CurioTypography.fieldValueMedium)
                                        .lineLimit(1...3)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)

                                    if !model.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        Divider().padding(.leading, 12)

                                        HStack(alignment: .top, spacing: 9) {
                                            Capsule(style: .continuous)
                                                .fill(Color.accentColor.opacity(0.75))
                                                .frame(width: 2.5)
                                                .padding(.vertical, 2)

                                            TextField("Excerpt", text: $model.excerpt, axis: .vertical)
                                                .textFieldStyle(.plain)
                                                .font(CurioTypography.secondaryMeta)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2...4)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                    }

                                    Divider().padding(.leading, 12)

                                    TextField("Add a note…", text: $model.note, axis: .vertical)
                                        .textFieldStyle(.plain)
                                        .font(CurioTypography.rowTitle)
                                        .lineLimit(3...6)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                }
                            }

                        case .spreadsheetImport:
                            VStack(alignment: .leading, spacing: 6) {
                                sectionHeader("New Collection Name")
                                    .padding(.horizontal, 4)
                                macGroupedCard {
                                    TextField("Collection name", text: $model.spreadsheetCollectionName)
                                        .textFieldStyle(.plain)
                                        .font(CurioTypography.fieldValueMedium)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                }
                            }
                        }

                        if let errorMessage = model.errorMessage {
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .padding(.horizontal, 4)
                        } else {
                            Text(footerMessageForCurrentMode)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 18)
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var macNoteDestinationCard: some View {
        macGroupedCard {
            VStack(alignment: .leading, spacing: 0) {
                if !model.existingNotes.isEmpty {
                    HStack {
                        Text("Save To")
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("Save To", selection: $model.noteSaveAction) {
                            ForEach(ShareNoteSaveAction.allCases) { action in
                                Text(action.rawValue).tag(action)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .accessibilityLabel("Save To")
                        .frame(width: 210)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)

                    Divider().padding(.leading, 12)
                }

                if model.noteSaveAction == .existingNote, !model.existingNotes.isEmpty {
                    if model.existingNotes.count > 6 {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .font(CurioTypography.captionMetaMedium)
                                .foregroundStyle(.secondary)
                            TextField("Filter notes…", text: $model.existingNoteSearchQuery)
                                .textFieldStyle(.plain)
                                .font(CurioTypography.secondaryMeta)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)

                        Divider().padding(.leading, 12)
                    }

                    let notes = model.filteredExistingNotes
                    if notes.isEmpty {
                        Text("No matching notes")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(notes) { item in
                                    let isSelected = model.selectedExistingNote?.id == item.id
                                    Button {
                                        model.selectedExistingNoteID = item.id
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                                .font(CurioTypography.rowTitleSelected)
                                                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.45))
                                                .accessibilityHidden(true)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(item.title)
                                                    .font(isSelected ? CurioTypography.rowTitleSemibold : CurioTypography.rowTitle)
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Text(item.previewSnippet.isEmpty ? item.containerName : "\(item.containerName) — \(item.previewSnippet)")
                                                    .font(CurioTypography.captionMeta)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer(minLength: 0)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6.5)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                                }
                            }
                        }
                        .frame(maxHeight: 132)
                    }
                } else {
                    HStack {
                        Text("Notebook")
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if model.noteContainers.count > 1 {
                            Picker("Notebook", selection: $model.selectedNoteContainerID) {
                                ForEach(model.noteContainers) { container in
                                    Text(
                                        container.isAtFreeTierCap
                                            ? "\(container.name) (100/100 Free Limit)"
                                            : container.name
                                    )
                                    .tag(container.id)
                                }
                            }
                            .labelsHidden()
                            .accessibilityLabel("Notebook")
                            .frame(maxWidth: 230)
                        } else {
                            Text(
                                model.selectedNoteContainer.isAtFreeTierCap
                                    ? "\(model.selectedNoteContainer.name) (100/100)"
                                    : model.selectedNoteContainer.name
                            )
                            .font(CurioTypography.rowTitleSelected)
                            .foregroundStyle(model.selectedNoteContainer.isAtFreeTierCap ? .orange : .primary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                }
            }
        }
    }

    private var macHeaderBar: some View {
        ZStack {
            HStack {
                macCircleButton(
                    systemImage: "xmark",
                    prominent: false,
                    isEnabled: true,
                    accessibilityLabel: "Cancel",
                    action: onCancel
                )
                .keyboardShortcut(.cancelAction)

                Spacer()

                macCircleButton(
                    systemImage: "checkmark",
                    prominent: true,
                    isEnabled: model.canSave,
                    isBusy: model.isSaving,
                    accessibilityLabel: "Save"
                ) {
                    model.save(onComplete: onSaved)
                }
                .keyboardShortcut(.defaultAction)
            }

            HStack(spacing: 6) {
                Text(model.navigationHeaderTitle)
                    .font(CurioTypography.cardTitle)
                if model.isLoadingMetadata {
                    ProgressView()
                        .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 18)
        .frame(height: Self.macHeaderHeight)
    }

    @ViewBuilder
    private func macCircleButton(
        systemImage: String,
        prominent: Bool,
        isEnabled: Bool,
        isBusy: Bool = false,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        let diameter = Self.macControlDiameter
        Button(action: action) {
            ZStack {
                if prominent {
                    Circle()
                        .fill(isEnabled ? Color.accentColor : Color.secondary.opacity(0.28))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(isEnabled ? 0.22 : 0.08), lineWidth: 0.75)
                        )
                }

                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .tint(prominent ? .white : .primary)
                } else {
                    Image(systemName: systemImage)
                        .font(CurioTypography.sheetTitle)
                        .imageScale(.medium)
                        .foregroundStyle(
                            prominent
                                ? Color.white
                                : Color.primary.opacity(isEnabled ? 0.88 : 0.38)
                        )
                }
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
        }
        .buttonStyle(ShareCirclePressStyle(reduceMotion: reduceMotion))
        .disabled(!isEnabled)
        .modifier(MacShareCircleSurfaceModifier(prominent: prominent, reduceTransparency: reduceTransparency, colorScheme: colorScheme))
        .frame(width: diameter, height: diameter)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private func macGroupedCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let fill = colorScheme == .dark
            ? Color.white.opacity(0.055)
            : Color(nsColor: .controlBackgroundColor)
        let border = colorScheme == .dark
            ? Color.white.opacity(0.10)
            : Color.black.opacity(0.07)

        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(border, lineWidth: 0.75))
    }
    #endif

    // MARK: - Shared Subviews

    private var noteFooterDescription: String {
        if model.noteSaveAction == .existingNote, let target = model.selectedExistingNote {
            return "Appends to “\(target.title)” in \(target.containerName)."
        }
        if model.selectedNoteContainer.isAtFreeTierCap {
            return "“\(model.selectedNoteContainer.name)” is at the 100-item Free limit — queued item will pause in Curio until Pro is unlocked or space is freed."
        }
        return "Saves to “\(model.selectedNoteContainer.name)”. The first line becomes the title."
    }

    private var footerMessageForCurrentMode: String {
        switch model.captureMode {
        case .note:
            return noteFooterDescription
        case .webClip:
            if model.webClipsAtFreeTierCap {
                return "Web Clips is at the 100-item Free limit — queued clip will pause in Curio until Pro is unlocked or space is freed."
            }
            return "Saves directly to Web Clips in Curio."
        case .spreadsheetImport:
            return "Imports all rows into a new Curio collection (first 3 fields shown in list)."
        }
    }

    private var previewHeaderRow: some View {
        HStack(spacing: 12) {
            thumbnailBadge

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: headerBadgeSymbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    Text(headerBadgeTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if model.isLoadingMetadata {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }

                Text(headerSubtitleText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private var headerBadgeSymbol: String {
        switch model.captureMode {
        case .webClip:
            return "globe"
        case .spreadsheetImport:
            return "tablecells.fill"
        case .note:
            if !model.sharedImageDatas.isEmpty {
                return "photo.fill"
            }
            if !model.sharedFileSummary.isEmpty {
                return model.sharedFileIconName
            }
            if !model.displayURLSubtitle.isEmpty {
                return "link"
            }
            return "note.text"
        }
    }

    private var headerBadgeTitle: String {
        switch model.captureMode {
        case .webClip:
            return model.displayDomain
        case .spreadsheetImport:
            return "Spreadsheet Import"
        case .note:
            if !model.displayURLSubtitle.isEmpty {
                let cleanTitle = model.title.trimmingCharacters(in: .whitespacesAndNewlines)
                return cleanTitle.isEmpty ? model.displayDomain : cleanTitle
            }
            if !model.sharedImageDatas.isEmpty {
                let count = model.sharedImageDatas.count
                return count == 1 ? "1 Photo Attached" : "\(count) Photos Attached"
            }
            if !model.sharedFileSummary.isEmpty {
                return "Attachment"
            }
            return "Note"
        }
    }

    private var headerSubtitleText: String {
        switch model.captureMode {
        case .webClip:
            return model.displayURLSubtitle.isEmpty ? "Shared web snippet" : model.displayURLSubtitle
        case .spreadsheetImport:
            return model.spreadsheetRowSummary.isEmpty ? model.sharedFileSummary : model.spreadsheetRowSummary
        case .note:
            if !model.displayURLSubtitle.isEmpty {
                return model.displayURLSubtitle
            }
            if !model.sharedFileSummary.isEmpty {
                return model.sharedFileSummary
            }
            if !model.sharedImageDatas.isEmpty {
                return "Included with your note"
            }
            return ""
        }
    }

    @ViewBuilder
    private var thumbnailBadge: some View {
        let thumbShape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        if let imgData = model.previewImageData,
           let previewImg = makePlatformImage(from: imgData) {
            previewImg
                .resizable()
                .scaledToFill()
                .frame(width: 48, height: 48)
                .clipShape(thumbShape)
                .overlay(
                    thumbShape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
                .accessibilityHidden(true)
        } else {
            ZStack {
                thumbShape
                    .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.11))
                Image(systemName: model.captureMode == .webClip ? "safari" : headerBadgeSymbol)
                    .font(CurioTypography.featureIcon)
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
        }
    }

    private var offlineUnavailableView: some View {
        VStack(spacing: 14) {
            ContentUnavailableView(
                "Offline Mode Is On",
                systemImage: "wifi.slash",
                description: Text("Web Clips are paused while Offline Mode is enabled. You can save this link offline directly to a Note instead.")
            )
            Button("Save to Note Offline") {
                model.captureMode = .note
            }
            .buttonStyle(.borderedProminent)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    private func makePlatformImage(from data: Data) -> Image? {
        #if canImport(AppKit)
        guard let nsImage = NSImage(data: data) else { return nil }
        return Image(nsImage: nsImage)
        #elseif canImport(UIKit)
        guard let uiImage = UIImage(data: data) else { return nil }
        return Image(uiImage: uiImage)
        #else
        return nil
        #endif
    }
}

#if canImport(UIKit)
private struct iOSExistingNotePickerView: View {
    @Bindable var model: WebClipShareViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(model.filteredExistingNotes) { item in
                let isSelected = model.selectedExistingNote?.id == item.id
                Button {
                    model.selectedExistingNoteID = item.id
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.body.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(item.previewSnippet.isEmpty ? item.containerName : "\(item.containerName) — \(item.previewSnippet)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .searchable(text: $model.existingNoteSearchQuery, prompt: "Search notes…")
        .navigationTitle("Choose Note")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif

#if canImport(AppKit)
private struct ShareCirclePressStyle: ButtonStyle {
    var reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.955 : 1.0)
            .animation(
                reduceMotion ? .linear(duration: 0.08) : .spring(duration: 0.13, bounce: 0.0),
                value: configuration.isPressed
            )
    }
}

private struct MacShareCircleSurfaceModifier: ViewModifier {
    var prominent: Bool
    var reduceTransparency: Bool
    var colorScheme: ColorScheme

    func body(content: Content) -> some View {
        if prominent {
            content
        } else if reduceTransparency {
            content
                .background(
                    Circle()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.09) : Color.white.opacity(0.88))
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08),
                            lineWidth: 0.75
                        )
                )
        } else if #available(macOS 26.0, *) {
            content.glassEffect(.regular.interactive(true), in: Circle())
        } else {
            content
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle()
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.08),
                            lineWidth: 0.75
                        )
                )
        }
    }
}
#endif
// MARK: - Share Extension Semantic Typography Mirror

private enum CurioTypography {
    static var sheetTitle: Font { .title3.weight(.semibold) }
    static var cardTitle: Font { .headline }
    static var fieldValue: Font { .body }
    static var fieldValueMedium: Font { .body.weight(.medium) }
    static var rowTitle: Font { .body }
    static var rowTitleSelected: Font { .body.weight(.medium) }
    static var rowTitleSemibold: Font { .body.weight(.semibold) }
    static var secondaryMeta: Font { .callout }
    static var captionMeta: Font {
        #if canImport(AppKit)
        .subheadline
        #else
        .caption
        #endif
    }
    static var captionMetaMedium: Font {
        #if canImport(AppKit)
        .subheadline.weight(.medium)
        #else
        .caption.weight(.medium)
        #endif
    }
    static var featureIcon: Font {
        #if canImport(AppKit)
        .title2.weight(.medium)
        #else
        .title3.weight(.medium)
        #endif
    }
}


