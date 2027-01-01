import CommonCrypto
import CryptoKit
import CoreGraphics
import Foundation
import ImageIO
import LocalAuthentication
import PDFKit
import Security
import UniformTypeIdentifiers

// MARK: - MediaVault (Content-Addressed Storage + EXIF/GPS Stripping + On-Disk AES-256-GCM Encryption)

/// Content-addressed SHA-256 external media vault with decompression-bomb protection, EXIF/GPS stripping,
/// transparent AES-256-GCM on-disk encryption for locked collections, and symlink-resolved allowlist checks.
public final class MediaVault: @unchecked Sendable {
    public let rootDirectory: URL
    public let originalsDirectory: URL
    public let thumbnailsDirectory: URL
    private let markerFilename = ".curio-media-vault"
    private let refCountLock = NSLock()
    private var activeIngestCountsBySHA: [String: Int] = [:]

    public static let encryptedFileMagic = Data("CURIOENC".utf8)
    public static let maxImageBytes = 25 * 1024 * 1024
    public static let maxAttachmentBytes = 50 * 1024 * 1024
    public static let maxDimensionPixels = 12_000
    public static let maxSingleFramePixels: Int64 = 100_000_000
    public static let maxAnimationFrames = 200
    public static let maxAggregateAnimationPixels: Int64 = 150_000_000
    public static let allowedMediaExtensions: Set<String> = [
        "jpg", "jpeg", "png", "webp", "heic", "gif", "tiff"
    ]
    public static let allowedAttachmentExtensions: Set<String> = [
        "pdf", "txt", "md", "markdown", "rtf", "csv", "tsv", "json", "xml",
        "yaml", "yml", "html", "htm", "ics", "vcf", "eml", "zip",
        "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "epub",
        "jpg", "jpeg", "png", "webp", "heic", "gif", "tiff"
    ]

    public init(rootDirectory: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        let canonicalRoot = rootDirectory.resolvingSymlinksInPath().standardizedFileURL
        self.rootDirectory = canonicalRoot
        self.originalsDirectory = canonicalRoot.appendingPathComponent("Originals", isDirectory: true)
        self.thumbnailsDirectory = canonicalRoot.appendingPathComponent("Thumbnails", isDirectory: true)

        try fm.createDirectory(at: originalsDirectory, withIntermediateDirectories: true)
        try fm.createDirectory(at: thumbnailsDirectory, withIntermediateDirectories: true)

        let markerURL = canonicalRoot.appendingPathComponent(markerFilename)
        if !fm.fileExists(atPath: markerURL.path) {
            try Data("curio-owned-media-vault-v1".utf8).write(to: markerURL, options: .atomic)
        }
        Self.applyPlatformFileProtectionIfSupported(at: canonicalRoot)
        Self.applyPlatformFileProtectionIfSupported(at: originalsDirectory)
        Self.applyPlatformFileProtectionIfSupported(at: thumbnailsDirectory)
    }

    private static func applyPlatformFileProtectionIfSupported(at url: URL) {
        #if !os(macOS)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: url.path
        )
        #endif
    }

    private static func isValidSHA256Hex(_ candidate: String) -> Bool {
        guard candidate.utf8.count == 64 else { return false }
        return candidate.utf8.allSatisfy { b in
            (b >= 0x30 && b <= 0x39) || (b >= 0x61 && b <= 0x66)
        }
    }

    private static func validateImageSourceDimensions(
        _ source: CGImageSource
    ) throws -> (width: Int, height: Int, frameCount: Int) {
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 0, frameCount <= maxAnimationFrames else {
            throw CurioSecurityError.invalidImagePayload
        }
        var frame0Width = 0
        var frame0Height = 0
        var totalPixels: Int64 = 0

        for idx in 0..<frameCount {
            guard let fProps = CGImageSourceCopyPropertiesAtIndex(source, idx, nil) as? [CFString: Any] else {
                throw CurioSecurityError.invalidImagePayload
            }
            let fw = (fProps[kCGImagePropertyPixelWidth] as? Int) ?? 0
            let fh = (fProps[kCGImagePropertyPixelHeight] as? Int) ?? 0
            guard fw > 0, fh > 0 else {
                throw CurioSecurityError.invalidImagePayload
            }
            guard fw <= maxDimensionPixels,
                  fh <= maxDimensionPixels,
                  Int64(fw) * Int64(fh) <= maxSingleFramePixels else {
                throw CurioSecurityError.imageDimensionsExceeded(fw, fh)
            }
            totalPixels += Int64(fw) * Int64(fh)
            guard totalPixels <= maxAggregateAnimationPixels else {
                throw CurioSecurityError.imageDimensionsExceeded(fw, fh)
            }
            if idx == 0 {
                frame0Width = fw
                frame0Height = fh
            }
        }
        return (frame0Width, frame0Height, frameCount)
    }

    private static func validateUntrustedImageBytes(_ bytes: Data) throws -> CGImageSource {
        guard !bytes.isEmpty else {
            throw CurioSecurityError.invalidImagePayload
        }
        guard bytes.count <= maxImageBytes else {
            throw CurioSecurityError.responseTooLarge(maxImageBytes)
        }
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let src = CGImageSourceCreateWithData(bytes as CFData, sourceOptions as CFDictionary) else {
            throw CurioSecurityError.invalidImagePayload
        }
        _ = try validateImageSourceDimensions(src)
        return src
    }

    private func hasAnyPersistedCopy(for ref: MediaReference) -> Bool {
        let fm = FileManager.default
        let candidates: [URL?] = [
            try? verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName),
            try? verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName),
            try? verifiedVaultChildURL(parent: originalsDirectory, filename: ref.encryptedRelativeFileName),
            try? verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.encryptedRelativeThumbnailName)
        ]
        return candidates.contains { url in
            guard let url else { return false }
            return fm.fileExists(atPath: url.path)
        }
    }

    private func incrementReferenceCount(for ref: MediaReference) {
        let key = ref.sha256.lowercased()
        let existedOnDisk = hasAnyPersistedCopy(for: ref)
        refCountLock.lock()
        let current = activeIngestCountsBySHA[key] ?? 0
        let baseline = (current == 0 && existedOnDisk) ? 1 : current
        activeIngestCountsBySHA[key] = baseline + 1
        refCountLock.unlock()
    }

    internal func rollbackReferenceCount(for ref: MediaReference) {
        let key = ref.sha256.lowercased()
        refCountLock.lock()
        if let current = activeIngestCountsBySHA[key] {
            if current <= 1 {
                activeIngestCountsBySHA.removeValue(forKey: key)
            } else {
                activeIngestCountsBySHA[key] = current - 1
            }
        }
        refCountLock.unlock()
    }

    public func ingestImageData(
        _ data: Data,
        originalFilename: String,
        stripMetadata: Bool? = nil,
        encryptionKeyForLockedCollection: SymmetricKey? = nil
    ) throws -> MediaReference {
        guard !data.isEmpty, data.count <= Self.maxImageBytes else {
            throw CurioSecurityError.responseTooLarge(Self.maxImageBytes)
        }

        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let initialSource = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            throw CurioSecurityError.invalidImagePayload
        }
        let (width, height, frameCount) = try Self.validateImageSourceDimensions(initialSource)

        let shouldStrip = stripMetadata ?? CurioPrivacyPolicy.shared.stripImageMetadataOnImport
        let sanitizedImageBytes: Data
        let finalSource: CGImageSource
        if shouldStrip {
            guard let stripped = Self.stripSensitiveMetadata(from: initialSource, fallbackData: data),
                  !stripped.isEmpty else {
                throw CurioSecurityError.invalidImagePayload
            }
            guard stripped.count <= Self.maxImageBytes else {
                throw CurioSecurityError.responseTooLarge(Self.maxImageBytes)
            }
            guard let reSource = CGImageSourceCreateWithData(stripped as CFData, sourceOptions as CFDictionary),
                  CGImageSourceGetCount(reSource) == frameCount else {
                throw CurioSecurityError.invalidImagePayload
            }
            sanitizedImageBytes = stripped
            finalSource = reSource
        } else {
            sanitizedImageBytes = data
            finalSource = initialSource
        }

        let digest = SHA256.hash(data: sanitizedImageBytes)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let ext = sanitizedExtension(from: finalSource, fallbackFilename: originalFilename)

        let ref = MediaReference(
            sha256: hex,
            fileExtension: ext,
            originalFilename: sanitizeFilename(originalFilename),
            width: width,
            height: height,
            byteSize: sanitizedImageBytes.count
        )

        incrementReferenceCount(for: ref)

        if let key = encryptionKeyForLockedCollection {
            let encOrigTarget = try verifiedVaultChildURL(
                parent: originalsDirectory,
                filename: ref.encryptedRelativeFileName
            )
            if !FileManager.default.fileExists(atPath: encOrigTarget.path) {
                let sealed = try sealMediaBytes(sanitizedImageBytes, sha256: hex, using: key)
                try sealed.write(to: encOrigTarget, options: .atomic)
                Self.applyPlatformFileProtectionIfSupported(at: encOrigTarget)
            }
            let encThumbTarget = try verifiedVaultChildURL(
                parent: thumbnailsDirectory,
                filename: ref.encryptedRelativeThumbnailName
            )
            if !FileManager.default.fileExists(atPath: encThumbTarget.path) {
                try writeDownsampledThumbnail(
                    from: finalSource,
                    to: encThumbTarget,
                    maxPixelSize: 480,
                    sha256: hex,
                    encryptionKey: key
                )
                Self.applyPlatformFileProtectionIfSupported(at: encThumbTarget)
            }
        } else {
            let originalTarget = try verifiedVaultChildURL(
                parent: originalsDirectory,
                filename: ref.relativeFileName
            )
            if !FileManager.default.fileExists(atPath: originalTarget.path) {
                try sanitizedImageBytes.write(to: originalTarget, options: .atomic)
                Self.applyPlatformFileProtectionIfSupported(at: originalTarget)
            }
            let thumbTarget = try verifiedVaultChildURL(
                parent: thumbnailsDirectory,
                filename: ref.relativeThumbnailName
            )
            if !FileManager.default.fileExists(atPath: thumbTarget.path) {
                try writeDownsampledThumbnail(
                    from: finalSource,
                    to: thumbTarget,
                    maxPixelSize: 480,
                    sha256: hex,
                    encryptionKey: nil
                )
                Self.applyPlatformFileProtectionIfSupported(at: thumbTarget)
            }
        }

        return ref
    }

    /// Strips GPS coordinates, camera serials, lens data, and EXIF/TIFF/IPTC/MakerApple dictionaries while preserving orientation, pixels, & safe animation timing.
    public static func stripSensitiveMetadata(from source: CGImageSource, fallbackData: Data) -> Data? {
        let count = CGImageSourceGetCount(source)
        guard count > 0, count <= maxAnimationFrames else { return nil }

        let sourceType = (CGImageSourceGetType(source) as String?) ?? UTType.jpeg.identifier
        let supportedDestTypes = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        let targetType = supportedDestTypes.contains(sourceType) ? sourceType : UTType.png.identifier

        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData, targetType as CFString, count, nil) else {
            return nil
        }

        if let containerProps = CGImageSourceCopyProperties(source, nil) as? [CFString: Any] {
            var cleanContainerProps: [CFString: Any] = [:]
            if let rawGIF = containerProps[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                var cleanGIF: [CFString: Any] = [:]
                if let loopCount = rawGIF[kCGImagePropertyGIFLoopCount] {
                    cleanGIF[kCGImagePropertyGIFLoopCount] = loopCount
                }
                if !cleanGIF.isEmpty {
                    cleanContainerProps[kCGImagePropertyGIFDictionary] = cleanGIF
                }
            }
            if let rawPNG = containerProps[kCGImagePropertyPNGDictionary] as? [CFString: Any] {
                var cleanPNG: [CFString: Any] = [:]
                if let loopCount = rawPNG[kCGImagePropertyAPNGLoopCount] {
                    cleanPNG[kCGImagePropertyAPNGLoopCount] = loopCount
                }
                if !cleanPNG.isEmpty {
                    cleanContainerProps[kCGImagePropertyPNGDictionary] = cleanPNG
                }
            }
            if !cleanContainerProps.isEmpty {
                CGImageDestinationSetProperties(dest, cleanContainerProps as CFDictionary)
            }
        }

        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else {
                return nil
            }
            var cleanProps: [CFString: Any] = [:]
            if let rawProps = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] {
                if let orientation = rawProps[kCGImagePropertyOrientation] {
                    cleanProps[kCGImagePropertyOrientation] = orientation
                }
                if let rawGIF = rawProps[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                    var cleanGIF: [CFString: Any] = [:]
                    if let delay = rawGIF[kCGImagePropertyGIFDelayTime] {
                        cleanGIF[kCGImagePropertyGIFDelayTime] = delay
                    }
                    if let unclamped = rawGIF[kCGImagePropertyGIFUnclampedDelayTime] {
                        cleanGIF[kCGImagePropertyGIFUnclampedDelayTime] = unclamped
                    }
                    if !cleanGIF.isEmpty {
                        cleanProps[kCGImagePropertyGIFDictionary] = cleanGIF
                    }
                }
                if let rawPNG = rawProps[kCGImagePropertyPNGDictionary] as? [CFString: Any] {
                    var cleanPNG: [CFString: Any] = [:]
                    if let delay = rawPNG[kCGImagePropertyAPNGDelayTime] {
                        cleanPNG[kCGImagePropertyAPNGDelayTime] = delay
                    }
                    if let unclamped = rawPNG[kCGImagePropertyAPNGUnclampedDelayTime] {
                        cleanPNG[kCGImagePropertyAPNGUnclampedDelayTime] = unclamped
                    }
                    if !cleanPNG.isEmpty {
                        cleanProps[kCGImagePropertyPNGDictionary] = cleanPNG
                    }
                }
            }
            if count == 1 && (targetType == UTType.jpeg.identifier || targetType == UTType.heic.identifier) {
                cleanProps[kCGImageDestinationLossyCompressionQuality] = 0.92
            }
            CGImageDestinationAddImage(dest, cgImage, cleanProps as CFDictionary)
        }

        guard CGImageDestinationFinalize(dest), outData.length > 0 else {
            return nil
        }
        return outData as Data
    }

    /// Encrypts both Original and Thumbnail files on disk with `AES-256-GCM` (`CURIOENC` header) when a collection is locked.
    public func encryptMediaOnDisk(_ ref: MediaReference, using key: SymmetricKey) throws {
        let orig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
        try encryptMediaFileIfPlaintext(at: orig, sha256: ref.sha256, using: key)
        let thumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        try encryptMediaFileIfPlaintext(at: thumb, sha256: ref.sha256, using: key)
    }

    /// Decrypts Original and Thumbnail files back to standard image files when a collection is permanently unlocked (and unshared with other locked collections).
    public func decryptMediaOnDisk(_ ref: MediaReference, using key: SymmetricKey) throws {
        let orig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
        try decryptMediaFileIfEncrypted(at: orig, sha256: ref.sha256, using: key)
        let thumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        try decryptMediaFileIfEncrypted(at: thumb, sha256: ref.sha256, using: key)
    }

    public func isMediaEncryptedOnDisk(_ ref: MediaReference) -> Bool {
        if let encOrig = try? verifiedVaultChildURL(parent: originalsDirectory, filename: ref.encryptedRelativeFileName),
           FileManager.default.fileExists(atPath: encOrig.path) {
            return true
        }
        guard let orig = try? originalURL(for: ref),
              let handle = try? FileHandle(forReadingFrom: orig) else { return false }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: Self.encryptedFileMagic.count) else { return false }
        return header == Self.encryptedFileMagic
    }

    /// Estimates serialized JSON bytes for a media asset (`thumbnail` + optional `original`) using file metadata only,
    /// avoiding loading image/attachment bytes into RAM while planning multi-page sync batches.
    public func estimatedSyncMediaBytes(
        for ref: MediaReference,
        isLockedDomain: Bool,
        includeOriginals: Bool
    ) -> Int {
        let fm = FileManager.default
        func existingFileSize(_ candidates: [URL?]) -> Int {
            for candidate in candidates.compactMap({ $0 }) {
                if fm.fileExists(atPath: candidate.path),
                   let attrs = try? fm.attributesOfItem(atPath: candidate.path),
                   let size = attrs[.size] as? NSNumber {
                    return max(0, size.intValue)
                }
            }
            return 0
        }

        let plainOrig = try? verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
        let plainThumb = try? verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        let encOrig = try? verifiedVaultChildURL(parent: originalsDirectory, filename: ref.encryptedRelativeFileName)
        let encThumb = try? verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.encryptedRelativeThumbnailName)

        let thumbBytes: Int
        let origBytes: Int
        if isLockedDomain {
            thumbBytes = existingFileSize([encThumb, encOrig, plainThumb, plainOrig])
            origBytes = includeOriginals ? existingFileSize([encOrig, encThumb, plainOrig, plainThumb]) : 0
        } else {
            thumbBytes = existingFileSize([plainThumb, plainOrig])
            origBytes = includeOriginals ? existingFileSize([plainOrig, plainThumb]) : 0
        }
        return ((thumbBytes * 4) / 3) + ((origBytes * 4) / 3) + 384
    }

    /// Loads image bytes from disk, isolating locked (`.cenc`) and unlocked (`<sha256>.<ext>`) domains so shared SHA-256 images
    /// across unlocked and locked collections neither leak plaintext nor fail to render when the vault is locked.
    public func loadImageData(
        for ref: MediaReference,
        preferOriginal: Bool,
        isLockedDomain: Bool? = nil,
        decryptionKey: SymmetricKey?
    ) throws -> Data {
        let fm = FileManager.default
        let plainOrig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
        let plainThumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        let encOrig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.encryptedRelativeFileName)
        let encThumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.encryptedRelativeThumbnailName)

        if isLockedDomain == false {
            let target = preferOriginal
                ? (fm.fileExists(atPath: plainOrig.path) ? plainOrig : plainThumb)
                : (fm.fileExists(atPath: plainThumb.path) ? plainThumb : plainOrig)
            let raw = try Data(contentsOf: target)
            if raw.starts(with: Self.encryptedFileMagic) {
                guard let key = decryptionKey else { throw CurioSecurityError.vaultLocked }
                return try openSealedMediaBytes(raw, sha256: ref.sha256, using: key)
            }
            return raw
        }

        let useEncPartition: Bool = {
            if isLockedDomain == true { return true }
            if preferOriginal {
                return fm.fileExists(atPath: encOrig.path) && !fm.fileExists(atPath: plainOrig.path)
            }
            return fm.fileExists(atPath: encThumb.path) && !fm.fileExists(atPath: plainThumb.path)
        }()

        if useEncPartition {
            let candidates = preferOriginal ? [encOrig, encThumb, plainOrig, plainThumb] : [encThumb, encOrig, plainThumb, plainOrig]
            guard let target = candidates.first(where: { fm.fileExists(atPath: $0.path) }) else {
                throw CocoaError(.fileNoSuchFile)
            }
            let raw = try Data(contentsOf: target)
            guard let key = decryptionKey else {
                throw CurioSecurityError.vaultLocked
            }
            if raw.starts(with: Self.encryptedFileMagic) {
                return try openSealedMediaBytes(raw, sha256: ref.sha256, using: key)
            }
            return raw
        }

        let targetURL = preferOriginal ? try originalURL(for: ref) : try thumbnailURL(for: ref)
        let raw = try Data(contentsOf: targetURL)
        if raw.starts(with: Self.encryptedFileMagic) {
            guard let key = decryptionKey else {
                throw CurioSecurityError.vaultLocked
            }
            return try openSealedMediaBytes(raw, sha256: ref.sha256, using: key)
        }
        return raw
    }

    /// Loads ONLY the authentic original file bytes (`Originals/<sha256>.<ext>` or `<sha256>.cenc`),
    /// never falling back to a JPEG thumbnail. Ideal for PDF rendering, Quick Look, and file export.
    public func loadOriginalOnlyData(
        for ref: MediaReference,
        isLockedDomain: Bool? = nil,
        decryptionKey: SymmetricKey?
    ) throws -> Data {
        let fm = FileManager.default
        let plainOrig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
        let encOrig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.encryptedRelativeFileName)

        if isLockedDomain == true || (!fm.fileExists(atPath: plainOrig.path) && fm.fileExists(atPath: encOrig.path)) {
            let target = fm.fileExists(atPath: encOrig.path) ? encOrig : plainOrig
            guard fm.fileExists(atPath: target.path) else {
                throw CocoaError(.fileNoSuchFile)
            }
            guard let key = decryptionKey else {
                throw CurioSecurityError.vaultLocked
            }
            let raw = try Data(contentsOf: target)
            if raw.starts(with: Self.encryptedFileMagic) {
                return try openSealedMediaBytes(raw, sha256: ref.sha256, using: key)
            }
            return raw
        }

        guard fm.fileExists(atPath: plainOrig.path) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let raw = try Data(contentsOf: plainOrig)
        if raw.starts(with: Self.encryptedFileMagic) {
            guard let key = decryptionKey else {
                throw CurioSecurityError.vaultLocked
            }
            return try openSealedMediaBytes(raw, sha256: ref.sha256, using: key)
        }
        return raw
    }

    /// Loads ONLY the rendered JPEG thumbnail (`Thumbnails/<sha256>_thumb.jpg` or `<sha256>_thumb.cenc`) if one exists,
    /// returning `nil` for non-visual attachments (such as `.csv` or `.zip`) instead of returning raw file bytes.
    public func loadThumbnailOnlyData(
        for ref: MediaReference,
        isLockedDomain: Bool? = nil,
        decryptionKey: SymmetricKey?
    ) throws -> Data? {
        let fm = FileManager.default
        let plainThumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        let encThumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.encryptedRelativeThumbnailName)

        if isLockedDomain == true || (!fm.fileExists(atPath: plainThumb.path) && fm.fileExists(atPath: encThumb.path)) {
            let target = fm.fileExists(atPath: encThumb.path) ? encThumb : plainThumb
            guard fm.fileExists(atPath: target.path) else { return nil }
            guard let key = decryptionKey else {
                throw CurioSecurityError.vaultLocked
            }
            let raw = try Data(contentsOf: target)
            if raw.starts(with: Self.encryptedFileMagic) {
                return try openSealedMediaBytes(raw, sha256: ref.sha256, using: key)
            }
            return raw
        }

        guard fm.fileExists(atPath: plainThumb.path) else { return nil }
        let raw = try Data(contentsOf: plainThumb)
        if raw.starts(with: Self.encryptedFileMagic) {
            guard let key = decryptionKey else {
                throw CurioSecurityError.vaultLocked
            }
            return try openSealedMediaBytes(raw, sha256: ref.sha256, using: key)
        }
        return raw
    }

    /// Ingests a PDF, receipt, manual, spreadsheet, text document, or image into `MediaVault` for `FieldKind.attachment`.
    /// Automatically extracts PDF page counts, Page-1 JPEG thumbnails, selectable PDF text, and offline Apple Vision OCR,
    /// encrypting in memory BEFORE touching disk when `encryptionKeyForLockedCollection != nil`.
    public func ingestAttachmentFile(
        at sourceURL: URL,
        performOCR: Bool = true,
        encryptionKeyForLockedCollection: SymmetricKey? = nil
    ) throws -> MediaReference {
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: sourceURL.path),
           let fileSize = attrs[.size] as? Int,
           fileSize > Self.maxAttachmentBytes {
            throw CurioSecurityError.responseTooLarge(Self.maxAttachmentBytes)
        }
        let rawData = try Data(contentsOf: sourceURL, options: [.mappedIfSafe])
        return try ingestAttachmentData(
            rawData,
            originalFilename: sourceURL.lastPathComponent,
            performOCR: performOCR,
            encryptionKeyForLockedCollection: encryptionKeyForLockedCollection
        )
    }

    public func ingestAttachmentData(
        _ data: Data,
        originalFilename: String,
        performOCR: Bool = true,
        encryptionKeyForLockedCollection: SymmetricKey? = nil
    ) throws -> MediaReference {
        guard !data.isEmpty else {
            throw CurioSecurityError.invalidAttachmentPayload
        }
        guard data.count <= Self.maxAttachmentBytes else {
            throw CurioSecurityError.responseTooLarge(Self.maxAttachmentBytes)
        }

        let cleanDisplayFilename = sanitizeAttachmentFilename(originalFilename)
        let candidateExt = (cleanDisplayFilename as NSString).pathExtension.lowercased()
        let resolvedExt: String
        if AttachmentDocumentOCREngine.hasPDFMagicHeader(data) {
            resolvedExt = "pdf"
        } else if Self.allowedAttachmentExtensions.contains(candidateExt) {
            resolvedExt = candidateExt
        } else if let imgSrc = try? Self.validateUntrustedImageBytes(data) {
            resolvedExt = sanitizedExtension(from: imgSrc, fallbackFilename: cleanDisplayFilename)
        } else {
            throw CurioSecurityError.invalidAttachmentPayload
        }

        if resolvedExt == "pdf" {
            guard let pdf = PDFDocument(data: data), pdf.pageCount > 0 else {
                throw CurioSecurityError.invalidAttachmentPayload
            }
        }

        var finalBytes = data
        var validatedImageSource: CGImageSource? = nil
        if Self.allowedMediaExtensions.contains(resolvedExt) {
            let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
            guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
                throw CurioSecurityError.invalidImagePayload
            }
            _ = try Self.validateImageSourceDimensions(source)
            validatedImageSource = source
            if CurioPrivacyPolicy.shared.stripImageMetadataOnImport,
               let stripped = Self.stripSensitiveMetadata(from: source, fallbackData: data),
               !stripped.isEmpty {
                finalBytes = stripped
                if let reSource = CGImageSourceCreateWithData(stripped as CFData, sourceOptions as CFDictionary) {
                    validatedImageSource = reSource
                }
            }
        }

        let inspection = AttachmentDocumentOCREngine.inspectAttachment(
            data: finalBytes,
            fileExtension: resolvedExt,
            performVisionOCR: performOCR
        )

        let digest = SHA256.hash(data: finalBytes)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let normalizedDisplayFilename: String = {
            if (cleanDisplayFilename as NSString).pathExtension.isEmpty {
                return "\(cleanDisplayFilename).\(resolvedExt)"
            }
            return cleanDisplayFilename
        }()

        let ref = MediaReference(
            sha256: hex,
            fileExtension: resolvedExt,
            originalFilename: normalizedDisplayFilename,
            width: inspection.pixelWidth,
            height: inspection.pixelHeight,
            byteSize: finalBytes.count,
            pageCount: inspection.pageCount,
            extractedOCRText: inspection.extractedText
        )

        let fm = FileManager.default
        if let lockKey = encryptionKeyForLockedCollection {
            let encOriginalDest = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.encryptedRelativeFileName)
            let encThumbDest = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.encryptedRelativeThumbnailName)
            if !fm.fileExists(atPath: encOriginalDest.path) {
                let sealed = try sealMediaBytes(finalBytes, sha256: hex, using: lockKey)
                try sealed.write(to: encOriginalDest, options: .atomic)
                Self.applyPlatformFileProtectionIfSupported(at: encOriginalDest)
            }
            if !fm.fileExists(atPath: encThumbDest.path) {
                if let pdfThumb = inspection.firstPageThumbnailJPEG {
                    let sealedThumb = try sealMediaBytes(pdfThumb, sha256: hex, using: lockKey)
                    try sealedThumb.write(to: encThumbDest, options: .atomic)
                    Self.applyPlatformFileProtectionIfSupported(at: encThumbDest)
                } else if let imgSrc = validatedImageSource {
                    try writeDownsampledThumbnail(
                        from: imgSrc,
                        to: encThumbDest,
                        maxPixelSize: 480,
                        sha256: hex,
                        encryptionKey: lockKey
                    )
                    Self.applyPlatformFileProtectionIfSupported(at: encThumbDest)
                }
            }
        } else {
            let originalDest = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
            let thumbDest = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
            if !fm.fileExists(atPath: originalDest.path) {
                try finalBytes.write(to: originalDest, options: .atomic)
                Self.applyPlatformFileProtectionIfSupported(at: originalDest)
            }
            if !fm.fileExists(atPath: thumbDest.path) {
                if let pdfThumb = inspection.firstPageThumbnailJPEG {
                    try pdfThumb.write(to: thumbDest, options: .atomic)
                    Self.applyPlatformFileProtectionIfSupported(at: thumbDest)
                } else if let imgSrc = validatedImageSource {
                    try writeDownsampledThumbnail(
                        from: imgSrc,
                        to: thumbDest,
                        maxPixelSize: 480,
                        sha256: hex,
                        encryptionKey: nil
                    )
                    Self.applyPlatformFileProtectionIfSupported(at: thumbDest)
                }
            }
        }

        incrementReferenceCount(for: ref)
        return ref
    }

    /// Writes incoming synced media/attachment bytes, validating SHA-256 integrity, safe extensions, and bounds,
    /// and encrypting in memory BEFORE touching disk when `isLockedCollection == true`.
    /// Returns the URLs of newly created files on disk so callers can clean them up if an outer SQLite transaction rolls back (`SEC-18`).
    @discardableResult
    public func writeIncomingSyncedMedia(
        reference ref: MediaReference,
        thumbnailPlaintextBytes: Data?,
        originalPlaintextBytes: Data?,
        isLockedCollection: Bool,
        encryptionKey: SymmetricKey?,
        writeOriginals: Bool
    ) throws -> [URL] {
        let normalizedSHA = ref.sha256.lowercased()
        let normalizedExt = ref.fileExtension.lowercased()
        let isImageExt = Self.allowedMediaExtensions.contains(normalizedExt)
        guard Self.isValidSHA256Hex(normalizedSHA),
              Self.allowedAttachmentExtensions.contains(normalizedExt) else {
            throw CurioSecurityError.invalidImagePayload
        }

        var validatedOrigSource: CGImageSource?
        var generatedPDFThumbBytes: Data?
        if let origBytes = originalPlaintextBytes {
            guard !origBytes.isEmpty, origBytes.count <= Self.maxAttachmentBytes else {
                throw CurioSecurityError.responseTooLarge(Self.maxAttachmentBytes)
            }
            if isImageExt {
                validatedOrigSource = try Self.validateUntrustedImageBytes(origBytes)
            } else if normalizedExt == "pdf" {
                guard let pdf = PDFDocument(data: origBytes), pdf.pageCount > 0 else {
                    throw CurioSecurityError.invalidAttachmentPayload
                }
                if thumbnailPlaintextBytes == nil {
                    generatedPDFThumbBytes = AttachmentDocumentOCREngine.inspectPDF(
                        data: origBytes,
                        performVisionOCR: false
                    ).firstPageThumbnailJPEG
                }
            }
            let actualHex = SHA256.hash(data: origBytes).map { String(format: "%02x", $0) }.joined()
            guard actualHex == normalizedSHA else {
                throw CurioSecurityError.invalidImagePayload
            }
        }
        if let thumbBytes = thumbnailPlaintextBytes {
            _ = try Self.validateUntrustedImageBytes(thumbBytes)
        }

        let effectiveThumbBytes = thumbnailPlaintextBytes ?? generatedPDFThumbBytes
        let safeRef = MediaReference(
            sha256: normalizedSHA,
            fileExtension: normalizedExt,
            originalFilename: sanitizeAttachmentFilename(ref.originalFilename),
            width: ref.width,
            height: ref.height,
            byteSize: ref.byteSize,
            pageCount: ref.pageCount,
            extractedOCRText: ref.extractedOCRText
        )

        let fm = FileManager.default
        var newlyWrittenURLs: [URL] = []
        if isLockedCollection {
            guard let key = encryptionKey else {
                throw CurioSecurityError.vaultLocked
            }
            incrementReferenceCount(for: safeRef)
            let encThumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: safeRef.encryptedRelativeThumbnailName)
            if let thumbBytes = effectiveThumbBytes {
                if !fm.fileExists(atPath: encThumb.path) {
                    let sealed = try sealMediaBytes(thumbBytes, sha256: normalizedSHA, using: key)
                    try sealed.write(to: encThumb, options: .atomic)
                    Self.applyPlatformFileProtectionIfSupported(at: encThumb)
                    newlyWrittenURLs.append(encThumb)
                }
            }
            if writeOriginals, let origBytes = originalPlaintextBytes {
                let encOrig = try verifiedVaultChildURL(parent: originalsDirectory, filename: safeRef.encryptedRelativeFileName)
                if !fm.fileExists(atPath: encOrig.path) {
                    let sealed = try sealMediaBytes(origBytes, sha256: normalizedSHA, using: key)
                    try sealed.write(to: encOrig, options: .atomic)
                    Self.applyPlatformFileProtectionIfSupported(at: encOrig)
                    newlyWrittenURLs.append(encOrig)
                }
                if effectiveThumbBytes == nil,
                   let origSrc = validatedOrigSource,
                   !fm.fileExists(atPath: encThumb.path) {
                    try writeDownsampledThumbnail(
                        from: origSrc,
                        to: encThumb,
                        maxPixelSize: 480,
                        sha256: normalizedSHA,
                        encryptionKey: key
                    )
                    Self.applyPlatformFileProtectionIfSupported(at: encThumb)
                    newlyWrittenURLs.append(encThumb)
                }
            }
        } else {
            incrementReferenceCount(for: safeRef)
            let plainThumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: safeRef.relativeThumbnailName)
            if let thumbBytes = effectiveThumbBytes {
                if !fm.fileExists(atPath: plainThumb.path) {
                    try thumbBytes.write(to: plainThumb, options: .atomic)
                    Self.applyPlatformFileProtectionIfSupported(at: plainThumb)
                    newlyWrittenURLs.append(plainThumb)
                }
            }
            if writeOriginals, let origBytes = originalPlaintextBytes {
                let plainOrig = try verifiedVaultChildURL(parent: originalsDirectory, filename: safeRef.relativeFileName)
                if !fm.fileExists(atPath: plainOrig.path) {
                    try origBytes.write(to: plainOrig, options: .atomic)
                    Self.applyPlatformFileProtectionIfSupported(at: plainOrig)
                    newlyWrittenURLs.append(plainOrig)
                }
                if effectiveThumbBytes == nil,
                   let origSrc = validatedOrigSource,
                   !fm.fileExists(atPath: plainThumb.path) {
                    try writeDownsampledThumbnail(
                        from: origSrc,
                        to: plainThumb,
                        maxPixelSize: 480,
                        sha256: normalizedSHA,
                        encryptionKey: nil
                    )
                    Self.applyPlatformFileProtectionIfSupported(at: plainThumb)
                    newlyWrittenURLs.append(plainThumb)
                }
            }
        }
        return newlyWrittenURLs
    }

    /// Reconciles `.cenc` (locked) vs. `<sha256>.<ext>` (unlocked) media files across all `.media` and `.group([.media])` values,
    /// preserving independent encrypted + plaintext copies whenever a SHA-256 is referenced in both locked and unlocked collections,
    /// and securely wiping orphaned media files when `removeOrphanedFiles == true` (enabled by default).
    public func reconcileEncryptionDomains(
        collections: [CollectionSchema],
        documents: [DocumentRecord],
        key: SymmetricKey?,
        removeOrphanedFiles: Bool = true
    ) {
        let lockedColIDs = Set(collections.filter(\.isLocked).map(\.id))
        var lockedRefs: [String: MediaReference] = [:]
        var unlockedRefs: [String: MediaReference] = [:]
        var exactCountsBySHA: [String: Int] = [:]

        func record(_ ref: MediaReference, inLocked: Bool) {
            let lowerSHA = ref.sha256.lowercased()
            exactCountsBySHA[lowerSHA, default: 0] += 1
            if inLocked {
                lockedRefs[lowerSHA] = ref
            } else {
                unlockedRefs[lowerSHA] = ref
            }
        }

        for doc in documents {
            let inLocked = lockedColIDs.contains(doc.collectionID)
            if let banner = doc.coverBanner {
                record(banner, inLocked: inLocked)
            }
            for val in doc.values.values {
                switch val {
                case .media(let ref):
                    record(ref, inLocked: inLocked)
                case .group(let items):
                    for item in items {
                        if case .media(let ref) = item {
                            record(ref, inLocked: inLocked)
                        }
                    }
                default:
                    break
                }
            }
        }

        let allLockedCollectionsHydrated = lockedColIDs.isEmpty || key != nil
        if allLockedCollectionsHydrated {
            refCountLock.lock()
            activeIngestCountsBySHA = exactCountsBySHA
            refCountLock.unlock()
        }

        let fm = FileManager.default
        let allSHAs = Set(lockedRefs.keys).union(unlockedRefs.keys)

        for sha in allSHAs {
            let ref = lockedRefs[sha] ?? unlockedRefs[sha]!
            let needsLocked = lockedRefs[sha] != nil
            let needsUnlocked = unlockedRefs[sha] != nil

            guard let plainOrig = try? verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName),
                  let plainThumb = try? verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName),
                  let encOrig = try? verifiedVaultChildURL(parent: originalsDirectory, filename: ref.encryptedRelativeFileName),
                  let encThumb = try? verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.encryptedRelativeThumbnailName) else {
                continue
            }

            if needsLocked, let key {
                if !fm.fileExists(atPath: encOrig.path), fm.fileExists(atPath: plainOrig.path),
                   let raw = try? Data(contentsOf: plainOrig) {
                    if raw.starts(with: Self.encryptedFileMagic) {
                        try? raw.write(to: encOrig, options: .atomic)
                    } else if let sealed = try? sealMediaBytes(raw, sha256: sha, using: key) {
                        try? sealed.write(to: encOrig, options: .atomic)
                    }
                    Self.applyPlatformFileProtectionIfSupported(at: encOrig)
                }
                if !fm.fileExists(atPath: encThumb.path), fm.fileExists(atPath: plainThumb.path),
                   let raw = try? Data(contentsOf: plainThumb) {
                    if raw.starts(with: Self.encryptedFileMagic) {
                        try? raw.write(to: encThumb, options: .atomic)
                    } else if let sealed = try? sealMediaBytes(raw, sha256: sha, using: key) {
                        try? sealed.write(to: encThumb, options: .atomic)
                    }
                    Self.applyPlatformFileProtectionIfSupported(at: encThumb)
                }
            }

            if needsUnlocked {
                // Ensure plaintext `<sha256>.<ext>` & `<sha256>_thumb.jpg` exist (decrypting from `.cenc` or legacy `CURIOENC` if needed)
                if let key {
                    if fm.fileExists(atPath: plainOrig.path),
                       let raw = try? Data(contentsOf: plainOrig),
                       raw.starts(with: Self.encryptedFileMagic),
                       let clear = try? openSealedMediaBytes(raw, sha256: sha, using: key) {
                        try? clear.write(to: plainOrig, options: .atomic)
                    } else if !fm.fileExists(atPath: plainOrig.path),
                              fm.fileExists(atPath: encOrig.path),
                              let raw = try? Data(contentsOf: encOrig),
                              let clear = try? openSealedMediaBytes(raw, sha256: sha, using: key) {
                        try? clear.write(to: plainOrig, options: .atomic)
                    }

                    if fm.fileExists(atPath: plainThumb.path),
                       let raw = try? Data(contentsOf: plainThumb),
                       raw.starts(with: Self.encryptedFileMagic),
                       let clear = try? openSealedMediaBytes(raw, sha256: sha, using: key) {
                        try? clear.write(to: plainThumb, options: .atomic)
                    } else if !fm.fileExists(atPath: plainThumb.path),
                              fm.fileExists(atPath: encThumb.path),
                              let raw = try? Data(contentsOf: encThumb),
                              let clear = try? openSealedMediaBytes(raw, sha256: sha, using: key) {
                        try? clear.write(to: plainThumb, options: .atomic)
                    }
                }
            } else if needsLocked && fm.fileExists(atPath: encOrig.path) {
                // Referenced ONLY in locked collections: securely wipe any plaintext original/thumbnail copy!
                try? zeroAndRemoveFileIfExists(at: plainOrig)
                try? zeroAndRemoveFileIfExists(at: plainThumb)
            }

            if !needsLocked && needsUnlocked && fm.fileExists(atPath: plainOrig.path) && allLockedCollectionsHydrated {
                try? zeroAndRemoveFileIfExists(at: encOrig)
                try? zeroAndRemoveFileIfExists(at: encThumb)
            }
        }

        if removeOrphanedFiles && allLockedCollectionsHydrated {
            for dir in [originalsDirectory, thumbnailsDirectory] {
                guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
                for fileURL in files {
                    let leaf = fileURL.lastPathComponent
                    if leaf.hasPrefix(".") { continue }
                    let shaPrefix = (leaf
                        .replacingOccurrences(of: "_thumb.cenc", with: "")
                        .replacingOccurrences(of: "_thumb.jpg", with: "")
                        .components(separatedBy: ".").first ?? "")
                        .lowercased()
                    if shaPrefix.count == 64 && !allSHAs.contains(shaPrefix) {
                        try? zeroAndRemoveFileIfExists(at: fileURL)
                    }
                }
            }
        }
    }

    public func originalURL(for ref: MediaReference) throws -> URL {
        try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
    }

    public func thumbnailURL(for ref: MediaReference) throws -> URL {
        let thumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        if FileManager.default.fileExists(atPath: thumb.path) {
            return thumb
        }
        return try originalURL(for: ref)
    }

    public func deleteMediaIfUnreferenced(_ ref: MediaReference, activeSHA256Set: Set<String>) throws {
        let lowerSHA = ref.sha256.lowercased()
        let lowerActive = Set(activeSHA256Set.map { $0.lowercased() })
        guard !lowerActive.contains(lowerSHA) else { return }
        refCountLock.lock()
        activeIngestCountsBySHA.removeValue(forKey: lowerSHA)
        refCountLock.unlock()
        try forceZeroAndRemoveMediaFiles(for: ref)
    }

    public func deleteUnreferencedMedia(_ ref: MediaReference) throws {
        try verifyOwnershipMarker()
        let key = ref.sha256.lowercased()
        var shouldDeleteFiles = true
        refCountLock.lock()
        if let count = activeIngestCountsBySHA[key] {
            if count > 1 {
                activeIngestCountsBySHA[key] = count - 1
                shouldDeleteFiles = false
            } else {
                activeIngestCountsBySHA.removeValue(forKey: key)
                shouldDeleteFiles = true
            }
        }
        refCountLock.unlock()
        guard shouldDeleteFiles else { return }
        try forceZeroAndRemoveMediaFiles(for: ref)
    }

    private func forceZeroAndRemoveMediaFiles(for ref: MediaReference) throws {
        try verifyOwnershipMarker()
        let orig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.relativeFileName)
        let thumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.relativeThumbnailName)
        let encOrig = try verifiedVaultChildURL(parent: originalsDirectory, filename: ref.encryptedRelativeFileName)
        let encThumb = try verifiedVaultChildURL(parent: thumbnailsDirectory, filename: ref.encryptedRelativeThumbnailName)
        try zeroAndRemoveFileIfExists(at: orig)
        try zeroAndRemoveFileIfExists(at: thumb)
        try zeroAndRemoveFileIfExists(at: encOrig)
        try zeroAndRemoveFileIfExists(at: encThumb)
    }

    /// Enforces `/security-and-hardening` derived-path rules:
    /// 1. Ownership marker present before write/delete
    /// 2. Symlinks resolved on parent & target
    /// 3. Strictly under `rootDirectory` at depth >= 2 (`Originals/<file>` or `Thumbnails/<file>`)
    public func verifiedVaultChildURL(parent: URL, filename: String) throws -> URL {
        try verifyOwnershipMarker()
        let cleanLeaf = (filename as NSString).lastPathComponent
        guard cleanLeaf == filename,
              !cleanLeaf.isEmpty,
              cleanLeaf != ".",
              cleanLeaf != "..",
              !cleanLeaf.contains("/") else {
            throw CurioSecurityError.pathOutsideAllowlistedVault(filename)
        }

        let resolvedParent = parent.resolvingSymlinksInPath().standardizedFileURL
        let candidate = resolvedParent.appendingPathComponent(cleanLeaf, isDirectory: false)
        let resolvedCandidate: URL
        if FileManager.default.fileExists(atPath: candidate.path) {
            resolvedCandidate = candidate.resolvingSymlinksInPath().standardizedFileURL
        } else {
            resolvedCandidate = candidate.standardizedFileURL
        }

        let rootComponents = rootDirectory.pathComponents
        let targetComponents = resolvedCandidate.pathComponents
        guard targetComponents.count >= rootComponents.count + 2,
              Array(targetComponents.prefix(rootComponents.count)) == rootComponents else {
            throw CurioSecurityError.pathOutsideAllowlistedVault(resolvedCandidate.path)
        }
        return resolvedCandidate
    }

    private func verifyOwnershipMarker() throws {
        let markerURL = rootDirectory.appendingPathComponent(markerFilename)
        guard FileManager.default.fileExists(atPath: markerURL.path) else {
            throw CurioSecurityError.missingVaultOwnershipMarker
        }
    }

    private func sealMediaBytes(_ plainBytes: Data, sha256: String, using key: SymmetricKey) throws -> Data {
        let aad = Data("curio.media.v1:\(sha256)".utf8)
        let sealed = try AES.GCM.seal(plainBytes, using: key, authenticating: aad)
        guard let combined = sealed.combined else {
            throw CurioSecurityError.encryptionFailed
        }
        var out = Data()
        out.reserveCapacity(Self.encryptedFileMagic.count + combined.count)
        out.append(Self.encryptedFileMagic)
        out.append(combined)
        return out
    }

    private func openSealedMediaBytes(_ fileBytes: Data, sha256: String, using key: SymmetricKey) throws -> Data {
        guard fileBytes.count > Self.encryptedFileMagic.count + 28,
              fileBytes.starts(with: Self.encryptedFileMagic) else {
            throw CurioSecurityError.decryptionFailed
        }
        let combined = fileBytes.dropFirst(Self.encryptedFileMagic.count)
        let aad = Data("curio.media.v1:\(sha256)".utf8)
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw CurioSecurityError.decryptionFailed
        }
    }

    private func encryptMediaFileIfPlaintext(at url: URL, sha256: String, using key: SymmetricKey) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let existing = try Data(contentsOf: url)
        guard !existing.starts(with: Self.encryptedFileMagic) else { return }
        let sealed = try sealMediaBytes(existing, sha256: sha256, using: key)
        overwriteWithZeroesBestEffort(at: url, byteCount: existing.count)
        try sealed.write(to: url, options: .atomic)
    }

    private func decryptMediaFileIfEncrypted(at url: URL, sha256: String, using key: SymmetricKey) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let existing = try Data(contentsOf: url)
        guard existing.starts(with: Self.encryptedFileMagic) else { return }
        let plain = try openSealedMediaBytes(existing, sha256: sha256, using: key)
        try plain.write(to: url, options: .atomic)
    }

    private func zeroAndRemoveFileIfExists(at url: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        if let size = (try? fm.attributesOfItem(atPath: url.path)[.size] as? Int), size > 0 {
            overwriteWithZeroesBestEffort(at: url, byteCount: min(size, Self.maxAttachmentBytes))
        }
        try fm.removeItem(at: url)
    }

    private func overwriteWithZeroesBestEffort(at url: URL, byteCount: Int) {
        guard byteCount > 0, let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        let chunk = Data(repeating: 0, count: min(byteCount, 65_536))
        var remaining = byteCount
        while remaining > 0 {
            let step = min(remaining, chunk.count)
            try? handle.write(contentsOf: step == chunk.count ? chunk : chunk.prefix(step))
            remaining -= step
        }
        try? handle.synchronize()
    }

    private func writeDownsampledThumbnail(
        from source: CGImageSource,
        to destination: URL,
        maxPixelSize: Int,
        sha256: String,
        encryptionKey: SymmetricKey?
    ) throws {
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return
        }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return
        }
        let encodeProps: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.84]
        CGImageDestinationAddImage(dest, cgThumb, encodeProps as CFDictionary)
        if CGImageDestinationFinalize(dest) {
            let thumbBytes = mutableData as Data
            if let key = encryptionKey {
                let sealed = try sealMediaBytes(thumbBytes, sha256: sha256, using: key)
                try sealed.write(to: destination, options: .atomic)
            } else {
                try thumbBytes.write(to: destination, options: .atomic)
            }
        }
    }

    private func sanitizedExtension(from source: CGImageSource, fallbackFilename: String) -> String {
        if let uti = CGImageSourceGetType(source) as String?,
           let utType = UTType(uti),
           let preferred = utType.preferredFilenameExtension?.lowercased() {
            return preferred
        }
        let ext = (fallbackFilename as NSString).pathExtension.lowercased()
        let allowed: Set<String> = ["jpg", "jpeg", "png", "webp", "heic", "gif", "tiff"]
        return allowed.contains(ext) ? ext : "jpg"
    }

    private func sanitizeFilename(_ raw: String) -> String {
        let leaf = (raw as NSString).lastPathComponent
        let cleaned = leaf.replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
        return cleaned.isEmpty ? "cover.jpg" : String(cleaned.prefix(120))
    }

    private func sanitizeAttachmentFilename(_ raw: String) -> String {
        let leaf = (raw as NSString).lastPathComponent
        let cleaned = leaf
            .replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return cleaned.isEmpty ? "attachment.pdf" : String(cleaned.prefix(140))
    }
}
