import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Real-App Sneaker Collection Tutorial Presets, Seeder & CoreGraphics Artwork (`CurioCore`)

public enum SneakerTutorialSpec {
    public static let defaultCollectionName = "Sneaker Collection"
    public static let defaultIconName = "shoe"
    public static let defaultAccentHex = "#FF6B35"
    public static let singularItemName = "sneaker"
    public static let pluralItemName = "sneakers"

    public static let modelNameFieldTitle = "Model Name"
    public static let designerFieldTitle = "Designer"
    public static let costFieldTitle = "Cost"
    public static let conditionFieldTitle = "Condition"
    public static let photoFieldTitle = "Photo"
    public static let summaryTotalTitle = "Total Value"
    public static let barcodeFieldTitle = "Barcode"

    public static let thirdSneakerTargetCost: Decimal = 300
    public static let thirdSneakerBarcodeSKU = "SNK-WB-0300"

    public static let conditionOptions: [PicklistOption] = [
        PicklistOption(name: "Deadstock", colorHex: "#34C759", sortOrder: 0),
        PicklistOption(name: "Lightly Worn", colorHex: "#007AFF", sortOrder: 1),
        PicklistOption(name: "Daily Wear", colorHex: "#FF9500", sortOrder: 2)
    ]

    public static let presetFieldsPreview: [(name: String, typeBadge: String, symbolName: String)] = [
        ("Model Name", "Text — Primary Title", "textformat"),
        ("Designer", "Text", "person.crop.rectangle"),
        ("Cost", "Currency (USD)", "dollarsign.circle")
    ]
}

// MARK: - Pure CoreGraphics Sneaker Artwork Generator (Zero UI Framework Imports)

public enum SneakerTutorialArtworkRenderer {
    public enum Colorway: String, CaseIterable, Sendable {
        case chicagoHighTop
        case greyRunner
        case creamBurgundyTrainer
        case cobaltRetroLow
    }

    public static func renderPNGData(for colorway: Colorway) -> Data? {
        let width = 600
        let height = 420
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        let palette = paletteColors(for: colorway)

        // 1. Studio gradient backdrop
        let bgColors = [palette.bgTop, palette.bgBottom] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: CGFloat(height)),
                end: CGPoint(x: CGFloat(width), y: 0),
                options: []
            )
        }

        // 2. Soft floor contact shadow
        ctx.saveGState()
        ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.14))
        ctx.fillEllipse(in: CGRect(x: 92, y: 74, width: 418, height: 34))
        ctx.restoreGState()

        // 3. Outsole
        ctx.saveGState()
        let outsolePath = CGMutablePath()
        outsolePath.addRoundedRect(in: CGRect(x: 96, y: 92, width: 408, height: 22), cornerWidth: 10, cornerHeight: 10)
        ctx.addPath(outsolePath)
        ctx.setFillColor(palette.outsole)
        ctx.fillPath()
        ctx.restoreGState()

        // 4. Sculpted Midsole
        ctx.saveGState()
        let midsolePath = CGMutablePath()
        midsolePath.move(to: CGPoint(x: 94, y: 110))
        midsolePath.addLine(to: CGPoint(x: 506, y: 110))
        midsolePath.addQuadCurve(to: CGPoint(x: 496, y: 142), control: CGPoint(x: 512, y: 128))
        midsolePath.addLine(to: CGPoint(x: 106, y: 148))
        midsolePath.addQuadCurve(to: CGPoint(x: 94, y: 110), control: CGPoint(x: 88, y: 130))
        midsolePath.closeSubpath()
        ctx.addPath(midsolePath)
        ctx.setFillColor(palette.midsole)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.09))
        ctx.setLineWidth(1.5)
        ctx.addPath(midsolePath)
        ctx.strokePath()
        ctx.restoreGState()

        // 5. Main Leather / Mesh Upper Silhouette
        let collarTopY: CGFloat = (colorway == .chicagoHighTop) ? 314 : 254
        ctx.saveGState()
        let upperPath = CGMutablePath()
        upperPath.move(to: CGPoint(x: 106, y: 146))
        upperPath.addQuadCurve(to: CGPoint(x: 122, y: collarTopY), control: CGPoint(x: 96, y: 230))
        upperPath.addLine(to: CGPoint(x: 232, y: collarTopY - 8))
        upperPath.addQuadCurve(to: CGPoint(x: 374, y: 196), control: CGPoint(x: 292, y: 238))
        upperPath.addQuadCurve(to: CGPoint(x: 496, y: 142), control: CGPoint(x: 468, y: 186))
        upperPath.closeSubpath()
        ctx.addPath(upperPath)
        ctx.setFillColor(palette.upperBase)
        ctx.fillPath()
        ctx.restoreGState()

        // 6. Heel Counter & Mudguard Overlay Panels
        ctx.saveGState()
        let overlayPath = CGMutablePath()
        overlayPath.move(to: CGPoint(x: 106, y: 146))
        overlayPath.addQuadCurve(to: CGPoint(x: 120, y: collarTopY - 26), control: CGPoint(x: 98, y: 215))
        overlayPath.addLine(to: CGPoint(x: 204, y: collarTopY - 34))
        overlayPath.addQuadCurve(to: CGPoint(x: 218, y: 146), control: CGPoint(x: 224, y: 205))
        overlayPath.closeSubpath()
        ctx.addPath(overlayPath)
        ctx.setFillColor(palette.overlay)
        ctx.fillPath()

        let toeGuard = CGMutablePath()
        toeGuard.move(to: CGPoint(x: 344, y: 144))
        toeGuard.addQuadCurve(to: CGPoint(x: 382, y: 196), control: CGPoint(x: 350, y: 184))
        toeGuard.addQuadCurve(to: CGPoint(x: 496, y: 142), control: CGPoint(x: 468, y: 186))
        toeGuard.closeSubpath()
        ctx.addPath(toeGuard)
        ctx.setFillColor(palette.overlay)
        ctx.fillPath()
        ctx.restoreGState()

        // 7. Padded Collar Accent
        ctx.saveGState()
        let collarPath = CGMutablePath()
        collarPath.addRoundedRect(
            in: CGRect(x: 118, y: collarTopY - 30, width: 106, height: 30),
            cornerWidth: 10,
            cornerHeight: 10
        )
        ctx.addPath(collarPath)
        ctx.setFillColor(palette.accent)
        ctx.fillPath()
        ctx.restoreGState()

        // 8. Signature Side Stripe / Swoosh Accent
        ctx.saveGState()
        ctx.setFillColor(palette.accent)
        switch colorway {
        case .chicagoHighTop, .cobaltRetroLow:
            let swoosh = CGMutablePath()
            swoosh.move(to: CGPoint(x: 160, y: 218))
            swoosh.addQuadCurve(to: CGPoint(x: 332, y: 176), control: CGPoint(x: 235, y: 162))
            swoosh.addQuadCurve(to: CGPoint(x: 168, y: 236), control: CGPoint(x: 238, y: 186))
            swoosh.closeSubpath()
            ctx.addPath(swoosh)
            ctx.fillPath()
        case .greyRunner:
            let emblem = CGMutablePath()
            emblem.move(to: CGPoint(x: 236, y: 172))
            emblem.addLine(to: CGPoint(x: 254, y: 222))
            emblem.addLine(to: CGPoint(x: 274, y: 222))
            emblem.addLine(to: CGPoint(x: 292, y: 188))
            emblem.addLine(to: CGPoint(x: 304, y: 222))
            emblem.addLine(to: CGPoint(x: 322, y: 222))
            emblem.addLine(to: CGPoint(x: 304, y: 172))
            emblem.addLine(to: CGPoint(x: 285, y: 172))
            emblem.addLine(to: CGPoint(x: 268, y: 204))
            emblem.addLine(to: CGPoint(x: 255, y: 172))
            emblem.closeSubpath()
            ctx.addPath(emblem)
            ctx.fillPath()
        case .creamBurgundyTrainer:
            for offset in [0, 22, 44] {
                let x = CGFloat(232 + offset)
                let stripe = CGMutablePath()
                stripe.move(to: CGPoint(x: x, y: 154))
                stripe.addLine(to: CGPoint(x: x + 11, y: 154))
                stripe.addLine(to: CGPoint(x: x + 27, y: 214))
                stripe.addLine(to: CGPoint(x: x + 16, y: 214))
                stripe.closeSubpath()
                ctx.addPath(stripe)
                ctx.fillPath()
            }
        }
        ctx.restoreGState()

        // 9. Crisp Laces along Eyestay
        ctx.saveGState()
        ctx.setStrokeColor(palette.laces)
        ctx.setLineCap(.round)
        ctx.setLineWidth(5.0)
        for idx in 0..<4 {
            let t = CGFloat(idx) / 3.0
            let lx = 242 + t * 96
            let ly = (collarTopY - 26) - t * 56
            ctx.move(to: CGPoint(x: lx - 10, y: ly + 10))
            ctx.addLine(to: CGPoint(x: lx + 12, y: ly - 6))
        }
        ctx.strokePath()
        ctx.restoreGState()

        guard let cgImage = ctx.makeImage() else {
            return nil
        }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }
        return mutableData as Data
    }

    private struct Palette {
        let bgTop: CGColor
        let bgBottom: CGColor
        let outsole: CGColor
        let midsole: CGColor
        let upperBase: CGColor
        let overlay: CGColor
        let accent: CGColor
        let laces: CGColor
    }

    private static func paletteColors(for colorway: Colorway) -> Palette {
        switch colorway {
        case .chicagoHighTop:
            return Palette(
                bgTop: CGColor(srgbRed: 0.97, green: 0.96, blue: 0.95, alpha: 1.0),
                bgBottom: CGColor(srgbRed: 0.91, green: 0.90, blue: 0.89, alpha: 1.0),
                outsole: CGColor(srgbRed: 0.78, green: 0.14, blue: 0.18, alpha: 1.0),
                midsole: CGColor(srgbRed: 0.98, green: 0.97, blue: 0.95, alpha: 1.0),
                upperBase: CGColor(srgbRed: 0.98, green: 0.98, blue: 0.97, alpha: 1.0),
                overlay: CGColor(srgbRed: 0.80, green: 0.14, blue: 0.18, alpha: 1.0),
                accent: CGColor(srgbRed: 0.11, green: 0.12, blue: 0.14, alpha: 1.0),
                laces: CGColor(srgbRed: 0.13, green: 0.14, blue: 0.16, alpha: 1.0)
            )
        case .greyRunner:
            return Palette(
                bgTop: CGColor(srgbRed: 0.95, green: 0.96, blue: 0.97, alpha: 1.0),
                bgBottom: CGColor(srgbRed: 0.88, green: 0.90, blue: 0.92, alpha: 1.0),
                outsole: CGColor(srgbRed: 0.18, green: 0.19, blue: 0.21, alpha: 1.0),
                midsole: CGColor(srgbRed: 0.96, green: 0.95, blue: 0.91, alpha: 1.0),
                upperBase: CGColor(srgbRed: 0.73, green: 0.75, blue: 0.78, alpha: 1.0),
                overlay: CGColor(srgbRed: 0.53, green: 0.55, blue: 0.58, alpha: 1.0),
                accent: CGColor(srgbRed: 0.25, green: 0.28, blue: 0.33, alpha: 1.0),
                laces: CGColor(srgbRed: 0.95, green: 0.95, blue: 0.93, alpha: 1.0)
            )
        case .creamBurgundyTrainer:
            return Palette(
                bgTop: CGColor(srgbRed: 0.97, green: 0.95, blue: 0.92, alpha: 1.0),
                bgBottom: CGColor(srgbRed: 0.92, green: 0.89, blue: 0.84, alpha: 1.0),
                outsole: CGColor(srgbRed: 0.65, green: 0.44, blue: 0.24, alpha: 1.0),
                midsole: CGColor(srgbRed: 0.72, green: 0.50, blue: 0.29, alpha: 1.0),
                upperBase: CGColor(srgbRed: 0.96, green: 0.94, blue: 0.88, alpha: 1.0),
                overlay: CGColor(srgbRed: 0.88, green: 0.84, blue: 0.76, alpha: 1.0),
                accent: CGColor(srgbRed: 0.49, green: 0.13, blue: 0.19, alpha: 1.0),
                laces: CGColor(srgbRed: 0.94, green: 0.91, blue: 0.84, alpha: 1.0)
            )
        case .cobaltRetroLow:
            return Palette(
                bgTop: CGColor(srgbRed: 0.95, green: 0.97, blue: 1.00, alpha: 1.0),
                bgBottom: CGColor(srgbRed: 0.88, green: 0.92, blue: 0.98, alpha: 1.0),
                outsole: CGColor(srgbRed: 0.11, green: 0.31, blue: 0.74, alpha: 1.0),
                midsole: CGColor(srgbRed: 0.99, green: 0.99, blue: 0.98, alpha: 1.0),
                upperBase: CGColor(srgbRed: 0.98, green: 0.99, blue: 1.00, alpha: 1.0),
                overlay: CGColor(srgbRed: 0.12, green: 0.34, blue: 0.78, alpha: 1.0),
                accent: CGColor(srgbRed: 0.10, green: 0.28, blue: 0.68, alpha: 1.0),
                laces: CGColor(srgbRed: 0.14, green: 0.34, blue: 0.76, alpha: 1.0)
            )
        }
    }
}

// MARK: - Shared `CurioVaultSessionStore` Sneaker Tutorial Operations

@MainActor
public extension CurioVaultSessionStore {
    /// Creates the real `"Sneaker Collection"` pre-configured with `Model Name` (Title), `Designer`, and `Cost` (USD).
    @discardableResult
    func createTutorialSneakerCollection(
        name: String = SneakerTutorialSpec.defaultCollectionName,
        iconName: String = SneakerTutorialSpec.defaultIconName,
        showsIcon: Bool = true,
        accentHex: String = SneakerTutorialSpec.defaultAccentHex,
        parentID: UUID? = nil,
        scheduleSync: Bool = false
    ) throws -> CollectionSchema {
        var created = try createBlankCollection(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? SneakerTutorialSpec.defaultCollectionName
                : name,
            iconName: iconName,
            showsIcon: showsIcon,
            accentHex: accentHex,
            parentID: parentID,
            itemSingularName: SneakerTutorialSpec.singularItemName,
            itemPluralName: SneakerTutorialSpec.pluralItemName,
            browsingMode: .list,
            galleryCardStyle: .framed,
            scheduleSync: scheduleSync
        )
        created.showSummaryRibbon = false
        created.showItemCountInSummary = true
        try updateCollection(created, scheduleSync: scheduleSync)

        // Rename default primary Title field to "Model Name"
        if var primaryField = fields(for: created.id).first(where: \.isPrimaryTitle) {
            primaryField.name = SneakerTutorialSpec.modelNameFieldTitle
            primaryField.sortOrder = 0
            primaryField.showInList = true
            primaryField.showInDocument = true
            primaryField.showInTable = true
            try saveField(primaryField, scheduleSync: scheduleSync)
        }

        // Preset Field 2: Designer (Text)
        let designerField = FieldDefinition(
            collectionID: created.id,
            name: SneakerTutorialSpec.designerFieldTitle,
            kind: .text,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            showInCard: true
        )
        try saveField(designerField, scheduleSync: scheduleSync)

        // Preset Field 3: Cost (Currency USD)
        var costConfig = FieldConfiguration()
        costConfig.currencyCode = "USD"
        let costField = FieldDefinition(
            collectionID: created.id,
            name: SneakerTutorialSpec.costFieldTitle,
            kind: .currency,
            sortOrder: 2,
            showInTable: true,
            showInCard: true,
            configuration: costConfig
        )
        try saveField(costField, scheduleSync: scheduleSync)

        return collections.first(where: { $0.id == created.id }) ?? created
    }

    /// Evaluates live Step 2 schema progress (`Condition` Single-Select, `Photo` Image, and `Total Value` Cost Summary).
    func evaluateTutorialSneakerSchemaProgress(in collectionID: UUID) -> OnboardingTourCoordinator.SchemaSetupProgress {
        guard let col = collections.first(where: { $0.id == collectionID }) else {
            return OnboardingTourCoordinator.SchemaSetupProgress()
        }
        let colFields = fields(for: collectionID)
        let hasCondition = colFields.contains { $0.kind == .select || $0.kind == .multiSelect }
        let hasImage = colFields.contains { $0.kind == .image }
        let hasSummary = col.showSummaryRibbon && !col.summaryEntries.isEmpty
        return OnboardingTourCoordinator.SchemaSetupProgress(
            hasConditionDropdown: hasCondition,
            hasPhotoField: hasImage,
            hasCostSummary: hasSummary
        )
    }

    /// Builds a pre-filled `FieldDefinition` draft for the tutorial's active field-creation prompt.
    func makeTutorialPrefilledFieldDraft(
        kind: FieldKind,
        in collectionID: UUID,
        activeStep: OnboardingTourCoordinator.Step?
    ) -> FieldDefinition? {
        let existing = fields(for: collectionID)
        let sortOrder = existing.count

        switch (activeStep, kind) {
        case (.configureFieldsAndSummary, .select):
            var cfg = FieldConfiguration()
            cfg.inlineOptions = SneakerTutorialSpec.conditionOptions
            return FieldDefinition(
                collectionID: collectionID,
                name: SneakerTutorialSpec.conditionFieldTitle,
                kind: .select,
                sortOrder: sortOrder,
                showInTable: true,
                showInCard: true,
                configuration: cfg
            )

        case (.configureFieldsAndSummary, .image):
            return FieldDefinition(
                collectionID: collectionID,
                name: SneakerTutorialSpec.photoFieldTitle,
                kind: .image,
                sortOrder: sortOrder,
                isCoverImage: !existing.contains(where: \.isCoverImage),
                showInTable: true,
                showInCard: true
            )

        case (.addBarcodeField, .barcode):
            var cfg = FieldConfiguration()
            cfg.barcodeSymbology = .code128
            cfg.barcodeDisplaySize = .standard
            return FieldDefinition(
                collectionID: collectionID,
                name: SneakerTutorialSpec.barcodeFieldTitle,
                kind: .barcode,
                sortOrder: sortOrder,
                showInTable: true,
                showInCard: true,
                configuration: cfg
            )

        default:
            return nil
        }
    }

    /// Seeds the 2 completely filled starter sneaker documents (`$420` + `$210` = `$630`) once Step 2 fields & summary are ready.
    @discardableResult
    func seedInitialTwoTutorialSneakersIfNeeded(
        in collectionID: UUID,
        scheduleSync: Bool = false
    ) -> [DocumentRecord] {
        let existingDocs = documents(in: collectionID)
        guard existingDocs.count < 2 else {
            return existingDocs
        }
        let colFields = fields(for: collectionID)
        let titleField = colFields.first(where: \.isPrimaryTitle)
        let designerField = colFields.first {
            !$0.isPrimaryTitle && $0.kind == .text && $0.name.localizedCaseInsensitiveContains("designer")
        } ?? colFields.first { !$0.isPrimaryTitle && $0.kind == .text }
        let costField = colFields.first { $0.kind == .currency || $0.kind == .decimal }
        let conditionField = colFields.first { $0.kind == .select }
        let imageField = colFields.first { $0.kind == .image }

        // Ensure image field is visible in Table view too
        if var imgF = imageField, !imgF.showInTable {
            imgF.showInTable = true
            try? saveField(imgF, scheduleSync: scheduleSync)
        }

        let conditionOptions: [String] = {
            if let conditionField {
                let resolved = resolvedOptions(for: conditionField).map(\.name)
                if !resolved.isEmpty { return resolved }
            }
            return SneakerTutorialSpec.conditionOptions.map(\.name)
        }()
        let deadstockOption = conditionOptions.first { $0.localizedCaseInsensitiveContains("deadstock") || $0.localizedCaseInsensitiveContains("mint") }
            ?? conditionOptions.first ?? "Deadstock"
        let wornOption = conditionOptions.first { $0.localizedCaseInsensitiveContains("lightly") || $0.localizedCaseInsensitiveContains("good") }
            ?? conditionOptions.dropFirst().first ?? deadstockOption

        let specs: [(model: String, designer: String, cost: Decimal, condition: String, colorway: SneakerTutorialArtworkRenderer.Colorway, filename: String)] = [
            (
                "Air Jordan 1 Retro High OG \"Chicago\"",
                "Nike — Peter Moore",
                Decimal(420),
                deadstockOption,
                .chicagoHighTop,
                "aj1-chicago.png"
            ),
            (
                "New Balance 990v6 Made in USA",
                "New Balance — Teddy Santis",
                Decimal(210),
                wornOption,
                .greyRunner,
                "nb-990v6.png"
            )
        ]

        var seeded: [DocumentRecord] = existingDocs
        for spec in specs {
            if seeded.contains(where: { doc in
                guard let titleField else { return false }
                return doc.values[titleField.id]?.stringValue == spec.model
            }) {
                continue
            }
            var vals: [UUID: FieldValue] = [:]
            if let titleField {
                vals[titleField.id] = .text(spec.model)
            }
            if let designerField {
                vals[designerField.id] = .text(spec.designer)
            }
            if let costField {
                vals[costField.id] = (costField.kind == .currency)
                    ? .currency(spec.cost)
                    : .decimal(NSDecimalNumber(decimal: spec.cost).doubleValue)
            }
            if let conditionField {
                vals[conditionField.id] = .select(spec.condition)
            }
            if let imageField,
               let pngData = SneakerTutorialArtworkRenderer.renderPNGData(for: spec.colorway),
               let mediaRef = try? mediaVault.ingestImageData(pngData, originalFilename: spec.filename) {
                vals[imageField.id] = .media(mediaRef)
            }

            let record = DocumentRecord(collectionID: collectionID, values: vals)
            if let saved = try? upsertDocument(record, scheduleSync: scheduleSync) {
                seeded.append(saved)
            }
        }
        return seeded
    }

    /// Builds the pre-filled 3rd sneaker draft (`Adidas Samba Wales Bonner`) with every field filled EXCEPT `Cost` (`nil`).
    func makeTutorialThirdSneakerDraft(in collectionID: UUID) -> DocumentRecord {
        let colFields = fields(for: collectionID)
        let titleField = colFields.first(where: \.isPrimaryTitle)
        let designerField = colFields.first {
            !$0.isPrimaryTitle && $0.kind == .text && $0.name.localizedCaseInsensitiveContains("designer")
        } ?? colFields.first { !$0.isPrimaryTitle && $0.kind == .text }
        let conditionField = colFields.first { $0.kind == .select }
        let imageField = colFields.first { $0.kind == .image }

        let deadstockOption: String = {
            if let conditionField {
                let opts = resolvedOptions(for: conditionField).map(\.name)
                if let match = opts.first(where: { $0.localizedCaseInsensitiveContains("deadstock") || $0.localizedCaseInsensitiveContains("mint") }) {
                    return match
                }
                if let first = opts.first { return first }
            }
            return "Deadstock"
        }()

        var vals: [UUID: FieldValue] = [:]
        if let titleField {
            vals[titleField.id] = .text("Adidas Samba Wales Bonner")
        }
        if let designerField {
            vals[designerField.id] = .text("Adidas × Grace Wales Bonner")
        }
        if let conditionField {
            vals[conditionField.id] = .select(deadstockOption)
        }
        if let imageField,
           let pngData = SneakerTutorialArtworkRenderer.renderPNGData(for: .creamBurgundyTrainer),
           let mediaRef = try? mediaVault.ingestImageData(pngData, originalFilename: "samba-wales-bonner.png") {
            vals[imageField.id] = .media(mediaRef)
        }
        // Intentionally leave Cost empty so the user enters 300!
        return DocumentRecord(collectionID: collectionID, values: vals)
    }

    /// Populates printable SKU barcodes on the tutorial sneakers once the user generates a barcode in Step 8.
    func backfillCompanionTutorialSneakerBarcodesIfNeeded(
        in collectionID: UUID,
        barcodeFieldID: UUID,
        excludingDocID: UUID,
        scheduleSync: Bool = false
    ) {
        let colFields = fields(for: collectionID)
        let titleField = colFields.first(where: \.isPrimaryTitle)
        for (idx, doc) in documents(in: collectionID).enumerated() where doc.id != excludingDocID {
            let current = doc.values[barcodeFieldID]?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard current.isEmpty else { continue }
            let title = titleField.flatMap { doc.values[$0.id]?.stringValue } ?? ""
            let fallbackSKU: String
            if title.localizedCaseInsensitiveContains("Jordan") {
                fallbackSKU = "SNK-AJ1-0420"
            } else if title.localizedCaseInsensitiveContains("990") {
                fallbackSKU = "SNK-NB6-0210"
            } else {
                fallbackSKU = String(format: "SNK-INV-%03d", idx + 1)
            }
            try? updateDocumentValue(
                docID: doc.id,
                fieldID: barcodeFieldID,
                value: .text(fallbackSKU),
                scheduleSync: scheduleSync
            )
        }
    }
}
