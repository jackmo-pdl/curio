import CoreFoundation
import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Security
import UniformTypeIdentifiers

// MARK: - 1. Deterministic System Collection Schema for Web Clips

public enum WebClipCollectionSpec {
    public static let collectionID = UUID(uuidString: "C010B000-0000-4000-8000-000000000C11")!
    public static let titleFieldID = UUID(uuidString: "C010B000-0000-4000-8000-000000000C12")!
    public static let previewImageFieldID = UUID(uuidString: "C010B000-0000-4000-8000-000000000C13")!
    public static let siteFieldID = UUID(uuidString: "C010B000-0000-4000-8000-000000000C14")!
    public static let urlFieldID = UUID(uuidString: "C010B000-0000-4000-8000-000000000C15")!
    public static let selectedTextFieldID = UUID(uuidString: "C010B000-0000-4000-8000-000000000C16")!
    public static let noteFieldID = UUID(uuidString: "C010B000-0000-4000-8000-000000000C17")!
    public static let clippedAtFieldID = UUID(uuidString: "C010B000-0000-4000-8000-000000000C18")!

    public static let offlineModeReminderMessage = "Offline Mode is on. Turn off Offline Mode in Privacy & Security to open Web Clips."

    public static func makeCollectionSchema(now: Date = Date()) -> CollectionSchema {
        CollectionSchema(
            id: collectionID,
            parentID: nil,
            containerKind: .webClips,
            name: "Web Clips",
            subtitle: "Saved pages, selected quotes, and notes",
            iconName: "globe",
            showsIcon: true,
            accentHex: CurioSemanticAccentHex.webClips,
            isLocked: false,
            localOnly: false,
            defaultLayout: .grid,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            showItemCountInSummary: false,
            groupingMode: .dividers,
            sortOrder: -10,
            createdAt: now,
            updatedAt: now,
            shortcutsPolicy: .disabled,
            itemSingularName: "clip",
            itemPluralName: "clips"
        )
    }

    public static func makeDefaultFields() -> [FieldDefinition] {
        [
            FieldDefinition(
                id: titleFieldID,
                collectionID: collectionID,
                name: "Title",
                kind: .text,
                sortOrder: 0,
                isPrimaryTitle: true,
                showInTable: true,
                showInCard: true
            ),
            FieldDefinition(
                id: previewImageFieldID,
                collectionID: collectionID,
                name: "Preview",
                kind: .image,
                sortOrder: 1,
                isCoverImage: true,
                showInTable: false,
                showInCard: true
            ),
            FieldDefinition(
                id: siteFieldID,
                collectionID: collectionID,
                name: "Site",
                kind: .text,
                sortOrder: 2,
                isSubtitle: true,
                showInTable: true,
                showInCard: true
            ),
            FieldDefinition(
                id: urlFieldID,
                collectionID: collectionID,
                name: "URL",
                kind: .url,
                sortOrder: 3,
                showInTable: true,
                showInCard: false,
                configuration: FieldConfiguration(addDividerAfter: true)
            ),
            FieldDefinition(
                id: selectedTextFieldID,
                collectionID: collectionID,
                name: "Selected Text",
                kind: .multilineText,
                sortOrder: 4,
                showInTable: false,
                showInCard: true,
                configuration: FieldConfiguration(hideIfEmptyInList: true)
            ),
            FieldDefinition(
                id: noteFieldID,
                collectionID: collectionID,
                name: "Note",
                kind: .multilineText,
                sortOrder: 5,
                showInTable: true,
                showInCard: true,
                configuration: FieldConfiguration(addDividerAfter: true)
            ),
            FieldDefinition(
                id: clippedAtFieldID,
                collectionID: collectionID,
                name: "Clipped",
                kind: .date,
                sortOrder: 6,
                showInTable: true,
                showInCard: false
            )
        ]
    }
}

// MARK: - 2. Clip Draft & Metadata Models

public struct WebClipDraftPayload: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var urlString: String
    public var siteName: String
    public var selectedText: String
    public var note: String
    public var previewImageData: Data?
    public var clippedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String = "",
        siteName: String = "",
        selectedText: String = "",
        note: String = "",
        previewImageData: Data? = nil,
        clippedAt: Date = Date()
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.urlString = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedSite = siteName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.siteName = cleanedSite.isEmpty ? Self.cleanDomain(from: urlString) : cleanedSite
        self.selectedText = selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        self.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        self.previewImageData = previewImageData
        self.clippedAt = clippedAt
    }

    public static func cleanDomain(from urlString: String) -> String {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              var host = url.host?.lowercased(),
              !host.isEmpty else {
            return ""
        }
        if host.hasPrefix("www.") {
            host.removeFirst(4)
        }
        return host
    }
}

public struct WebClipResolvedMetadata: Sendable, Equatable {
    public var title: String
    public var siteName: String
    public var descriptionText: String
    public var canonicalURLString: String
    public var previewImageURL: URL?
    public var previewImageData: Data?

    public init(
        title: String = "",
        siteName: String = "",
        descriptionText: String = "",
        canonicalURLString: String = "",
        previewImageURL: URL? = nil,
        previewImageData: Data? = nil
    ) {
        self.title = title
        self.siteName = siteName
        self.descriptionText = descriptionText
        self.canonicalURLString = canonicalURLString
        self.previewImageURL = previewImageURL
        self.previewImageData = previewImageData
    }
}

// MARK: - 3. SSRF-Guarded & Offline-Aware HTML Metadata Parser

public enum WebClipMetadataParser {
    private static let maxHTMLScanBytes = 384 * 1024
    private static let maxImageDownloadBytes = 6 * 1024 * 1024
    private static let maxThumbnailPixelDimension = 1200

    /// Parses `<title>`, OpenGraph (`og:*`), and Twitter Card (`twitter:*`) tags from raw HTML text without executing scripts.
    public static func parseHTML(_ html: String, baseURL: URL? = nil) -> WebClipResolvedMetadata {
        let headSlice: String = {
            if let headEnd = html.range(of: "</head>", options: .caseInsensitive) {
                return String(html[..<headEnd.upperBound])
            }
            return String(html.prefix(131_072))
        }()

        let metaTags = extractMetaAttributes(from: headSlice)

        func metaValue(_ keys: [String]) -> String? {
            for key in keys {
                let target = key.lowercased()
                for attrs in metaTags {
                    let prop = (attrs["property"] ?? attrs["name"] ?? "").lowercased()
                    if prop == target,
                       let content = attrs["content"]?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !content.isEmpty {
                        return decodeHTMLEntities(content)
                    }
                }
            }
            return nil
        }

        let rawTitleTag = extractTagText("title", in: headSlice).map(decodeHTMLEntities)
        let resolvedTitle = (metaValue(["og:title", "twitter:title"]) ?? rawTitleTag ?? "")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let fallbackDomain = baseURL.map { WebClipDraftPayload.cleanDomain(from: $0.absoluteString) } ?? ""
        let resolvedSite = (metaValue(["og:site_name", "application-name"]) ?? fallbackDomain)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let resolvedDescription = (metaValue(["og:description", "twitter:description", "description"]) ?? "")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let canonicalURLString: String = {
            if let ogURL = metaValue(["og:url"]),
               let resolved = URL(string: ogURL, relativeTo: baseURL)?.absoluteURL,
               resolved.scheme?.lowercased() == "https" {
                return resolved.absoluteString
            }
            return baseURL?.absoluteString ?? ""
        }()

        let previewImageURL: URL? = {
            let imageKeys = ["og:image:secure_url", "og:image", "og:image:url", "twitter:image", "twitter:image:src"]
            for key in imageKeys {
                for attrs in metaTags {
                    let prop = (attrs["property"] ?? attrs["name"] ?? "").lowercased()
                    guard prop == key,
                          let rawContent = attrs["content"]?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !rawContent.isEmpty else {
                        continue
                    }
                    let unescaped = decodeHTMLEntities(rawContent)
                    if let candidate = URL(string: unescaped, relativeTo: baseURL)?.absoluteURL,
                       (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(candidate, resolveDNS: false)) != nil {
                        return candidate
                    }
                }
            }
            return nil
        }()

        return WebClipResolvedMetadata(
            title: resolvedTitle,
            siteName: resolvedSite.isEmpty ? fallbackDomain : resolvedSite,
            descriptionText: resolvedDescription,
            canonicalURLString: canonicalURLString,
            previewImageURL: previewImageURL,
            previewImageData: nil
        )
    }

    /// Fetches OpenGraph metadata and an optional downsampled preview image strictly through `NetworkBoundaryGuard`.
    /// Immediately throws `CurioSecurityError.offlineModeActive` before any DNS or socket call if Offline Mode is enabled.
    public static func fetchMetadata(
        for pageURL: URL,
        includePreviewImage: Bool = true,
        policy: CurioPrivacyPolicy = .shared
    ) async throws -> WebClipResolvedMetadata {
        if policy.isOfflineModeEnabled {
            throw CurioSecurityError.offlineModeActive
        }

        var req = URLRequest(url: pageURL)
        req.httpMethod = "GET"
        req.timeoutInterval = 8
        req.setValue("text/html,application/xhtml+xml;q=0.9,*/*;q=0.5", forHTTPHeaderField: "Accept")
        req.setValue("CurioWebClipper/1.0", forHTTPHeaderField: "User-Agent")

        let (rawData, response) = try await NetworkBoundaryGuard.secureFetch(
            request: req,
            policy: policy,
            timeoutInterval: 8,
            maxBytes: maxHTMLScanBytes * 2,
            truncateAtMaxBytes: true
        )
        guard (200...299).contains(response.statusCode) else {
            let domain = WebClipDraftPayload.cleanDomain(from: pageURL.absoluteString)
            return WebClipResolvedMetadata(
                title: domain,
                siteName: domain,
                canonicalURLString: pageURL.absoluteString
            )
        }

        let html = decodeHTMLSlice(
            rawData,
            maxBytes: maxHTMLScanBytes,
            textEncodingName: response.textEncodingName
        )

        let effectiveBase = response.url ?? pageURL
        var metadata = parseHTML(html, baseURL: effectiveBase)
        if metadata.title.isEmpty {
            metadata.title = WebClipDraftPayload.cleanDomain(from: effectiveBase.absoluteString)
        }
        if metadata.canonicalURLString.isEmpty {
            metadata.canonicalURLString = effectiveBase.absoluteString
        }

        if includePreviewImage, let imageURL = metadata.previewImageURL {
            metadata.previewImageData = try? await fetchDownsampledPreviewImage(from: imageURL, policy: policy)
        }

        return metadata
    }

    /// Downloads and normalizes a remote preview image into a compact EXIF-free JPEG thumbnail (`<= 1200px`) safe for Share Extension memory bounds.
    public static func fetchDownsampledPreviewImage(
        from imageURL: URL,
        policy: CurioPrivacyPolicy = .shared
    ) async throws -> Data? {
        if policy.isOfflineModeEnabled {
            throw CurioSecurityError.offlineModeActive
        }
        var imgReq = URLRequest(url: imageURL)
        imgReq.httpMethod = "GET"
        imgReq.timeoutInterval = 7
        imgReq.setValue("image/*,*/*;q=0.5", forHTTPHeaderField: "Accept")

        let (data, response) = try await NetworkBoundaryGuard.secureFetch(
            request: imgReq,
            policy: policy,
            timeoutInterval: 7,
            maxBytes: maxImageDownloadBytes
        )
        guard (200...299).contains(response.statusCode),
              !data.isEmpty,
              data.count <= maxImageDownloadBytes else {
            return nil
        }
        return downsampleAndSanitizeImage(data)
    }

    public static func downsampleAndSanitizeImage(_ rawData: Data) -> Data? {
        guard !rawData.isEmpty, rawData.count <= MediaVault.maxImageBytes else {
            return nil
        }
        let sourceOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(rawData as CFData, sourceOpts as CFDictionary) else {
            return nil
        }
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 0, frameCount <= MediaVault.maxAnimationFrames else {
            return nil
        }

        // Enforce 12,000px / 100MP header pixel-dimension bomb guards BEFORE rasterizing any CGImage!
        var totalPixels: Int64 = 0
        for idx in 0..<frameCount {
            guard let props = CGImageSourceCopyPropertiesAtIndex(source, idx, sourceOpts as CFDictionary) as? [CFString: Any] else {
                return nil
            }
            let pw = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
            let ph = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
            guard pw > 0,
                  ph > 0,
                  pw <= MediaVault.maxDimensionPixels,
                  ph <= MediaVault.maxDimensionPixels,
                  Int64(pw) * Int64(ph) <= MediaVault.maxSingleFramePixels else {
                return nil
            }
            totalPixels += Int64(pw) * Int64(ph)
            guard totalPixels <= MediaVault.maxAggregateAnimationPixels else {
                return nil
            }
        }

        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxThumbnailPixelDimension
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) else {
            return nil
        }

        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            outData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let encodeProps: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.82
        ]
        CGImageDestinationAddImage(dest, cgImage, encodeProps as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }
        return outData as Data
    }

    /// Slices raw HTML bytes strictly on valid UTF-8 scalar boundaries (or an explicit HTTP charset) so cutting at 384 KB never splits a multi-byte UTF-8 sequence into ISO-8859-1 mojibake.
    public static func decodeHTMLSlice(_ rawData: Data, maxBytes: Int = 393_216, textEncodingName: String? = nil) -> String {
        guard !rawData.isEmpty, maxBytes > 0 else { return "" }
        let rawPrefix = rawData.count > maxBytes ? Data(rawData.prefix(maxBytes)) : rawData

        if let charset = textEncodingName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !charset.isEmpty,
           charset.lowercased() != "utf-8",
           charset.lowercased() != "utf8" {
            let cfEnc = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
            if cfEnc != kCFStringEncodingInvalidId {
                let nsEnc = CFStringConvertEncodingToNSStringEncoding(cfEnc)
                let encoding = String.Encoding(rawValue: nsEnc)
                if let decoded = String(data: rawPrefix, encoding: encoding) {
                    return decoded
                }
            }
        }

        let alignedUTF8Slice = trimIncompleteTrailingUTF8Sequence(rawPrefix, wasTruncated: rawData.count > maxBytes)
        if let validUTF8 = String(data: alignedUTF8Slice, encoding: .utf8) {
            return validUTF8
        }
        // Only fall back to lossy UTF-8 (preserving valid UTF-8 characters in <head> instead of corrupting the whole page via Latin-1)
        return String(decoding: alignedUTF8Slice, as: UTF8.self)
    }

    private static func trimIncompleteTrailingUTF8Sequence(_ slice: Data, wasTruncated: Bool) -> Data {
        guard wasTruncated, !slice.isEmpty else { return slice }
        let count = slice.count
        var leadOffset = count - 1
        let minOffset = max(0, count - 4)
        while leadOffset > minOffset && (slice[slice.startIndex + leadOffset] & 0xC0) == 0x80 {
            leadOffset -= 1
        }
        let leadByte = slice[slice.startIndex + leadOffset]
        if leadByte < 0x80 {
            // If leadOffset < count - 1, trailing bytes were stray continuation bytes
            return leadOffset == count - 1 ? slice : slice.prefix(leadOffset + 1)
        }
        let expectedLen: Int
        if (leadByte & 0xE0) == 0xC0 {
            expectedLen = 2
        } else if (leadByte & 0xF0) == 0xE0 {
            expectedLen = 3
        } else if (leadByte & 0xF8) == 0xF0 {
            expectedLen = 4
        } else {
            return slice.prefix(leadOffset)
        }
        let actualLen = count - leadOffset
        if actualLen < expectedLen {
            return slice.prefix(leadOffset)
        }
        return slice
    }

    // MARK: Lightweight HTML Helpers

    private static func extractTagText(_ tag: String, in html: String) -> String? {
        let pattern = "<\(tag)\\b[^>]*>([\\s\\S]*?)</\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: html) else {
            return nil
        }
        return String(html[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractMetaAttributes(from html: String) -> [[String: String]] {
        guard let metaRegex = try? NSRegularExpression(
                  pattern: "<meta\\b(?:[^\"'>]|\"[^\"]*\"|'[^']*')*>",
                  options: [.caseInsensitive]
              ),
              let attrRegex = try? NSRegularExpression(
                  pattern: "([a-zA-Z0-9_:\\-]+)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s\"'>]+))",
                  options: []
              ) else {
            return []
        }

        let fullRange = NSRange(html.startIndex..., in: html)
        var results: [[String: String]] = []
        for metaMatch in metaRegex.matches(in: html, range: fullRange) {
            guard let tagRange = Range(metaMatch.range, in: html) else { continue }
            let tagText = String(html[tagRange])
            let tagNSRange = NSRange(tagText.startIndex..., in: tagText)
            var attrs: [String: String] = [:]
            for attrMatch in attrRegex.matches(in: tagText, range: tagNSRange) {
                guard let keyRange = Range(attrMatch.range(at: 1), in: tagText) else { continue }
                let key = String(tagText[keyRange]).lowercased()
                let valueRange = Range(attrMatch.range(at: 2), in: tagText)
                    ?? Range(attrMatch.range(at: 3), in: tagText)
                    ?? Range(attrMatch.range(at: 4), in: tagText)
                if let valueRange {
                    attrs[key] = String(tagText[valueRange])
                }
            }
            if !attrs.isEmpty {
                results.append(attrs)
            }
        }
        return results
    }

    private static let namedHTMLEntityMap: [String: String] = [
        "amp": "&",
        "lt": "<",
        "gt": ">",
        "quot": "\"",
        "apos": "'",
        "nbsp": " ",
        "mdash": "—",
        "ndash": "–",
        "hellip": "…",
        "rsquo": "’",
        "lsquo": "‘",
        "rdquo": "”",
        "ldquo": "“",
        "bull": "•",
        "copy": "©",
        "reg": "®",
        "trade": "™",
        "times": "×",
        "divide": "÷",
        "euro": "€",
        "pound": "£",
        "yen": "¥",
        "cent": "¢"
    ]

    private static let singlePassEntityRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: "&(?:#x([0-9a-fA-F]{1,6})|#([0-9]{1,7})|([a-zA-Z][a-zA-Z0-9]{1,15}));",
        options: []
    )

    public static func decodeHTMLEntities(_ input: String) -> String {
        guard input.contains("&"), let regex = singlePassEntityRegex else { return input }
        let matches = regex.matches(in: input, range: NSRange(input.startIndex..., in: input))
        guard !matches.isEmpty else { return input }

        var result = String()
        result.reserveCapacity(input.count)
        var cursor = input.startIndex

        for match in matches {
            guard let matchRange = Range(match.range, in: input) else { continue }
            result.append(contentsOf: input[cursor..<matchRange.lowerBound])

            var decodedReplacement: String?
            if let hexRange = Range(match.range(at: 1), in: input),
               let code = UInt32(input[hexRange], radix: 16),
               code > 0,
               let scalar = UnicodeScalar(code) {
                decodedReplacement = String(Character(scalar))
            } else if let decRange = Range(match.range(at: 2), in: input),
                      let code = UInt32(input[decRange], radix: 10),
                      code > 0,
                      let scalar = UnicodeScalar(code) {
                decodedReplacement = String(Character(scalar))
            } else if let nameRange = Range(match.range(at: 3), in: input) {
                let rawName = String(input[nameRange])
                decodedReplacement = namedHTMLEntityMap[rawName] ?? namedHTMLEntityMap[rawName.lowercased()]
            }

            if let decodedReplacement {
                result.append(decodedReplacement)
            } else {
                result.append(contentsOf: input[matchRange])
            }
            cursor = matchRange.upperBound
        }
        result.append(contentsOf: input[cursor..<input.endIndex])
        return result
    }
}

// MARK: - 4. Encrypted App Group Spool Queue & Offline Flag Mirror

private struct SharedOfflineModeState: Codable, Sendable {
    var isOfflineModeEnabled: Bool
    var isAppLockEnabled: Bool?
    var updatedAt: Date
}

/// Typed Keychain error thrown when the shared Data Protection Keychain exists (`isEntitled == true`)
/// but temporarily denies access (e.g. `errSecInteractionNotAllowed`, `errSecAuthFailed`, `errSecUserCanceled`),
/// preventing `WebClipSpoolQueue` from silently minting a split-brain file fallback key (`SEC-21`).
public enum WebClipSpoolKeychainError: LocalizedError, Sendable, Equatable {
    case transientOrDenied(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .transientOrDenied(let status):
            return "Shared Data Protection Keychain unavailable or denied (OSStatus \(status))."
        }
    }
}

public enum SpoolKeychainReadResult: Sendable, Equatable {
    case keyData(Data)
    case itemNotFound
    case notEntitled
    case failure(OSStatus)
}

public enum SpoolKeychainAddResult: Sendable, Equatable {
    case added
    case duplicateItem
    case notEntitled
    case failure(OSStatus)
}

/// Injectable shared-group Data Protection Keychain backend for `WebClipSpoolQueue` (`SEC-21`).
public protocol SpoolKeychainBackendProtocol: Sendable {
    func readSharedSpoolKey(service: String, account: String, accessGroup: String) -> SpoolKeychainReadResult
    func addSharedSpoolKey(_ keyData: Data, service: String, account: String, accessGroup: String) -> SpoolKeychainAddResult
}

/// Production shared-group Keychain backend enforcing `kSecUseDataProtectionKeychain: true` on every query/insert
/// and verifying runtime `keychain-access-groups` entitlement on macOS so unentitled Direct / Developer-ID builds
/// never fall through to legacy `login.keychain-db` (`SecACL` password prompts or split-brain keys).
public struct SystemDataProtectionSpoolKeychainBackend: SpoolKeychainBackendProtocol {
    public init() {}

    public static func isCurrentProcessEntitledForSharedGroup(_ accessGroup: String) -> Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else {
            return false
        }
        if let rawGroups = SecTaskCopyValueForEntitlement(task, "keychain-access-groups" as CFString, nil) as? [String],
           rawGroups.contains(where: { $0 == accessGroup || $0.hasSuffix(".com.curiodb.app.shared") }) {
            return true
        }
        return false
        #else
        return true
        #endif
    }

    public func readSharedSpoolKey(service: String, account: String, accessGroup: String) -> SpoolKeychainReadResult {
        guard Self.isCurrentProcessEntitledForSharedGroup(accessGroup) else {
            return .notEntitled
        }
        let readQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: accessGroup,
            kSecUseDataProtectionKeychain as String: true,
            kSecAttrSynchronizable as String: kCFBooleanFalse!,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(readQuery as CFDictionary, &item)
        if status == errSecSuccess, let keyData = item as? Data, keyData.count == 32 {
            return .keyData(keyData)
        }
        if status == errSecItemNotFound {
            return .itemNotFound
        }
        if status == errSecMissingEntitlement {
            return .notEntitled
        }
        return .failure(status)
    }

    public func addSharedSpoolKey(_ keyData: Data, service: String, account: String, accessGroup: String) -> SpoolKeychainAddResult {
        guard Self.isCurrentProcessEntitledForSharedGroup(accessGroup) else {
            return .notEntitled
        }
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: accessGroup,
            kSecUseDataProtectionKeychain as String: true,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecAttrSynchronizable as String: kCFBooleanFalse!,
            kSecValueData as String: keyData
        ]
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status == errSecSuccess {
            return .added
        }
        if status == errSecDuplicateItem {
            return .duplicateItem
        }
        if status == errSecMissingEntitlement {
            return .notEntitled
        }
        return .failure(status)
    }
}

private struct SealedWebClipEnvelope: Codable, Sendable {
    var version: Int
    var clipID: UUID
    var createdAt: Date
    var combinedSealData: Data
}

private struct SharedExtensionOutboundAuditRecord: Codable, Sendable {
    var host: String
    var method: String
    var outcome: String
    var wasBlocked: Bool
    var timestamp: Date
}

public struct SpooledDraftEntry<Payload: Sendable>: Sendable {
    public let fileURL: URL
    public let payload: Payload

    public init(fileURL: URL, payload: Payload) {
        self.fileURL = fileURL
        self.payload = payload
    }
}

/// Encrypted cross-process handoff queue between the Share Extension and Curio's main app.
/// - Fails closed (`isOfflineModeEnabled == true`) whenever the shared policy mirror has not been initialized or Offline Mode is active.
/// - Encrypts every spooled clip with `CryptoKit.AES.GCM` (256-bit key + authenticated AAD bound to `clipID`).
public final class WebClipSpoolQueue: @unchecked Sendable {
    public static let shared = WebClipSpoolQueue()

    #if os(macOS)
    public static let appGroupIdentifier = "52ZFU5Q53N.group.com.curiodb.app"
    #else
    public static let appGroupIdentifier = "group.com.curiodb.app"
    #endif
    public static let sharedKeychainAccessGroup = "52ZFU5Q53N.com.curiodb.app.shared"
    public static let darwinQueuedNotificationName = "com.curiodb.app.webclip.queued"

    private static let policyFileName = "curio_webclips_policy_v1.json"
    private static let privacyStateFileName = "curio_privacy_state_v1.json"
    private static let auditLogFileName = "curio_share_outbound_audit_v1.sealed"
    private static let auditAAD = Data("curio.share.outbound.audit.v1".utf8)
    private static let spoolSubdirectory = "PendingWebClips"
    private static let keySubdirectory = ".keys"
    private static let quarantineSubdirectory = ".quarantine"
    private static let fallbackKeyFileName = "spool_key_v1.bin"
    private static let keychainService = "com.curiodb.app.webclips.spool"
    private static let keychainAccount = "spool_aes256_v1"

    private let overrideDirectoryURL: URL?
    private let overrideSymmetricKey: SymmetricKey?
    private let customKeychainBackend: (any SpoolKeychainBackendProtocol)?
    internal let lock = NSLock()

    public init(
        overrideDirectoryURL: URL? = nil,
        overrideSymmetricKey: SymmetricKey? = nil,
        keychainBackend: (any SpoolKeychainBackendProtocol)? = nil
    ) {
        self.overrideDirectoryURL = overrideDirectoryURL
        self.overrideSymmetricKey = overrideSymmetricKey
        self.customKeychainBackend = keychainBackend
    }

    public func resolvedContainerDirectory() -> URL? {
        if let overrideDirectoryURL {
            return overrideDirectoryURL
        }
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier) {
            return groupURL.appendingPathComponent("WebClipsBridge", isDirectory: true)
        }
        return nil
    }

    private func loadSharedPrivacyStateUnlocked(in baseDir: URL) -> SharedOfflineModeState? {
        let primaryURL = baseDir.appendingPathComponent(Self.privacyStateFileName)
        if let data = try? Data(contentsOf: primaryURL),
           let decoded = try? JSONDecoder().decode(SharedOfflineModeState.self, from: data) {
            return decoded
        }
        let legacyURL = baseDir.appendingPathComponent(Self.policyFileName)
        if let data = try? Data(contentsOf: legacyURL),
           let decoded = try? JSONDecoder().decode(SharedOfflineModeState.self, from: data) {
            return decoded
        }
        return nil
    }

    private func writeSharedPrivacyStateUnlocked(_ state: SharedOfflineModeState, in baseDir: URL) {
        do {
            try FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
            let encoded = try JSONEncoder().encode(state)
            try writeProtectedFile(encoded, to: baseDir.appendingPathComponent(Self.privacyStateFileName))
            try writeProtectedFile(encoded, to: baseDir.appendingPathComponent(Self.policyFileName))
        } catch {
            // Unentitled test or sandboxed environment; safely ignored.
        }
    }

    /// Mirrors `isOfflineModeEnabled` into the App Group container (`curio_privacy_state_v1.json`) while preserving `isAppLockEnabled`.
    public func syncOfflineModeFlag(isOffline: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else { return }
        let existingAppLock = loadSharedPrivacyStateUnlocked(in: baseDir)?.isAppLockEnabled ?? false
        let state = SharedOfflineModeState(
            isOfflineModeEnabled: isOffline,
            isAppLockEnabled: existingAppLock,
            updatedAt: Date()
        )
        writeSharedPrivacyStateUnlocked(state, in: baseDir)
    }

    /// Mirrors `isAppLockEnabled` into the App Group container (`curio_privacy_state_v1.json`) so Share Extensions, Widgets,
    /// and out-of-process AppIntent runners enforce Full-App Biometric Lock uniformly (`SEC-01`).
    public func syncAppLockFlag(isAppLockEnabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else { return }
        let existingOffline = loadSharedPrivacyStateUnlocked(in: baseDir)?.isOfflineModeEnabled ?? true
        let state = SharedOfflineModeState(
            isOfflineModeEnabled: existingOffline,
            isAppLockEnabled: isAppLockEnabled,
            updatedAt: Date()
        )
        writeSharedPrivacyStateUnlocked(state, in: baseDir)
        if isAppLockEnabled {
            securelyRemoveFile(at: baseDir.appendingPathComponent(Self.shareCatalogFileName))
        }
    }

    /// Atomically mirrors both `isOfflineModeEnabled` and `isAppLockEnabled` into `curio_privacy_state_v1.json`.
    public func syncSharedPrivacyState(isOffline: Bool, isAppLockEnabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else { return }
        let state = SharedOfflineModeState(
            isOfflineModeEnabled: isOffline,
            isAppLockEnabled: isAppLockEnabled,
            updatedAt: Date()
        )
        writeSharedPrivacyStateUnlocked(state, in: baseDir)
        if isAppLockEnabled {
            securelyRemoveFile(at: baseDir.appendingPathComponent(Self.shareCatalogFileName))
        }
    }

    internal func isAppLockEnabledInSharedContainerUnlocked(in baseDir: URL) -> Bool {
        loadSharedPrivacyStateUnlocked(in: baseDir)?.isAppLockEnabled ?? false
    }

    /// Reads the shared Full-App Biometric Lock flag from `curio_privacy_state_v1.json` in the App Group container.
    public func isAppLockEnabledInSharedContainer() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else {
            return false
        }
        return isAppLockEnabledInSharedContainerUnlocked(in: baseDir)
    }

    /// Reads the shared Offline Mode flag, defaulting to `true` (Offline / fail-closed) if uninitialized.
    public func isOfflineModeEnabledInSharedContainer() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else {
            return CurioPrivacyPolicy.shared.isOfflineModeEnabled
        }
        guard let decoded = loadSharedPrivacyStateUnlocked(in: baseDir) else {
            return true
        }
        return decoded.isOfflineModeEnabled
    }

    /// Encrypts and writes a pending `WebClipDraftPayload` into the App Group spool, refusing if Offline Mode is active.
    public func enqueue(_ draft: WebClipDraftPayload, enforceSharedOfflineFlag: Bool = true) throws {
        if enforceSharedOfflineFlag && isOfflineModeEnabledInSharedContainer() {
            throw CurioSecurityError.offlineModeActive
        }

        lock.lock()
        defer { lock.unlock() }

        guard let baseDir = resolvedContainerDirectory() else {
            throw CurioSecurityError.encryptionFailed
        }
        let spoolDir = baseDir.appendingPathComponent(Self.spoolSubdirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: spoolDir, withIntermediateDirectories: true)

        let key = try resolveOrCreateSpoolKey(in: baseDir)
        let plaintext = try JSONEncoder().encode(draft)
        let aad = Self.aadBytes(for: draft.id)
        let sealedBox = try AES.GCM.seal(plaintext, using: key, authenticating: aad)
        guard let combined = sealedBox.combined else {
            throw CurioSecurityError.encryptionFailed
        }

        let envelope = SealedWebClipEnvelope(
            version: 1,
            clipID: draft.id,
            createdAt: draft.clippedAt,
            combinedSealData: combined
        )
        let envelopeData = try JSONEncoder().encode(envelope)
        let fileURL = spoolDir.appendingPathComponent("clip-\(draft.id.uuidString).curiocliptask")
        try writeProtectedFile(envelopeData, to: fileURL)
        WebClipDarwinNotifier.postClipQueued()
    }

    /// Non-destructively decrypts and inspects all valid spooled Web Clips in chronological order.
    /// Transient file-read failures (e.g., iOS data protection before first unlock) leave the spool file untouched.
    public func peekWebClipDrafts(
        enforceOfflineCheck: Bool = true,
        policy: CurioPrivacyPolicy = .shared
    ) throws -> [SpooledDraftEntry<WebClipDraftPayload>] {
        if enforceOfflineCheck && policy.isOfflineModeEnabled {
            return []
        }

        lock.lock()
        defer { lock.unlock() }

        guard let baseDir = resolvedContainerDirectory() else { return [] }
        let spoolDir = baseDir.appendingPathComponent(Self.spoolSubdirectory, isDirectory: true)
        guard FileManager.default.fileExists(atPath: spoolDir.path) else { return [] }

        let files = (try? FileManager.default.contentsOfDirectory(
            at: spoolDir,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ))?.filter { $0.pathExtension == "curiocliptask" } ?? []

        guard !files.isEmpty else { return [] }
        let key = try resolveOrCreateSpoolKey(in: baseDir)
        let candidateKeys = candidateDecryptionKeys(primaryKey: key, in: baseDir)

        var entries: [SpooledDraftEntry<WebClipDraftPayload>] = []
        for fileURL in files {
            guard let rawData = try? Data(contentsOf: fileURL) else {
                continue
            }
            guard let envelope = try? JSONDecoder().decode(SealedWebClipEnvelope.self, from: rawData),
                  envelope.version == 1 else {
                quarantineCorruptedSpoolFile(at: fileURL, in: baseDir, reason: "Malformed SealedWebClipEnvelope")
                continue
            }

            let aad = Self.aadBytes(for: envelope.clipID)
            if let sealedBox = try? AES.GCM.SealedBox(combined: envelope.combinedSealData),
               let plaintext = openSealedBoxWithCandidates(sealedBox, authenticating: aad, candidateKeys: candidateKeys),
               let draft = try? JSONDecoder().decode(WebClipDraftPayload.self, from: plaintext),
               draft.id == envelope.clipID {
                entries.append(SpooledDraftEntry(fileURL: fileURL, payload: draft))
            } else {
                quarantineCorruptedSpoolFile(at: fileURL, in: baseDir, reason: "AES-GCM authentication or payload decode mismatch")
            }
        }

        entries.sort { $0.payload.clippedAt < $1.payload.clippedAt }
        return entries
    }

    /// Zero-wipes and unlinks a single spooled draft file strictly AFTER SQLite & MediaVault persistence commits.
    public func acknowledgeProcessedSpoolFile(at fileURL: URL) {
        lock.lock()
        defer { lock.unlock() }
        securelyRemoveFile(at: fileURL)
    }

    /// Persists outbound network/privacy audit entries generated inside the Share Extension into the encrypted App Group bridge.
    public func recordShareExtensionAuditEntries(_ entries: [OutboundRequestLogEntry]) {
        guard !entries.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else { return }
        do {
            try FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
            let key = try resolveOrCreateSpoolKey(in: baseDir)
            let candidateKeys = candidateDecryptionKeys(primaryKey: key, in: baseDir)
            let fileURL = baseDir.appendingPathComponent(Self.auditLogFileName)
            var combinedRecords: [SharedExtensionOutboundAuditRecord] = []
            if let existingCipher = try? Data(contentsOf: fileURL),
               let box = try? AES.GCM.SealedBox(combined: existingCipher),
               let clear = openSealedBoxWithCandidates(box, authenticating: Self.auditAAD, candidateKeys: candidateKeys),
               let decoded = try? JSONDecoder().decode([SharedExtensionOutboundAuditRecord].self, from: clear) {
                combinedRecords = decoded
            }
            for entry in entries.reversed() {
                combinedRecords.append(
                    SharedExtensionOutboundAuditRecord(
                        host: entry.host,
                        method: entry.method,
                        outcome: entry.outcome,
                        wasBlocked: entry.wasBlocked,
                        timestamp: entry.timestamp
                    )
                )
            }
            if combinedRecords.count > 100 {
                combinedRecords = Array(combinedRecords.suffix(100))
            }
            let encoded = try JSONEncoder().encode(combinedRecords)
            if let sealed = try AES.GCM.seal(encoded, using: key, authenticating: Self.auditAAD).combined {
                try writeProtectedFile(sealed, to: fileURL)
            }
        } catch {
            // Unentitled sandbox fallback; non-fatal.
        }
    }

    /// Flushes any encrypted Share Extension outbound audit entries into the host app's `CurioPrivacyPolicy`.
    public func drainShareExtensionAuditEntries(into policy: CurioPrivacyPolicy = .shared) {
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else { return }
        let fileURL = baseDir.appendingPathComponent(Self.auditLogFileName)
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let cipherBytes = try? Data(contentsOf: fileURL),
              let key = try? resolveOrCreateSpoolKey(in: baseDir) else {
            return
        }
        let candidateKeys = candidateDecryptionKeys(primaryKey: key, in: baseDir)
        guard let box = try? AES.GCM.SealedBox(combined: cipherBytes),
              let clear = openSealedBoxWithCandidates(box, authenticating: Self.auditAAD, candidateKeys: candidateKeys),
              let records = try? JSONDecoder().decode([SharedExtensionOutboundAuditRecord].self, from: clear) else {
            quarantineCorruptedSpoolFile(at: fileURL, in: baseDir, reason: "audit_decrypt_or_schema_failure")
            return
        }
        securelyRemoveFile(at: fileURL)
        for rec in records {
            policy.recordOutboundAttempt(
                host: rec.host,
                method: rec.method,
                outcome: rec.outcome,
                wasBlocked: rec.wasBlocked,
                timestamp: rec.timestamp
            )
        }
    }

    /// Decrypts, returns, and securely deletes all valid spooled clips in chronological order.
    public func dequeueAll(enforceOfflineCheck: Bool = true, policy: CurioPrivacyPolicy = .shared) throws -> [WebClipDraftPayload] {
        let entries = try peekWebClipDrafts(enforceOfflineCheck: enforceOfflineCheck, policy: policy)
        for entry in entries {
            acknowledgeProcessedSpoolFile(at: entry.fileURL)
        }
        return entries.map(\.payload)
    }

    /// Lists non-destructively quarantined spool envelopes that failed authentication or schema decoding (`SEC-21`).
    public func quarantinedSpoolFileURLs() -> [URL] {
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else { return [] }
        let quarantineDir = baseDir.appendingPathComponent(Self.quarantineSubdirectory, isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: quarantineDir,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return files.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private static func aadBytes(for clipID: UUID) -> Data {
        Data("curio.webclip.v1.\(clipID.uuidString)".utf8)
    }

    internal func openSealedBoxWithCandidates(
        _ sealedBox: AES.GCM.SealedBox,
        authenticating aad: Data,
        candidateKeys: [SymmetricKey]
    ) -> Data? {
        for candidate in candidateKeys {
            if let clear = try? AES.GCM.open(sealedBox, using: candidate, authenticating: aad) {
                return clear
            }
        }
        return nil
    }

    internal func readFallbackFileSpoolKeyIfPresent(in baseDir: URL) -> SymmetricKey? {
        let keyFileURL = baseDir
            .appendingPathComponent(Self.keySubdirectory, isDirectory: true)
            .appendingPathComponent(Self.fallbackKeyFileName)
        guard let existing = try? Data(contentsOf: keyFileURL), existing.count == 32 else {
            return nil
        }
        return SymmetricKey(data: existing)
    }

    /// Returns `[primaryKey]` followed by `.keys/spool_key_v1.bin` (when present and distinct) so cross-channel
    /// (`Direct` <-> `App Store`) or pre-entitlement spooled captures recover seamlessly (`SEC-21`).
    internal func candidateDecryptionKeys(primaryKey: SymmetricKey, in baseDir: URL) -> [SymmetricKey] {
        guard let fallbackKey = readFallbackFileSpoolKeyIfPresent(in: baseDir) else {
            return [primaryKey]
        }
        let primaryBytes = primaryKey.withUnsafeBytes { Data($0) }
        let fallbackBytes = fallbackKey.withUnsafeBytes { Data($0) }
        if primaryBytes == fallbackBytes {
            return [primaryKey]
        }
        return [primaryKey, fallbackKey]
    }

    internal func quarantineCorruptedSpoolFile(at fileURL: URL, in baseDir: URL, reason: String) {
        let quarantineDir = baseDir.appendingPathComponent(Self.quarantineSubdirectory, isDirectory: true)
        do {
            try FileManager.default.createDirectory(
                at: quarantineDir,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            let baseName = fileURL.lastPathComponent
            var destURL = quarantineDir.appendingPathComponent(baseName)
            if FileManager.default.fileExists(atPath: destURL.path) {
                destURL = quarantineDir.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(baseName)")
            }
            try FileManager.default.moveItem(at: fileURL, to: destURL)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destURL.path)
            ZeroTelemetryDiagnostics.shared.record(
                severity: .warning,
                subsystem: "WebClipSpool",
                code: "SPOOL_QUARANTINE",
                summary: "Moved undecryptable or malformed spool item into quarantine (\(reason))."
            )
        } catch {
            // Leave file untouched rather than zero-wiping user captures if quarantine move fails transiently.
        }
    }

    internal func resolveOrCreateSpoolKey(in baseDir: URL) throws -> SymmetricKey {
        if let overrideSymmetricKey {
            return overrideSymmetricKey
        }

        // 1. Attempt shared Apple Data Protection Keychain access group first (`kSecUseDataProtectionKeychain: true`,
        //    `AfterFirstUnlockThisDeviceOnly`, non-synchronizable). Transient/auth failures throw instead of minting a split-brain key.
        let activeBackend: (any SpoolKeychainBackendProtocol)? = customKeychainBackend
            ?? (overrideDirectoryURL == nil ? SystemDataProtectionSpoolKeychainBackend() : nil)

        if let backend = activeBackend {
            switch backend.readSharedSpoolKey(
                service: Self.keychainService,
                account: Self.keychainAccount,
                accessGroup: Self.sharedKeychainAccessGroup
            ) {
            case .keyData(let keyData) where keyData.count == 32:
                return SymmetricKey(data: keyData)
            case .keyData:
                ZeroTelemetryDiagnostics.shared.record(
                    severity: .error,
                    subsystem: "WebClipSpool",
                    code: "SPOOL_KEYCHAIN_ERR",
                    summary: "Shared Data Protection Keychain returned unexpected key byte length."
                )
                throw WebClipSpoolKeychainError.transientOrDenied(errSecInvalidData)
            case .itemNotFound:
                // Seed from existing App Group fallback key if upgrading from Direct -> App Store so existing items stay unified!
                let fresh = readFallbackFileSpoolKeyIfPresent(in: baseDir) ?? SymmetricKey(size: .bits256)
                let rawBytes = fresh.withUnsafeBytes { Data($0) }
                switch backend.addSharedSpoolKey(
                    rawBytes,
                    service: Self.keychainService,
                    account: Self.keychainAccount,
                    accessGroup: Self.sharedKeychainAccessGroup
                ) {
                case .added:
                    return fresh
                case .duplicateItem:
                    if case .keyData(let retryData) = backend.readSharedSpoolKey(
                        service: Self.keychainService,
                        account: Self.keychainAccount,
                        accessGroup: Self.sharedKeychainAccessGroup
                    ), retryData.count == 32 {
                        return SymmetricKey(data: retryData)
                    }
                    throw WebClipSpoolKeychainError.transientOrDenied(errSecDuplicateItem)
                case .notEntitled:
                    break
                case .failure(let addStatus):
                    ZeroTelemetryDiagnostics.shared.record(
                        severity: .error,
                        subsystem: "WebClipSpool",
                        code: "SPOOL_KEYCHAIN_ERR",
                        summary: "Shared Data Protection Keychain SecItemAdd failed with OSStatus \(addStatus)."
                    )
                    throw WebClipSpoolKeychainError.transientOrDenied(addStatus)
                }
            case .notEntitled:
                break
            case .failure(let readStatus):
                ZeroTelemetryDiagnostics.shared.record(
                    severity: .error,
                    subsystem: "WebClipSpool",
                    code: "SPOOL_KEYCHAIN_ERR",
                    summary: "Shared Data Protection Keychain SecItemCopyMatching failed with OSStatus \(readStatus)."
                )
                throw WebClipSpoolKeychainError.transientOrDenied(readStatus)
            }
        }

        // 2. Deterministic App Group file key exclusively for unentitled Direct / Developer-ID / Simulator / test builds (`-34018`)
        let keyDir = baseDir.appendingPathComponent(Self.keySubdirectory, isDirectory: true)
        try FileManager.default.createDirectory(
            at: keyDir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let keyFileURL = keyDir.appendingPathComponent(Self.fallbackKeyFileName)
        if let existing = try? Data(contentsOf: keyFileURL), existing.count == 32 {
            return SymmetricKey(data: existing)
        }
        let fresh = SymmetricKey(size: .bits256)
        let rawBytes = fresh.withUnsafeBytes { Data($0) }
        try writeProtectedFile(rawBytes, to: keyFileURL)
        return fresh
    }

    internal func writeProtectedFile(_ data: Data, to url: URL) throws {
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    internal func securelyRemoveFile(at url: URL) {
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? Int,
           size > 0, size <= 64 * 1024 * 1024,
           let handle = try? FileHandle(forWritingTo: url) {
            let chunkBytes = 64 * 1024
            let zeroChunk = Data(repeating: 0, count: min(size, chunkBytes))
            var remaining = size
            while remaining > 0 {
                let writeCount = min(remaining, zeroChunk.count)
                if writeCount == zeroChunk.count {
                    try? handle.write(contentsOf: zeroChunk)
                } else {
                    try? handle.write(contentsOf: zeroChunk.prefix(writeCount))
                }
                remaining -= writeCount
            }
            try? handle.synchronize()
            try? handle.close()
        }
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - 5. Zero-Payload Darwin Cross-Process Notification Bridge

public enum WebClipDarwinNotifier {
    public static let localDidReceiveSignalNotification = Notification.Name("com.curiodb.app.webclip.darwinSignal")

    private static let installObserverOnce: Void = {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let cfName = CFNotificationName(WebClipSpoolQueue.darwinQueuedNotificationName as CFString)
        CFNotificationCenterAddObserver(
            center,
            nil,
            { _, _, _, _, _ in
                NotificationCenter.default.post(
                    name: WebClipDarwinNotifier.localDidReceiveSignalNotification,
                    object: nil
                )
            },
            cfName.rawValue,
            nil,
            .deliverImmediately
        )
    }()

    public static func startListeningInHostApp() {
        _ = installObserverOnce
    }

    public static func postClipQueued() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let cfName = CFNotificationName(WebClipSpoolQueue.darwinQueuedNotificationName as CFString)
        CFNotificationCenterPostNotification(center, cfName, nil, nil, true)
    }
}

// MARK: - 6. CurioVaultSessionStore Integration

extension CurioVaultSessionStore {
    public var webClipsCollection: CollectionSchema? {
        collections.first(where: { $0.containerKind == .webClips })
    }

    /// Ensures the system-managed `Web Clips` collection and its canonical fields exist in SQLite.
    @discardableResult
    public func ensureWebClipsCollection(scheduleSync: Bool = false) throws -> CollectionSchema {
        let col: CollectionSchema
        if var existing = webClipsCollection {
            if existing.accentHex.uppercased() == "#0088FF" {
                existing.accentHex = CurioSemanticAccentHex.webClips
                try updateCollection(existing, scheduleSync: false)
            }
            col = existing
        } else {
            let created = WebClipCollectionSpec.makeCollectionSchema()
            try updateCollection(created, scheduleSync: false)
            col = created
        }

        let existingFieldIDs = Set((fieldsByCollection[col.id] ?? []).map(\.id))
        var addedAnyField = false
        for specField in WebClipCollectionSpec.makeDefaultFields() where !existingFieldIDs.contains(specField.id) {
            var fieldCopy = specField
            fieldCopy.collectionID = col.id
            try saveField(fieldCopy, scheduleSync: false)
            addedAnyField = true
        }

        if scheduleSync && addedAnyField {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return col
    }

    /// Inserts a captured `WebClipDraftPayload` into the `Web Clips` collection, sanitizing preview media via `MediaVault`.
    @discardableResult
    public func ingestWebClipDraft(
        _ draft: WebClipDraftPayload,
        scheduleSync: Bool = true,
        notifyFreeTierDelegate: Bool = true
    ) throws -> DocumentRecord {
        let col = try ensureWebClipsCollection(scheduleSync: false)
        if col.isLocked {
            guard isCollectionUnlocked(col), vaultKeyManager.isVaultKeyAvailable else {
                throw CurioSecurityError.vaultLocked
            }
        }
        if documentsByID[draft.id] == nil {
            let currentCount = totalDocumentCount(in: col.id)
            if let delegate = hostDelegate,
               !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
                if notifyFreeTierDelegate {
                    delegate.vaultSessionDidHitFreeTierLimit()
                }
                throw NSError(
                    domain: "CurioStore",
                    code: 402,
                    userInfo: [NSLocalizedDescriptionKey: "Free Tier document limit reached for Web Clips. Unlock Curio Pro for unlimited documents."]
                )
            }
        }
        let colFields = fieldsByCollection[col.id] ?? []

        func resolveFieldID(preferred: UUID, fallbackKind: FieldKind, fallbackName: String) -> UUID? {
            if colFields.contains(where: { $0.id == preferred }) {
                return preferred
            }
            return colFields.first(where: {
                $0.kind == fallbackKind && $0.name.caseInsensitiveCompare(fallbackName) == .orderedSame
            })?.id ?? colFields.first(where: { $0.kind == fallbackKind })?.id
        }

        var values: [UUID: FieldValue] = [:]
        let fallbackTitle: String = {
            if !draft.title.isEmpty { return draft.title }
            if !draft.siteName.isEmpty { return draft.siteName }
            if !draft.selectedText.isEmpty { return String(draft.selectedText.prefix(72)) }
            return "Untitled Web Clip"
        }()

        if let titleID = resolveFieldID(preferred: WebClipCollectionSpec.titleFieldID, fallbackKind: .text, fallbackName: "Title") {
            values[titleID] = .text(fallbackTitle)
        }
        if !draft.siteName.isEmpty,
           let siteID = resolveFieldID(preferred: WebClipCollectionSpec.siteFieldID, fallbackKind: .text, fallbackName: "Site") {
            values[siteID] = .text(draft.siteName)
        }
        if !draft.urlString.isEmpty,
           let urlID = resolveFieldID(preferred: WebClipCollectionSpec.urlFieldID, fallbackKind: .url, fallbackName: "URL") {
            values[urlID] = .text(draft.urlString)
        }
        if !draft.selectedText.isEmpty,
           let selID = resolveFieldID(preferred: WebClipCollectionSpec.selectedTextFieldID, fallbackKind: .multilineText, fallbackName: "Selected Text") {
            values[selID] = .text(draft.selectedText)
        }
        if !draft.note.isEmpty,
           let noteID = resolveFieldID(preferred: WebClipCollectionSpec.noteFieldID, fallbackKind: .multilineText, fallbackName: "Note") {
            values[noteID] = .text(draft.note)
        }
        if let dateID = resolveFieldID(preferred: WebClipCollectionSpec.clippedAtFieldID, fallbackKind: .date, fallbackName: "Clipped") {
            values[dateID] = .date(draft.clippedAt)
        }
        if let rawImage = draft.previewImageData,
           !rawImage.isEmpty,
           let previewID = resolveFieldID(preferred: WebClipCollectionSpec.previewImageFieldID, fallbackKind: .image, fallbackName: "Preview") {
            let encKey: SymmetricKey?
            if col.isLocked {
                encKey = try vaultKeyManager.resolveOrCreateActiveKey()
            } else {
                encKey = nil
            }
            if let mediaRef = try? mediaVault.ingestImageData(
                rawImage,
                originalFilename: "webclip-\(draft.id.uuidString.prefix(8)).jpg",
                encryptionKeyForLockedCollection: encKey
            ) {
                values[previewID] = .media(mediaRef)
            }
        }

        let record = DocumentRecord(
            id: draft.id,
            collectionID: col.id,
            isFavorite: false,
            createdAt: draft.clippedAt,
            updatedAt: draft.clippedAt,
            values: values
        )
        return try upsertDocument(record, editedFieldIDs: Set(values.keys), scheduleSync: scheduleSync)
    }

    /// Drains any encrypted clips queued by the Share Extension when Online Mode is active.
    /// Uses non-destructive `peekWebClipDrafts`, isolates per-entry errors (`SEC-22`), and zero-wipes each spool file strictly AFTER SQLite commit succeeds.
    @discardableResult
    public func drainPendingWebClipSpool(
        queue: WebClipSpoolQueue = .shared,
        policy: CurioPrivacyPolicy = .shared
    ) throws -> [DocumentRecord] {
        queue.drainShareExtensionAuditEntries(into: policy)
        guard !policy.isOfflineModeEnabled else { return [] }
        let entries = try queue.peekWebClipDrafts(enforceOfflineCheck: true, policy: policy)
        guard !entries.isEmpty else { return [] }
        var created: [DocumentRecord] = []
        created.reserveCapacity(entries.count)
        var firstError: Error?
        var shouldNotifyFreeTierOnce = false

        for entry in entries {
            do {
                let doc = try ingestWebClipDraft(
                    entry.payload,
                    scheduleSync: false,
                    notifyFreeTierDelegate: false
                )
                queue.acknowledgeProcessedSpoolFile(at: entry.fileURL)
                notifiedFreeTierBlockedSpoolEntryIDs.remove(entry.payload.id)
                created.append(doc)
            } catch {
                if firstError == nil {
                    firstError = error
                }
                let nsErr = error as NSError
                if nsErr.code == 402 {
                    if notifiedFreeTierBlockedSpoolEntryIDs.insert(entry.payload.id).inserted {
                        shouldNotifyFreeTierOnce = true
                    }
                }
            }
        }

        if shouldNotifyFreeTierOnce {
            hostDelegate?.vaultSessionDidHitFreeTierLimit()
        }
        if !created.isEmpty {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
            syncShareTargetCatalogToSpool(queue: queue)
            return created
        }
        if let firstError {
            throw firstError
        }
        return []
    }
}
