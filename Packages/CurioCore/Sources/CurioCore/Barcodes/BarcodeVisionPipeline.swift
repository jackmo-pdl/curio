import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(CoreImage) && !os(watchOS)
import CoreImage
#endif
#if canImport(CoreML) && !os(watchOS)
import CoreML
#endif
#if canImport(Vision) && !os(watchOS)
@preconcurrency import Vision
#endif
#if canImport(ImageIO)
import ImageIO
#endif
#if canImport(CoreVideo) && !os(watchOS)
import CoreVideo
#endif

// MARK: - 1. Multi-Frame Barcode Consensus & True Symbology Preservation Tracker

public final class BarcodeMultiFrameConsensusTracker: @unchecked Sendable {
    private struct CandidateVote {
        let result: DetectedBarcodeResult
        var count: Int
        var lastSeen: CFAbsoluteTime
    }

    private let lock = NSLock()
    private let windowDurationSeconds: CFAbsoluteTime
    private var votesByKey: [String: CandidateVote] = [:]

    public init(windowDurationSeconds: CFAbsoluteTime = 0.50) {
        self.windowDurationSeconds = max(0.15, windowDurationSeconds)
    }

    public func reset() {
        lock.lock()
        votesByKey.removeAll()
        lock.unlock()
    }

    /// Evaluates detected observations from a single frame, returning a consensus-confirmed result once threshold is met.
    /// - High-confidence (`>= 0.85`) 2D Reed-Solomon codes (`QR`, `DataMatrix`, `PDF417`, `Aztec`) and checksum-verified
    ///   codes (`Code 128`, `GS1-128`, `Code 93`, verified `EAN-13`/`EAN-8`/`UPC-A`/`UPC-E`/`ITF-14`) lock in 1 frame.
    /// - Checksum-free 1D formats (`Code 39`, `Codabar`) or lower-confidence frames require 2 matching frames within the window,
    ///   preventing motion-blur misreads while preserving Vision's actual detected symbology.
    public func ingestFrameObservations(
        _ results: [DetectedBarcodeResult],
        timestamp: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
    ) -> DetectedBarcodeResult? {
        guard !results.isEmpty else { return nil }

        lock.lock()
        defer { lock.unlock() }

        // Expire stale candidate votes outside the sliding window
        votesByKey = votesByKey.filter { timestamp - $0.value.lastSeen <= windowDurationSeconds }

        for item in results {
            let requiredVotes = Self.requiredConsensusFrames(for: item)
            if requiredVotes <= 1 {
                votesByKey.removeAll()
                return item
            }

            let key = "\(item.symbology.rawValue)|\(item.payload)"
            if var existing = votesByKey[key] {
                existing.count += 1
                existing.lastSeen = timestamp
                votesByKey[key] = existing
                if existing.count >= requiredVotes {
                    votesByKey.removeAll()
                    return item
                }
            } else {
                votesByKey[key] = CandidateVote(result: item, count: 1, lastSeen: timestamp)
            }
        }
        return nil
    }

    public static func requiredConsensusFrames(for item: DetectedBarcodeResult) -> Int {
        guard item.confidence >= 0.82 else {
            return 2
        }
        switch item.symbology {
        case .qr, .dataMatrix, .pdf417, .aztec, .code128, .gs1_128, .code93:
            return 1
        case .ean13, .ean8, .upca, .itf14:
            let digits = item.payload
                .split(separator: "+").first.map(String.init) ?? item.payload
            let cleanDigits = digits.filter(\.isWholeNumber)
            return BarcodeEngine.verifyGS1Mod10(cleanDigits) ? 1 : 2
        case .upce:
            return BarcodeLinearEncoders.expandUPCEToUPCA(item.payload) != nil ? 1 : 2
        case .code39, .codabar, .auto:
            return 2
        }
    }
}

// MARK: - 2. Apple Vision ML Revision 4 + Adaptive Stage-2 CoreML CV Pre-Detector

#if canImport(Vision) && canImport(CoreGraphics) && !os(watchOS)
public enum BarcodeVisionDetector {

    /// Full 24-symbology Apple Vision Revision 4 catalog.
    public static let allSupportedSymbologies: [VNBarcodeSymbology] = [
        .qr,
        .microQR,
        .dataMatrix,
        .pdf417,
        .microPDF417,
        .aztec,
        .code128,
        .ean13,
        .ean8,
        .upce,
        .itf14,
        .i2of5,
        .i2of5Checksum,
        .code39,
        .code39Checksum,
        .code39FullASCII,
        .code39FullASCIIChecksum,
        .code93,
        .code93i,
        .codabar,
        .gs1DataBar,
        .gs1DataBarExpanded,
        .gs1DataBarLimited,
        .msiPlessey
    ]

    #if canImport(CoreImage)
    private static let enhancementCIContext = CIContext(options: [.useSoftwareRenderer: false])
    #endif

    #if canImport(CoreML)
    nonisolated(unsafe) private static let cachedPreDetectorModel: VNCoreMLModel? = {
        guard let url = Bundle.module.url(
            forResource: "CurioBarcodeRegionDetector",
            withExtension: "mlmodelc"
        ) else {
            return nil
        }
        let config = MLModelConfiguration()
        config.computeUnits = .all
        guard let mlModel = try? MLModel(contentsOf: url, configuration: config) else {
            return nil
        }
        return try? VNCoreMLModel(for: mlModel)
    }()

    public static var isCoreMLPreDetectorAvailable: Bool {
        cachedPreDetectorModel != nil
    }
    #else
    public static var isCoreMLPreDetectorAvailable: Bool { false }
    #endif

    /// Configures a `VNDetectBarcodesRequest` explicitly for `VNDetectBarcodesRequestRevision4`
    /// (setting `.revision` BEFORE `.symbologies`, because setting `.revision` resets `.symbologies`),
    /// plus `coalesceCompositeSymbologies = true`.
    public static func makeConfiguredRequest(symbologies: [VNBarcodeSymbology]? = nil) -> VNDetectBarcodesRequest {
        let req = VNDetectBarcodesRequest()
        req.revision = VNDetectBarcodesRequestRevision4
        let desired = (symbologies?.isEmpty == false) ? symbologies! : allSupportedSymbologies
        if let supported = try? req.supportedSymbologies(), !supported.isEmpty {
            let supportedSet = Set(supported)
            let filtered = desired.filter { supportedSet.contains($0) }
            req.symbologies = filtered.isEmpty ? supported : filtered
        } else {
            req.symbologies = desired
        }
        req.coalesceCompositeSymbologies = true
        return req
    }

    public static func detectBarcodes(
        in cgImage: CGImage,
        orientation: CGImagePropertyOrientation = .up,
        symbologies: [VNBarcodeSymbology]? = nil,
        usePreDetectorFallback: Bool = true
    ) -> [DetectedBarcodeResult] {
        // Stage 1: Fast full-frame Vision Revision 4 pass
        let stage1 = performDirectVisionPass(
            cgImage: cgImage,
            orientation: orientation,
            symbologies: symbologies,
            detectedViaPreDetector: false
        )
        if !stage1.isEmpty || !usePreDetectorFallback {
            return stage1
        }

        // Stage 2: CoreML Region Pre-Detector + Vision Rectangle Localization + Perspective/Contrast Crop Enhancement
        return performPreDetectorEnhancedPass(
            cgImage: cgImage,
            orientation: orientation,
            symbologies: symbologies
        )
    }

    #if canImport(CoreVideo)
    public static func detectBarcodes(
        in pixelBuffer: CVPixelBuffer,
        orientation: CGImagePropertyOrientation = .up,
        symbologies: [VNBarcodeSymbology]? = nil,
        runStage2PreDetectorOnMiss: Bool = false
    ) -> [DetectedBarcodeResult] {
        let req = makeConfiguredRequest(symbologies: symbologies)
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: orientation, options: [:])
        try? handler.perform([req])
        let stage1 = convertObservations(req.results ?? [], detectedViaPreDetector: false)
        if !stage1.isEmpty || !runStage2PreDetectorOnMiss {
            return stage1
        }

        #if canImport(CoreImage)
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer).oriented(orientation)
        let extent = ciImage.extent.integral
        guard extent.width > 32, extent.height > 32,
              let cgImage = enhancementCIContext.createCGImage(ciImage, from: extent) else {
            return []
        }
        return performPreDetectorEnhancedPass(
            cgImage: cgImage,
            orientation: .up,
            symbologies: symbologies
        )
        #else
        return []
        #endif
    }
    #endif

    #if canImport(ImageIO)
    public static func detectBarcodes(
        in imageData: Data,
        symbologies: [VNBarcodeSymbology]? = nil,
        usePreDetectorFallback: Bool = true
    ) -> [DetectedBarcodeResult] {
        guard !imageData.isEmpty,
              let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return []
        }
        var orientation: CGImagePropertyOrientation = .up
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let rawOrient = props[kCGImagePropertyOrientation] as? UInt32,
           let parsedOrient = CGImagePropertyOrientation(rawValue: rawOrient) {
            orientation = parsedOrient
        }
        return detectBarcodes(
            in: cgImage,
            orientation: orientation,
            symbologies: symbologies,
            usePreDetectorFallback: usePreDetectorFallback
        )
    }
    #endif

    // MARK: - Stage 1 Direct Vision Rev 4 Pass

    private static func performDirectVisionPass(
        cgImage: CGImage,
        orientation: CGImagePropertyOrientation,
        symbologies: [VNBarcodeSymbology]?,
        detectedViaPreDetector: Bool
    ) -> [DetectedBarcodeResult] {
        let request = makeConfiguredRequest(symbologies: symbologies)
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        return convertObservations(request.results ?? [], detectedViaPreDetector: detectedViaPreDetector)
    }

    // MARK: - Stage 2 CoreML Region Pre-Detector + Perspective/Contrast/Unsharp Crop Enhancement

    private struct CandidateRegion {
        let normalizedBox: CGRect
        let quadCorners: (topLeft: CGPoint, topRight: CGPoint, bottomLeft: CGPoint, bottomRight: CGPoint)?
        let score: Float
    }

    private static func performPreDetectorEnhancedPass(
        cgImage: CGImage,
        orientation: CGImagePropertyOrientation,
        symbologies: [VNBarcodeSymbology]?
    ) -> [DetectedBarcodeResult] {
        #if canImport(CoreImage)
        let baseCI = CIImage(cgImage: cgImage).oriented(orientation)
        let fullExtent = baseCI.extent.integral
        guard fullExtent.width >= 24, fullExtent.height >= 24 else { return [] }

        let orientedCG: CGImage
        if orientation == .up {
            orientedCG = cgImage
        } else if let materialized = enhancementCIContext.createCGImage(baseCI, from: fullExtent) {
            orientedCG = materialized
        } else {
            orientedCG = cgImage
        }

        // 1. Gather candidate regions from CoreML CurioBarcodeRegionDetector + VNDetectRectanglesRequest
        let candidates = proposeBarcodeRegions(in: orientedCG)

        var seenKeys = Set<String>()
        var aggregated: [DetectedBarcodeResult] = []

        func mergeResults(_ hits: [DetectedBarcodeResult]) {
            for hit in hits {
                let key = "\(hit.symbology.rawValue)|\(hit.payload)"
                if seenKeys.insert(key).inserted {
                    aggregated.append(hit)
                }
            }
        }

        // 2. Evaluate enhanced crops on top candidate regions
        for region in candidates.prefix(6) {
            if let enhancedCrop = buildEnhancedCropCGImage(from: baseCI, region: region) {
                let hits = performDirectVisionPass(
                    cgImage: enhancedCrop,
                    orientation: .up,
                    symbologies: symbologies,
                    detectedViaPreDetector: true
                )
                mergeResults(hits)
            }
        }
        if !aggregated.isEmpty {
            return aggregated
        }

        // 3. Full-frame adaptive contrast + sharpening + rotation (45° / 90°) recovery for low-contrast / diagonal codes
        let recoveryAngles: [CGFloat] = [0, .pi / 4, -.pi / 4]
        for angle in recoveryAngles {
            if let enhancedFull = buildEnhancedFullFrameCGImage(from: baseCI, rotationRadians: angle) {
                let hits = performDirectVisionPass(
                    cgImage: enhancedFull,
                    orientation: .up,
                    symbologies: symbologies,
                    detectedViaPreDetector: true
                )
                mergeResults(hits)
                if !aggregated.isEmpty {
                    return aggregated
                }
            }
        }
        return aggregated
        #else
        return []
        #endif
    }

    private static func proposeBarcodeRegions(in cgImage: CGImage) -> [CandidateRegion] {
        var proposals: [CandidateRegion] = []
        var requests: [VNRequest] = []

        #if canImport(CoreML)
        var coreMLReq: VNCoreMLRequest?
        if let model = cachedPreDetectorModel {
            let req = VNCoreMLRequest(model: model)
            req.imageCropAndScaleOption = .scaleFill
            coreMLReq = req
            requests.append(req)
        }
        #endif

        let rectReq = VNDetectRectanglesRequest()
        rectReq.minimumAspectRatio = 0.14
        rectReq.maximumAspectRatio = 1.0
        rectReq.minimumSize = 0.04
        rectReq.minimumConfidence = 0.35
        rectReq.maximumObservations = 6
        requests.append(rectReq)

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform(requests)

        #if canImport(CoreML)
        if let mlResults = coreMLReq?.results as? [VNRecognizedObjectObservation] {
            for obs in mlResults where obs.confidence >= 0.12 {
                proposals.append(
                    CandidateRegion(
                        normalizedBox: obs.boundingBox,
                        quadCorners: nil,
                        score: obs.confidence + 0.25
                    )
                )
            }
        }
        #endif

        if let rectResults = rectReq.results {
            for rectObs in rectResults {
                proposals.append(
                    CandidateRegion(
                        normalizedBox: rectObs.boundingBox,
                        quadCorners: (
                            topLeft: rectObs.topLeft,
                            topRight: rectObs.topRight,
                            bottomLeft: rectObs.bottomLeft,
                            bottomRight: rectObs.bottomRight
                        ),
                        score: rectObs.confidence
                    )
                )
            }
        }

        // Add high-density foreground cluster proposals (catches tiny barcodes embedded inside large whitespace/documents)
        if let foregroundBox = detectHighGradientForegroundBox(in: cgImage) {
            proposals.append(CandidateRegion(normalizedBox: foregroundBox, quadCorners: nil, score: 0.70))
        }

        proposals.sort { $0.score > $1.score }
        return nonMaxSuppress(proposals, iouThreshold: 0.55)
    }

    private static func detectHighGradientForegroundBox(in cgImage: CGImage) -> CGRect? {
        let sampleW = 96
        let sampleH = 96
        guard cgImage.width > 160 || cgImage.height > 160 else { return nil }
        var gray = [UInt8](repeating: 255, count: sampleW * sampleH)
        let graySpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &gray,
            width: sampleW,
            height: sampleH,
            bitsPerComponent: 8,
            bytesPerRow: sampleW,
            space: graySpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = .low
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleW, height: sampleH))

        // Locate grid cells with strong horizontal+vertical bar transition gradients
        var minGX = sampleW, maxGX = -1, minGY = sampleH, maxGY = -1
        let cell = 6
        let gridW = sampleW / cell
        let gridH = sampleH / cell

        for gy in 0..<gridH {
            for gx in 0..<gridW {
                var gradSum = 0
                for dy in 0..<cell {
                    let y = gy * cell + dy
                    for dx in 0..<(cell - 1) {
                        let x = gx * cell + dx
                        let a = Int(gray[y * sampleW + x])
                        let b = Int(gray[y * sampleW + x + 1])
                        gradSum += abs(a - b)
                    }
                }
                if gradSum >= 520 {
                    minGX = min(minGX, gx)
                    maxGX = max(maxGX, gx)
                    minGY = min(minGY, gy)
                    maxGY = max(maxGY, gy)
                }
            }
        }

        guard maxGX >= minGX, maxGY >= minGY else { return nil }
        let normX = Double(minGX * cell) / Double(sampleW)
        let normTopY = Double(minGY * cell) / Double(sampleH)
        let normW = Double((maxGX - minGX + 1) * cell) / Double(sampleW)
        let normH = Double((maxGY - minGY + 1) * cell) / Double(sampleH)
        guard normW < 0.88 || normH < 0.88 else { return nil }
        // Vision normalized coordinates have origin at bottom-left
        let normBottomY = max(0.0, 1.0 - normTopY - normH)
        return CGRect(x: normX, y: normBottomY, width: normW, height: normH)
    }

    private static func nonMaxSuppress(_ regions: [CandidateRegion], iouThreshold: CGFloat) -> [CandidateRegion] {
        var kept: [CandidateRegion] = []
        for cand in regions {
            let overlaps = kept.contains { existing in
                let inter = existing.normalizedBox.intersection(cand.normalizedBox)
                guard !inter.isNull, inter.width > 0, inter.height > 0 else { return false }
                let interArea = inter.width * inter.height
                let unionArea = existing.normalizedBox.width * existing.normalizedBox.height
                    + cand.normalizedBox.width * cand.normalizedBox.height - interArea
                return unionArea > 0 && (interArea / unionArea) > iouThreshold
            }
            if !overlaps {
                kept.append(cand)
            }
        }
        return kept
    }

    #if canImport(CoreImage)
    private static func buildEnhancedCropCGImage(from baseCI: CIImage, region: CandidateRegion) -> CGImage? {
        let ext = baseCI.extent
        var working: CIImage

        if let quad = region.quadCorners,
           let persp = CIFilter(name: "CIPerspectiveCorrection") {
            func denorm(_ pt: CGPoint) -> CIVector {
                CIVector(x: ext.minX + pt.x * ext.width, y: ext.minY + pt.y * ext.height)
            }
            persp.setValue(baseCI, forKey: kCIInputImageKey)
            persp.setValue(denorm(quad.topLeft), forKey: "inputTopLeft")
            persp.setValue(denorm(quad.topRight), forKey: "inputTopRight")
            persp.setValue(denorm(quad.bottomLeft), forKey: "inputBottomLeft")
            persp.setValue(denorm(quad.bottomRight), forKey: "inputBottomRight")
            if let corrected = persp.outputImage, corrected.extent.width > 16, corrected.extent.height > 16 {
                working = corrected
            } else {
                return nil
            }
        } else {
            let padX = max(0.035, region.normalizedBox.width * 0.14)
            let padY = max(0.035, region.normalizedBox.height * 0.14)
            let padded = region.normalizedBox.insetBy(dx: -padX, dy: -padY)
                .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard !padded.isNull, padded.width > 0.02, padded.height > 0.02 else { return nil }
            let cropRect = CGRect(
                x: ext.minX + padded.minX * ext.width,
                y: ext.minY + padded.minY * ext.height,
                width: padded.width * ext.width,
                height: padded.height * ext.height
            ).integral
            working = baseCI.cropped(to: cropRect)
        }

        // Upscale tiny crops so Vision has crisp >= 640px sampling density
        let minTargetDim: CGFloat = 640
        let maxCurrent = max(working.extent.width, working.extent.height)
        if maxCurrent > 0 && maxCurrent < minTargetDim {
            let scale = min(4.0, (minTargetDim / maxCurrent).rounded(.up))
            working = working.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        working = applyContrastAndSharpen(to: working)
        return materializeWithQuietBorder(working)
    }

    private static func buildEnhancedFullFrameCGImage(from baseCI: CIImage, rotationRadians: CGFloat) -> CGImage? {
        var working = baseCI
        if abs(rotationRadians) > 0.001 {
            working = working.transformed(by: CGAffineTransform(rotationAngle: rotationRadians))
        }
        working = applyContrastAndSharpen(to: working)
        return materializeWithQuietBorder(working)
    }

    private static func applyContrastAndSharpen(to image: CIImage) -> CIImage {
        var current = image
        if let controls = CIFilter(name: "CIColorControls") {
            controls.setValue(current, forKey: kCIInputImageKey)
            controls.setValue(0.0, forKey: kCIInputSaturationKey)
            controls.setValue(1.42, forKey: kCIInputContrastKey)
            controls.setValue(0.03, forKey: kCIInputBrightnessKey)
            if let out = controls.outputImage {
                current = out
            }
        }
        if let sharpen = CIFilter(name: "CIUnsharpMask") {
            sharpen.setValue(current, forKey: kCIInputImageKey)
            sharpen.setValue(1.5, forKey: kCIInputRadiusKey)
            sharpen.setValue(0.85, forKey: kCIInputIntensityKey)
            if let out = sharpen.outputImage {
                current = out
            }
        }
        return current
    }

    private static func materializeWithQuietBorder(_ ciImage: CIImage) -> CGImage? {
        let extent = ciImage.extent.integral
        guard extent.width > 8, extent.height > 8, extent.width <= 4096, extent.height <= 4096,
              let rawCG = enhancementCIContext.createCGImage(ciImage, from: extent) else {
            return nil
        }
        let border = 24
        let outW = rawCG.width + border * 2
        let outH = rawCG.height + border * 2
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return rawCG
        }
        ctx.interpolationQuality = .none
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))
        ctx.draw(rawCG, in: CGRect(x: border, y: border, width: rawCG.width, height: rawCG.height))
        return ctx.makeImage()
    }
    #endif

    // MARK: - Observation Extraction & Exact Symbology Mapping

    private static func convertObservations(
        _ observations: [VNBarcodeObservation],
        detectedViaPreDetector: Bool
    ) -> [DetectedBarcodeResult] {
        var seen = Set<String>()
        var results: [DetectedBarcodeResult] = []

        for obs in observations {
            let rawData = obs.payloadData
            let extractedString: String? = {
                if var str = obs.payloadStringValue {
                    // Recover UTF-8 when a PDF417 decoder surfaces UTF-8 multi-byte sequences via ISO-8859-1 default GLI
                    if (obs.symbology == .pdf417 || obs.symbology == .microPDF417),
                       str.unicodeScalars.contains(where: { $0.value >= 128 && $0.value <= 255 }),
                       let latin1 = str.data(using: .isoLatin1),
                       let recoveredUTF8 = String(data: latin1, encoding: .utf8),
                       recoveredUTF8 != str {
                        str = recoveredUTF8
                    }
                    // Never strip AAMVA / control delimiters (\r, \n, \u{1E}, \u{1C}, \u{1D}) or fixed-width fields!
                    if BarcodeEngine.hasSignificantControlOrAAMVAStructure(str) {
                        return str.isEmpty ? nil : str
                    }
                    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                }
                if let rawData, !rawData.isEmpty {
                    return String(data: rawData, encoding: .utf8) ?? String(data: rawData, encoding: .isoLatin1)
                }
                return nil
            }()

            guard var payload = extractedString, !payload.isEmpty else { continue }

            let supplemental: String? = {
                guard let sup = obs.supplementalPayloadString?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !sup.isEmpty else {
                    return nil
                }
                return sup
            }()

            let mappedSymbology = mapVisionSymbology(
                obs.symbology,
                payload: payload,
                isGS1DataCarrier: obs.isGS1DataCarrier
            )

            // Combine EAN-13 / ISBN-13 supplemental 2- or 5-digit price/issue add-on cleanly if present
            if mappedSymbology == .ean13, let supplemental, !payload.contains("+") {
                let digits = payload.filter(\.isWholeNumber)
                if digits.count == 13 && (supplemental.count == 2 || supplemental.count == 5) {
                    payload = "\(digits)+\(supplemental)"
                }
            }

            let pdf417Layout: DetectedPDF417Layout? = {
                #if canImport(CoreImage)
                if let desc = obs.barcodeDescriptor as? CIPDF417CodeDescriptor {
                    let totalCells = desc.columnCount * desc.rowCount
                    let payloadBytes = Array(desc.errorCorrectedPayload)
                    var candidates: [Int] = []
                    if payloadBytes.count >= 2 {
                        candidates.append(Int(payloadBytes[0]) | (Int(payloadBytes[1]) << 8))
                        candidates.append((Int(payloadBytes[0]) << 8) | Int(payloadBytes[1]))
                    }
                    candidates.append(payloadBytes.count / 2)

                    var inferredECLevel = -1
                    for cw0 in candidates where cw0 >= 1 && cw0 <= min(928, totalCells) {
                        let eccWords = totalCells - cw0
                        for lvl in 0...8 where eccWords == (1 << (lvl + 1)) {
                            inferredECLevel = lvl
                            break
                        }
                        if inferredECLevel >= 0 { break }
                    }

                    return DetectedPDF417Layout(
                        columnCount: desc.columnCount,
                        rowCount: desc.rowCount,
                        errorCorrectionLevel: inferredECLevel,
                        isCompact: desc.isCompact
                    )
                }
                #endif
                return nil
            }()

            let dedupeKey = "\(mappedSymbology.rawValue)|\(payload)"
            guard seen.insert(dedupeKey).inserted else { continue }

            results.append(
                DetectedBarcodeResult(
                    payload: payload,
                    rawPayloadData: rawData,
                    supplementalPayload: supplemental,
                    symbology: mappedSymbology,
                    rawSymbologyIdentifier: obs.symbology.rawValue,
                    confidence: obs.confidence,
                    isGS1DataCarrier: obs.isGS1DataCarrier,
                    isColorInverted: obs.isColorInverted,
                    boundingBox: BarcodeNormalizedRect(obs.boundingBox),
                    pdf417Layout: pdf417Layout,
                    detectedViaPreDetector: detectedViaPreDetector
                )
            )
        }
        return results
    }

    public static func mapVisionSymbology(
        _ sym: VNBarcodeSymbology,
        payload: String,
        isGS1DataCarrier: Bool = false
    ) -> BarcodeSymbologyKind {
        switch sym {
        case .qr, .microQR:
            return .qr
        case .dataMatrix:
            return .dataMatrix
        case .pdf417, .microPDF417:
            return .pdf417
        case .aztec:
            return .aztec
        case .ean13:
            // Vision decodes 12-digit UPC-A as EAN-13 with a leading "0"
            let clean = (payload.split(separator: "+").first.map(String.init) ?? payload).filter(\.isWholeNumber)
            if clean.count == 12 && BarcodeEngine.verifyGS1Mod10(clean) {
                return .upca
            }
            return .ean13
        case .ean8:
            return .ean8
        case .upce:
            return .upce
        case .itf14, .i2of5, .i2of5Checksum:
            let clean = payload.filter(\.isWholeNumber)
            return clean.count == 14 ? .itf14 : .code128
        case .code39, .code39Checksum, .code39FullASCII, .code39FullASCIIChecksum:
            return .code39
        case .code93, .code93i:
            return .code93
        case .codabar:
            return .codabar
        case .gs1DataBar, .gs1DataBarExpanded, .gs1DataBarLimited:
            return .gs1_128
        case .code128:
            return (isGS1DataCarrier || payload.hasPrefix("\u{1D}") || payload.hasPrefix("(01)")) ? .gs1_128 : .code128
        default:
            return .code128
        }
    }
}
#endif
