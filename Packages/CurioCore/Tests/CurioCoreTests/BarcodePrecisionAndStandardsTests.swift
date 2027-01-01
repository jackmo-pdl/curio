import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import CurioCore

@Suite("Barcode Precision Encoders, Vision Rev 4 + CoreML Pipeline & Extended Standards Tests")
struct BarcodePrecisionAndStandardsTests {

    // MARK: - Optional Local ZXing-CPP CLI Cross-Verification Oracle

    private static let zxingReaderPath = "/opt/homebrew/Cellar/zxing-cpp/3.2.1/bin/ZXingReader"

    private func decodeWithZXingIfInstalled(pngData: Data) throws -> String? {
        #if os(macOS)
        guard FileManager.default.isExecutableFile(atPath: Self.zxingReaderPath) else {
            return nil
        }
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-zxing-\(UUID().uuidString).png")
        try pngData.write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: Self.zxingReaderPath)
        proc.arguments = ["-bytes", tempURL.path]
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = Pipe()
        try proc.run()
        proc.waitUntilExit()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        guard proc.terminationStatus == 0 else {
            return ""
        }
        return String(data: outData, encoding: .utf8) ?? ""
        #else
        return nil
        #endif
    }

    // MARK: - 1. DataMatrix (ECC 200) Square & Rectangular Round-Trip

    @Test("DataMatrix ECC 200 square, digit-pair, binary, and rectangular symbols round-trip through Vision Rev 4")
    func dataMatrixECC200SquareAndRectangularRoundTrip() throws {
        let payloads: [(text: String, rectangular: Bool)] = [
            ("CURIO-DM-ECC200-2026", false),
            ("01095011015300031728022910LOT42", false),
            ("https://id.gs1.org/01/09501101530003/10/BATCH9?17=291231", false),
            ("UDI-VIAL-98412", true),
            ("010950110153000321SN7788", true)
        ]

        for item in payloads {
            let opts = BarcodeGenerationOptions(dataMatrixPreferRectangular: item.rectangular)
            let matrix = try #require(
                BarcodeEngine.encode2DMatrix(payload: item.text, symbology: .dataMatrix, options: opts),
                "Expected DataMatrix matrix for \(item.text)"
            )
            if item.rectangular {
                #expect(matrix.width > matrix.height, "Expected rectangular DataMatrix width > height, got \(matrix.width)x\(matrix.height)")
            } else {
                #expect(matrix.width == matrix.height, "Expected square DataMatrix width == height, got \(matrix.width)x\(matrix.height)")
            }

            let png = try #require(
                BarcodeEngine.renderPNGData(
                    payload: item.text,
                    symbology: .dataMatrix,
                    options: opts,
                    targetPixelWidth: 900
                )
            )

            let visionHits = BarcodeEngine.detectBarcodes(in: png, usePreDetectorFallback: false)
            #expect(!visionHits.isEmpty, "Vision Rev 4 failed to decode DataMatrix for \(item.text)")
            if let first = visionHits.first {
                #expect(first.symbology == .dataMatrix)
                #expect(first.payload == item.text)
            }

            if let zxingText = try decodeWithZXingIfInstalled(pngData: png) {
                #expect(!zxingText.isEmpty, "ZXingReader failed to decode DataMatrix for \(item.text)")
            }
        }
    }

    // MARK: - 2. PDF417 Precision Layout, Compaction Modes, Compact PDF417 & Byte-Exact AAMVA CDS v10

    @Test("PDF417 explicit columns, rows, ECC levels 0-8, Text/Byte/Numeric compaction, and Compact PDF417 round-trip")
    func pdf417CompactionModesAndExplicitDimensionsRoundTrip() throws {
        let cases: [(payload: String, options: BarcodePDF417Options)] = [
            (
                "CURIO PDF417 TEXT MODE 2026 — Line 1\nLine 2: Precision Cluster Verification",
                BarcodePDF417Options(dataColumns: 6, errorCorrectionLevel: 3, compactionMode: .text)
            ),
            (
                "902109876543210001122334455667788990012345678",
                BarcodePDF417Options(dataColumns: 4, errorCorrectionLevel: 2, compactionMode: .numeric)
            ),
            (
                "Binary/UTF-8 Payload: Café & Lab #42 [ECC-5]",
                BarcodePDF417Options(dataColumns: 5, rows: 24, errorCorrectionLevel: 5, compactionMode: .byte)
            ),
            (
                "COMPACT-PDF417-LABEL-7741",
                BarcodePDF417Options(dataColumns: 3, errorCorrectionLevel: 2, compactionMode: .auto, isCompact: true)
            )
        ]

        for (payload, pdfOpts) in cases {
            let genOpts = BarcodeGenerationOptions(pdf417: pdfOpts)
            let matrix = try #require(
                BarcodeEngine.encode2DMatrix(payload: payload, symbology: .pdf417, options: genOpts)
            )
            if pdfOpts.isCompact {
                var fullOpts = pdfOpts
                fullOpts.isCompact = false
                let fullMatrix = try #require(
                    BarcodeEngine.encode2DMatrix(
                        payload: payload,
                        symbology: .pdf417,
                        options: BarcodeGenerationOptions(pdf417: fullOpts)
                    )
                )
                // Compact PDF417 omits the 17-module right row indicator and 17 stop modules (1-bar vs 18-module stop = 34 modules narrower)
                #expect(matrix.width == fullMatrix.width - 34)
            }

            let png = try #require(
                BarcodeEngine.renderPNGData(
                    payload: payload,
                    symbology: .pdf417,
                    options: genOpts,
                    targetPixelWidth: 1200
                ),
                "Failed to render PDF417 for \(payload)"
            )

            let decoded = BarcodeEngine.detectBarcodes(in: png, usePreDetectorFallback: false)
            #expect(!decoded.isEmpty, "Vision failed to decode PDF417 for \(payload)")
            let first = try #require(decoded.first)
            #expect(first.symbology == .pdf417)
            #expect(first.payload == payload)

            if let layout = first.pdf417Layout, let expectedCols = pdfOpts.dataColumns {
                #expect(layout.columnCount == expectedCols)
                if let expectedRows = pdfOpts.rows {
                    #expect(layout.rowCount >= expectedRows)
                }
                if let expectedECC = pdfOpts.errorCorrectionLevel {
                    #expect(layout.errorCorrectionLevel == expectedECC)
                }
            }

            if !pdfOpts.isCompact, let zxingOut = try decodeWithZXingIfInstalled(pngData: png) {
                #expect(!zxingOut.isEmpty, "ZXingReader failed on PDF417 payload: \(payload)")
            }
        }
    }

    @MainActor
    @Test("AAMVA CDS v10 Driver's License builder -> PDF417 render -> Vision Rev 4 scan -> byte-exact & structured parse")
    func aamvaCDSv10ByteExactPDF417RoundTrip() throws {
        var draft = AAMVACredentialDraft()
        draft.stateCode = "TX"
        draft.licenseNumber = "39485712"
        draft.firstName = "ELENA"
        draft.middleName = "MARIE"
        draft.lastName = "VASQUEZ"
        draft.dateOfBirthISO = "1994-11-23"
        draft.issueDateISO = "2024-03-10"
        draft.expirationDateISO = "2032-11-23"
        draft.streetAddress = "400 CONGRESS AVE APT 12B"
        draft.city = "AUSTIN"
        draft.postalCode = "787010000"
        draft.isRealIDCompliant = true
        draft.isOrganDonor = true

        let aamvaPayload = BarcodeAAMVACodec.buildPayload(from: draft)
        #expect(aamvaPayload.hasPrefix("@\n\u{1E}\rANSI 636015100001DL0031"))
        #expect(BarcodeAAMVACodec.looksLikeAAMVA(aamvaPayload))

        let genOpts = BarcodeGenerationOptions(pdf417: .aamvaDefault)
        let png = try #require(
            BarcodeEngine.renderPNGData(
                payload: aamvaPayload,
                symbology: .pdf417,
                options: genOpts,
                targetPixelWidth: 1500
            )
        )

        let scanned = BarcodeEngine.detectBarcodes(in: png, usePreDetectorFallback: false)
        let hit = try #require(scanned.first, "Vision Rev 4 did not decode AAMVA PDF417 image")
        #expect(hit.symbology == .pdf417)
        #expect(hit.payload == aamvaPayload)
        #expect(hit.pdf417Layout?.columnCount == 13)
        #expect(hit.pdf417Layout?.errorCorrectionLevel == 5)
        #expect(hit.pdf417Layout?.isCompact == false)

        if let zxingOut = try decodeWithZXingIfInstalled(pngData: png) {
            #expect(!zxingOut.isEmpty, "ZXingReader failed to decode generated AAMVA PDF417")
        }

        let parsed = BarcodePayloadParser.parse(hit.payload, symbology: .pdf417)
        #expect(parsed.kind == .aamvaDriverLicense)
        #expect(parsed.isStructured)
        #expect(parsed.title.localizedCaseInsensitiveContains("Elena"))
        #expect(parsed.title.localizedCaseInsensitiveContains("Vasquez"))

        let flatValues = parsed.sections.flatMap(\.fields).map { "\($0.label): \($0.value)" }.joined(separator: "\n")
        #expect(flatValues.contains("39485712"))
        #expect(flatValues.contains("Texas"))
        #expect(flatValues.contains("REAL ID Compliant"))
        #expect(flatValues.contains("1994-11-23"))
        #expect(flatValues.localizedCaseInsensitiveContains("Austin"))

        // Verify saved barcode persistence preserves raw AAMVA control bytes and PDF417 options
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-aamva-save-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())
        let saved = try store.upsertSavedBarcode(
            title: "TX Sample ID",
            payload: hit.payload,
            symbology: .pdf417,
            generationOptions: genOpts
        )
        let reloaded = try #require(store.loadSavedBarcodes().first(where: { $0.id == saved.id }))
        #expect(reloaded.payload == aamvaPayload)
        #expect(reloaded.generationOptions.pdf417.dataColumns == 13)
        #expect(reloaded.generationOptions.pdf417.errorCorrectionLevel == 5)
    }

    // MARK: - 3. 1D Linear ISO Encoders & UPC-E <-> UPC-A Cross-Matching

    @Test("Code 128 Auto DP compression, GS1-128 FNC1, ITF-14, Code 39, Code 93, Codabar, UPC-E, and EAN-13 add-ons")
    func linearISOEncodersRoundTripThroughVision() throws {
        // 1. Code 128 Auto Set C density check (20 digits in Set C should be dramatically narrower than 20 ASCII letters)
        let numericModules = try #require(BarcodeEngine.encodeLinearModules(payload: "12345678901234567890", symbology: .code128))
        let alphaModules = try #require(BarcodeEngine.encodeLinearModules(payload: "ABCDEFGHIJKLMNOPQRST", symbology: .code128))
        #expect(Double(numericModules.count) < Double(alphaModules.count) * 0.65)

        // 2. Round-trip all new 1D linear symbologies through Vision Rev 4
        let linearCases: [(payload: String, symbology: BarcodeSymbologyKind, options: BarcodeGenerationOptions, expectedPayloadSubstring: String)] = [
            ("INV-20260000123456-Z", .code128, .standard, "INV-20260000123456-Z"),
            ("(01)09501101530003(17)280229(10)LOT42", .gs1_128, .standard, "01095011015300031728022910LOT42"),
            ("19501101530000", .itf14, BarcodeGenerationOptions(itf14IncludeBearerBars: true), "19501101530000"),
            ("LAB-39-ITEM", .code39, BarcodeGenerationOptions(code39IncludeMod43Checksum: false), "LAB-39-ITEM"),
            ("CURIO-93/OK", .code93, .standard, "CURIO-93/OK"),
            ("4015678", .codabar, BarcodeGenerationOptions(codabarStartGuard: "A", codabarStopGuard: "B"), "4015678"),
            ("04252614", .upce, .standard, "0425261")
        ]

        for item in linearCases {
            let png = try #require(
                BarcodeEngine.renderPNGData(
                    payload: item.payload,
                    symbology: item.symbology,
                    options: item.options,
                    targetPixelWidth: 1100
                ),
                "Failed to render 1D PNG for \(item.symbology.rawValue)"
            )
            let hits = BarcodeEngine.detectBarcodes(in: png, usePreDetectorFallback: false)
            #expect(!hits.isEmpty, "Vision Rev 4 failed to decode 1D \(item.symbology.rawValue)")
            if let first = hits.first {
                let digitsOrRaw = first.payload.replacingOccurrences(of: "\u{1D}", with: "")
                #expect(
                    digitsOrRaw.contains(item.expectedPayloadSubstring) || item.payload.contains(digitsOrRaw),
                    "Unexpected Vision payload '\(first.payload)' for \(item.symbology.rawValue)"
                )
                if item.symbology == .gs1_128 {
                    #expect(first.symbology == .gs1_128 || first.isGS1DataCarrier)
                } else if item.symbology == .upce {
                    #expect(first.symbology == .upce)
                } else if item.symbology == .code39 {
                    #expect(first.symbology == .code39)
                } else if item.symbology == .code93 {
                    #expect(first.symbology == .code93)
                } else if item.symbology == .codabar {
                    #expect(first.symbology == .codabar)
                }
            }

            if let zxingOut = try decodeWithZXingIfInstalled(pngData: png) {
                #expect(!zxingOut.isEmpty, "ZXingReader failed on \(item.symbology.rawValue)")
            }
        }

        // 3. EAN-13 Bookland ISBN with 5-digit price add-on (+52499 -> $24.99)
        let bookPNG = try #require(
            BarcodeEngine.renderPNGData(
                payload: "9780441172719+52499",
                symbology: .ean13,
                targetPixelWidth: 1200
            )
        )
        let bookHits = BarcodeEngine.detectBarcodes(in: bookPNG, usePreDetectorFallback: false)
        let bookHit = try #require(bookHits.first)
        #expect(bookHit.payload.hasPrefix("9780441172719"))
        let bookParsed = BarcodePayloadParser.parse("9780441172719+52499", symbology: .ean13)
        #expect(bookParsed.kind == .isbnBook)
        #expect(bookParsed.isbn13ForCatalogLookup == "9780441172719")
        let bookText = bookParsed.formattedMarkdown()
        #expect(bookText.contains("24.99"))
    }

    @MainActor
    @Test("Bidirectional UPC-E <-> UPC-A expansion across all zero-suppression rules and workspace document matching")
    func upceToUpcaExpansionAndWorkspaceLookup() throws {
        // Verify all 4 zero-suppression digit classes (last digit 0-2, 3, 4, 5-9)
        let pairs: [(upce8: String, upca12: String)] = [
            ("04252614", "042100005264"),
            ("01234505", "012000003455"),
            ("01234531", "012300000451"),
            ("01234543", "012340000053"),
            ("01234572", "012345000072")
        ]

        for pair in pairs {
            let expanded = try #require(BarcodeLinearEncoders.expandUPCEToUPCA(pair.upce8))
            #expect(expanded == pair.upca12)
            let compressed = try #require(BarcodeLinearEncoders.compressUPCAToUPCE(pair.upca12))
            #expect(compressed == pair.upce8)
        }

        let parsedUPCE = BarcodePayloadParser.parse("04252614", symbology: .upce)
        #expect(parsedUPCE.kind == .gs1RetailProduct)
        #expect(parsedUPCE.retailCodeForCatalogLookup == "042100005264")
        let md = parsedUPCE.formattedMarkdown()
        #expect(md.contains("04252614"))
        #expect(md.contains("042100005264"))

        // Verify CurioVaultSessionStore matches scanned UPC-E against stored UPC-A and GS1 Digital Link against EAN-13
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-upce-match-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())

        let pantry = CollectionSchema(name: "Pantry", iconName: "cart", accentHex: "#34C759")
        try store.updateCollection(pantry, scheduleSync: false)
        let titleF = FieldDefinition(collectionID: pantry.id, name: "Product", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let upcF = FieldDefinition(collectionID: pantry.id, name: "UPC", kind: .barcode, sortOrder: 1)
        try store.saveField(titleF, scheduleSync: false)
        try store.saveField(upcF, scheduleSync: false)

        let sodaDoc = try store.upsertDocument(
            DocumentRecord(
                collectionID: pantry.id,
                values: [
                    titleF.id: .text("Sparkling Yuzu"),
                    upcF.id: .text("042100005264")
                ]
            ),
            editedFieldIDs: [titleF.id, upcF.id],
            scheduleSync: false
        )

        let matchedFromUPCE8 = store.findDocumentsMatchingBarcode("04252614")
        #expect(matchedFromUPCE8.map(\.id) == [sodaDoc.id])

        let matchedFromUPCE6 = store.findDocumentsMatchingBarcode("425261")
        #expect(matchedFromUPCE6.map(\.id) == [sodaDoc.id])

        let matchedFromDigitalLink = store.findDocumentsMatchingBarcode("https://id.gs1.org/01/00042100005264/10/LOT9")
        #expect(matchedFromDigitalLink.map(\.id) == [sodaDoc.id])
    }

    // MARK: - 4. CoreML Pre-Detector Availability, Stage-2 Difficult Image Recovery & Multi-Frame Consensus

    @Test("CoreML pre-detector resource loads, Stage-2 recovers low-contrast small barcodes, and consensus preserves symbology")
    func coreMLPreDetectorAndMultiFrameConsensus() throws {
        #expect(BarcodeVisionDetector.isCoreMLPreDetectorAvailable == true)

        // Build a challenging synthetic canvas: low-contrast small QR tile tucked into a large 1800x1800 cluttered frame
        let smallQR = try #require(
            BarcodeEngine.renderCGImage(
                payload: "https://curiodb.app/stage2-recovery",
                symbology: .qr,
                targetPixelWidth: 220
            )
        )
        let canvasSize = 1800
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(
            CGContext(
                data: nil,
                width: canvasSize,
                height: canvasSize,
                bitsPerComponent: 8,
                bytesPerRow: canvasSize * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        ctx.setFillColor(red: 0.72, green: 0.72, blue: 0.73, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: canvasSize, height: canvasSize))
        ctx.saveGState()
        ctx.setAlpha(0.52)
        ctx.draw(smallQR, in: CGRect(x: 1320, y: 260, width: 210, height: 210))
        ctx.restoreGState()
        let challengingImage = try #require(ctx.makeImage())

        let recovered = BarcodeVisionDetector.detectBarcodes(in: challengingImage, usePreDetectorFallback: true)
        #expect(recovered.contains(where: { $0.payload == "https://curiodb.app/stage2-recovery" }))

        // Verify Multi-Frame Consensus Tracker:
        // - Checksummed symbologies (UPC-E, DataMatrix) confirm in 1 frame with exact symbology preserved.
        // - Unchecksummed 1D symbologies (Code 39, Codabar) require 2 matching frames and reject single-frame noise.
        let tracker = BarcodeMultiFrameConsensusTracker(windowDurationSeconds: 1.5)

        let upceObs = DetectedBarcodeResult(
            payload: "04252614",
            symbology: .upce,
            rawSymbologyIdentifier: "VNBarcodeSymbologyUPCE",
            confidence: 0.96
        )
        let instantLock = try #require(tracker.ingestFrameObservations([upceObs]))
        #expect(instantLock.symbology == .upce)
        #expect(instantLock.payload == "04252614")

        tracker.reset()
        let noisyCode39 = DetectedBarcodeResult(
            payload: "WRONG-1",
            symbology: .code39,
            rawSymbologyIdentifier: "VNBarcodeSymbologyCode39",
            confidence: 0.88
        )
        #expect(tracker.ingestFrameObservations([noisyCode39]) == nil)

        let validCode39 = DetectedBarcodeResult(
            payload: "ASSET-774",
            symbology: .code39,
            rawSymbologyIdentifier: "VNBarcodeSymbologyCode39",
            confidence: 0.91
        )
        #expect(tracker.ingestFrameObservations([validCode39]) == nil)
        let confirmedCode39 = try #require(tracker.ingestFrameObservations([validCode39]))
        #expect(confirmedCode39.symbology == .code39)
        #expect(confirmedCode39.payload == "ASSET-774")
    }

    // MARK: - 5. Extended Standards Parsers (GS1 Digital Link, FDA UDI / HIBC, EMVCo / EPC QR, Matter / HomeKit)

    @Test("GS1 Digital Link URI, FDA UDI / HIBC Mod-43 & ISBT 128, EMVCo CRC-16 & EPC SEPA, and Matter / HomeKit setup QRs")
    func extendedOfflineStandardsParsersAndSecretRedaction() throws {
        // 1. GS1 Digital Link URI
        let dlURI = "https://id.gs1.org/01/09501101530003/10/LOT2026/21/SN0091?17=280229&3103=000750"
        let parsedDL = BarcodePayloadParser.parse(dlURI, symbology: .qr)
        #expect(parsedDL.kind == .gs1DigitalLink)
        let dlMD = parsedDL.formattedMarkdown()
        #expect(dlMD.contains("09501101530003"))
        #expect(dlMD.contains("LOT2026"))
        #expect(dlMD.contains("SN0091"))
        #expect(dlMD.contains("2028-02-29"))
        #expect(dlMD.contains("0.75"))

        // 2. FDA UDI / HIBC (ANSI/HIBC 2.6 Mod-43) & ISBT 128
        // Compute exact Mod-43 check character for "+H123MED90010/$$3280229LOT7" (LIC H123, PCN MED9001, UOM 0)
        let hibcCharset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%")
        let hibcBody = "+H123MED90010/$$3280229LOT7"
        let hibcSum = hibcBody.reduce(0) { acc, ch in
            acc + (hibcCharset.firstIndex(of: ch) ?? 0)
        }
        let hibcCheck = hibcCharset[hibcSum % 43]
        let validHIBC = "\(hibcBody)\(hibcCheck)"

        let parsedHIBC = BarcodePayloadParser.parse(validHIBC, symbology: .code128)
        #expect(parsedHIBC.kind == .medicalDeviceUDI)
        let hibcMD = parsedHIBC.formattedMarkdown()
        #expect(hibcMD.contains("H123"))
        #expect(hibcMD.contains("MED9001"))
        #expect(hibcMD.contains("Verified"))

        let badCheck = hibcCharset[(hibcSum + 1) % 43]
        let invalidHIBC = BarcodePayloadParser.parse("\(hibcBody)\(badCheck)", symbology: .code128)
        #expect(invalidHIBC.kind == .medicalDeviceUDI)
        #expect(invalidHIBC.formattedMarkdown().contains("Expected"))

        let parsedISBT = BarcodePayloadParser.parse("=W12342612345600", symbology: .code128)
        #expect(parsedISBT.kind == .medicalDeviceUDI)
        #expect(parsedISBT.formattedMarkdown().contains("W1234"))

        // 3. EMVCo Merchant-Presented Payment QR (with valid & tampered CRC-16/CCITT-FALSE) + EPC SEPA QR
        let emvBodyWithoutCRCValue = "00020101021226300012com.curiopay0110MERCH99887520458125303840540524.505802US5913CURIO COFFEE 6006AUSTIN6304"
        let crc = Self.computeEMVCRC16(emvBodyWithoutCRCValue)
        let validEMV = emvBodyWithoutCRCValue + String(format: "%04X", crc)

        let parsedEMV = BarcodePayloadParser.parse(validEMV, symbology: .qr)
        #expect(parsedEMV.kind == .paymentQR)
        let emvMD = parsedEMV.formattedMarkdown()
        #expect(emvMD.contains("CURIO COFFEE"))
        #expect(emvMD.contains("AUSTIN"))
        #expect(emvMD.contains("USD"))
        #expect(emvMD.contains("24.50"))
        #expect(emvMD.contains("Verified"))

        let tamperedEMV = emvBodyWithoutCRCValue + String(format: "%04X", crc ^ 1)
        let parsedTamperedEMV = BarcodePayloadParser.parse(tamperedEMV, symbology: .qr)
        #expect(parsedTamperedEMV.kind == .paymentQR)
        #expect(parsedTamperedEMV.formattedMarkdown().contains("Mismatch"))

        let epcPayload = """
        BCD
        002
        1
        SCT
        COBADEFFXXX
        Curio Atelier GmbH
        DE89370400440532013000
        EUR149.90

        INV-2026-0881
        """
        let parsedEPC = BarcodePayloadParser.parse(epcPayload, symbology: .qr)
        #expect(parsedEPC.kind == .paymentQR)
        let epcMD = parsedEPC.formattedMarkdown()
        #expect(epcMD.contains("Curio Atelier GmbH"))
        #expect(epcMD.contains("DE89370400440532013000"))
        #expect(epcMD.contains("149.90"))

        // 4. Matter (MT:) & Apple HomeKit (X-HM://) Setup QRs + Secret Redaction
        // Standard Matter Specification test vector: MT:Y.K9042C00KA0648G00 (VID 0xFFF1=65521, PID 0x8001=32769, Passcode 20202021, Discriminator 3840)
        let matterURI = "MT:Y.K9042C00KA0648G00"
        let parsedMatter = BarcodePayloadParser.parse(matterURI, symbology: .qr)
        #expect(parsedMatter.kind == .smartHomeSetup)
        let matterFullMD = parsedMatter.formattedMarkdown(redactSecrets: false)
        #expect(matterFullMD.contains("20202021"))
        #expect(matterFullMD.contains("3840"))
        let matterRedactedMD = parsedMatter.formattedMarkdown(redactSecrets: true)
        #expect(!matterRedactedMD.contains("20202021"))
        #expect(matterRedactedMD.contains("••••"))

        // Build a known Apple HomeKit X-HM:// payload: category 5 (Lightbulb), BLE+IP flags (6), PIN 15935724 ("159-35-724"), setup ID "7Q9K"
        let hkValue: UInt64 = (UInt64(5) << 31) | (UInt64(2) << 27) | UInt64(15_935_724)
        let hkChars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var rem = hkValue
        var base36Nine = Array(repeating: Character("0"), count: 9)
        for idx in stride(from: 8, through: 0, by: -1) {
            base36Nine[idx] = hkChars[Int(rem % 36)]
            rem /= 36
        }
        let homeKitURI = "X-HM://\(String(base36Nine))7Q9K"
        let parsedHK = BarcodePayloadParser.parse(homeKitURI, symbology: .qr)
        #expect(parsedHK.kind == .smartHomeSetup)
        let hkFullMD = parsedHK.formattedMarkdown(redactSecrets: false)
        #expect(hkFullMD.contains("159-35-724"))
        #expect(hkFullMD.contains("7Q9K"))
        let hkRedactedMD = parsedHK.formattedMarkdown(redactSecrets: true)
        #expect(!hkRedactedMD.contains("159-35-724"))
        #expect(hkRedactedMD.contains("••••"))
    }

    private static func computeEMVCRC16(_ ascii: String) -> UInt16 {
        var crc: UInt16 = 65535
        for byte in ascii.utf8 {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                if (crc & 32768) != 0 {
                    crc = (crc << 1) ^ 4129
                } else {
                    crc <<= 1
                }
            }
        }
        return crc
    }
}
