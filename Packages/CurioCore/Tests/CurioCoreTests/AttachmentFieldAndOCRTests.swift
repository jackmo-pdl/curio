import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PDFKit
import SQLite3
import Testing
import UniformTypeIdentifiers
@testable import CurioCore

@Suite("Item 3B: First-Class File / PDF Attachment Field & Vision OCR FTS5 Suite")
struct AttachmentFieldAndOCRTests {

    private static func makeTempDir(prefix: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
    }

    /// Renders high-contrast printed text onto a white raster JPEG image (zero selectable PDF text layer)
    /// so we can deterministically verify offline Apple Vision `VNRecognizeTextRequest` OCR.
    private static func makePrintedTextScanJPEG(
        headline: String,
        bodyLine: String,
        width: Int = 900,
        height: Int = 520
    ) throws -> Data {
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        let ctx = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: cs,
                bitmapInfo: bitmapInfo
            )
        )

        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let drawLine: (String, CGFloat, CGFloat) -> Void = { text, fontSize, y in
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
            let attrs: [CFString: Any] = [
                kCTFontAttributeName: font,
                kCTForegroundColorFromContextAttributeName: true
            ]
            if let attrStr = CFAttributedStringCreate(
                kCFAllocatorDefault,
                text as CFString,
                attrs as CFDictionary
            ) {
                let ctLine = CTLineCreateWithAttributedString(attrStr)
                ctx.saveGState()
                ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
                ctx.textMatrix = .identity
                ctx.textPosition = CGPoint(x: 64, y: y)
                CTLineDraw(ctLine, ctx)
                ctx.restoreGState()
            }
        }

        drawLine(headline, 48, CGFloat(height) - 150)
        drawLine(bodyLine, 38, CGFloat(height) - 250)

        let cgImage = try #require(ctx.makeImage())
        let out = NSMutableData()
        let dest = try #require(
            CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil)
        )
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.92]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    @Test("FieldKind.attachment registers as the 27th field type across catalog, group items, and MediaReference metadata")
    func attachmentFieldCatalogAndMetadata() {
        #expect(FieldKind.allCases.count == 27)
        #expect(FieldKind.allFieldsCatalogOrder.count == 27)
        #expect(FieldKind.allFieldsCatalogOrder.contains(.attachment))
        #expect(FieldKind.allowedGroupItemKinds.contains(.attachment))

        #expect(FieldKind.attachment.displayName == "File / PDF")
        #expect(FieldKind.attachment.symbolName == "paperclip")
        #expect(FieldKind.attachment.needsFieldsCatalogInfoButton == true)

        let pdfRef = MediaReference(
            sha256: String(repeating: "a", count: 64),
            fileExtension: "pdf",
            originalFilename: "Warranty-2026.pdf",
            byteSize: 245_760,
            pageCount: 3,
            extractedOCRText: "AppleCare+ Serial C02ZQ1"
        )
        #expect(pdfRef.isPDF == true)
        #expect(pdfRef.isImageAsset == false)
        #expect(pdfRef.attachmentSymbolName == "doc.richtext")
        #expect(pdfRef.attachmentMetadataSubtitle.contains("PDF"))
        #expect(pdfRef.attachmentMetadataSubtitle.contains("3 pages"))
        #expect(!pdfRef.attachmentMetadataSubtitle.contains("·"))
        #expect(!pdfRef.attachmentMetadataSubtitle.contains("•"))

        let attachmentField = FieldDefinition(
            collectionID: UUID(),
            name: "Receipt",
            kind: .attachment,
            sortOrder: 1
        )
        let val = FieldValue.media(pdfRef)
        #expect(val.formatted(for: attachmentField) == "Warranty-2026.pdf")
        #expect(val.fullTextSearchableString.contains("Warranty-2026.pdf"))
        #expect(val.fullTextSearchableString.contains("AppleCare+ Serial C02ZQ1"))
    }

    @Test("Vector PDF attachment ingestion generates Page-1 thumbnail, extracts embedded text, and indexes into SQLite FTS5")
    @MainActor
    func vectorPDFIngestionThumbnailAndFTSSearch() throws {
        let root = Self.makeTempDir(prefix: "CurioAttachPDF")
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: InMemorySecretStore())
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Home Inventory", isLocked: false, scheduleSync: false)
        let pdfField = try store.shortcutsUpsertField(in: col.id, name: "Receipt PDF", kind: .attachment)

        let pdfData = AttachmentDocumentOCREngine.generateVectorDocumentPDF(
            title: "B&H Photo Video Invoice",
            subtitle: "Invoice INV-2026-PHOTON-88421",
            lines: [
                "Item: Fujifilm X100VI Digital Camera",
                "Extended Warranty Token: WARRANTY-OMEGA-7731",
                "Total Paid: $1,599.00"
            ]
        )

        let mediaRef = try store.ingestAttachmentData(
            pdfData,
            filename: "BH-Invoice-88421.pdf",
            for: col.id,
            performOCR: true
        )

        #expect(mediaRef.isPDF == true)
        #expect(mediaRef.pageCount == 1)
        #expect(mediaRef.byteSize == pdfData.count)
        let extracted = try #require(mediaRef.extractedOCRText)
        #expect(extracted.contains("INV-2026-PHOTON-88421"))
        #expect(extracted.contains("WARRANTY-OMEGA-7731"))

        let loadedOriginal = try store.mediaVault.loadOriginalOnlyData(
            for: mediaRef,
            isLockedDomain: false,
            decryptionKey: nil
        )
        #expect(loadedOriginal == pdfData)
        #expect(PDFDocument(data: loadedOriginal)?.pageCount == 1)

        let thumbData = try #require(
            try store.mediaVault.loadThumbnailOnlyData(
                for: mediaRef,
                isLockedDomain: false,
                decryptionKey: nil
            )
        )
        let thumbSource = try #require(CGImageSourceCreateWithData(thumbData as CFData, nil))
        let thumbImage = try #require(CGImageSourceCreateImageAtIndex(thumbSource, 0, nil))
        #expect(thumbImage.width > 0 && thumbImage.width <= 480)
        #expect(thumbImage.height > 0 && thumbImage.height <= 480)

        let doc = try store.createDocumentWithNamedFields(
            in: col.id,
            primaryTitle: "Living Room Camera",
            namedFields: [:]
        )
        try store.updateDocumentValue(
            docID: doc.id,
            fieldID: pdfField.id,
            value: .media(mediaRef),
            scheduleSync: false
        )

        let ftsInvoiceHits = try store.database.searchDocumentIDsFTS(query: "PHOTON", collectionID: col.id)
        #expect(ftsInvoiceHits.contains(doc.id))

        let ftsWarrantyHits = try store.database.searchDocumentIDsFTS(query: "WARRANTY", collectionID: col.id)
        #expect(ftsWarrantyHits.contains(doc.id))

        let ftsFilenameHits = try store.database.searchDocumentIDsFTS(query: "88421", collectionID: col.id)
        #expect(ftsFilenameHits.contains(doc.id))
    }

    @Test("Multi-page scanned camera pages compile into a multi-page PDF and extract printed text via offline Apple Vision OCR")
    @MainActor
    func multiPageScannedReceiptCompilationAndVisionOCR() throws {
        let root = Self.makeTempDir(prefix: "CurioScanOCR")
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: InMemorySecretStore())
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Receipts", isLocked: false, scheduleSync: false)
        let scanField = try store.shortcutsUpsertField(in: col.id, name: "Scanned Receipt", kind: .attachment)

        let page1 = try Self.makePrintedTextScanJPEG(
            headline: "ACME HARDWARE RECEIPT",
            bodyLine: "SERIAL KRYPTON9482"
        )
        let page2 = try Self.makePrintedTextScanJPEG(
            headline: "EXTENDED COVERAGE PAGE",
            bodyLine: "POLICY VANGUARD5510"
        )

        let mediaRef = try store.ingestScannedDocumentPages(
            [page1, page2],
            suggestedTitle: "Acme Hardware Scan",
            for: col.id,
            performOCR: true
        )

        #expect(mediaRef.isPDF == true)
        #expect(mediaRef.pageCount == 2)
        #expect(mediaRef.originalFilename.hasPrefix("Acme Hardware Scan-"))
        #expect(mediaRef.originalFilename.hasSuffix(".pdf"))

        let loadedPDFBytes = try store.mediaVault.loadOriginalOnlyData(
            for: mediaRef,
            isLockedDomain: false,
            decryptionKey: nil
        )
        let compiledPDF = try #require(PDFDocument(data: loadedPDFBytes))
        #expect(compiledPDF.pageCount == 2)

        let ocrText = (mediaRef.extractedOCRText ?? "").uppercased()
        #expect(ocrText.contains("ACME") || ocrText.contains("RECEIPT"))
        #expect(ocrText.contains("KRYPTON") || ocrText.contains("VANGUARD"))

        let doc = try store.createDocumentWithNamedFields(
            in: col.id,
            primaryTitle: "Drill Press Purchase",
            namedFields: [:]
        )
        try store.updateDocumentValue(
            docID: doc.id,
            fieldID: scanField.id,
            value: .media(mediaRef),
            scheduleSync: false
        )

        let ftsHits = try store.database.searchDocumentIDsFTS(query: "ACME", collectionID: col.id)
        #expect(ftsHits.contains(doc.id))
    }

    @Test("Locked collection attachments enforce SEC-20: AES-256-GCM .cenc files on disk and zero plaintext FTS5 leakage")
    @MainActor
    func lockedCollectionAttachmentEncryptionAndZeroFTSLeakage() throws {
        let root = Self.makeTempDir(prefix: "CurioLockedPDF")
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: InMemorySecretStore())
        defer { store.close() }

        let recoveryKey = try #require(try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        try store.unlockVaultWithPassphraseOrKey(recoveryKey)

        let lockedCol = try store.createBlankCollection(name: "Tax & Legal Vault", isLocked: true, scheduleSync: false)
        let attachmentField = try store.shortcutsUpsertField(in: lockedCol.id, name: "Tax Return PDF", kind: .attachment)

        let confidentialPDF = AttachmentDocumentOCREngine.generateVectorDocumentPDF(
            title: "Form 1040 Confidential Schedule",
            subtitle: "Taxpayer Token CLASSIFIEDXENON9912",
            lines: ["Adjusted Gross Summary: CONFIDENTIAL-VAULT-ONLY"]
        )

        let mediaRef = try store.ingestAttachmentData(
            confidentialPDF,
            filename: "2025-Tax-Return.pdf",
            for: lockedCol.id,
            performOCR: true
        )

        let doc = try store.createDocumentWithNamedFields(
            in: lockedCol.id,
            primaryTitle: "FY2025 Federal Filing",
            namedFields: [:]
        )
        try store.updateDocumentValue(
            docID: doc.id,
            fieldID: attachmentField.id,
            value: .media(mediaRef),
            scheduleSync: false
        )

        // 1. Verify NO plaintext .pdf or _thumb.jpg exists on disk — only AES-256-GCM .cenc ciphertexts!
        let originalsDir = store.mediaVault.rootDirectory.appendingPathComponent("originals", isDirectory: true)
        let thumbsDir = store.mediaVault.rootDirectory.appendingPathComponent("thumbnails", isDirectory: true)
        let plainPDFURL = originalsDir.appendingPathComponent("\(mediaRef.sha256).pdf")
        let encOrigURL = originalsDir.appendingPathComponent("\(mediaRef.sha256).cenc")
        let plainThumbURL = thumbsDir.appendingPathComponent("\(mediaRef.sha256)_thumb.jpg")
        let encThumbURL = thumbsDir.appendingPathComponent("\(mediaRef.sha256)_thumb.cenc")

        #expect(!FileManager.default.fileExists(atPath: plainPDFURL.path))
        #expect(!FileManager.default.fileExists(atPath: plainThumbURL.path))
        #expect(FileManager.default.fileExists(atPath: encOrigURL.path))
        #expect(FileManager.default.fileExists(atPath: encThumbURL.path))

        let rawDiskBytes = try Data(contentsOf: encOrigURL)
        #expect(!rawDiskBytes.starts(with: Data("%PDF-".utf8)))
        #expect(rawDiskBytes.range(of: Data("CLASSIFIEDXENON9912".utf8)) == nil)
        #expect(rawDiskBytes.count == confidentialPDF.count + 36) // 12-byte GCM nonce + ciphertext + 16-byte tag

        // 2. Verify SEC-20: ZERO hits in SQLite FTS5 for locked collection PDF OCR text or filename!
        let ftsLeakHits1 = try store.database.searchDocumentIDsFTS(query: "CLASSIFIEDXENON9912")
        let ftsLeakHits2 = try store.database.searchDocumentIDsFTS(query: "2025-Tax-Return")
        #expect(ftsLeakHits1.isEmpty)
        #expect(ftsLeakHits2.isEmpty)

        // 3. Verify decrypting while unlocked returns bit-identical PDF bytes, then locking blocks access
        let unlockedKey = try #require(store.vaultKeyManager.unlockedSymmetricKey)
        let decryptedPDF = try store.mediaVault.loadOriginalOnlyData(
            for: mediaRef,
            isLockedDomain: true,
            decryptionKey: unlockedKey
        )
        #expect(decryptedPDF == confidentialPDF)

        _ = store.lockAllProtectedCollections()
        #expect(throws: CurioSecurityError.self) {
            _ = try store.mediaVault.loadOriginalOnlyData(
                for: mediaRef,
                isLockedDomain: true,
                decryptionKey: nil
            )
        }
    }

    @Test("Plain-text / CSV attachments and encrypted .curioarchive round-trip preserve attachment files & OCR index")
    @MainActor
    func textAttachmentAndEncryptedArchiveRoundTrip() throws {
        let rootA = Self.makeTempDir(prefix: "CurioAttachArchA")
        let rootB = Self.makeTempDir(prefix: "CurioAttachArchB")
        defer {
            try? FileManager.default.removeItem(at: rootA)
            try? FileManager.default.removeItem(at: rootB)
        }

        let storeA = try CurioVaultSessionStore(storageRootURL: rootA, secretStore: InMemorySecretStore())
        defer { storeA.close() }
        let keyA = try #require(try storeA.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        try storeA.unlockVaultWithPassphraseOrKey(keyA)

        let colA = try storeA.createBlankCollection(name: "Vendor Contracts", isLocked: false, scheduleSync: false)
        let fileFieldA = try storeA.shortcutsUpsertField(in: colA.id, name: "Supporting File", kind: .attachment)

        let csvContent = "sku,part_name,lot_code\n9001,Titanium Hinge,LOT-ZEPHYR-314\n"
        let csvData = Data(csvContent.utf8)
        let csvRef = try storeA.ingestAttachmentData(
            csvData,
            filename: "parts-manifest.csv",
            for: colA.id,
            performOCR: true
        )
        #expect(csvRef.isPDF == false)
        #expect(csvRef.pageCount == nil)
        #expect(csvRef.extractedOCRText?.contains("LOT-ZEPHYR-314") == true)

        let docA = try storeA.createDocumentWithNamedFields(
            in: colA.id,
            primaryTitle: "Hinge Supply Batch",
            namedFields: [:]
        )
        try storeA.updateDocumentValue(
            docID: docA.id,
            fieldID: fileFieldA.id,
            value: .media(csvRef),
            scheduleSync: false
        )

        let snapshotA = try storeA.makeEncryptedArchiveSnapshot()
        let sealed = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(
            snapshotA,
            secret: "attachment-archive-passphrase",
            iterations: CSVAndJSONCodec.minArchivePBKDF2Iterations
        )

        let storeB = try CurioVaultSessionStore(storageRootURL: rootB, secretStore: InMemorySecretStore())
        defer { storeB.close() }
        let keyB = try #require(try storeB.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        try storeB.unlockVaultWithPassphraseOrKey(keyB)

        let decodedOnB = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(
            sealed,
            secret: "attachment-archive-passphrase"
        )
        _ = try storeB.bulkImportArchive(decodedOnB, scheduleSync: false)

        let restoredDocB = try #require(storeB.documentsByID[docA.id])
        guard case .media(let restoredRef) = restoredDocB.values[fileFieldA.id] else {
            Issue.record("Expected restored FieldValue.media attachment on Store B")
            return
        }
        #expect(restoredRef.originalFilename == "parts-manifest.csv")
        let restoredBytes = try storeB.mediaVault.loadOriginalOnlyData(
            for: restoredRef,
            isLockedDomain: false,
            decryptionKey: nil
        )
        #expect(restoredBytes == csvData)

        let ftsHitsOnB = try storeB.database.searchDocumentIDsFTS(query: "ZEPHYR", collectionID: colA.id)
        #expect(ftsHitsOnB.contains(docA.id))
    }
}
