import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Builds Curio's engaging first-launch starter workspace spanning the four everyday & enthusiast hooks:
/// 1. `Places to Try` — Restaurants, coffee bars & listening rooms with live multi-pin Apple Maps & go-to orders
/// 2. `Wishlist & Gift Ideas` + `People & Occasions` (Sub-collection) — Linked gift & grail ideas with budget rollups & drop-alert savings
/// 3. `Recipes & Drinks` — Visual gallery cards with prep timers, tags, and repeating ingredient lists
/// 4. `Subscriptions & Trials` — Live monthly/yearly burn formulas and conditional free-trial cancel deadlines
public enum StarterWorkspaceShowcase {
    private enum ArtworkMotif: Sendable {
        case mapPin
        case showcaseFrame
        case culinaryPlate
        case appBadge
    }

    private static func detUUID(_ index: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-C0DE%08X", index))!
    }

    private static func makeUTCDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return comps.date ?? Date(timeIntervalSince1970: 1_764_000_000)
    }

    private static func parseHexRGB(_ hex: String) -> (CGFloat, CGFloat, CGFloat) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var raw: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&raw)
        let r = CGFloat((raw >> 16) & 0xFF) / 255.0
        let g = CGFloat((raw >> 8) & 0xFF) / 255.0
        let b = CGFloat(raw & 0xFF) / 255.0
        return (r, g, b)
    }

    private static func drawText(
        _ string: String,
        in ctx: CGContext,
        fontSize: CGFloat,
        bold: Bool,
        alpha: CGFloat,
        origin: CGPoint
    ) {
        let fontName = bold ? "HelveticaNeue-Bold" : "HelveticaNeue-Medium"
        let font = CTFontCreateWithName(fontName as CFString, fontSize, nil)
        let color = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        let attrStr = NSAttributedString(string: string, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attrStr)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private static func renderStarterArtworkPNG(
        primaryHex: String,
        secondaryHex: String,
        badgeText: String,
        captionText: String,
        motif: ArtworkMotif,
        width: Int = 360,
        height: Int = 270
    ) -> Data? {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else {
            return nil
        }

        let w = CGFloat(width)
        let h = CGFloat(height)
        let (r1, g1, b1) = parseHexRGB(primaryHex)
        let (r2, g2, b2) = parseHexRGB(secondaryHex)

        let colors = [
            CGColor(srgbRed: r1, green: g1, blue: b1, alpha: 1.0),
            CGColor(srgbRed: r2, green: g2, blue: b2, alpha: 1.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: h),
                end: CGPoint(x: w, y: 0),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }

        ctx.saveGState()
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14))
        ctx.fillEllipse(in: CGRect(x: w * 0.50, y: h * 0.34, width: w * 0.64, height: w * 0.64))
        ctx.restoreGState()

        let safeInsetX: CGFloat = 48
        let rightMotifInset: CGFloat = 44

        switch motif {
        case .mapPin:
            let ringSize = min(w, h) * 0.50
            let ringRect = CGRect(x: w - ringSize - rightMotifInset, y: (h - ringSize) * 0.5, width: ringSize, height: ringSize)
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.28))
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: ringRect)
            ctx.strokeEllipse(in: ringRect.insetBy(dx: 20, dy: 20))
            let dotRect = ringRect.insetBy(dx: ringSize * 0.38, dy: ringSize * 0.38)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.88))
            ctx.fillEllipse(in: dotRect)

        case .showcaseFrame:
            let cardW = min(w, h) * 0.48
            let cardRect = CGRect(x: w - cardW - rightMotifInset, y: (h - cardW) * 0.5, width: cardW, height: cardW)
            let path = CGPath(roundedRect: cardRect, cornerWidth: 24, cornerHeight: 24, transform: nil)
            ctx.addPath(path)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.18))
            ctx.fillPath()
            ctx.addPath(path)
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.42))
            ctx.setLineWidth(1.75)
            ctx.strokePath()

        case .culinaryPlate:
            let plateSize = min(w, h) * 0.52
            let plateRect = CGRect(x: w - plateSize - rightMotifInset, y: (h - plateSize) * 0.5, width: plateSize, height: plateSize)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.20))
            ctx.fillEllipse(in: plateRect)
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.48))
            ctx.setLineWidth(2.0)
            ctx.strokeEllipse(in: plateRect.insetBy(dx: 10, dy: 10))

        case .appBadge:
            let boxSize = min(w, h) * 0.40
            let boxRect = CGRect(x: safeInsetX, y: h - boxSize - 26, width: boxSize, height: boxSize)
            let path = CGPath(roundedRect: boxRect, cornerWidth: 24, cornerHeight: 24, transform: nil)
            ctx.addPath(path)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.22))
            ctx.fillPath()
            ctx.addPath(path)
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.38))
            ctx.setLineWidth(1.5)
            ctx.strokePath()
        }

        drawText(
            badgeText,
            in: ctx,
            fontSize: motif == .appBadge ? 32 : 26,
            bold: true,
            alpha: 0.98,
            origin: CGPoint(x: safeInsetX, y: motif == .appBadge ? 64 : h - 68)
        )
        drawText(
            captionText.uppercased(),
            in: ctx,
            fontSize: 12.5,
            bold: true,
            alpha: 0.84,
            origin: CGPoint(x: safeInsetX, y: 28)
        )

        guard let cgImage = ctx.makeImage() else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    private static func makeMedia(
        vault: MediaVault?,
        filename: String,
        primaryHex: String,
        secondaryHex: String,
        badgeText: String,
        captionText: String,
        motif: ArtworkMotif
    ) -> FieldValue {
        guard let vault,
              let png = renderStarterArtworkPNG(
                  primaryHex: primaryHex,
                  secondaryHex: secondaryHex,
                  badgeText: badgeText,
                  captionText: captionText,
                  motif: motif
              ),
              let ref = try? vault.ingestImageData(png, originalFilename: filename, stripMetadata: false) else {
            return .empty
        }
        return .media(ref)
    }

    public static func buildArchive(mediaVault: MediaVault? = nil) -> CurioWorkspaceArchive {
        let epoch = Date(timeIntervalSince1970: 1_764_000_000)

        // =====================================================================
        // 1. PLACES TO TRY (Multi-Pin Apple Maps + Go-To Orders + Status Board)
        // =====================================================================
        let placesCol = CollectionSchema(
            id: detUUID(1),
            name: "Places to Try",
            subtitle: "Restaurants, coffee bars & date-night recs with live Apple Maps pins & go-to orders",
            iconName: "fork.knife",
            accentHex: "#FF3B30",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            sortOrder: 0,
            createdAt: epoch,
            updatedAt: epoch,
            itemSingularName: "Place",
            itemPluralName: "Places"
        )

        let plName = FieldDefinition(
            id: detUUID(101),
            collectionID: placesCol.id,
            name: "Place",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let plPhoto = FieldDefinition(
            id: detUUID(102),
            collectionID: placesCol.id,
            name: "Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let plCategory = FieldDefinition(
            id: detUUID(103),
            collectionID: placesCol.id,
            name: "Category",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: detUUID(141), name: "Dinner", colorHex: "#FF3B30", sortOrder: 0),
                    PicklistOption(id: detUUID(142), name: "Coffee & Bakery", colorHex: "#FF9500", sortOrder: 1),
                    PicklistOption(id: detUUID(143), name: "Cocktails & Hi-Fi", colorHex: "#AF52DE", sortOrder: 2),
                    PicklistOption(id: detUUID(144), name: "Weekend Spot", colorHex: "#007AFF", sortOrder: 3)
                ],
                showCaptionInList: false
            )
        )
        let plStatus = FieldDefinition(
            id: detUUID(104),
            collectionID: placesCol.id,
            name: "Status",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: detUUID(145), name: "Want to Try", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(id: detUUID(146), name: "Booked", colorHex: "#FF9500", sortOrder: 1),
                    PicklistOption(id: detUUID(147), name: "Favorite", colorHex: "#34C759", sortOrder: 2)
                ],
                showCaptionInList: false
            )
        )
        let plNeighborhood = FieldDefinition(
            id: detUUID(105),
            collectionID: placesCol.id,
            name: "Neighborhood",
            kind: .text,
            sortOrder: 4,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: false)
        )
        let plLocation = FieldDefinition(
            id: detUUID(106),
            collectionID: placesCol.id,
            name: "Location",
            kind: .address,
            sortOrder: 5,
            showInTable: false,
            configuration: FieldConfiguration(
                addDividerAfter: true,
                documentMapDisplay: .small,
                collectionMapDisplay: .small
            )
        )
        let plTags = FieldDefinition(
            id: detUUID(107),
            collectionID: placesCol.id,
            name: "Vibe & Tags",
            kind: .multiSelect,
            sortOrder: 6,
            showInTable: false,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(id: detUUID(151), name: "Date Night", colorHex: "#FF2D55", sortOrder: 0),
                PicklistOption(id: detUUID(152), name: "Walk-In Friendly", colorHex: "#34C759", sortOrder: 1),
                PicklistOption(id: detUUID(153), name: "Patio", colorHex: "#00C7BE", sortOrder: 2),
                PicklistOption(id: detUUID(154), name: "Late Night", colorHex: "#5856D6", sortOrder: 3),
                PicklistOption(id: detUUID(155), name: "Must Order", colorHex: "#FF9500", sortOrder: 4)
            ])
        )
        let plPrice = FieldDefinition(
            id: detUUID(108),
            collectionID: placesCol.id,
            name: "Price",
            kind: .select,
            sortOrder: 7,
            showInTable: false,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(id: detUUID(161), name: "$", colorHex: "#34C759", sortOrder: 0),
                PicklistOption(id: detUUID(162), name: "$$", colorHex: "#007AFF", sortOrder: 1),
                PicklistOption(id: detUUID(163), name: "$$$", colorHex: "#FF9500", sortOrder: 2),
                PicklistOption(id: detUUID(164), name: "$$$$", colorHex: "#AF52DE", sortOrder: 3)
            ])
        )
        let plRating = FieldDefinition(
            id: detUUID(109),
            collectionID: placesCol.id,
            name: "Rating",
            kind: .rating,
            sortOrder: 8,
            showInTable: false,
            footerSummary: .average,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let plGoToOrder = FieldDefinition(
            id: detUUID(110),
            collectionID: placesCol.id,
            name: "Go-To Order & Notes",
            kind: .multilineText,
            sortOrder: 9,
            showInTable: false
        )

        // =====================================================================
        // 2. WISHLIST & GIFT IDEAS + PEOPLE & OCCASIONS (Sub-collection)
        //    Showcases Gallery browsing, barcode/catalog Auto-Fill, cross-collection
        //    `.documentReference`, `.inverseRelationship`, `.summary` rollups & `REF` formulas
        // =====================================================================
        let wishlistCol = CollectionSchema(
            id: detUUID(2),
            name: "Wishlist & Gift Ideas",
            subtitle: "Grail pickups & gift ideas linked to people with live budget rollups & target prices",
            iconName: "gift",
            accentHex: "#FF2D55",
            defaultLayout: .grid,
            catalogCategory: .generalWiki,
            autoFillEnabled: true,
            showSummaryRibbon: false,
            sortOrder: 1,
            createdAt: epoch,
            updatedAt: epoch,
            itemSingularName: "Idea",
            itemPluralName: "Ideas",
            browsingMode: .gallery
        )

        let peopleCol = CollectionSchema(
            id: detUUID(3),
            parentID: wishlistCol.id,
            name: "People & Occasions",
            subtitle: "Sub-collection with automatic gift backlinks & planned budget rollups",
            iconName: "person.2",
            accentHex: "#5856D6",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            sortOrder: 2,
            createdAt: epoch,
            updatedAt: epoch,
            itemSingularName: "Person",
            itemPluralName: "People"
        )

        let wItem = FieldDefinition(
            id: detUUID(201),
            collectionID: wishlistCol.id,
            name: "Item",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let wPhoto = FieldDefinition(
            id: detUUID(202),
            collectionID: wishlistCol.id,
            name: "Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false
        )
        let wForRef = FieldDefinition(
            id: detUUID(203),
            collectionID: wishlistCol.id,
            name: "For",
            kind: .documentReference,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(targetCollectionID: peopleCol.id, addDividerAfter: true)
        )
        let wPriority = FieldDefinition(
            id: detUUID(204),
            collectionID: wishlistCol.id,
            name: "Priority",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(id: detUUID(241), name: "Grail", colorHex: "#AF52DE", sortOrder: 0),
                PicklistOption(id: detUUID(242), name: "Must Get", colorHex: "#FF2D55", sortOrder: 1),
                PicklistOption(id: detUUID(243), name: "Next Up", colorHex: "#007AFF", sortOrder: 2),
                PicklistOption(id: detUUID(244), name: "Picked Up", colorHex: "#34C759", sortOrder: 3)
            ])
        )
        let wPrice = FieldDefinition(
            id: detUUID(205),
            collectionID: wishlistCol.id,
            name: "Price",
            kind: .currency,
            sortOrder: 4,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let wTargetPrice = FieldDefinition(
            id: detUUID(206),
            collectionID: wishlistCol.id,
            name: "Target Price",
            kind: .currency,
            sortOrder: 5,
            showInTable: false,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let wOccasionLookup = FieldDefinition(
            id: detUUID(207),
            collectionID: wishlistCol.id,
            name: "Occasion",
            kind: .formula,
            sortOrder: 6,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(formulaExpression: "REF({For}, \"Occasion\")")
        )
        let wDropSavings = FieldDefinition(
            id: detUUID(208),
            collectionID: wishlistCol.id,
            name: "Drop Alert Savings",
            kind: .formula,
            sortOrder: 7,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "IF({Price} > {Target Price}, ROUND({Price} - {Target Price}, 2), 0)"
            )
        )
        let wStoreLink = FieldDefinition(
            id: detUUID(209),
            collectionID: wishlistCol.id,
            name: "Store Link",
            kind: .url,
            sortOrder: 8,
            showInTable: false
        )
        let wPurchased = FieldDefinition(
            id: detUUID(210),
            collectionID: wishlistCol.id,
            name: "Purchased",
            kind: .checkbox,
            sortOrder: 9,
            showInTable: false,
            footerSummary: .percentTrue
        )
        let wBarcode = FieldDefinition(
            id: detUUID(211),
            collectionID: wishlistCol.id,
            name: "UPC / Product Barcode",
            kind: .barcode,
            sortOrder: 10,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(
                hideIfEmptyInList: true,
                barcodeSymbology: .auto,
                barcodeDisplaySize: .standard
            )
        )

        // People & Occasions sub-collection fields
        let pName = FieldDefinition(
            id: detUUID(301),
            collectionID: peopleCol.id,
            name: "Name",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let pOccasion = FieldDefinition(
            id: detUUID(302),
            collectionID: peopleCol.id,
            name: "Occasion",
            kind: .text,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let pSavedIdeasBacklink = FieldDefinition(
            id: detUUID(303),
            collectionID: peopleCol.id,
            name: "Saved Ideas",
            kind: .inverseRelationship,
            sortOrder: 2,
            showInTable: false,
            configuration: FieldConfiguration(
                inverseSourceCollectionID: wishlistCol.id,
                inverseSourceFieldID: wForRef.id,
                addDividerAfter: true
            )
        )
        let pPlannedBudgetRollup = FieldDefinition(
            id: detUUID(304),
            collectionID: peopleCol.id,
            name: "Planned Budget",
            kind: .summary,
            sortOrder: 3,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                rollupLinkFieldID: pSavedIdeasBacklink.id,
                rollupTargetFieldName: "Price",
                rollupFunction: .sum
            )
        )
        let pPurchasedRollup = FieldDefinition(
            id: detUUID(305),
            collectionID: peopleCol.id,
            name: "Purchased Progress",
            kind: .summary,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(
                formulaFormat: "percent",
                rollupLinkFieldID: pSavedIdeasBacklink.id,
                rollupTargetFieldName: "Purchased",
                rollupFunction: .percentTrue
            )
        )

        // =====================================================================
        // 3. RECIPES & DRINKS (Gallery + Prep Timers + Repeating Ingredients)
        // =====================================================================
        let recipesCol = CollectionSchema(
            id: detUUID(4),
            name: "Recipes & Drinks",
            subtitle: "Go-to weeknight dinners, bakes & cafe drinks with timers & ingredient lists",
            iconName: "flame",
            accentHex: "#FF9500",
            defaultLayout: .grid,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            sortOrder: 3,
            createdAt: epoch,
            updatedAt: epoch,
            itemSingularName: "Recipe",
            itemPluralName: "Recipes",
            browsingMode: .gallery
        )

        let rDish = FieldDefinition(
            id: detUUID(401),
            collectionID: recipesCol.id,
            name: "Dish",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let rPhoto = FieldDefinition(
            id: detUUID(402),
            collectionID: recipesCol.id,
            name: "Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let rCategory = FieldDefinition(
            id: detUUID(403),
            collectionID: recipesCol.id,
            name: "Category",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: detUUID(441), name: "Weeknight Dinner", colorHex: "#FF3B30", sortOrder: 0),
                    PicklistOption(id: detUUID(442), name: "Coffee & Matcha", colorHex: "#34C759", sortOrder: 1),
                    PicklistOption(id: detUUID(443), name: "Weekend Bake", colorHex: "#FF9500", sortOrder: 2),
                    PicklistOption(id: detUUID(444), name: "Hosting", colorHex: "#AF52DE", sortOrder: 3)
                ],
                showCaptionInList: false
            )
        )
        let rTags = FieldDefinition(
            id: detUUID(404),
            collectionID: recipesCol.id,
            name: "Tags",
            kind: .multiSelect,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: detUUID(451), name: "Under 30 Min", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(id: detUUID(452), name: "High Protein", colorHex: "#FF9500", sortOrder: 1),
                    PicklistOption(id: detUUID(453), name: "Crowd Pleaser", colorHex: "#FF2D55", sortOrder: 2),
                    PicklistOption(id: detUUID(454), name: "One-Pan", colorHex: "#00C7BE", sortOrder: 3),
                    PicklistOption(id: detUUID(455), name: "Morning Ritual", colorHex: "#34C759", sortOrder: 4)
                ],
                showCaptionInList: false
            )
        )
        let rTime = FieldDefinition(
            id: detUUID(405),
            collectionID: recipesCol.id,
            name: "Prep & Cook Time",
            kind: .timeInterval,
            sortOrder: 4,
            showInTable: true,
            footerSummary: .average
        )
        let rRating = FieldDefinition(
            id: detUUID(406),
            collectionID: recipesCol.id,
            name: "Rating",
            kind: .rating,
            sortOrder: 5,
            showInTable: false,
            footerSummary: .average,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let rIngredients = FieldDefinition(
            id: detUUID(407),
            collectionID: recipesCol.id,
            name: "Ingredients",
            kind: .group,
            sortOrder: 6,
            showInTable: false,
            configuration: FieldConfiguration(
                addDividerAfter: true,
                groupItemKind: .text,
                groupRepeatMode: .dynamic,
                groupItemLabel: "Ingredient"
            )
        )
        let rMethod = FieldDefinition(
            id: detUUID(408),
            collectionID: recipesCol.id,
            name: "Method & Tweaks",
            kind: .multilineText,
            sortOrder: 7,
            showInTable: false
        )

        // =====================================================================
        // 4. SUBSCRIPTIONS & TRIALS (Live Monthly/Yearly Burn + Trial Alerts)
        // =====================================================================
        var subsCol = CollectionSchema(
            id: detUUID(5),
            name: "Subscriptions & Trials",
            subtitle: "Recurring memberships & free trials with live monthly/annual burn & cancel alerts",
            iconName: "clock.arrow.circlepath",
            accentHex: "#007AFF",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            sortOrder: 4,
            createdAt: epoch,
            updatedAt: epoch,
            itemSingularName: "Subscription",
            itemPluralName: "Subscriptions"
        )

        let sService = FieldDefinition(
            id: detUUID(501),
            collectionID: subsCol.id,
            name: "Service",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let sIcon = FieldDefinition(
            id: detUUID(502),
            collectionID: subsCol.id,
            name: "App Icon",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true, allowWebImageSearch: true)
        )
        let sCategory = FieldDefinition(
            id: detUUID(503),
            collectionID: subsCol.id,
            name: "Category",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: detUUID(541), name: "AI & Apps", colorHex: "#5856D6", sortOrder: 0),
                    PicklistOption(id: detUUID(542), name: "Music & Streaming", colorHex: "#FF2D55", sortOrder: 1),
                    PicklistOption(id: detUUID(543), name: "Fitness & Health", colorHex: "#34C759", sortOrder: 2),
                    PicklistOption(id: detUUID(544), name: "Cloud & Storage", colorHex: "#007AFF", sortOrder: 3)
                ],
                showCaptionInList: false
            )
        )
        let sPrice = FieldDefinition(
            id: detUUID(504),
            collectionID: subsCol.id,
            name: "Price",
            kind: .currency,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let sCycle = FieldDefinition(
            id: detUUID(505),
            collectionID: subsCol.id,
            name: "Cycle",
            kind: .select,
            sortOrder: 4,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: detUUID(551), name: "Monthly", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(id: detUUID(552), name: "Yearly", colorHex: "#34C759", sortOrder: 1),
                    PicklistOption(id: detUUID(553), name: "Weekly", colorHex: "#FF9500", sortOrder: 2)
                ],
                addDividerAfter: true,
                showCaptionInList: false
            )
        )
        let sAutoRenew = FieldDefinition(
            id: detUUID(506),
            collectionID: subsCol.id,
            name: "Auto-Renew",
            kind: .checkbox,
            sortOrder: 5,
            showInTable: false,
            footerSummary: .percentTrue
        )
        let sCancelBy = FieldDefinition(
            id: detUUID(507),
            collectionID: subsCol.id,
            name: "Cancel By",
            kind: .date,
            sortOrder: 6,
            showInTable: true,
            configuration: FieldConfiguration(
                hideIfEmptyInList: true,
                showCaptionInList: true,
                conditionalVisibility: ConditionalVisibilityRule(
                    isEnabled: true,
                    mode: .rules,
                    matchLogic: .all,
                    clauses: [
                        VisibilityConditionClause(
                            id: detUUID(561),
                            sourceFieldID: sAutoRenew.id,
                            op: .isFalse
                        )
                    ]
                )
            )
        )
        let sMonthlyCost = FieldDefinition(
            id: detUUID(508),
            collectionID: subsCol.id,
            name: "Monthly Cost",
            kind: .formula,
            sortOrder: 7,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND(MONTHLY_COST({Price}, {Cycle}), 2)",
                showCaptionInList: true
            )
        )
        let sYearlyCost = FieldDefinition(
            id: detUUID(509),
            collectionID: subsCol.id,
            name: "Yearly Cost",
            kind: .formula,
            sortOrder: 8,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND(ANNUAL_COST({Price}, {Cycle}), 2)"
            )
        )
        let sManageURL = FieldDefinition(
            id: detUUID(510),
            collectionID: subsCol.id,
            name: "Manage Link",
            kind: .url,
            sortOrder: 9,
            showInTable: false
        )

        subsCol.summaryEntries = [
            CollectionSummaryEntry(id: detUUID(591), title: "Monthly Burn", fieldID: sMonthlyCost.id, function: .sum),
            CollectionSummaryEntry(id: detUUID(592), title: "Yearly Burn", fieldID: sYearlyCost.id, function: .sum)
        ]

        // =====================================================================
        // STARTER DOCUMENTS
        // =====================================================================

        // --- People & Occasions (Inserted first so single-pass documentRef imports resolve immediately) ---
        var personMaya = DocumentRecord(
            id: detUUID(601),
            collectionID: peopleCol.id,
            isFavorite: true,
            createdAt: epoch,
            updatedAt: epoch,
            values: [
                pName.id: .text("Maya"),
                pOccasion.id: .text("Birthday")
            ]
        )
        personMaya.shortID = "PPLMY2"

        var personSelf = DocumentRecord(
            id: detUUID(602),
            collectionID: peopleCol.id,
            createdAt: epoch.addingTimeInterval(-600),
            updatedAt: epoch.addingTimeInterval(-600),
            values: [
                pName.id: .text("Me (Grail List)"),
                pOccasion.id: .text("Studio Upgrade")
            ]
        )
        personSelf.shortID = "PPLME3"

        var personJordan = DocumentRecord(
            id: detUUID(603),
            collectionID: peopleCol.id,
            createdAt: epoch.addingTimeInterval(-1200),
            updatedAt: epoch.addingTimeInterval(-1200),
            values: [
                pName.id: .text("Jordan"),
                pOccasion.id: .text("Tokyo Trip")
            ]
        )
        personJordan.shortID = "PPLJR4"

        // --- Places to Try ---
        var placeCeres = DocumentRecord(
            id: detUUID(611),
            collectionID: placesCol.id,
            isFavorite: true,
            createdAt: epoch,
            updatedAt: epoch,
            values: [
                plName.id: .text("Ceres Wood-Fired Pizza"),
                plPhoto.id: makeMedia(vault: mediaVault, filename: "starter-place-ceres.png", primaryHex: "#DC2626", secondaryHex: "#7F1D1D", badgeText: "Ceres", captionText: "West Village · Wood-Fired", motif: .mapPin),
                plCategory.id: .select("Dinner"),
                plStatus.id: .select("Favorite"),
                plNeighborhood.id: .text("West Village"),
                plLocation.id: .address(
                    AddressFieldValue(
                        address: "184 Bedford St, New York, NY 10014",
                        label: "Ceres West Village",
                        latitude: 40.7295,
                        longitude: -74.0028
                    )
                ),
                plTags.id: .multiSelect(["Date Night", "Must Order"]),
                plPrice.id: .select("$$"),
                plRating.id: .integer(5),
                plGoToOrder.id: .text("Blistered white clam pie with Calabrian chili honey + chilled Lambrusco at the counter.")
            ]
        )
        placeCeres.shortID = "PLCCR2"

        var placeMaru = DocumentRecord(
            id: detUUID(612),
            collectionID: placesCol.id,
            createdAt: epoch.addingTimeInterval(-900),
            updatedAt: epoch.addingTimeInterval(-900),
            values: [
                plName.id: .text("Maru Espresso & Pastry Bar"),
                plPhoto.id: makeMedia(vault: mediaVault, filename: "starter-place-maru.png", primaryHex: "#D97706", secondaryHex: "#451A03", badgeText: "Maru", captionText: "Arts District · Cream Top", motif: .mapPin),
                plCategory.id: .select("Coffee & Bakery"),
                plStatus.id: .select("Favorite"),
                plNeighborhood.id: .text("Arts District"),
                plLocation.id: .address(
                    AddressFieldValue(
                        address: "1019 S Santa Fe Ave, Los Angeles, CA 90021",
                        label: "Maru Coffee Arts District",
                        latitude: 34.0326,
                        longitude: -118.2301
                    )
                ),
                plTags.id: .multiSelect(["Walk-In Friendly", "Must Order"]),
                plPrice.id: .select("$"),
                plRating.id: .integer(5),
                plGoToOrder.id: .text("Cream-top iced Einspänner + warm cardamom kouign-amann before 10am.")
            ]
        )
        placeMaru.shortID = "PLCMR3"

        var placeShiru = DocumentRecord(
            id: detUUID(613),
            collectionID: placesCol.id,
            isFavorite: true,
            createdAt: epoch.addingTimeInterval(-1800),
            updatedAt: epoch.addingTimeInterval(-1800),
            values: [
                plName.id: .text("Bar Shiru Hi-Fi Listening Room"),
                plPhoto.id: makeMedia(vault: mediaVault, filename: "starter-place-shiru.png", primaryHex: "#6D28D9", secondaryHex: "#1E1B4B", badgeText: "Shiru", captionText: "Vinyl & Highballs", motif: .mapPin),
                plCategory.id: .select("Cocktails & Hi-Fi"),
                plStatus.id: .select("Booked"),
                plNeighborhood.id: .text("Uptown"),
                plLocation.id: .address(
                    AddressFieldValue(
                        address: "1614 Telegraph Ave, Oakland, CA 94612",
                        label: "Bar Shiru Hi-Fi",
                        latitude: 37.8060,
                        longitude: -122.2697
                    )
                ),
                plTags.id: .multiSelect(["Date Night", "Late Night"]),
                plPrice.id: .select("$$$"),
                plRating.id: .integer(5),
                plGoToOrder.id: .text("Japanese whisky highball on hand-carved ice while jazz pressings play on vintage horns.")
            ]
        )
        placeShiru.shortID = "PLCSH4"

        var placeTacos = DocumentRecord(
            id: detUUID(614),
            collectionID: placesCol.id,
            createdAt: epoch.addingTimeInterval(-2700),
            updatedAt: epoch.addingTimeInterval(-2700),
            values: [
                plName.id: .text("Taqueria Cuatro Vientos"),
                plPhoto.id: makeMedia(vault: mediaVault, filename: "starter-place-tacos.png", primaryHex: "#EA580C", secondaryHex: "#7C2D12", badgeText: "Asada", captionText: "Pilsen · Mesquite Grill", motif: .mapPin),
                plCategory.id: .select("Dinner"),
                plStatus.id: .select("Want to Try"),
                plNeighborhood.id: .text("Pilsen"),
                plLocation.id: .address(
                    AddressFieldValue(
                        address: "1820 S Racine Ave, Chicago, IL 60608",
                        label: "Cuatro Vientos Pilsen",
                        latitude: 41.8569,
                        longitude: -87.6563
                    )
                ),
                plTags.id: .multiSelect(["Walk-In Friendly", "Late Night", "Patio"]),
                plPrice.id: .select("$"),
                plRating.id: .integer(4),
                plGoToOrder.id: .text("Mesquite-grilled carne asada vampiros with house salsa macha — recommended by Jordan.")
            ]
        )
        placeTacos.shortID = "PLCTC5"

        // --- Wishlist & Gift Ideas ---
        var wishGrinder = DocumentRecord(
            id: detUUID(621),
            collectionID: wishlistCol.id,
            isFavorite: true,
            createdAt: epoch.addingTimeInterval(-300),
            updatedAt: epoch.addingTimeInterval(-300),
            values: [
                wItem.id: .text("Fellow Ode Brew Grinder Gen 2"),
                wPhoto.id: makeMedia(vault: mediaVault, filename: "starter-wish-ode.png", primaryHex: "#1E293B", secondaryHex: "#0F172A", badgeText: "Ode 2", captionText: "Matte Black · 64mm Burrs", motif: .showcaseFrame),
                wForRef.id: .documentRef(personMaya.id),
                wPriority.id: .select("Picked Up"),
                wPrice.id: .decimal(345.00),
                wTargetPrice.id: .decimal(295.00),
                wStoreLink.id: .text("https://fellowproducts.com"),
                wPurchased.id: .boolean(true),
                wBarcode.id: .text("850015648472")
            ]
        )
        wishGrinder.shortID = "WSHOD2"

        var wishSantal = DocumentRecord(
            id: detUUID(622),
            collectionID: wishlistCol.id,
            createdAt: epoch.addingTimeInterval(-1100),
            updatedAt: epoch.addingTimeInterval(-1100),
            values: [
                wItem.id: .text("Le Labo Santal 33 Eau de Parfum"),
                wPhoto.id: makeMedia(vault: mediaVault, filename: "starter-wish-santal.png", primaryHex: "#B45309", secondaryHex: "#451A03", badgeText: "No. 33", captionText: "50ml · Custom Label", motif: .showcaseFrame),
                wForRef.id: .documentRef(personMaya.id),
                wPriority.id: .select("Must Get"),
                wPrice.id: .decimal(235.00),
                wTargetPrice.id: .decimal(235.00),
                wStoreLink.id: .text("https://www.lelabofragrances.com"),
                wPurchased.id: .boolean(false)
            ]
        )
        wishSantal.shortID = "WSHSN3"

        var wishTurntable = DocumentRecord(
            id: detUUID(623),
            collectionID: wishlistCol.id,
            isFavorite: true,
            createdAt: epoch.addingTimeInterval(-1900),
            updatedAt: epoch.addingTimeInterval(-1900),
            values: [
                wItem.id: .text("Technics SL-1500C Direct-Drive Turntable"),
                wPhoto.id: makeMedia(vault: mediaVault, filename: "starter-wish-technics.png", primaryHex: "#7C3AED", secondaryHex: "#1E1B4B", badgeText: "1500C", captionText: "Ortofon 2M Red · Silver", motif: .showcaseFrame),
                wForRef.id: .documentRef(personSelf.id),
                wPriority.id: .select("Grail"),
                wPrice.id: .decimal(1299.00),
                wTargetPrice.id: .decimal(1050.00),
                wStoreLink.id: .text("https://us.technics.com"),
                wPurchased.id: .boolean(false)
            ]
        )
        wishTurntable.shortID = "WSHTK4"

        var wishCamera = DocumentRecord(
            id: detUUID(624),
            collectionID: wishlistCol.id,
            createdAt: epoch.addingTimeInterval(-2500),
            updatedAt: epoch.addingTimeInterval(-2500),
            values: [
                wItem.id: .text("Peak Design Travel Duffel 35L"),
                wPhoto.id: makeMedia(vault: mediaVault, filename: "starter-wish-duffel.png", primaryHex: "#0D9488", secondaryHex: "#134E4A", badgeText: "35L", captionText: "Sage Weatherproof Canvas", motif: .showcaseFrame),
                wForRef.id: .documentRef(personJordan.id),
                wPriority.id: .select("Next Up"),
                wPrice.id: .decimal(140.00),
                wTargetPrice.id: .decimal(115.00),
                wStoreLink.id: .text("https://www.peakdesign.com"),
                wPurchased.id: .boolean(false)
            ]
        )
        wishCamera.shortID = "WSHPD5"

        // --- Recipes & Drinks ---
        var recipeRigatoni = DocumentRecord(
            id: detUUID(631),
            collectionID: recipesCol.id,
            isFavorite: true,
            createdAt: epoch.addingTimeInterval(-400),
            updatedAt: epoch.addingTimeInterval(-400),
            values: [
                rDish.id: .text("Spicy Calabrian Vodka Rigatoni"),
                rPhoto.id: makeMedia(vault: mediaVault, filename: "starter-recipe-rigatoni.png", primaryHex: "#EA580C", secondaryHex: "#9A3412", badgeText: "Rigatoni", captionText: "Calabrian Chili & Parm", motif: .culinaryPlate),
                rCategory.id: .select("Weeknight Dinner"),
                rTags.id: .multiSelect(["Under 30 Min", "Crowd Pleaser"]),
                rTime.id: .timeInterval(25 * 60),
                rRating.id: .integer(5),
                rIngredients.id: .group([
                    .text("1 lb bronze-die rigatoni"),
                    .text("4.5 oz double-concentrated tomato paste"),
                    .text("2 tbsp crushed Calabrian chilies"),
                    .text("3/4 cup heavy cream + splash of vodka"),
                    .text("Aged Parmigiano-Reggiano & fresh basil")
                ]),
                rMethod.id: .text("Caramelize tomato paste, shallots, garlic, and Calabrian chili oil until deep brick-red. Deglaze, swirl in cream and starchy pasta water, then toss rigatoni off-heat with cold butter and grated Parmigiano.")
            ]
        )
        recipeRigatoni.shortID = "RCPRG2"

        var recipeTacos = DocumentRecord(
            id: detUUID(632),
            collectionID: recipesCol.id,
            createdAt: epoch.addingTimeInterval(-1400),
            updatedAt: epoch.addingTimeInterval(-1400),
            values: [
                rDish.id: .text("Crispy Chili Oil Smash Tacos"),
                rPhoto.id: makeMedia(vault: mediaVault, filename: "starter-recipe-smash.png", primaryHex: "#DC2626", secondaryHex: "#7F1D1D", badgeText: "Smash", captionText: "Lacy Edges & Lime Crema", motif: .culinaryPlate),
                rCategory.id: .select("Weeknight Dinner"),
                rTags.id: .multiSelect(["Under 30 Min", "High Protein", "One-Pan"]),
                rTime.id: .timeInterval(20 * 60),
                rRating.id: .integer(5),
                rIngredients.id: .group([
                    .text("8 small corn or flour tortillas"),
                    .text("1 lb 85/15 grass-fed ground beef or turkey"),
                    .text("Shredded Oaxaca cheese & pickled red onions"),
                    .text("Crisp chili crunch, cilantro & lime crema")
                ]),
                rMethod.id: .text("Press seasoned meat thin onto tortillas, sear meat-side down in cast iron 3 minutes until lacy and crisp, flip onto melted Oaxaca cheese for 45 seconds, and top with lime crema and chili crisp.")
            ]
        )
        recipeTacos.shortID = "RCPTC3"

        var recipeMatcha = DocumentRecord(
            id: detUUID(633),
            collectionID: recipesCol.id,
            createdAt: epoch.addingTimeInterval(-2200),
            updatedAt: epoch.addingTimeInterval(-2200),
            values: [
                rDish.id: .text("Iced Brown Sugar Oat Matcha"),
                rPhoto.id: makeMedia(vault: mediaVault, filename: "starter-recipe-matcha.png", primaryHex: "#15803D", secondaryHex: "#14532D", badgeText: "Matcha", captionText: "Uji First-Harvest Whisk", motif: .culinaryPlate),
                rCategory.id: .select("Coffee & Matcha"),
                rTags.id: .multiSelect(["Under 30 Min", "Morning Ritual"]),
                rTime.id: .timeInterval(5 * 60),
                rRating.id: .integer(5),
                rIngredients.id: .group([
                    .text("3.5g sifted ceremonial Uji matcha"),
                    .text("35ml 175°F filtered water for whisking"),
                    .text("1.5 tsp Okinawa black sugar & cinnamon syrup"),
                    .text("180ml chilled barista oat milk over pebble ice")
                ]),
                rMethod.id: .text("Sift matcha into warm chawan, add 175°F water, and whisk in brisk W-strokes for 20 seconds until micro-foamed. Pour slowly over iced brown-sugar oat milk for a clean layered gradient.")
            ]
        )
        recipeMatcha.shortID = "RCPMT4"

        var recipeCookies = DocumentRecord(
            id: detUUID(634),
            collectionID: recipesCol.id,
            createdAt: epoch.addingTimeInterval(-3000),
            updatedAt: epoch.addingTimeInterval(-3000),
            values: [
                rDish.id: .text("Brown Butter Sea Salt Chocolate Cookies"),
                rPhoto.id: makeMedia(vault: mediaVault, filename: "starter-recipe-cookies.png", primaryHex: "#B45309", secondaryHex: "#78350F", badgeText: "70%", captionText: "Toasted Butter & Maldon", motif: .culinaryPlate),
                rCategory.id: .select("Weekend Bake"),
                rTags.id: .multiSelect(["Crowd Pleaser"]),
                rTime.id: .timeInterval(35 * 60),
                rRating.id: .integer(5),
                rIngredients.id: .group([
                    .text("225g browned unsalted butter, cooled"),
                    .text("200g dark muscovado sugar + 75g cane sugar"),
                    .text("240g chopped 70% dark chocolate feves"),
                    .text("Flaky Maldon sea salt")
                ]),
                rMethod.id: .text("Toast butter solids until hazelnut-fragrant, whisk with dark brown sugar and espresso powder, fold in hand-chopped chocolate pools, pan-bang at 10 minutes for rippled edges, and finish with flaky salt.")
            ]
        )
        recipeCookies.shortID = "RCPCK5"

        // --- Subscriptions & Trials ---
        var subSpotify = DocumentRecord(
            id: detUUID(641),
            collectionID: subsCol.id,
            createdAt: epoch.addingTimeInterval(-500),
            updatedAt: epoch.addingTimeInterval(-500),
            values: [
                sService.id: .text("Spotify Duo"),
                sIcon.id: makeMedia(vault: mediaVault, filename: "starter-sub-spotify.png", primaryHex: "#16A34A", secondaryHex: "#14532D", badgeText: "SP", captionText: "Lossless Audio", motif: .appBadge),
                sCategory.id: .select("Music & Streaming"),
                sPrice.id: .decimal(16.99),
                sCycle.id: .select("Monthly"),
                sAutoRenew.id: .boolean(true),
                sManageURL.id: .text("https://www.spotify.com/account")
            ]
        )
        subSpotify.shortID = "SUBSP2"

        var subICloud = DocumentRecord(
            id: detUUID(642),
            collectionID: subsCol.id,
            createdAt: epoch.addingTimeInterval(-1500),
            updatedAt: epoch.addingTimeInterval(-1500),
            values: [
                sService.id: .text("iCloud+ 2TB Family"),
                sIcon.id: makeMedia(vault: mediaVault, filename: "starter-sub-icloud.png", primaryHex: "#2563EB", secondaryHex: "#1E3A8A", badgeText: "2TB", captionText: "Apple Storage", motif: .appBadge),
                sCategory.id: .select("Cloud & Storage"),
                sPrice.id: .decimal(9.99),
                sCycle.id: .select("Monthly"),
                sAutoRenew.id: .boolean(true),
                sManageURL.id: .text("https://apps.apple.com/account/subscriptions")
            ]
        )
        subICloud.shortID = "SUBIC3"

        var subClassPass = DocumentRecord(
            id: detUUID(643),
            collectionID: subsCol.id,
            createdAt: epoch.addingTimeInterval(-2300),
            updatedAt: epoch.addingTimeInterval(-2300),
            values: [
                sService.id: .text("ClassPass Studio Credits"),
                sIcon.id: makeMedia(vault: mediaVault, filename: "starter-sub-classpass.png", primaryHex: "#4F46E5", secondaryHex: "#1E1B4B", badgeText: "CP", captionText: "38 Credits / Mo", motif: .appBadge),
                sCategory.id: .select("Fitness & Health"),
                sPrice.id: .decimal(79.00),
                sCycle.id: .select("Monthly"),
                sAutoRenew.id: .boolean(true),
                sManageURL.id: .text("https://classpass.com/account")
            ]
        )
        subClassPass.shortID = "SUBCP4"

        var subTrial = DocumentRecord(
            id: detUUID(644),
            collectionID: subsCol.id,
            isFavorite: true,
            createdAt: epoch.addingTimeInterval(-100),
            updatedAt: epoch.addingTimeInterval(-100),
            values: [
                sService.id: .text("MasterClass Annual (Free Trial)"),
                sIcon.id: makeMedia(vault: mediaVault, filename: "starter-sub-masterclass.png", primaryHex: "#E11D48", secondaryHex: "#881337", badgeText: "MC", captionText: "Cancel Before Charge", motif: .appBadge),
                sCategory.id: .select("Music & Streaming"),
                sPrice.id: .decimal(120.00),
                sCycle.id: .select("Yearly"),
                sAutoRenew.id: .boolean(false),
                sCancelBy.id: .date(makeUTCDate(2026, 12, 18)),
                sManageURL.id: .text("https://www.masterclass.com/account")
            ]
        )
        subTrial.shortID = "SUBMC5"

        // =====================================================================
        // SAVED SMART VIEWS
        // =====================================================================
        let fiveStarSpotsView = SavedViewDefinition(
            id: detUUID(801),
            collectionID: placesCol.id,
            name: "5-Star Favorites",
            layout: .table,
            sortFieldID: plName.id,
            sortAscending: true,
            filters: [FilterRule(id: detUUID(901), fieldID: plRating.id, op: .equals, operand: "5")]
        )

        let placesStatusBoardView = SavedViewDefinition(
            id: detUUID(802),
            collectionID: placesCol.id,
            name: "To-Try Board",
            layout: .kanban,
            kanbanFieldID: plStatus.id
        )

        let wishlistBoardView = SavedViewDefinition(
            id: detUUID(803),
            collectionID: wishlistCol.id,
            name: "By Priority",
            layout: .kanban,
            kanbanFieldID: wPriority.id
        )

        return CurioWorkspaceArchive(
            exportedAt: epoch,
            collections: [placesCol, wishlistCol, peopleCol, recipesCol, subsCol],
            picklists: [],
            fields: [
                plName, plPhoto, plCategory, plStatus, plNeighborhood, plLocation, plTags, plPrice, plRating, plGoToOrder,
                wItem, wPhoto, wForRef, wPriority, wPrice, wTargetPrice, wOccasionLookup, wDropSavings, wStoreLink, wPurchased, wBarcode,
                pName, pOccasion, pSavedIdeasBacklink, pPlannedBudgetRollup, pPurchasedRollup,
                rDish, rPhoto, rCategory, rTags, rTime, rRating, rIngredients, rMethod,
                sService, sIcon, sCategory, sPrice, sCycle, sAutoRenew, sCancelBy, sMonthlyCost, sYearlyCost, sManageURL
            ],
            savedViews: [fiveStarSpotsView, placesStatusBoardView, wishlistBoardView],
            documents: [
                personMaya, personSelf, personJordan,
                placeCeres, placeMaru, placeShiru, placeTacos,
                wishGrinder, wishSantal, wishTurntable, wishCamera,
                recipeRigatoni, recipeTacos, recipeMatcha, recipeCookies,
                subSpotify, subICloud, subClassPass, subTrial
            ]
        )
    }
}
