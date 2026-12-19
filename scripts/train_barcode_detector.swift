#!/usr/bin/env swift
import CoreGraphics
import CoreImage
import CreateML
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Reproducible offline trainer for Curio's compact on-device CoreML barcode region pre-detector.
// Uses Apple CreateML transfer-learning object detection (ScenePrint feature extractor) so the compiled
// .mlmodelc bundle reuses the OS Neural Engine backbone and stays compact (~1-2 MB).

struct AnnotationBox: Codable {
    struct Coordinates: Codable {
        let x: Int
        let y: Int
        let width: Int
        let height: Int
    }
    let label: String
    let coordinates: Coordinates
}

struct ImageAnnotationEntry: Codable {
    let imagefilename: String
    let annotation: [AnnotationBox]
}

func makeSyntheticBarcodePatch(kind: Int, seed: Int) -> CGImage? {
    let ciCtx = CIContext()
    switch kind % 3 {
    case 0:
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data("https://curiodb.app/item/\(seed)".utf8), forKey: "inputMessage")
        f.setValue("M", forKey: "inputCorrectionLevel")
        guard let out = f.outputImage else { return nil }
        let scaled = out.transformed(by: CGAffineTransform(scaleX: 5, y: 5))
        return ciCtx.createCGImage(scaled, from: scaled.extent.integral)
    case 1:
        guard let f = CIFilter(name: "CIPDF417BarcodeGenerator") else { return nil }
        f.setValue(Data("ANSI 636014100002DLDAQD\(100000 + seed)\nDCSCURIO\nDACSTUDIO\r".utf8), forKey: "inputMessage")
        f.setValue(4, forKey: "inputCorrectionLevel")
        guard let out = f.outputImage else { return nil }
        let scaled = out.transformed(by: CGAffineTransform(scaleX: 3, y: 3))
        return ciCtx.createCGImage(scaled, from: scaled.extent.integral)
    default:
        guard let f = CIFilter(name: "CICode128BarcodeGenerator") else { return nil }
        f.setValue(Data("CURIO-SKU-\(1000 + seed)".utf8), forKey: "inputMessage")
        f.setValue(4.0, forKey: "inputQuietSpace")
        guard let out = f.outputImage else { return nil }
        let scaled = out.transformed(by: CGAffineTransform(scaleX: 3, y: 2.2))
        return ciCtx.createCGImage(scaled, from: scaled.extent.integral)
    }
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "TrainBarcodeDetector", code: 1)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "TrainBarcodeDetector", code: 2)
    }
}

let fm = FileManager.default
let repoRoot = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
let tempDatasetDir = fm.temporaryDirectory.appendingPathComponent("curio-barcode-detector-train-\(UUID().uuidString)", isDirectory: true)
try fm.createDirectory(at: tempDatasetDir, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tempDatasetDir) }

let canvasSize = 416
let sampleCount = 36
var annotations: [ImageAnnotationEntry] = []
let colorSpace = CGColorSpaceCreateDeviceRGB()

for idx in 0..<sampleCount {
    guard let patch = makeSyntheticBarcodePatch(kind: idx, seed: idx * 17 + 3),
          let ctx = CGContext(
              data: nil,
              width: canvasSize,
              height: canvasSize,
              bitsPerComponent: 8,
              bytesPerRow: canvasSize * 4,
              space: colorSpace,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          ) else {
        continue
    }

    // Background luminance + realistic clutter lines/cards
    let bg = CGFloat(0.72 + Double((idx * 13) % 22) * 0.01)
    ctx.setFillColor(red: bg, green: bg - 0.02, blue: bg - 0.03, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: 0, width: canvasSize, height: canvasSize))

    ctx.setFillColor(red: bg - 0.16, green: bg - 0.15, blue: bg - 0.14, alpha: 0.45)
    for k in 0..<5 {
        let rx = CGFloat((idx * 37 + k * 71) % (canvasSize - 80))
        let ry = CGFloat((idx * 53 + k * 67) % (canvasSize - 40))
        ctx.fill(CGRect(x: rx, y: ry, width: 64, height: 10))
    }

    let is2DSquare = (idx % 3 == 0)
    let drawW = is2DSquare ? (96 + (idx % 4) * 26) : (168 + (idx % 4) * 32)
    let drawH = is2DSquare ? drawW : (68 + (idx % 3) * 18)
    let margin = 24
    let originX = margin + ((idx * 61) % max(1, canvasSize - drawW - margin * 2))
    let originYTop = margin + ((idx * 47) % max(1, canvasSize - drawH - margin * 2))
    let cgY = canvasSize - originYTop - drawH

    // White sticker backing + nearest-neighbor barcode patch
    ctx.interpolationQuality = .none
    ctx.setFillColor(red: 0.98, green: 0.98, blue: 0.98, alpha: 1.0)
    ctx.fill(CGRect(x: originX - 6, y: cgY - 6, width: drawW + 12, height: drawH + 12))
    ctx.draw(patch, in: CGRect(x: originX, y: cgY, width: drawW, height: drawH))

    guard let composite = ctx.makeImage() else { continue }
    let fname = String(format: "sample_%03d.png", idx)
    try writePNG(composite, to: tempDatasetDir.appendingPathComponent(fname))

    // CreateML JSON object-detector coordinates specify box center (x, y) from top-left + (width, height)
    let centerX = originX + drawW / 2
    let centerY = originYTop + drawH / 2
    annotations.append(
        ImageAnnotationEntry(
            imagefilename: fname,
            annotation: [
                AnnotationBox(
                    label: "barcode",
                    coordinates: .init(x: centerX, y: centerY, width: drawW + 12, height: drawH + 12)
                )
            ]
        )
    )
}

let jsonData = try JSONEncoder().encode(annotations)
try jsonData.write(to: tempDatasetDir.appendingPathComponent("annotations.json"))

print("Training CreateML transfer-learning barcode pre-detector on \(annotations.count) synthetic scenes…")
let params = MLObjectDetector.ModelParameters(
    validation: .split(strategy: .fixed(ratio: 0.0, seed: 42)),
    maxIterations: 25,
    algorithm: .transferLearning(.objectPrint(revision: 1))
)
let detector = try MLObjectDetector(
    trainingData: .directoryWithImagesAndJsonAnnotation(at: tempDatasetDir),
    parameters: params,
    annotationType: .boundingBox(units: .pixel, origin: .topLeft, anchor: .center)
)

let mlmodelURL = fm.temporaryDirectory.appendingPathComponent("CurioBarcodeRegionDetector.mlmodel")
try? fm.removeItem(at: mlmodelURL)
let metadata = MLModelMetadata(
    author: "Curio",
    shortDescription: "On-device transfer-learning barcode bounding-box region pre-detector for difficult/cluttered scans.",
    license: "GPL-3.0",
    version: "1.0"
)
try detector.write(to: mlmodelURL, metadata: metadata)

let resourcesDir = repoRoot.appendingPathComponent("Packages/CurioCore/Sources/CurioCore/Resources", isDirectory: true)
try fm.createDirectory(at: resourcesDir, withIntermediateDirectories: true)
let compiledDest = resourcesDir.appendingPathComponent("CurioBarcodeRegionDetector.mlmodelc", isDirectory: true)
try? fm.removeItem(at: compiledDest)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
proc.arguments = ["coremlcompiler", "compile", mlmodelURL.path, resourcesDir.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0, fm.fileExists(atPath: compiledDest.path) else {
    throw NSError(domain: "TrainBarcodeDetector", code: Int(proc.terminationStatus))
}
try? fm.removeItem(at: mlmodelURL)
print("Compiled CoreML barcode region pre-detector to \(compiledDest.path)")
