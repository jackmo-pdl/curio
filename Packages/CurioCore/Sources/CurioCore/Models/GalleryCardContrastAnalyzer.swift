import CoreGraphics
import Foundation

/// Resolved WCAG 2.1 contrast-verified palette for `GalleryCardStyle.pillOverlay` cards.
public struct GalleryOverlayContrastSpec: Hashable, Sendable {
    /// When `true`, renders a near-black (`#14161D`) Title pill with white ink and dark (`#111318`) adjacent metadata ink.
    /// When `false`, renders a solid white (`#FFFFFF`) Title pill with dark (`#111318`) ink and white (`#FFFFFF`) adjacent metadata ink.
    public let usesDarkPill: Bool
    /// When `true`, the subtle bottom linear vignette darkens toward black; when `false`, it lightens toward white.
    public let vignetteIsDark: Bool
    /// Peak bottom-edge opacity (`0.0...0.84`) of the unblurred linear vignette, solved so adjacent metadata ink achieves WCAG >= 4.5:1 (>= 7.0:1 in increased contrast).
    public let vignettePeakOpacity: Double
    /// Average WCAG relative luminance (`0.0...1.0`) sampled across the bottom strip of the image.
    public let averageBottomLuminance: Double
    /// Guaranteed worst-case WCAG 2.1 contrast ratio of the adjacent metadata ink against the vignette-composited bottom strip.
    public let minimumAdjacentTextContrastRatio: Double
    /// Guaranteed WCAG 2.1 contrast ratio of the Title ink inside the solid capsule pill.
    public let pillTextContrastRatio: Double

    public init(
        usesDarkPill: Bool,
        vignetteIsDark: Bool,
        vignettePeakOpacity: Double,
        averageBottomLuminance: Double,
        minimumAdjacentTextContrastRatio: Double,
        pillTextContrastRatio: Double
    ) {
        self.usesDarkPill = usesDarkPill
        self.vignetteIsDark = vignetteIsDark
        self.vignettePeakOpacity = vignettePeakOpacity
        self.averageBottomLuminance = averageBottomLuminance
        self.minimumAdjacentTextContrastRatio = minimumAdjacentTextContrastRatio
        self.pillTextContrastRatio = pillTextContrastRatio
    }

    public static let defaultDarkBackdrop = GalleryOverlayContrastSpec(
        usesDarkPill: false,
        vignetteIsDark: true,
        vignettePeakOpacity: 0.48,
        averageBottomLuminance: 0.18,
        minimumAdjacentTextContrastRatio: 7.2,
        pillTextContrastRatio: 17.9
    )
}

/// Pure CoreGraphics sRGB luminance and WCAG 2.1 contrast solver for unblurred Gallery Pill Overlay cards.
public enum GalleryCardContrastAnalyzer {
    // Near-black ink/pill (`#111318` -> sRGB 17, 19, 24)
    public static let darkInkSRGB: (r: Double, g: Double, b: Double) = (17.0 / 255.0, 19.0 / 255.0, 24.0 / 255.0)
    // Solid dark pill fill (`#14161D` -> sRGB 20, 22, 29)
    public static let darkPillFillSRGB: (r: Double, g: Double, b: Double) = (20.0 / 255.0, 22.0 / 255.0, 29.0 / 255.0)
    // Pure white ink / solid white pill fill (`#FFFFFF`)
    public static let whiteSRGB: (r: Double, g: Double, b: Double) = (1.0, 1.0, 1.0)

    /// Linearizes a single normalized sRGB channel (`0.0...1.0`) per IEC 61966-2-1 / WCAG 2.1.
    public static func linearizeSRGB(_ channel: Double) -> Double {
        let clamped = max(0.0, min(1.0, channel))
        if clamped <= 0.04045 {
            return clamped / 12.92
        }
        return pow((clamped + 0.055) / 1.055, 2.4)
    }

    /// Computes WCAG 2.1 relative luminance (`0.0...1.0`) from normalized sRGB channels.
    public static func relativeLuminance(r: Double, g: Double, b: Double) -> Double {
        0.2126 * linearizeSRGB(r) + 0.7152 * linearizeSRGB(g) + 0.0722 * linearizeSRGB(b)
    }

    /// Computes WCAG 2.1 contrast ratio (`1.0...21.0`) between two relative luminances.
    public static func contrastRatio(_ l1: Double, _ l2: Double) -> Double {
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// Analyzes the bottom `bottomFraction` (`default 0.32`) of `cgImage` by downsampling into a `16x8` sRGB grid
    /// and solving for an accessible pill + vignette specification without blurring the artwork.
    public static func analyze(
        cgImage: CGImage,
        bottomFraction: Double = 0.32,
        increasedContrast: Bool = false
    ) -> GalleryOverlayContrastSpec {
        let imgW = cgImage.width
        let imgH = cgImage.height
        guard imgW > 0, imgH > 0 else {
            return .defaultDarkBackdrop
        }

        let clampedFraction = max(0.15, min(1.0, bottomFraction))
        let stageAspect = 4.0 / 3.0
        let imgAspect = Double(imgW) / Double(imgH)
        let visX: Double
        let visY: Double
        let visW: Double
        let visH: Double
        if imgAspect > stageAspect {
            visH = Double(imgH)
            visW = visH * stageAspect
            visX = (Double(imgW) - visW) * 0.5
            visY = 0.0
        } else {
            visW = Double(imgW)
            visH = visW / stageAspect
            visX = 0.0
            visY = (Double(imgH) - visH) * 0.5
        }

        let cropW = max(1, min(imgW, Int(visW.rounded())))
        let cropH = max(1, min(imgH, Int((visH * clampedFraction).rounded())))
        let cropX = max(0, min(imgW - cropW, Int(visX.rounded())))
        let cropY = max(0, min(imgH - cropH, Int((visY + visH - Double(cropH)).rounded())))
        let cropRect = CGRect(x: cropX, y: cropY, width: cropW, height: cropH)
        let sampledSource = cgImage.cropping(to: cropRect) ?? cgImage

        let gridW = 16
        let gridH = 8
        var pixels = [UInt8](repeating: 0, count: gridW * gridH * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        guard let ctx = CGContext(
            data: &pixels,
            width: gridW,
            height: gridH,
            bitsPerComponent: 8,
            bytesPerRow: gridW * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return .defaultDarkBackdrop
        }

        ctx.interpolationQuality = .medium
        ctx.draw(sampledSource, in: CGRect(x: 0, y: 0, width: gridW, height: gridH))

        var samples: [(r: Double, g: Double, b: Double, lum: Double)] = []
        samples.reserveCapacity(gridW * gridH)

        for idx in stride(from: 0, to: pixels.count, by: 4) {
            let a = Double(pixels[idx + 3]) / 255.0
            let r: Double
            let g: Double
            let b: Double
            if a > 0.001 {
                // Unpremultiply against a neutral mid-light card backing if translucent
                let rawR = min(1.0, (Double(pixels[idx]) / 255.0) / a)
                let rawG = min(1.0, (Double(pixels[idx + 1]) / 255.0) / a)
                let rawB = min(1.0, (Double(pixels[idx + 2]) / 255.0) / a)
                r = rawR * a + 0.94 * (1.0 - a)
                g = rawG * a + 0.94 * (1.0 - a)
                b = rawB * a + 0.95 * (1.0 - a)
            } else {
                r = 0.94
                g = 0.94
                b = 0.95
            }
            samples.append((r, g, b, relativeLuminance(r: r, g: g, b: b)))
        }

        return solve(samples: samples, increasedContrast: increasedContrast)
    }

    /// Pure deterministic solver over normalized sRGB samples (exposed for direct unit testing).
    public static func solve(
        samples: [(r: Double, g: Double, b: Double, lum: Double)],
        increasedContrast: Bool = false
    ) -> GalleryOverlayContrastSpec {
        guard !samples.isEmpty else { return .defaultDarkBackdrop }

        let targetContrast = increasedContrast ? 7.2 : 5.2
        let avgLum = samples.reduce(0.0) { $0 + $1.lum } / Double(samples.count)
        let sortedLums = samples.map(\.lum).sorted()
        let p10Lum = sortedLums[max(0, min(sortedLums.count - 1, Int(Double(sortedLums.count - 1) * 0.10)))]
        let p50Lum = sortedLums[max(0, min(sortedLums.count - 1, Int(Double(sortedLums.count - 1) * 0.50)))]

        let darkInkLum = relativeLuminance(r: darkInkSRGB.r, g: darkInkSRGB.g, b: darkInkSRGB.b)
        let darkPillLum = relativeLuminance(r: darkPillFillSRGB.r, g: darkPillFillSRGB.g, b: darkPillFillSRGB.b)
        let whiteLum = 1.0

        // Choose dark pill + dark adjacent ink over a clean light frost when the bottom band is predominantly bright
        // (including white-backdrop product/album studio shots where a centered object lowers p10Lum).
        let preferLightTheme = (avgLum > 0.52 && p10Lum > 0.24) || (avgLum > 0.54 && p50Lum > 0.65)

        // Secondary text sits across the feathered bottom vignette band where effective strength is ~0.76 * peakOpacity.
        let effectiveBandFactor = 0.76

        if preferLightTheme {
            let minAlpha = increasedContrast ? 0.38 : 0.24
            let solvedPeak = solveVignettePeakOpacity(
                samples: samples,
                vignetteIsDark: false,
                inkLuminance: darkInkLum,
                targetContrast: targetContrast,
                minPeak: minAlpha,
                maxPeak: 0.90,
                bandFactor: effectiveBandFactor
            )
            let worstContrast = worstCompositedContrast(
                samples: samples,
                vignetteIsDark: false,
                effectiveAlpha: solvedPeak * effectiveBandFactor,
                inkLuminance: darkInkLum
            )
            if worstContrast >= (increasedContrast ? 7.0 : 4.5) {
                return GalleryOverlayContrastSpec(
                    usesDarkPill: true,
                    vignetteIsDark: false,
                    vignettePeakOpacity: solvedPeak,
                    averageBottomLuminance: avgLum,
                    minimumAdjacentTextContrastRatio: worstContrast,
                    pillTextContrastRatio: contrastRatio(whiteLum, darkPillLum)
                )
            }
        }

        // Default / high-variance path: solid white Title pill (dark ink) + white adjacent ink over dark vignette.
        let minDarkAlpha = increasedContrast ? 0.42 : 0.28
        let solvedDarkPeak = solveVignettePeakOpacity(
            samples: samples,
            vignetteIsDark: true,
            inkLuminance: whiteLum,
            targetContrast: targetContrast,
            minPeak: minDarkAlpha,
            maxPeak: 0.90,
            bandFactor: effectiveBandFactor
        )
        let worstDarkContrast = worstCompositedContrast(
            samples: samples,
            vignetteIsDark: true,
            effectiveAlpha: solvedDarkPeak * effectiveBandFactor,
            inkLuminance: whiteLum
        )

        return GalleryOverlayContrastSpec(
            usesDarkPill: false,
            vignetteIsDark: true,
            vignettePeakOpacity: solvedDarkPeak,
            averageBottomLuminance: avgLum,
            minimumAdjacentTextContrastRatio: worstDarkContrast,
            pillTextContrastRatio: contrastRatio(whiteLum, darkInkLum)
        )
    }

    private static func solveVignettePeakOpacity(
        samples: [(r: Double, g: Double, b: Double, lum: Double)],
        vignetteIsDark: Bool,
        inkLuminance: Double,
        targetContrast: Double,
        minPeak: Double,
        maxPeak: Double,
        bandFactor: Double
    ) -> Double {
        if worstCompositedContrast(
            samples: samples,
            vignetteIsDark: vignetteIsDark,
            effectiveAlpha: minPeak * bandFactor,
            inkLuminance: inkLuminance
        ) >= targetContrast {
            return minPeak
        }

        var low = minPeak
        var high = maxPeak
        for _ in 0..<18 {
            let mid = (low + high) * 0.5
            let cr = worstCompositedContrast(
                samples: samples,
                vignetteIsDark: vignetteIsDark,
                effectiveAlpha: mid * bandFactor,
                inkLuminance: inkLuminance
            )
            if cr >= targetContrast {
                high = mid
            } else {
                low = mid
            }
        }
        return high
    }

    private static func worstCompositedContrast(
        samples: [(r: Double, g: Double, b: Double, lum: Double)],
        vignetteIsDark: Bool,
        effectiveAlpha: Double,
        inkLuminance: Double
    ) -> Double {
        let a = max(0.0, min(1.0, effectiveAlpha))
        var worst = Double.greatestFiniteMagnitude
        for s in samples {
            let compR: Double
            let compG: Double
            let compB: Double
            if vignetteIsDark {
                compR = s.r * (1.0 - a)
                compG = s.g * (1.0 - a)
                compB = s.b * (1.0 - a)
            } else {
                compR = s.r * (1.0 - a) + a
                compG = s.g * (1.0 - a) + a
                compB = s.b * (1.0 - a) + a
            }
            let compLum = relativeLuminance(r: compR, g: compG, b: compB)
            worst = min(worst, contrastRatio(inkLuminance, compLum))
        }
        return worst.isFinite ? worst : 1.0
    }
}
