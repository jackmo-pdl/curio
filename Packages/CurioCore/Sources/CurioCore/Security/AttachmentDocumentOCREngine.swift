import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

// MARK: - Attachment Document Inspection, PDF Thumbnailing, Multi-Page PDF Compiler & On-Device Vision OCR

/// Pure cross-platform (`0` AppKit/UIKit imports) PDF/document text extraction, first-page thumbnail renderer,
/// multi-page camera scan PDF compiler, and offline Apple Vision (`VNRecognizeTextRequest`) OCR pipeline.
public enum AttachmentDocumentOCREngine {
    public static let maxIndexedCharacters = 32_768
    public static let maxEmbeddedTextPDFPages = 30
    public static let maxVisionOCRPDFPages = 8

    public struct ExtractionResult: Sendable, Hashable {
        public var pageCount: Int?
        public var extractedText: String?
        public var firstPageThumbnailJPEG: Data?
        public var pixelWidth: Int
        public var pixelHeight: Int

        public init(
            pageCount: Int? = nil,
            extractedText: String? = nil,
            firstPageThumbnailJPEG: Data? = nil,
            pixelWidth: Int = 0,
            pixelHeight: Int = 0
        ) {
            self.pageCount = pageCount
            self.extractedText = extractedText
            self.firstPageThumbnailJPEG = firstPageThumbnailJPEG
            self.pixelWidth = pixelWidth
            self.pixelHeight = pixelHeight
        }
    }

    private static let plainTextExtensions: Set<String> = [
        "txt", "md", "markdown", "csv", "tsv", "json", "xml", "yaml", "yml", "ics", "vcf", "html", "htm"
    ]

    /// Inspects an incoming attachment payload completely offline on-device:
    /// - For PDFs: counts pages, renders Page 1 to a crisp 480px JPEG thumbnail, extracts selectable PDF text,
    ///   and runs Apple Vision OCR (`VNRecognizeTextRequest`) on scanned/image-only pages.
    /// - For Images: runs Apple Vision OCR when `performVisionOCR == true`.
    /// - For Plain-Text documents: extracts a normalized UTF-8 searchable prefix.
    public static func inspectAttachment(
        data: Data,
        fileExtension: String,
        performVisionOCR: Bool = true
    ) -> ExtractionResult {
        let ext = fileExtension.lowercased()
        if ext == "pdf" || hasPDFMagicHeader(data) {
            return inspectPDF(data: data, performVisionOCR: performVisionOCR)
        }
        if MediaVault.allowedMediaExtensions.contains(ext) {
            return inspectImage(data: data, performVisionOCR: performVisionOCR)
        }
        if plainTextExtensions.contains(ext) {
            let text = extractNormalizedPlainText(from: data)
            return ExtractionResult(pageCount: nil, extractedText: text, firstPageThumbnailJPEG: nil)
        }
        return ExtractionResult()
    }

    public static func hasPDFMagicHeader(_ data: Data) -> Bool {
        guard data.count >= 5 else { return false }
        let prefix = data.prefix(1024)
        return prefix.range(of: Data("%PDF-".utf8)) != nil
    }

    // MARK: - PDF Inspection, Page-1 Thumbnailing & Hybrid PDFKit + Vision OCR

    public static func inspectPDF(data: Data, performVisionOCR: Bool = true) -> ExtractionResult {
        guard let pdf = PDFDocument(data: data), pdf.pageCount > 0 else {
            return ExtractionResult()
        }

        let totalPages = pdf.pageCount
        var thumbJPEG: Data? = nil
        var firstW = 0
        var firstH = 0

        if let firstPage = pdf.page(at: 0) {
            let box = firstPage.bounds(for: .mediaBox)
            firstW = max(0, Int(box.width.rounded()))
            firstH = max(0, Int(box.height.rounded()))
            if let cgThumb = renderPDFPageToCGImage(firstPage, maxPixelDimension: 480) {
                thumbJPEG = encodeJPEG(cgThumb, quality: 0.86)
            }
        }

        var chunks: [String] = []
        var accumulatedCount = 0
        let inspectLimit = min(totalPages, maxEmbeddedTextPDFPages)

        for pageIndex in 0..<inspectLimit {
            guard accumulatedCount < maxIndexedCharacters,
                  let page = pdf.page(at: pageIndex) else { break }

            let embedded = normalizeSearchWhitespace(page.string ?? "")
            if embedded.count >= 24 {
                chunks.append(embedded)
                accumulatedCount += embedded.count + 1
            } else if performVisionOCR && pageIndex < maxVisionOCRPDFPages {
                if let pageImage = renderPDFPageToCGImage(page, maxPixelDimension: 1400),
                   let ocrText = recognizeTextViaVision(in: pageImage),
                   !ocrText.isEmpty {
                    let merged = embedded.isEmpty ? ocrText : "\(embedded) \(ocrText)"
                    chunks.append(merged)
                    accumulatedCount += merged.count + 1
                } else if !embedded.isEmpty {
                    chunks.append(embedded)
                    accumulatedCount += embedded.count + 1
                }
            } else if !embedded.isEmpty {
                chunks.append(embedded)
                accumulatedCount += embedded.count + 1
            }
        }

        let combined = clampIndexedText(chunks.joined(separator: "\n"))
        return ExtractionResult(
            pageCount: totalPages,
            extractedText: combined,
            firstPageThumbnailJPEG: thumbJPEG,
            pixelWidth: firstW,
            pixelHeight: firstH
        )
    }

    public static func renderPDFPageToCGImage(_ page: PDFPage, maxPixelDimension: CGFloat) -> CGImage? {
        let mediaBounds = page.bounds(for: .mediaBox)
        let rawW = max(1.0, mediaBounds.width)
        let rawH = max(1.0, mediaBounds.height)
        let scale = min(maxPixelDimension / max(rawW, rawH), 2.5)
        let pixelW = max(1, Int((rawW * scale).rounded()))
        let pixelH = max(1, Int((rawH * scale).rounded()))

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: pixelW,
                  height: pixelH,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else {
            return nil
        }

        ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(pixelW), height: CGFloat(pixelH)))
        ctx.interpolationQuality = .high
        ctx.saveGState()
        ctx.scaleBy(x: CGFloat(pixelW) / rawW, y: CGFloat(pixelH) / rawH)
        ctx.translateBy(x: -mediaBounds.origin.x, y: -mediaBounds.origin.y)
        page.draw(with: .mediaBox, to: ctx)
        ctx.restoreGState()
        return ctx.makeImage()
    }

    // MARK: - Image OCR & Plain-Text Extraction

    private static func inspectImage(data: Data, performVisionOCR: Bool) -> ExtractionResult {
        let opts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let src = CGImageSourceCreateWithData(data as CFData, opts as CFDictionary),
              let cgImage = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return ExtractionResult()
        }
        let ocr = performVisionOCR ? recognizeTextViaVision(in: cgImage) : nil
        return ExtractionResult(
            pageCount: nil,
            extractedText: clampIndexedText(ocr ?? ""),
            firstPageThumbnailJPEG: nil,
            pixelWidth: cgImage.width,
            pixelHeight: cgImage.height
        )
    }

    public static func recognizeTextViaVision(in cgImage: CGImage) -> String? {
        var collectedLines: [String] = []
        let request = VNRecognizeTextRequest { req, _ in
            guard let observations = req.results as? [VNRecognizedTextObservation] else { return }
            for observation in observations {
                if let top = observation.topCandidates(1).first {
                    let trimmed = top.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        collectedLines.append(trimmed)
                    }
                }
            }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }

        let joined = normalizeSearchWhitespace(collectedLines.joined(separator: "\n"))
        return joined.isEmpty ? nil : joined
    }

    private static func extractNormalizedPlainText(from data: Data) -> String? {
        let prefixData = data.prefix(maxIndexedCharacters * 3)
        let decoded = String(decoding: prefixData, as: UTF8.self)
        let cleaned = normalizeSearchWhitespace(decoded.replacingOccurrences(of: "\0", with: " "))
        return clampIndexedText(cleaned)
    }

    // MARK: - Multi-Page Camera Scan -> Searchable PDF Compiler

    /// Compiles one or more scanned page images (JPEG/PNG/HEIC bytes from `VNDocumentCameraViewController` or macOS scan import)
    /// into a clean multi-page PDF document ready for `MediaVault.ingestAttachmentData`.
    public static func compileScannedPagesToPDF(pageImageDatas: [Data]) throws -> Data {
        guard !pageImageDatas.isEmpty else {
            throw CurioSecurityError.invalidImagePayload
        }

        let opts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        var decodedPages: [CGImage] = []
        decodedPages.reserveCapacity(pageImageDatas.count)

        for raw in pageImageDatas {
            guard !raw.isEmpty,
                  let src = CGImageSourceCreateWithData(raw as CFData, opts as CFDictionary),
                  let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
                  img.width > 0, img.height > 0 else {
                continue
            }
            decodedPages.append(img)
        }

        guard !decodedPages.isEmpty else {
            throw CurioSecurityError.invalidImagePayload
        }

        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData) else {
            throw CurioSecurityError.invalidImagePayload
        }

        var defaultBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let pdfCtx = CGContext(consumer: consumer, mediaBox: &defaultBox, nil) else {
            throw CurioSecurityError.invalidImagePayload
        }

        for cgImage in decodedPages {
            let aspect = CGFloat(cgImage.height) / max(1.0, CGFloat(cgImage.width))
            let pageWidth: CGFloat = 612.0
            let pageHeight = min(max(396.0, (pageWidth * aspect).rounded()), 1440.0)
            var boxRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
            let boxData = Data(bytes: &boxRect, count: MemoryLayout<CGRect>.size) as CFData
            pdfCtx.beginPDFPage([kCGPDFContextMediaBox: boxData] as CFDictionary)
            pdfCtx.interpolationQuality = .high
            pdfCtx.draw(cgImage, in: boxRect)
            pdfCtx.endPDFPage()
        }

        pdfCtx.closePDF()
        guard pdfData.length > 0 else {
            throw CurioSecurityError.invalidImagePayload
        }
        return pdfData as Data
    }

    // MARK: - Clean Vector PDF Generator (Showcase & Test Fixtures)

    /// Generates a compact, genuine vector PDF with selectable text layers using CoreGraphics + CoreText (`0` UI imports).
    public static func generateVectorDocumentPDF(
        title: String,
        subtitle: String? = nil,
        lines: [String]
    ) -> Data {
        let out = NSMutableData()
        guard let consumer = CGDataConsumer(data: out as CFMutableData) else { return Data() }
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return Data() }

        var boxCopy = mediaBox
        let boxData = Data(bytes: &boxCopy, count: MemoryLayout<CGRect>.size) as CFData
        ctx.beginPDFPage([kCGPDFContextMediaBox: boxData] as CFDictionary)

        ctx.setFillColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1.0)
        ctx.fill(CGRect(x: 40, y: 696, width: 532, height: 56))

        let titleFont = CTFontCreateWithName("Helvetica-Bold" as CFString, 18.0, nil)
        let subFont = CTFontCreateWithName("Helvetica" as CFString, 11.5, nil)
        let bodyFont = CTFontCreateWithName("Helvetica" as CFString, 12.0, nil)

        drawTextLine(title, font: titleFont, gray: 0.08, x: 56, y: 726, in: ctx)
        if let subtitle, !subtitle.isEmpty {
            drawTextLine(subtitle, font: subFont, gray: 0.36, x: 56, y: 707, in: ctx)
        }

        var cursorY: CGFloat = 660
        for line in lines {
            if cursorY < 56 { break }
            if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                drawTextLine(line, font: bodyFont, gray: 0.14, x: 56, y: cursorY, in: ctx)
            }
            cursorY -= 22
        }

        ctx.endPDFPage()
        ctx.closePDF()
        return out as Data
    }

    private static func drawTextLine(
        _ text: String,
        font: CTFont,
        gray: CGFloat,
        x: CGFloat,
        y: CGFloat,
        in ctx: CGContext
    ) {
        let color = CGColor(gray: gray, alpha: 1.0)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: color
        ]
        guard let attrStr = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary) else { return }
        let ctLine = CTLineCreateWithAttributedString(attrStr)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()
    }

    // MARK: - Formatting & JPEG Encoding Helpers

    private static func encodeJPEG(_ cgImage: CGImage, quality: Double) -> Data? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            out,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(dest), out.length > 0 else { return nil }
        return out as Data
    }

    private static func normalizeSearchWhitespace(_ raw: String) -> String {
        raw.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func clampIndexedText(_ normalized: String) -> String? {
        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.count <= maxIndexedCharacters {
            return trimmed
        }
        return String(trimmed.prefix(maxIndexedCharacters))
    }
}
