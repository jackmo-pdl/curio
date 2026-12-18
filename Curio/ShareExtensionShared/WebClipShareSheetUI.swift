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

// MARK: - 1. Unified Share Capture Mode & ViewModel (Files, Images, Spreadsheets & Web Clips)

enum ShareCaptureMode: String, CaseIterable, Identifiable {
    case collectionDocument = "Collection"
    case webClip = "Web Clip"
    case spreadsheetImport = "Spreadsheet"

    var id: String { rawValue }
}

@MainActor
@Observable
final class WebClipShareViewModel {
    var isOfflineMode: Bool
    var isLoadingMetadata: Bool = false
    var isSaving: Bool = false
    var errorMessage: String?

    var captureMode: ShareCaptureMode = .collectionDocument
    var availableModes: [ShareCaptureMode] = [.collectionDocument]

    var title: String = ""
    var urlString: String = ""
    var siteName: String = ""
    var excerpt: String = ""
    var note: String = ""
    var previewImageData: Data?
    var sharedImageDatas: [Data] = []
    var sharedFileSummary: String = ""
    var sharedFileIconName: String = "doc.fill"

    // Spreadsheet (.csv / .tsv) import state
    var sharedCSVData: Data?
    var spreadsheetCollectionName: String = ""
    var spreadsheetRowSummary: String = ""

    // Target collection catalog state for `.collectionDocument`
    var targetCollections: [ShareTargetCollectionDescriptor] = []
    var selectedCollectionID: UUID?
    var createsNewCollection: Bool = false
    var newCollectionName: String = ""

    private let spoolQueue: WebClipSpoolQueue
    private var loadTask: Task<Void, Never>?

    init(spoolQueue: WebClipSpoolQueue = .shared) {
        self.spoolQueue = spoolQueue
        self.isOfflineMode = spoolQueue.isOfflineModeEnabledInSharedContainer()
        let loaded = spoolQueue.loadShareTargetCatalog()?.collections ?? []
        self.targetCollections = loaded
        self.selectedCollectionID = loaded.first?.id
        self.createsNewCollection = loaded.isEmpty
    }

    var selectedTargetCollection: ShareTargetCollectionDescriptor? {
        guard !createsNewCollection, let selectedCollectionID else { return nil }
        return targetCollections.first(where: { $0.id == selectedCollectionID })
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

    var navigationHeaderTitle: String {
        switch captureMode {
        case .collectionDocument: return "Save to Curio"
        case .webClip: return "Web Clip"
        case .spreadsheetImport: return "Import Spreadsheet"
        }
    }

    var canSave: Bool {
        guard !isSaving else { return false }
        switch captureMode {
        case .webClip:
            guard !isOfflineMode else { return false }
            let hasURL = !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasExcerpt = !excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasNote = !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return hasURL || hasTitle || hasExcerpt || hasNote

        case .collectionDocument:
            let hasAnyInput = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !sharedImageDatas.isEmpty
                || previewImageData != nil
                || !sharedFileSummary.isEmpty
            if createsNewCollection {
                return hasAnyInput && !effectiveNewCollectionName.isEmpty
            }
            return hasAnyInput && selectedTargetCollection != nil

        case .spreadsheetImport:
            return sharedCSVData != nil && !spreadsheetCollectionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private var effectiveNewCollectionName: String {
        let trimmed = newCollectionName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return !sharedImageDatas.isEmpty ? "Shared Photos" : "Shared Items"
    }

    func loadFromExtensionItems(_ inputItems: [NSExtensionItem]) {
        isOfflineMode = spoolQueue.isOfflineModeEnabledInSharedContainer()
        let loaded = spoolQueue.loadShareTargetCatalog()?.collections ?? []
        targetCollections = loaded
        if selectedCollectionID == nil || !loaded.contains(where: { $0.id == selectedCollectionID }) {
            selectedCollectionID = loaded.first?.id
        }
        createsNewCollection = loaded.isEmpty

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

            // Decide capture mode cleanly: files, images, and offline shares NEVER misroute to Web Clips.
            let hasWebURL = !self.urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if self.sharedCSVData != nil {
                self.availableModes = [.spreadsheetImport, .collectionDocument]
                self.captureMode = .spreadsheetImport
            } else if extracted.hasStandaloneFileOrImage || !hasWebURL {
                if hasWebURL && !self.isOfflineMode {
                    self.availableModes = [.collectionDocument, .webClip]
                } else {
                    self.availableModes = [.collectionDocument]
                }
                self.captureMode = .collectionDocument
                if self.newCollectionName.isEmpty {
                    self.newCollectionName = !self.sharedImageDatas.isEmpty ? "Shared Photos" : "Shared Items"
                }
            } else {
                // Genuine web link / Safari webpage share
                if self.isOfflineMode {
                    self.availableModes = [.collectionDocument, .webClip]
                    self.captureMode = .collectionDocument
                } else {
                    self.availableModes = [.webClip, .collectionDocument]
                    self.captureMode = .webClip
                }
                if self.newCollectionName.isEmpty {
                    self.newCollectionName = "Saved Links"
                }
            }

            // Remote OpenGraph / preview enrichment runs strictly for genuine web URLs when Offline Mode is OFF
            if hasWebURL && !extracted.hasStandaloneFileOrImage && !self.spoolQueue.isOfflineModeEnabledInSharedContainer() {
                let sharedDefaults = UserDefaults(suiteName: WebClipSpoolQueue.appGroupIdentifier) ?? .standard
                let onlinePolicy = CurioPrivacyPolicy(defaults: sharedDefaults)
                onlinePolicy.isOfflineModeEnabled = false
                let spool = self.spoolQueue

                let enrichmentResult = await Self.runBoundedMetadataEnrichment(
                    currentTitle: self.title,
                    currentSiteName: self.siteName,
                    currentPreviewData: self.previewImageData,
                    urlString: self.urlString,
                    extractedPreviewURL: extracted.previewImageURL,
                    policy: onlinePolicy,
                    spoolQueue: spool
                )
                spool.recordShareExtensionAuditEntries(onlinePolicy.recentOutboundRequests)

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

            if self.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let domain = WebClipDraftPayload.cleanDomain(from: self.urlString)
                if !domain.isEmpty {
                    self.title = domain
                } else if !self.excerpt.isEmpty {
                    let firstLine = self.excerpt
                        .components(separatedBy: .newlines)
                        .first?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    self.title = String((firstLine.isEmpty ? self.excerpt : firstLine).prefix(80))
                } else if !self.sharedImageDatas.isEmpty {
                    self.title = self.sharedImageDatas.count == 1 ? "Shared Image" : "Shared Images (\(self.sharedImageDatas.count))"
                } else if !self.sharedFileSummary.isEmpty {
                    self.title = "Shared File"
                }
            }

            self.isLoadingMetadata = false
        }
    }

    func save(onComplete: @escaping () -> Void) {
        guard canSave else { return }
        switch captureMode {
        case .webClip:
            saveWebClip(onComplete: onComplete)
        case .collectionDocument:
            saveCollectionDocument(onComplete: onComplete)
        case .spreadsheetImport:
            saveSpreadsheetImport(onComplete: onComplete)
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

    private func saveCollectionDocument(onComplete: @escaping () -> Void) {
        isSaving = true
        errorMessage = nil
        loadTask?.cancel()

        let allImages: [Data] = {
            if !sharedImageDatas.isEmpty { return sharedImageDatas }
            if let previewImageData { return [previewImageData] }
            return []
        }()

        let combinedText: String = {
            var parts: [String] = []
            let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanFile = sharedFileSummary.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanNote.isEmpty { parts.append(cleanNote) }
            if !cleanFile.isEmpty && !cleanNote.contains(cleanFile) { parts.append(cleanFile) }
            return parts.joined(separator: "\n\n")
        }()

        let inputs = ShareIncomingInputBundle(
            title: title,
            urlString: urlString,
            siteName: siteName,
            selectedText: excerpt,
            text: combinedText,
            imageDatas: allImages
        )

        let destination: ShareDocumentTargetDestination
        if let targetCol = selectedTargetCollection {
            let proposedMap = ShareFieldAutoMapper.proposeMappings(inputs: inputs, for: targetCol)
            destination = .existingCollection(collectionID: targetCol.id, slotToFieldID: proposedMap)
        } else {
            let blueprints = ShareFieldAutoMapper.proposeNewCollectionFields(for: inputs)
            let icon = !allImages.isEmpty ? "photo.on.rectangle.angled" : "folder.fill"
            destination = .newCollection(
                name: effectiveNewCollectionName,
                iconName: icon,
                accentHex: "#007AFF",
                fields: blueprints
            )
        }

        let payload = ShareDocumentDraftPayload(destination: destination, inputs: inputs)
        do {
            try spoolQueue.enqueueDocumentDraft(payload)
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

    // MARK: - Attachment Extraction (Files, Images, CSVs, Safari JS Preprocessing & URLs)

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
        "txt", "md", "markdown", "json", "yaml", "yml", "xml", "log"
    ]

    nonisolated private static let maxSharedImageAttachments = 8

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
                        guard let ut = UTType(rawID) else { return false }
                        if ut == .url || ut == .plainText || ut == .utf8PlainText || ut == .utf16PlainText || ut == .rtf || ut == .html {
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

                // 3. Shared File (`file://`, CSV/TSV, PDF, or arbitrary document/file data)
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
                            result.csvSummary = "\(rowCount) \(rowCount == 1 ? "row" : "rows") · \(header.count) \(header.count == 1 ? "column" : "columns")"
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
                    } else {
                        result.fileIconName = "doc.fill"
                        result.fileSummary = filePayload.summaryLine
                        if Self.textFileExtensions.contains(lowerExt),
                           let raw = filePayload.data,
                           raw.count <= 65_536,
                           let textStr = String(data: raw, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                           !textStr.isEmpty {
                            if result.plainText.isEmpty {
                                result.plainText = String(textStr.prefix(4_000))
                            }
                        }
                    }
                    continue
                }

                // 4. Genuine Web URL (`http://` or `https://` only — never `file://`)
                if result.urlString.isEmpty,
                   isPureWebURLOrTextOnly,
                   provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let sharedURL = await loadURL(from: provider),
                   !sharedURL.isFileURL,
                   let scheme = sharedURL.scheme?.lowercased(),
                   (scheme == "https" || scheme == "http") {
                    result.urlString = sharedURL.absoluteString
                }

                // 5. Plain text snippet or URL pasted as text
                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                   let rawText = await loadPlainText(from: provider) {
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
                        if result.plainText.isEmpty {
                            result.plainText = trimmed
                        } else if !result.plainText.contains(trimmed) {
                            result.plainText += "\n\n" + trimmed
                        }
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
            return byteCount > 0 ? "\(fileName) · \(formattedSizeSummary)" : fileName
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

    private static func loadPlainText(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                if let str = item as? String {
                    continuation.resume(returning: str)
                } else if let data = item as? Data, let str = String(data: data, encoding: .utf8) {
                    continuation.resume(returning: str)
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
                    if let nsImage = item as? NSImage,
                       let tiff = nsImage.tiffRepresentation,
                       tiff.count <= maxLoadedShareFileBytes,
                       let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(tiff) {
                        continuation.resume(returning: (sanitized, ""))
                        return
                    }
                    #endif
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

// MARK: - 2. Adaptive Share Sheet View (Collection Document, Spreadsheet Import & Web Clip)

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

                        Section {
                            previewHeaderRow
                        }

                        switch model.captureMode {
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

                        case .collectionDocument:
                            iosCollectionDestinationSection

                            Section {
                                TextField("Title", text: $model.title, axis: .vertical)
                                    .font(.body)
                                    .lineLimit(1...4)
                            } header: {
                                sectionHeader("Title")
                            }
                            .textCase(nil)

                            if !model.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                excerptSection
                            }

                            noteSection(footerText: collectionFooterDescription)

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

                            noteSection(footerText: "Saves directly to Web Clips in Curio.")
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
    private var iosCollectionDestinationSection: some View {
        Section {
            if !model.targetCollections.isEmpty {
                Picker(
                    "Collection",
                    selection: Binding<String>(
                        get: {
                            if model.createsNewCollection { return "__new__" }
                            return model.selectedCollectionID?.uuidString ?? "__new__"
                        },
                        set: { raw in
                            if raw == "__new__" {
                                model.createsNewCollection = true
                            } else if let id = UUID(uuidString: raw) {
                                model.createsNewCollection = false
                                model.selectedCollectionID = id
                            }
                        }
                    )
                ) {
                    ForEach(model.targetCollections) { col in
                        Label(col.name, systemImage: col.iconName)
                            .tag(col.id.uuidString)
                    }
                    Divider()
                    Label("New Collection…", systemImage: "folder.badge.plus")
                        .tag("__new__")
                }
            }

            if model.createsNewCollection {
                TextField("New collection name", text: $model.newCollectionName)
            }
        } header: {
            sectionHeader("Destination")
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

                TextField("Content", text: $model.excerpt, axis: .vertical)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2...6)
            }
        } header: {
            HStack {
                sectionHeader(model.captureMode == .webClip ? "Excerpt" : "Content")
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

    private func noteSection(footerText: String) -> some View {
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
                Text(footerText)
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
    private static let macIconFontSize: CGFloat = 15

    private var macShareSheetBody: some View {
        VStack(spacing: 0) {
            macHeaderBar
            Divider().opacity(0.45)

            if model.captureMode == .webClip && model.isOfflineMode {
                offlineUnavailableView
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if model.availableModes.count > 1 {
                            Picker("Save As", selection: $model.captureMode) {
                                ForEach(model.availableModes) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        macGroupedCard {
                            previewHeaderRow
                                .padding(12)
                        }

                        if model.captureMode == .spreadsheetImport {
                            VStack(alignment: .leading, spacing: 6) {
                                sectionHeader("New Collection Name")
                                    .padding(.horizontal, 4)
                                macGroupedCard {
                                    TextField("Collection name", text: $model.spreadsheetCollectionName)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 13.5, weight: .medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                }
                            }
                        } else {
                            if model.captureMode == .collectionDocument {
                                macCollectionDestinationCard
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                sectionHeader("Details")
                                    .padding(.horizontal, 4)

                                macGroupedCard {
                                    VStack(alignment: .leading, spacing: 0) {
                                        TextField(
                                            model.captureMode == .webClip ? "Page title" : "Title",
                                            text: $model.title,
                                            axis: .vertical
                                        )
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 13.5, weight: .medium))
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

                                                TextField("Content", text: $model.excerpt, axis: .vertical)
                                                    .textFieldStyle(.plain)
                                                    .font(.system(size: 12.5))
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(2...4)
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 10)
                                        }

                                        Divider().padding(.leading, 12)

                                        TextField("Add a note…", text: $model.note, axis: .vertical)
                                            .textFieldStyle(.plain)
                                            .font(.system(size: 13))
                                            .lineLimit(3...6)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 10)
                                    }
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
                .mask(
                    VStack(spacing: 0) {
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black.opacity(0.45), location: 0.45),
                                .init(color: .black, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 14)
                        Color.black
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black.opacity(0.45), location: 0.55),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 16)
                    }
                )
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var macCollectionDestinationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("Destination")
                .padding(.horizontal, 4)

            macGroupedCard {
                VStack(alignment: .leading, spacing: 0) {
                    if !model.targetCollections.isEmpty {
                        HStack {
                            Text("Collection")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Picker(
                                "",
                                selection: Binding<String>(
                                    get: {
                                        if model.createsNewCollection { return "__new__" }
                                        return model.selectedCollectionID?.uuidString ?? "__new__"
                                    },
                                    set: { raw in
                                        if raw == "__new__" {
                                            model.createsNewCollection = true
                                        } else if let id = UUID(uuidString: raw) {
                                            model.createsNewCollection = false
                                            model.selectedCollectionID = id
                                        }
                                    }
                                )
                            ) {
                                ForEach(model.targetCollections) { col in
                                    Text(col.name).tag(col.id.uuidString)
                                }
                                Divider()
                                Text("New Collection…").tag("__new__")
                            }
                            .labelsHidden()
                            .frame(maxWidth: 220)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }

                    if model.createsNewCollection {
                        if !model.targetCollections.isEmpty {
                            Divider().padding(.leading, 12)
                        }
                        TextField("New collection name", text: $model.newCollectionName)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                    }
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
                    .font(.system(size: 14, weight: .semibold))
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
                        .font(.system(size: Self.macIconFontSize, weight: .semibold))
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

    private var collectionFooterDescription: String {
        if model.createsNewCollection {
            let name = model.newCollectionName.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? "Creates a new collection in Curio." : "Creates “\(name)” in Curio."
        }
        if let col = model.selectedTargetCollection {
            return "Saves as a new document in “\(col.name)”."
        }
        return "Saves as a new document in Curio."
    }

    private var footerMessageForCurrentMode: String {
        switch model.captureMode {
        case .webClip:
            return "Saves directly to Web Clips in Curio."
        case .collectionDocument:
            return collectionFooterDescription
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
        case .collectionDocument:
            if !model.sharedImageDatas.isEmpty {
                return "photo.fill"
            }
            if !model.sharedFileSummary.isEmpty {
                return model.sharedFileIconName
            }
            if !model.displayURLSubtitle.isEmpty {
                return "link"
            }
            return "doc.text.fill"
        }
    }

    private var headerBadgeTitle: String {
        switch model.captureMode {
        case .webClip:
            return model.displayDomain
        case .spreadsheetImport:
            return "Spreadsheet Import"
        case .collectionDocument:
            if !model.sharedImageDatas.isEmpty {
                let count = model.sharedImageDatas.count
                return count == 1 ? "Shared Image" : "\(count) Shared Images"
            }
            if !model.sharedFileSummary.isEmpty {
                return "Shared File"
            }
            if !model.displayURLSubtitle.isEmpty {
                return model.displayDomain
            }
            return "Text Note"
        }
    }

    private var headerSubtitleText: String {
        switch model.captureMode {
        case .webClip:
            return model.displayURLSubtitle.isEmpty ? "Shared web snippet" : model.displayURLSubtitle
        case .spreadsheetImport:
            return model.spreadsheetRowSummary.isEmpty ? model.sharedFileSummary : model.spreadsheetRowSummary
        case .collectionDocument:
            if !model.sharedFileSummary.isEmpty {
                return model.sharedFileSummary
            }
            if !model.sharedImageDatas.isEmpty {
                return "Metadata & GPS stripped automatically before saving"
            }
            if !model.displayURLSubtitle.isEmpty {
                return model.displayURLSubtitle
            }
            return "Local encrypted capture"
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
                .frame(width: 56, height: 56)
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
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 56, height: 56)
            .accessibilityHidden(true)
        }
    }

    private var offlineUnavailableView: some View {
        VStack(spacing: 14) {
            ContentUnavailableView(
                "Offline Mode Is On",
                systemImage: "wifi.slash",
                description: Text("Web Clips are paused while Offline Mode is enabled, or save this item offline directly to a Collection.")
            )
            Button("Save to Collection Offline") {
                model.captureMode = .collectionDocument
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
