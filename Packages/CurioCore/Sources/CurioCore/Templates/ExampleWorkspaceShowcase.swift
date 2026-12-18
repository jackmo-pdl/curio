import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Comprehensive, deterministic example collections and documents spanning Basic/Personal to Business/Advanced
/// workflows and demonstrating all 23 `FieldKind` types, Shared Lists, Sub-collections, Sections vs. Dividers,
/// Conditional Visibility (visual rules & formulas), Group fields (dynamic & fixed-count), Encrypted Secrets,
/// MediaVault artwork, Saved Smart Views, Summary Rollups, and Live AST Formulas.
public enum CurioExampleShowcase {
    public static let seedDefaultsKey = "curio.examples.showcaseSeeded.v1"

    private static func id(_ uuidString: String) -> UUID {
        UUID(uuidString: uuidString)!
    }

    private static func makeUTCDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return comps.date ?? Date()
    }

    // MARK: - Cross-Platform CoreGraphics Artwork Generator for MediaVault

    private enum ArtworkMotif: Sendable {
        case plate
        case badge
        case vinyl
        case monogram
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

    private static func renderCardArtworkPNG(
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

        // Smooth studio gradient background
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

        // Ambient soft highlight orb
        ctx.saveGState()
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14))
        ctx.fillEllipse(in: CGRect(x: w * 0.52, y: h * 0.34, width: w * 0.62, height: w * 0.62))
        ctx.restoreGState()

        let safeInsetX: CGFloat = 48
        let rightMotifInset: CGFloat = 44

        switch motif {
        case .vinyl:
            let discSize = min(w, h) * 0.56
            let discRect = CGRect(x: w - discSize - rightMotifInset, y: (h - discRectOffset(h, discSize)), width: discSize, height: discSize)
            ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.82))
            ctx.fillEllipse(in: discRect)
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16))
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: discRect.insetBy(dx: 12, dy: 12))
            ctx.strokeEllipse(in: discRect.insetBy(dx: 24, dy: 24))
            let labelRect = discRect.insetBy(dx: discSize * 0.33, dy: discSize * 0.33)
            ctx.setFillColor(CGColor(srgbRed: r1, green: g1, blue: b1, alpha: 0.95))
            ctx.fillEllipse(in: labelRect)
            let holeRect = discRect.insetBy(dx: discSize * 0.46, dy: discSize * 0.46)
            ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.97, blue: 0.98, alpha: 1.0))
            ctx.fillEllipse(in: holeRect)

        case .plate:
            let plateSize = min(w, h) * 0.52
            let plateRect = CGRect(x: w - plateSize - rightMotifInset, y: (h - plateSize) * 0.5, width: plateSize, height: plateSize)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.22))
            ctx.fillEllipse(in: plateRect)
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.48))
            ctx.setLineWidth(2.0)
            ctx.strokeEllipse(in: plateRect.insetBy(dx: 10, dy: 10))

        case .badge, .monogram:
            let boxSize = min(w, h) * 0.40
            let boxRect = CGRect(x: safeInsetX, y: h - boxSize - 26, width: boxSize, height: boxSize)
            let path = CGPath(roundedRect: boxRect, cornerWidth: 24, cornerHeight: 24, transform: nil)
            ctx.addPath(path)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.20))
            ctx.fillPath()
            ctx.addPath(path)
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.38))
            ctx.setLineWidth(1.5)
            ctx.strokePath()
        }

        // Draw crisp CoreText typography within square/portrait safe margins
        drawText(
            badgeText,
            in: ctx,
            fontSize: motif == .badge || motif == .monogram ? 32 : 26,
            bold: true,
            alpha: 0.98,
            origin: CGPoint(x: safeInsetX, y: motif == .badge || motif == .monogram ? 64 : h - 68)
        )
        drawText(
            captionText.uppercased(),
            in: ctx,
            fontSize: 12.5,
            bold: true,
            alpha: 0.82,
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

    private static func discRectOffset(_ h: CGFloat, _ size: CGFloat) -> CGFloat {
        (h + size) * 0.5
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

    private static func makeMedia(
        vault: MediaVault?,
        filename: String,
        primaryHex: String,
        secondaryHex: String,
        badgeText: String,
        captionText: String,
        motif: ArtworkMotif
    ) -> MediaReference? {
        guard let vault,
              let png = renderCardArtworkPNG(
                  primaryHex: primaryHex,
                  secondaryHex: secondaryHex,
                  badgeText: badgeText,
                  captionText: captionText,
                  motif: motif
              ) else {
            return nil
        }
        return try? vault.ingestImageData(png, originalFilename: filename, stripMetadata: false)
    }

    // MARK: - Build Complete Showcase Payload

    /// Builds the full suite of example Picklists, Collections, Sub-collections, Fields, Saved Views, and Documents.
    /// Every one of Curio's 23 `FieldKind` types is exercised across personal/basic and business/advanced schemas.
    public static func buildArchive(
        mediaVault: MediaVault? = nil,
        secretCipher: SecretFieldCipher? = nil,
        startingSortOrder: Int = 3
    ) -> CurioWorkspaceArchive {
        let baseDate = makeUTCDate(2026, 11, 20)

        // =====================================================================
        // SHARED PICKLISTS (`Settings -> Lists`)
        // =====================================================================

        let billingCategoriesList = PicklistDefinition(
            id: id("E1000000-0000-4000-8000-000000000001"),
            name: "Billing & Expense Categories",
            options: [
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000101"), name: "Cloud & Productivity", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000102"), name: "Fitness & Health", colorHex: "#34C759", sortOrder: 1),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000103"), name: "Media & News", colorHex: "#FF9500", sortOrder: 2),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000104"), name: "Design & Dev Tools", colorHex: "#5856D6", sortOrder: 3),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000105"), name: "Infrastructure", colorHex: "#00C7BE", sortOrder: 4)
            ]
        )

        let accountTiersList = PicklistDefinition(
            id: id("E1000000-0000-4000-8000-000000000002"),
            name: "Client Account Tiers",
            options: [
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000201"), name: "Enterprise", colorHex: "#5856D6", sortOrder: 0),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000202"), name: "Growth Retainer", colorHex: "#007AFF", sortOrder: 1),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000203"), name: "Studio Partner", colorHex: "#00C7BE", sortOrder: 2),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000204"), name: "Advisory", colorHex: "#FF9500", sortOrder: 3)
            ]
        )

        let capabilitiesList = PicklistDefinition(
            id: id("E1000000-0000-4000-8000-000000000003"),
            name: "Studio Capabilities",
            options: [
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000301"), name: "macOS & iOS", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000302"), name: "Brand Systems", colorHex: "#AF52DE", sortOrder: 1),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000303"), name: "Data Architecture", colorHex: "#00C7BE", sortOrder: 2),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000304"), name: "Industrial Design", colorHex: "#FF9500", sortOrder: 3),
                PicklistOption(id: id("E1000000-0000-4000-8000-000000000305"), name: "Web Platform", colorHex: "#34C759", sortOrder: 4)
            ]
        )

        // =====================================================================
        // 1. PERSONAL / BASIC: HOME & RECIPES
        //    Showcases: .text, .image, .select (inline), .multiSelect (Set),
        //    .timeInterval (Duration), .integer, .rating, .group (dynamic .text), .multilineText
        // =====================================================================

        let recipesColID = id("C2000000-0000-4000-8000-000000000001")
        let recipesCol = CollectionSchema(
            id: recipesColID,
            name: "Home & Recipes",
            subtitle: "Everyday cooking box with prep timers, tags & repeating ingredients",
            iconName: "house",
            accentHex: "#FF9500",
            defaultLayout: .grid,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            groupingMode: .dividers,
            sortOrder: startingSortOrder,
            createdAt: baseDate,
            updatedAt: baseDate
        )

        let rDish = FieldDefinition(
            id: id("F2010000-0000-4000-8000-000000000001"),
            collectionID: recipesColID,
            name: "Dish",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let rPhoto = FieldDefinition(
            id: id("F2010000-0000-4000-8000-000000000002"),
            collectionID: recipesColID,
            name: "Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let rCourse = FieldDefinition(
            id: id("F2010000-0000-4000-8000-000000000003"),
            collectionID: recipesColID,
            name: "Course",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: id("F2010000-0000-4000-8000-000000000101"), name: "Weeknight Dinner", colorHex: "#FF9500", sortOrder: 0),
                    PicklistOption(id: id("F2010000-0000-4000-8000-000000000102"), name: "Weekend Baking", colorHex: "#AF52DE", sortOrder: 1),
                    PicklistOption(id: id("F2010000-0000-4000-8000-000000000103"), name: "Brunch", colorHex: "#007AFF", sortOrder: 2),
                    PicklistOption(id: id("F2010000-0000-4000-8000-000000000104"), name: "Dessert", colorHex: "#FF2D55", sortOrder: 3)
                ],
                showCaptionInList: false
            )
        )
        let rTags = FieldDefinition(
            id: id("F2010000-0000-4000-8000-000000000004"),
            collectionID: recipesColID,
            name: "Dietary & Tags",
            kind: .multiSelect,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: id("F2010000-0000-4000-8000-000000000201"), name: "Vegetarian", colorHex: "#34C759", sortOrder: 0),
                    PicklistOption(id: id("F2010000-0000-4000-8000-000000000202"), name: "30-Min", colorHex: "#007AFF", sortOrder: 1),
                    PicklistOption(id: id("F2010000-0000-4000-8000-000000000203"), name: "High Protein", colorHex: "#FF9500", sortOrder: 2),
                    PicklistOption(id: id("F2010000-0000-4000-8000-000000000204"), name: "One-Pan", colorHex: "#00C7BE", sortOrder: 3),
                    PicklistOption(id: id("F2010000-0000-4000-8000-000000000205"), name: "Make Ahead", colorHex: "#5856D6", sortOrder: 4)
                ],
                showCaptionInList: false
            )
        )
        let rTime = FieldDefinition(
            id: id("F2010000-0000-4000-8000-000000000005"),
            collectionID: recipesColID,
            name: "Prep & Cook Time",
            kind: .timeInterval,
            sortOrder: 4,
            showInTable: true,
            footerSummary: .average,
            configuration: FieldConfiguration(showCaptionInList: true)
        )
        let rServings = FieldDefinition(
            id: id("F2010000-0000-4000-8000-000000000006"),
            collectionID: recipesColID,
            name: "Servings",
            kind: .integer,
            sortOrder: 5,
            showInTable: false
        )
        let rRating = FieldDefinition(
            id: id("F2010000-0000-4000-8000-000000000007"),
            collectionID: recipesColID,
            name: "Rating",
            kind: .rating,
            sortOrder: 6,
            showInTable: false,
            footerSummary: .average,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let rIngredients = FieldDefinition(
            id: id("F2010000-0000-4000-8000-000000000008"),
            collectionID: recipesColID,
            name: "Ingredients",
            kind: .group,
            sortOrder: 7,
            showInTable: false,
            configuration: FieldConfiguration(
                addDividerAfter: true,
                groupItemKind: .text,
                groupRepeatMode: .dynamic,
                groupItemLabel: "Ingredient"
            )
        )
        let rMethod = FieldDefinition(
            id: id("F2010000-0000-4000-8000-000000000009"),
            collectionID: recipesColID,
            name: "Method & Notes",
            kind: .multilineText,
            sortOrder: 8,
            showInTable: false
        )

        let mediaGnocchi = makeMedia(vault: mediaVault, filename: "recipe-gnocchi.png", primaryHex: "#D97706", secondaryHex: "#92400E", badgeText: "Gnocchi", captionText: "Brown Butter & Sage", motif: .plate)
        let mediaSalmon = makeMedia(vault: mediaVault, filename: "recipe-salmon.png", primaryHex: "#EA580C", secondaryHex: "#1E293B", badgeText: "Donburi", captionText: "White Miso Glaze", motif: .plate)
        let mediaSourdough = makeMedia(vault: mediaVault, filename: "recipe-sourdough.png", primaryHex: "#B45309", secondaryHex: "#78350F", badgeText: "Boule", captionText: "78% Hydration Tartine", motif: .plate)
        let mediaShakshuka = makeMedia(vault: mediaVault, filename: "recipe-shakshuka.png", primaryHex: "#DC2626", secondaryHex: "#991B1B", badgeText: "Skillet", captionText: "Charred Tomato & Feta", motif: .plate)
        let mediaMatcha = makeMedia(vault: mediaVault, filename: "recipe-matcha.png", primaryHex: "#15803D", secondaryHex: "#14532D", badgeText: "Matcha", captionText: "Mascarpone Cups", motif: .plate)

        let recipeDoc1 = DocumentRecord(
            id: id("D2010000-0000-4000-8000-000000000001"),
            collectionID: recipesColID,
            isFavorite: true,
            createdAt: baseDate.addingTimeInterval(-3600),
            updatedAt: baseDate.addingTimeInterval(-3600),
            values: [
                rDish.id: .text("Crispy Brown Butter Sage Gnocchi"),
                rPhoto.id: mediaGnocchi.map(FieldValue.media) ?? .empty,
                rCourse.id: .select("Weeknight Dinner"),
                rTags.id: .multiSelect(["Vegetarian", "30-Min", "One-Pan"]),
                rTime.id: .timeInterval(22 * 60),
                rServings.id: .integer(3),
                rRating.id: .integer(5),
                rIngredients.id: .group([
                    .text("500g shelf-stable potato gnocchi"),
                    .text("3 tbsp unsalted cultured butter"),
                    .text("14 fresh sage leaves"),
                    .text("1/2 cup finely grated Parmigiano-Reggiano"),
                    .text("Zest of 1/2 lemon & cracked black pepper")
                ]),
                rMethod.id: .text("Sear gnocchi dry in a cast-iron skillet with olive oil until golden blistered on one side (no boiling needed). Add butter and sage leaves until nutty and crisp, toss off-heat with lemon zest, pasta water splash, and Parmigiano.")
            ]
        )

        let recipeDoc2 = DocumentRecord(
            id: id("D2010000-0000-4000-8000-000000000002"),
            collectionID: recipesColID,
            createdAt: baseDate.addingTimeInterval(-7200),
            updatedAt: baseDate.addingTimeInterval(-7200),
            values: [
                rDish.id: .text("Miso Glazed Salmon Rice Bowls"),
                rPhoto.id: mediaSalmon.map(FieldValue.media) ?? .empty,
                rCourse.id: .select("Weeknight Dinner"),
                rTags.id: .multiSelect(["30-Min", "High Protein"]),
                rTime.id: .timeInterval(25 * 60),
                rServings.id: .integer(2),
                rRating.id: .integer(5),
                rIngredients.id: .group([
                    .text("2 wild king salmon fillets (6 oz each)"),
                    .text("2 tbsp white Shiro miso paste"),
                    .text("1 tbsp mirin + 1 tsp toasted sesame oil"),
                    .text("2 cups steamed short-grain Koshihikari rice"),
                    .text("Persian cucumber, scallions & nori strips")
                ]),
                rMethod.id: .text("Whisk white miso, mirin, soy sauce, and grated ginger. Brush generously over cubed or whole fillets and broil 6–7 minutes until caramelized at the edges. Serve over warm sushi rice with crisp sesame cucumbers.")
            ]
        )

        let recipeDoc3 = DocumentRecord(
            id: id("D2010000-0000-4000-8000-000000000003"),
            collectionID: recipesColID,
            createdAt: baseDate.addingTimeInterval(-10800),
            updatedAt: baseDate.addingTimeInterval(-10800),
            values: [
                rDish.id: .text("Overnight Country Sourdough Boule"),
                rPhoto.id: mediaSourdough.map(FieldValue.media) ?? .empty,
                rCourse.id: .select("Weekend Baking"),
                rTags.id: .multiSelect(["Vegetarian", "Make Ahead"]),
                rTime.id: .timeInterval(3 * 3600 + 45 * 60),
                rServings.id: .integer(8),
                rRating.id: .integer(5),
                rIngredients.id: .group([
                    .text("450g Cairnspring Trailblazer bread flour"),
                    .text("50g stone-ground whole wheat flour"),
                    .text("385g filtered water at 80°F"),
                    .text("100g ripe levain (100% hydration)"),
                    .text("10g fine sea salt")
                ]),
                rMethod.id: .text("Autolyse 45 min, mix in levain and salt, then perform 4 coil folds spaced 30 min apart during bulk fermentation. Cold-retard in banneton at 38°F overnight. Bake in preheated Dutch oven at 475°F (20 min lid on, 22 min lid off).")
            ]
        )

        let recipeDoc4 = DocumentRecord(
            id: id("D2010000-0000-4000-8000-000000000004"),
            collectionID: recipesColID,
            createdAt: baseDate.addingTimeInterval(-14400),
            updatedAt: baseDate.addingTimeInterval(-14400),
            values: [
                rDish.id: .text("Charred Pepper & Feta Shakshuka"),
                rPhoto.id: mediaShakshuka.map(FieldValue.media) ?? .empty,
                rCourse.id: .select("Brunch"),
                rTags.id: .multiSelect(["Vegetarian", "One-Pan", "High Protein"]),
                rTime.id: .timeInterval(30 * 60),
                rServings.id: .integer(4),
                rRating.id: .integer(4),
                rIngredients.id: .group([
                    .text("1 can (28 oz) whole San Marzano tomatoes, crushed"),
                    .text("1 red bell pepper + 1 Poblano, diced"),
                    .text("1 tsp toasted cumin seeds + smoked paprika"),
                    .text("5 pasture-raised eggs"),
                    .text("4 oz sheep's milk barrel-aged feta & cilantro")
                ]),
                rMethod.id: .text("Sweat peppers, shallots, garlic, and spices until sweet and jammy. Simmer crushed tomatoes 12 minutes until thickened, make 5 wells for eggs, scatter feta, and cover 5 minutes until whites set with runny yolks.")
            ]
        )

        let recipeDoc5 = DocumentRecord(
            id: id("D2010000-0000-4000-8000-000000000005"),
            collectionID: recipesColID,
            createdAt: baseDate.addingTimeInterval(-18000),
            updatedAt: baseDate.addingTimeInterval(-18000),
            values: [
                rDish.id: .text("Ceremonial Matcha Tiramisu Cups"),
                rPhoto.id: mediaMatcha.map(FieldValue.media) ?? .empty,
                rCourse.id: .select("Dessert"),
                rTags.id: .multiSelect(["Vegetarian", "Make Ahead"]),
                rTime.id: .timeInterval(35 * 60),
                rServings.id: .integer(6),
                rRating.id: .integer(5),
                rIngredients.id: .group([
                    .text("250g chilled mascarpone"),
                    .text("200ml heavy whipping cream + 45g caster sugar"),
                    .text("2.5 tbsp Uji ceremonial matcha, sifted"),
                    .text("18 crisp Savoiardi ladyfingers")
                ]),
                rMethod.id: .text("Whisk warm matcha shot and cool completely. Fold softly whipped cream into mascarpone with vanilla paste. Dip ladyfingers 1 second per side in matcha, layer in glass tumblers, chill 6 hours, and dust fresh matcha right before serving.")
            ]
        )

        // =====================================================================
        // 2. PERSONAL & HOUSEHOLD: SUBSCRIPTIONS & BILLS
        //    Showcases: Shared Picklist (.select), .currency, .checkbox, .date,
        //    Visual Conditional Visibility (Trial Ends when Auto-Pay is unchecked),
        //    .url, .image (with allowWebImageSearch), .formula (MONTHLY_COST, ANNUAL_COST, NEXT_RENEWAL),
        //    Collection Summary Card & Saved Views
        // =====================================================================

        let subsColID = id("C2000000-0000-4000-8000-000000000002")
        var subsCol = CollectionSchema(
            id: subsColID,
            name: "Subscriptions & Bills",
            subtitle: "Recurring memberships with live monthly/annual formulas & renewal dates",
            iconName: "clock.arrow.circlepath",
            accentHex: "#007AFF",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            showItemCountInSummary: true,
            summaryPinnedToBottom: false,
            groupingMode: .dividers,
            sortOrder: startingSortOrder + 1,
            createdAt: baseDate,
            updatedAt: baseDate
        )

        let sService = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000001"),
            collectionID: subsColID,
            name: "Service",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let sIcon = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000002"),
            collectionID: subsColID,
            name: "App Icon",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true, allowWebImageSearch: true)
        )
        let sCategory = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000003"),
            collectionID: subsColID,
            name: "Category",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                sharedPicklistID: billingCategoriesList.id,
                showCaptionInList: false
            )
        )
        let sAmount = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000004"),
            collectionID: subsColID,
            name: "Billed Amount",
            kind: .currency,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(currencyCode: "USD", showCaptionInList: true)
        )
        let sCycle = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000005"),
            collectionID: subsColID,
            name: "Billing Cycle",
            kind: .select,
            sortOrder: 4,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: id("F2020000-0000-4000-8000-000000000101"), name: "Monthly", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(id: id("F2020000-0000-4000-8000-000000000102"), name: "Yearly", colorHex: "#34C759", sortOrder: 1),
                    PicklistOption(id: id("F2020000-0000-4000-8000-000000000103"), name: "Weekly", colorHex: "#FF9500", sortOrder: 2)
                ],
                addDividerAfter: true,
                showCaptionInList: false
            )
        )
        let sAutoPay = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000006"),
            collectionID: subsColID,
            name: "Auto-Pay",
            kind: .checkbox,
            sortOrder: 5,
            showInTable: false,
            footerSummary: .percentTrue
        )
        let sStartDate = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000007"),
            collectionID: subsColID,
            name: "Start Date",
            kind: .date,
            sortOrder: 6,
            showInTable: false
        )
        let sTrialEnds = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000008"),
            collectionID: subsColID,
            name: "Manual Cancel / Trial Deadline",
            kind: .date,
            sortOrder: 7,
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
                            id: id("F2020000-0000-4000-8000-000000000901"),
                            sourceFieldID: sAutoPay.id,
                            op: .isFalse
                        )
                    ]
                )
            )
        )
        let sManageURL = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000009"),
            collectionID: subsColID,
            name: "Billing Portal",
            kind: .url,
            sortOrder: 8,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let sMonthlyCost = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000010"),
            collectionID: subsColID,
            name: "Monthly Equivalent",
            kind: .formula,
            sortOrder: 9,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND(MONTHLY_COST({Billed Amount}, {Billing Cycle}), 2)",
                showCaptionInList: true
            )
        )
        let sAnnualSpend = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000011"),
            collectionID: subsColID,
            name: "Annualized Spend",
            kind: .formula,
            sortOrder: 10,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND(ANNUAL_COST({Billed Amount}, {Billing Cycle}), 2)"
            )
        )
        let sNextRenewal = FieldDefinition(
            id: id("F2020000-0000-4000-8000-000000000012"),
            collectionID: subsColID,
            name: "Next Renewal",
            kind: .formula,
            sortOrder: 11,
            showInTable: false,
            configuration: FieldConfiguration(
                formulaExpression: "FORMAT_DATE(NEXT_RENEWAL({Start Date}, {Billing Cycle}), \"medium\")"
            )
        )

        subsCol.summaryEntries = [
            CollectionSummaryEntry(
                id: id("E9020000-0000-4000-8000-000000000001"),
                title: "Monthly Run Rate",
                fieldID: sMonthlyCost.id,
                function: .sum
            ),
            CollectionSummaryEntry(
                id: id("E9020000-0000-4000-8000-000000000002"),
                title: "Annual Run Rate",
                fieldID: sAnnualSpend.id,
                function: .sum
            )
        ]

        let mediaAppleOne = makeMedia(vault: mediaVault, filename: "sub-apple-one.png", primaryHex: "#111827", secondaryHex: "#374151", badgeText: "One", captionText: "Apple Family", motif: .badge)
        let mediaEquinox = makeMedia(vault: mediaVault, filename: "sub-equinox.png", primaryHex: "#0F172A", secondaryHex: "#334155", badgeText: "EQX", captionText: "Fitness Club", motif: .badge)
        let mediaRaycast = makeMedia(vault: mediaVault, filename: "sub-raycast.png", primaryHex: "#EF4444", secondaryHex: "#991B1B", badgeText: "RC", captionText: "Raycast Pro", motif: .badge)
        let mediaCloudflare = makeMedia(vault: mediaVault, filename: "sub-cloudflare.png", primaryHex: "#F97316", secondaryHex: "#C2410C", badgeText: "CF", captionText: "DNS & Edge", motif: .badge)
        let mediaNYT = makeMedia(vault: mediaVault, filename: "sub-nyt.png", primaryHex: "#1E293B", secondaryHex: "#475569", badgeText: "NYT", captionText: "All Access", motif: .badge)
        let mediaFigma = makeMedia(vault: mediaVault, filename: "sub-figma.png", primaryHex: "#7C3AED", secondaryHex: "#4C1D95", badgeText: "FIG", captionText: "Design Seat", motif: .badge)

        let subDoc1 = DocumentRecord(
            id: id("D2020000-0000-4000-8000-000000000001"),
            collectionID: subsColID,
            isFavorite: true,
            createdAt: baseDate.addingTimeInterval(-2000),
            updatedAt: baseDate.addingTimeInterval(-2000),
            values: [
                sService.id: .text("Apple One Premier"),
                sIcon.id: mediaAppleOne.map(FieldValue.media) ?? .empty,
                sCategory.id: .select("Cloud & Productivity"),
                sAmount.id: .decimal(37.95),
                sCycle.id: .select("Monthly"),
                sAutoPay.id: .boolean(true),
                sStartDate.id: .date(makeUTCDate(2025, 3, 12)),
                sManageURL.id: .text("https://apps.apple.com/account/subscriptions")
            ]
        )
        let subDoc2 = DocumentRecord(
            id: id("D2020000-0000-4000-8000-000000000002"),
            collectionID: subsColID,
            createdAt: baseDate.addingTimeInterval(-4000),
            updatedAt: baseDate.addingTimeInterval(-4000),
            values: [
                sService.id: .text("Equinox All-Access"),
                sIcon.id: mediaEquinox.map(FieldValue.media) ?? .empty,
                sCategory.id: .select("Fitness & Health"),
                sAmount.id: .decimal(295.00),
                sCycle.id: .select("Monthly"),
                sAutoPay.id: .boolean(true),
                sStartDate.id: .date(makeUTCDate(2025, 1, 5)),
                sManageURL.id: .text("https://www.equinox.com")
            ]
        )
        let subDoc3 = DocumentRecord(
            id: id("D2020000-0000-4000-8000-000000000003"),
            collectionID: subsColID,
            createdAt: baseDate.addingTimeInterval(-6000),
            updatedAt: baseDate.addingTimeInterval(-6000),
            values: [
                sService.id: .text("Raycast Pro"),
                sIcon.id: mediaRaycast.map(FieldValue.media) ?? .empty,
                sCategory.id: .select("Design & Dev Tools"),
                sAmount.id: .decimal(96.00),
                sCycle.id: .select("Yearly"),
                sAutoPay.id: .boolean(true),
                sStartDate.id: .date(makeUTCDate(2026, 2, 18)),
                sManageURL.id: .text("https://www.raycast.com/pro")
            ]
        )
        let subDoc4 = DocumentRecord(
            id: id("D2020000-0000-4000-8000-000000000004"),
            collectionID: subsColID,
            createdAt: baseDate.addingTimeInterval(-8000),
            updatedAt: baseDate.addingTimeInterval(-8000),
            values: [
                sService.id: .text("Cloudflare Pro Zone"),
                sIcon.id: mediaCloudflare.map(FieldValue.media) ?? .empty,
                sCategory.id: .select("Infrastructure"),
                sAmount.id: .decimal(240.00),
                sCycle.id: .select("Yearly"),
                sAutoPay.id: .boolean(true),
                sStartDate.id: .date(makeUTCDate(2026, 4, 1)),
                sManageURL.id: .text("https://dash.cloudflare.com")
            ]
        )
        let subDoc5 = DocumentRecord(
            id: id("D2020000-0000-4000-8000-000000000005"),
            collectionID: subsColID,
            createdAt: baseDate.addingTimeInterval(-10000),
            updatedAt: baseDate.addingTimeInterval(-10000),
            values: [
                sService.id: .text("New York Times All Access"),
                sIcon.id: mediaNYT.map(FieldValue.media) ?? .empty,
                sCategory.id: .select("Media & News"),
                sAmount.id: .decimal(6.25),
                sCycle.id: .select("Weekly"),
                sAutoPay.id: .boolean(true),
                sStartDate.id: .date(makeUTCDate(2026, 6, 10)),
                sManageURL.id: .text("https://www.nytimes.com/subscription")
            ]
        )
        // Auto-Pay = false so Conditional Visibility reveals `Manual Cancel / Trial Deadline`!
        let subDoc6 = DocumentRecord(
            id: id("D2020000-0000-4000-8000-000000000006"),
            collectionID: subsColID,
            createdAt: baseDate.addingTimeInterval(-12000),
            updatedAt: baseDate.addingTimeInterval(-12000),
            values: [
                sService.id: .text("Figma Dev Mode Seat (Trial)"),
                sIcon.id: mediaFigma.map(FieldValue.media) ?? .empty,
                sCategory.id: .select("Design & Dev Tools"),
                sAmount.id: .decimal(15.00),
                sCycle.id: .select("Monthly"),
                sAutoPay.id: .boolean(false),
                sStartDate.id: .date(makeUTCDate(2026, 11, 14)),
                sTrialEnds.id: .date(makeUTCDate(2026, 12, 14)),
                sManageURL.id: .text("https://www.figma.com/settings")
            ]
        )

        let subsYearlyView = SavedViewDefinition(
            id: id("B2020000-0000-4000-8000-000000000001"),
            collectionID: subsColID,
            name: "Annual Renewals",
            layout: .table,
            sortFieldID: sAmount.id,
            sortAscending: false,
            filters: [FilterRule(id: id("B2020000-0000-4000-8000-000000000101"), fieldID: sCycle.id, op: .equals, operand: "Yearly")]
        )
        let subsBoardView = SavedViewDefinition(
            id: id("B2020000-0000-4000-8000-000000000002"),
            collectionID: subsColID,
            name: "By Billing Cycle",
            layout: .kanban,
            kanbanFieldID: sCycle.id
        )

        // =====================================================================
        // 3. PERSONAL COLLECTOR: VINYL & DESIGN OBJECTS
        //    Showcases: `groupingMode: .sections` (Section Titles & Descriptions),
        //    `.color` (Color Swatch), `.group` (`fixedCount: 3` of `.decimal`),
        //    `multipleLinesInList: true`, `defaultLayout: .grid`
        // =====================================================================

        let objectsColID = id("C2000000-0000-4000-8000-000000000003")
        let objectsCol = CollectionSchema(
            id: objectsColID,
            name: "Vinyl & Design Objects",
            subtitle: "Pressings, industrial classics, color swatches & fixed W×D×H dimensions",
            iconName: "opticaldisc",
            accentHex: "#AF52DE",
            defaultLayout: .grid,
            catalogCategory: .musicAndVinyl,
            autoFillEnabled: true,
            showSummaryRibbon: false,
            groupingMode: .sections,
            sortOrder: startingSortOrder + 2,
            createdAt: baseDate,
            updatedAt: baseDate,
            browsingMode: .gallery,
            galleryCardStyle: .pillOverlay
        )

        let oTitle = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000001"),
            collectionID: objectsColID,
            name: "Title",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true,
            configuration: FieldConfiguration(
                sectionTitle: "Edition & Finish",
                sectionDescription: "Core attribution, pressing or material swatch, and collector tags."
            )
        )
        let oArt = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000002"),
            collectionID: objectsColID,
            name: "Artwork",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false
        )
        let oMaker = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000003"),
            collectionID: objectsColID,
            name: "Artist / Designer",
            kind: .text,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: false)
        )
        let oColor = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000004"),
            collectionID: objectsColID,
            name: "Finish / Vinyl Swatch",
            kind: .color,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: true)
        )
        let oTags = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000005"),
            collectionID: objectsColID,
            name: "Attributes",
            kind: .multiSelect,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: id("F2030000-0000-4000-8000-000000000101"), name: "First Pressing", colorHex: "#AF52DE", sortOrder: 0),
                    PicklistOption(id: id("F2030000-0000-4000-8000-000000000102"), name: "180g Audiophile", colorHex: "#007AFF", sortOrder: 1),
                    PicklistOption(id: id("F2030000-0000-4000-8000-000000000103"), name: "Museum Permanent Collection", colorHex: "#FF9500", sortOrder: 2),
                    PicklistOption(id: id("F2030000-0000-4000-8000-000000000104"), name: "Original Packaging", colorHex: "#34C759", sortOrder: 3)
                ],
                addDividerAfter: true
            )
        )
        let oDims = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000006"),
            collectionID: objectsColID,
            name: "Dimensions (W × D × H in)",
            kind: .group,
            sortOrder: 5,
            showInTable: true,
            configuration: FieldConfiguration(
                sectionTitle: "Physical Specs & Provenance",
                sectionDescription: "Exact 3-axis measurements (Width, Depth, Height) and insured appraisal.",
                showCaptionInList: true,
                groupItemKind: .decimal,
                groupRepeatMode: .fixedCount,
                groupFixedCount: 3,
                groupItemLabel: "Axis (in)"
            )
        )
        let oYear = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000007"),
            collectionID: objectsColID,
            name: "Release Year",
            kind: .integer,
            sortOrder: 6,
            showInTable: false
        )
        let oValue = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000008"),
            collectionID: objectsColID,
            name: "Appraised Value",
            kind: .currency,
            sortOrder: 7,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(currencyCode: "USD", showCaptionInList: false)
        )
        let oNotes = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000009"),
            collectionID: objectsColID,
            name: "Provenance Notes",
            kind: .multilineText,
            sortOrder: 8,
            showInTable: true,
            configuration: FieldConfiguration(
                hideIfEmptyInList: true,
                showCaptionInList: false,
                multipleLinesInList: true
            )
        )
        let oBarcode = FieldDefinition(
            id: id("F2030000-0000-4000-8000-000000000010"),
            collectionID: objectsColID,
            name: "Catalog Barcode / Asset Tag",
            kind: .barcode,
            sortOrder: 9,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(
                hideIfEmptyInList: true,
                barcodeSymbology: .auto,
                barcodeDisplaySize: .standard
            )
        )

        let mediaInRainbows = makeMedia(vault: mediaVault, filename: "obj-in-rainbows.png", primaryHex: "#E05A47", secondaryHex: "#1E1B4B", badgeText: "45 RPM", captionText: "In Rainbows Discbox", motif: .vinyl)
        let mediaBraun = makeMedia(vault: mediaVault, filename: "obj-braun-tp1.png", primaryHex: "#64748B", secondaryHex: "#1E293B", badgeText: "TP 1", captionText: "Braun Frankfurt 1959", motif: .vinyl)
        let mediaKindOfBlue = makeMedia(vault: mediaVault, filename: "obj-kind-of-blue.png", primaryHex: "#1D4ED8", secondaryHex: "#0F172A", badgeText: "LP", captionText: "Cobalt Mono Pressing", motif: .vinyl)
        let mediaAkari = makeMedia(vault: mediaVault, filename: "obj-akari-1a.png", primaryHex: "#D97706", secondaryHex: "#451A03", badgeText: "1A", captionText: "Washi & Bamboo", motif: .vinyl)

        let objDoc1 = DocumentRecord(
            id: id("D2030000-0000-4000-8000-000000000001"),
            collectionID: objectsColID,
            isFavorite: true,
            createdAt: baseDate.addingTimeInterval(-3000),
            updatedAt: baseDate.addingTimeInterval(-3000),
            values: [
                oTitle.id: .text("In Rainbows (45 RPM Deluxe Discbox)"),
                oArt.id: mediaInRainbows.map(FieldValue.media) ?? .empty,
                oMaker.id: .text("Radiohead · Stanley Donwood"),
                oColor.id: .color("#E05A47"),
                oTags.id: .multiSelect(["First Pressing", "180g Audiophile", "Original Packaging"]),
                oDims.id: .group([.decimal(12.6), .decimal(12.6), .decimal(0.9)]),
                oYear.id: .integer(2007),
                oValue.id: .decimal(340.00),
                oNotes.id: .text("Heavyweight 2×12\" 45 RPM pressing housed in clothbound lyric slipcase; acquired in London."),
                oBarcode.id: .text("0634904032418")
            ]
        )
        let objDoc2 = DocumentRecord(
            id: id("D2030000-0000-4000-8000-000000000002"),
            collectionID: objectsColID,
            createdAt: baseDate.addingTimeInterval(-6000),
            updatedAt: baseDate.addingTimeInterval(-6000),
            values: [
                oTitle.id: .text("Braun TP 1 Portable Radio & Phono"),
                oArt.id: mediaBraun.map(FieldValue.media) ?? .empty,
                oMaker.id: .text("Dieter Rams"),
                oColor.id: .color("#CBD5E1"),
                oTags.id: .multiSelect(["Museum Permanent Collection"]),
                oDims.id: .group([.decimal(9.3), .decimal(6.1), .decimal(2.1)]),
                oYear.id: .integer(1959),
                oValue.id: .decimal(1850.00),
                oNotes.id: .text("Anodized aluminum chassis with natural cowhide carry strap; serviced cartridge and capacitor recap in 2024."),
                oBarcode.id: .text("BRAUN-TP1-1959")
            ]
        )
        let objDoc3 = DocumentRecord(
            id: id("D2030000-0000-4000-8000-000000000003"),
            collectionID: objectsColID,
            createdAt: baseDate.addingTimeInterval(-9000),
            updatedAt: baseDate.addingTimeInterval(-9000),
            values: [
                oTitle.id: .text("Kind of Blue (UHQR Cobalt Pressing)"),
                oArt.id: mediaKindOfBlue.map(FieldValue.media) ?? .empty,
                oMaker.id: .text("Miles Davis"),
                oColor.id: .color("#1D4ED8"),
                oTags.id: .multiSelect(["180g Audiophile", "Original Packaging"]),
                oDims.id: .group([.decimal(12.8), .decimal(12.8), .decimal(1.1)]),
                oYear.id: .integer(1959),
                oValue.id: .decimal(195.00),
                oNotes.id: .text("All-analog master from original 3-track tapes on translucent cobalt Clarity Vinyl.")
            ]
        )
        let objDoc4 = DocumentRecord(
            id: id("D2030000-0000-4000-8000-000000000004"),
            collectionID: objectsColID,
            createdAt: baseDate.addingTimeInterval(-12000),
            updatedAt: baseDate.addingTimeInterval(-12000),
            values: [
                oTitle.id: .text("Akari 1A Light Sculpture"),
                oArt.id: mediaAkari.map(FieldValue.media) ?? .empty,
                oMaker.id: .text("Isamu Noguchi · Ozeki & Co."),
                oColor.id: .color("#F59E0B"),
                oTags.id: .multiSelect(["Museum Permanent Collection", "Original Packaging"]),
                oDims.id: .group([.decimal(10.2), .decimal(10.2), .decimal(16.9)]),
                oYear.id: .integer(1951),
                oValue.id: .decimal(260.00),
                oNotes.id: .text("Handcrafted Mino washi paper over bamboo ribbing in Gifu, Japan; stamped sun-and-moon mark.")
            ]
        )

        // =====================================================================
        // 4. SECURITY / CREDENTIALS: LOGINS & API KEYS
        //    Showcases: `.secret` (AES-256-GCM Encrypted Password), `.group` of `.secret`
        //    (Encrypted Recovery Codes), `.email`, `.url`, `.checkbox`, `localOnly: true`
        // =====================================================================

        let vaultColID = id("C2000000-0000-4000-8000-000000000004")
        let vaultCol = CollectionSchema(
            id: vaultColID,
            name: "Logins & API Keys",
            subtitle: "Device-only accounts with AES-256-GCM encrypted passwords & recovery codes",
            iconName: "key",
            accentHex: "#FF2D55",
            isLocked: false,
            localOnly: true,
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            groupingMode: .dividers,
            sortOrder: startingSortOrder + 3,
            createdAt: baseDate,
            updatedAt: baseDate,
            shortcutsPolicy: .disabled
        )

        let vAccount = FieldDefinition(
            id: id("F2040000-0000-4000-8000-000000000001"),
            collectionID: vaultColID,
            name: "Account",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let vEmail = FieldDefinition(
            id: id("F2040000-0000-4000-8000-000000000002"),
            collectionID: vaultColID,
            name: "Login Email",
            kind: .email,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: false)
        )
        let vURL = FieldDefinition(
            id: id("F2040000-0000-4000-8000-000000000003"),
            collectionID: vaultColID,
            name: "Console URL",
            kind: .url,
            sortOrder: 2,
            showInTable: true,
            configuration: FieldConfiguration(addDividerAfter: true, showCaptionInList: false)
        )
        let vSecret = FieldDefinition(
            id: id("F2040000-0000-4000-8000-000000000004"),
            collectionID: vaultColID,
            name: "Password / API Token",
            kind: .secret,
            sortOrder: 3,
            showInTable: false
        )
        let vHardware2FA = FieldDefinition(
            id: id("F2040000-0000-4000-8000-000000000005"),
            collectionID: vaultColID,
            name: "YubiKey / Passkey Bound",
            kind: .checkbox,
            sortOrder: 4,
            showInTable: true,
            footerSummary: .percentTrue,
            configuration: FieldConfiguration(addDividerAfter: true, showCaptionInList: true)
        )
        let vRecoveryGroup = FieldDefinition(
            id: id("F2040000-0000-4000-8000-000000000006"),
            collectionID: vaultColID,
            name: "Emergency Recovery Codes",
            kind: .group,
            sortOrder: 5,
            showInTable: false,
            configuration: FieldConfiguration(
                addDividerAfter: true,
                groupItemKind: .secret,
                groupRepeatMode: .dynamic,
                groupItemLabel: "Recovery Code"
            )
        )
        let vNotes = FieldDefinition(
            id: id("F2040000-0000-4000-8000-000000000007"),
            collectionID: vaultColID,
            name: "Rotation & Scope Notes",
            kind: .multilineText,
            sortOrder: 6,
            showInTable: false
        )
        let vCliSnippet = FieldDefinition(
            id: id("F2040000-0000-4000-8000-000000000008"),
            collectionID: vaultColID,
            name: "CLI / cURL Verification",
            kind: .codeBlock,
            sortOrder: 7,
            showInTable: false,
            configuration: FieldConfiguration(codeLanguage: "shell", showCodeLineNumbers: true)
        )

        func makeEncrypted(_ plaintext: String, fieldID: UUID) -> FieldValue {
            if let secretCipher,
               let env = try? secretCipher.encrypt(plaintext: plaintext, collectionID: vaultColID, fieldID: fieldID) {
                return .secret(env)
            }
            return .secret(
                EncryptedSecretEnvelope(
                    combinedCiphertextBase64: Data(plaintext.utf8).base64EncodedString(),
                    keyIdentifier: SecretFieldCipher.demoShowcaseKeyIdentifier
                )
            )
        }

        let vaultDoc1 = DocumentRecord(
            id: id("D2040000-0000-4000-8000-000000000001"),
            collectionID: vaultColID,
            createdAt: baseDate.addingTimeInterval(-2500),
            updatedAt: baseDate.addingTimeInterval(-2500),
            values: [
                vAccount.id: .text("Cloudflare DNS & Registrar"),
                vEmail.id: .text("ops@northstarstudio.example"),
                vURL.id: .text("https://dash.cloudflare.com"),
                vSecret.id: makeEncrypted("cf_live_9948xK2mQp7VzL4nRt8Yw", fieldID: vSecret.id),
                vHardware2FA.id: .boolean(true),
                vRecoveryGroup.id: .group([
                    makeEncrypted("CF-8841-9920", fieldID: vRecoveryGroup.id),
                    makeEncrypted("CF-3319-7402", fieldID: vRecoveryGroup.id)
                ]),
                vNotes.id: .text("Scoped Zone.DNS edit token for automated ACME TLS renewals; rotate every 180 days."),
                vCliSnippet.id: .text("curl -H \"Authorization: Bearer $CF_DNS_TOKEN\" \\\n  https://api.cloudflare.com/client/v4/user/tokens/verify")
            ]
        )
        let vaultDoc2 = DocumentRecord(
            id: id("D2040000-0000-4000-8000-000000000002"),
            collectionID: vaultColID,
            createdAt: baseDate.addingTimeInterval(-5000),
            updatedAt: baseDate.addingTimeInterval(-5000),
            values: [
                vAccount.id: .text("App Store Connect"),
                vEmail.id: .text("finance@northstarstudio.example"),
                vURL.id: .text("https://appstoreconnect.apple.com"),
                vSecret.id: makeEncrypted("asc_example_demo_51P9mK8vQ2wXz", fieldID: vSecret.id),
                vHardware2FA.id: .boolean(true),
                vRecoveryGroup.id: .group([
                    makeEncrypted("APPL-4012-7789", fieldID: vRecoveryGroup.id)
                ]),
                vNotes.id: .text("Read-only App Store Connect API token; primary owner hardware passkey stored in studio safe.")
            ]
        )
        let vaultDoc3 = DocumentRecord(
            id: id("D2040000-0000-4000-8000-000000000003"),
            collectionID: vaultColID,
            createdAt: baseDate.addingTimeInterval(-7500),
            updatedAt: baseDate.addingTimeInterval(-7500),
            values: [
                vAccount.id: .text("GitHub Organization Admin"),
                vEmail.id: .text("eng@northstarstudio.example"),
                vURL.id: .text("https://github.com/settings/tokens"),
                vSecret.id: makeEncrypted("ghp_ExampleFineGrainedToken8821Xz", fieldID: vSecret.id),
                vHardware2FA.id: .boolean(true),
                vRecoveryGroup.id: .group([
                    makeEncrypted("GH-1904-5521", fieldID: vRecoveryGroup.id),
                    makeEncrypted("GH-6673-0184", fieldID: vRecoveryGroup.id)
                ]),
                vNotes.id: .text("Fine-grained CI release signing token restricted to tagged macOS notarization workflows.")
            ]
        )
        let vaultDoc4 = DocumentRecord(
            id: id("D2040000-0000-4000-8000-000000000004"),
            collectionID: vaultColID,
            createdAt: baseDate.addingTimeInterval(-10000),
            updatedAt: baseDate.addingTimeInterval(-10000),
            values: [
                vAccount.id: .text("Studio NAS & WireGuard Gateway"),
                vEmail.id: .text("infra@northstarstudio.example"),
                vURL.id: .text("https://nas.northstarstudio.example"),
                vSecret.id: makeEncrypted("wg-psk-7729-Bravo-Sierra-4491", fieldID: vSecret.id),
                vHardware2FA.id: .boolean(false),
                vNotes.id: .text("Offsite ZFS snapshot target and point-to-point WireGuard tunnel key.")
            ]
        )

        // =====================================================================
        // 5–7. BUSINESS / ADVANCED RELATIONAL SUITE:
        //      - `Client Accounts` (Root CRM Collection — Sections + Pinned Bottom Summary)
        //        └── `Projects & SOWs` (Sub-collection — Kanban + Document + Documents + Formula Visibility)
        //        └── `Deliverables & Tasks` (Sub-collection — Checkboxes + Hours + Duration + URL Group)
        //
        //      Showcases: `.phone`, `.email`, `.url`, `.color`, `.documentReference` (1:1/N:1),
        //      `.documents` (1:N multi-record link), `.inverseRelationship` (both from single & multi links!),
        //      `.summary` Rollups (`.sum`, `.average`, `.percentTrue`), Cross-Document Dot Formulas
        //      (`{Client.Account Tier}`), Multi-Field Financial & Date Formulas, and Sub-collections!
        // =====================================================================

        let clientsColID = id("C2000000-0000-4000-8000-000000000005")
        let projectsColID = id("C2000000-0000-4000-8000-000000000006")
        let tasksColID = id("C2000000-0000-4000-8000-000000000007")

        var clientsCol = CollectionSchema(
            id: clientsColID,
            name: "Client Accounts",
            subtitle: "CRM directory with automatic project backlinks & rolled-up contract value",
            iconName: "person.crop.circle",
            accentHex: "#5856D6",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            showItemCountInSummary: true,
            summaryPinnedToBottom: true,
            groupingMode: .sections,
            sortOrder: startingSortOrder + 4,
            createdAt: baseDate,
            updatedAt: baseDate
        )

        var projectsCol = CollectionSchema(
            id: projectsColID,
            parentID: clientsColID,
            name: "Projects & SOWs",
            subtitle: "Sub-collection linking Clients & Deliverables with live budget & completion rollups",
            iconName: "briefcase",
            accentHex: "#00C7BE",
            defaultLayout: .kanban,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            showItemCountInSummary: false,
            summaryPinnedToBottom: false,
            groupingMode: .sections,
            sortOrder: startingSortOrder + 5,
            createdAt: baseDate,
            updatedAt: baseDate
        )

        let tasksCol = CollectionSchema(
            id: tasksColID,
            parentID: clientsColID,
            name: "Deliverables & Tasks",
            subtitle: "Sub-collection of billable milestones rolled up automatically into Projects",
            iconName: "tag",
            accentHex: "#34C759",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            groupingMode: .dividers,
            sortOrder: startingSortOrder + 6,
            createdAt: baseDate,
            updatedAt: baseDate
        )

        // Pre-declare cross-collection link field IDs so reciprocal inverse relationships wire cleanly
        let pClientRefID = id("F2060000-0000-4000-8000-000000000002")
        let pDeliverablesMultiID = id("F2060000-0000-4000-8000-000000000004")

        // --- Client Accounts Fields ---
        let cCompany = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000001"),
            collectionID: clientsColID,
            name: "Company",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true,
            configuration: FieldConfiguration(
                sectionTitle: "Account & Primary Contact",
                sectionDescription: "Organization identity, account tier, direct phone switchboard, and contact details."
            )
        )
        let cLogo = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000002"),
            collectionID: clientsColID,
            name: "Brand Mark",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false
        )
        let cTier = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000003"),
            collectionID: clientsColID,
            name: "Account Tier",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                sharedPicklistID: accountTiersList.id,
                showCaptionInList: false
            )
        )
        let cBrandColor = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000004"),
            collectionID: clientsColID,
            name: "Brand Color",
            kind: .color,
            sortOrder: 3,
            showInTable: false
        )
        let cEmail = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000005"),
            collectionID: clientsColID,
            name: "Primary Contact Email",
            kind: .email,
            sortOrder: 4,
            showInTable: false
        )
        let cPhone = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000006"),
            collectionID: clientsColID,
            name: "Direct Phone",
            kind: .phone,
            sortOrder: 5,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: false)
        )
        let cWebsite = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000007"),
            collectionID: clientsColID,
            name: "Website",
            kind: .url,
            sortOrder: 6,
            showInTable: false
        )
        let cHeadquarters = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000012"),
            collectionID: clientsColID,
            name: "Headquarters",
            kind: .address,
            sortOrder: 7,
            showInTable: true,
            configuration: FieldConfiguration(
                addDividerAfter: true,
                showCaptionInList: false,
                documentMapDisplay: .small,
                collectionMapDisplay: .small
            )
        )
        let cEngagementsBacklink = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000008"),
            collectionID: clientsColID,
            name: "Linked Engagements",
            kind: .inverseRelationship,
            sortOrder: 8,
            showInTable: false,
            configuration: FieldConfiguration(
                inverseSourceCollectionID: projectsColID,
                inverseSourceFieldID: pClientRefID,
                sectionTitle: "Portfolio Rollups & Revenue",
                sectionDescription: "Computed automatically across all linked records in Projects & SOWs."
            )
        )
        let cTotalContractRollup = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000009"),
            collectionID: clientsColID,
            name: "Total Contract Value",
            kind: .summary,
            sortOrder: 8,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                rollupLinkFieldID: cEngagementsBacklink.id,
                rollupTargetFieldName: "Net Budget",
                rollupFunction: .sum,
                showCaptionInList: true
            )
        )
        let cAvgHealthRollup = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000010"),
            collectionID: clientsColID,
            name: "Avg Project Health",
            kind: .summary,
            sortOrder: 9,
            showInTable: false,
            configuration: FieldConfiguration(
                rollupLinkFieldID: cEngagementsBacklink.id,
                rollupTargetFieldName: "Health Score",
                rollupFunction: .average
            )
        )
        let cStatusFormula = FieldDefinition(
            id: id("F2050000-0000-4000-8000-000000000011"),
            collectionID: clientsColID,
            name: "Relationship Standing",
            kind: .formula,
            sortOrder: 10,
            showInTable: false,
            configuration: FieldConfiguration(
                formulaExpression: "IF({Total Contract Value} >= 20000, \"Key Partner\", \"Active Account\")"
            )
        )

        clientsCol.summaryEntries = [
            CollectionSummaryEntry(
                id: id("E9050000-0000-4000-8000-000000000001"),
                title: "Total Portfolio Value",
                fieldID: cTotalContractRollup.id,
                function: .sum
            )
        ]

        // --- Projects & SOWs Fields ---
        let pName = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000001"),
            collectionID: projectsColID,
            name: "Project",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true,
            configuration: FieldConfiguration(
                sectionTitle: "Scope & Linked Relationships",
                sectionDescription: "Connects each statement of work to a Client Account and multiple Deliverables."
            )
        )
        let pClientRef = FieldDefinition(
            id: pClientRefID,
            collectionID: projectsColID,
            name: "Client",
            kind: .documentReference,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                targetCollectionID: clientsColID,
                showCaptionInList: false
            )
        )
        let pStage = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000003"),
            collectionID: projectsColID,
            name: "Stage",
            kind: .select,
            sortOrder: 2,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(id: id("F2060000-0000-4000-8000-000000000101"), name: "Discovery", colorHex: "#64748B", sortOrder: 0),
                    PicklistOption(id: id("F2060000-0000-4000-8000-000000000102"), name: "In Progress", colorHex: "#007AFF", sortOrder: 1),
                    PicklistOption(id: id("F2060000-0000-4000-8000-000000000103"), name: "In Review", colorHex: "#FF9500", sortOrder: 2),
                    PicklistOption(id: id("F2060000-0000-4000-8000-000000000104"), name: "Delivered", colorHex: "#34C759", sortOrder: 3)
                ],
                showCaptionInList: false
            )
        )
        let pDeliverablesMulti = FieldDefinition(
            id: pDeliverablesMultiID,
            collectionID: projectsColID,
            name: "Deliverables",
            kind: .documents,
            sortOrder: 3,
            showInTable: false,
            configuration: FieldConfiguration(targetCollectionID: tasksColID)
        )
        let pCapabilities = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000005"),
            collectionID: projectsColID,
            name: "Capabilities",
            kind: .multiSelect,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(
                sharedPicklistID: capabilitiesList.id,
                addDividerAfter: true
            )
        )
        let pKickoff = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000006"),
            collectionID: projectsColID,
            name: "Kickoff Date",
            kind: .date,
            sortOrder: 5,
            showInTable: false,
            configuration: FieldConfiguration(
                sectionTitle: "Schedule & Commercial Terms",
                sectionDescription: "Billing rate, retainer discount, and conditional QA sign-off notes."
            )
        )
        let pLaunch = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000007"),
            collectionID: projectsColID,
            name: "Target Launch",
            kind: .date,
            sortOrder: 6,
            showInTable: false
        )
        let pRate = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000008"),
            collectionID: projectsColID,
            name: "Hourly Rate",
            kind: .currency,
            sortOrder: 7,
            showInTable: false,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let pDiscount = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000009"),
            collectionID: projectsColID,
            name: "Retainer Discount %",
            kind: .decimal,
            sortOrder: 8,
            showInTable: false
        )
        let pSignedSOW = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000010"),
            collectionID: projectsColID,
            name: "Signed SOW",
            kind: .checkbox,
            sortOrder: 9,
            showInTable: false
        )
        let pHealth = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000011"),
            collectionID: projectsColID,
            name: "Health Score",
            kind: .rating,
            sortOrder: 10,
            showInTable: false,
            footerSummary: .average
        )
        let pReviewSignOff = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000012"),
            collectionID: projectsColID,
            name: "Stakeholder Sign-Off Checklist",
            kind: .multilineText,
            sortOrder: 11,
            showInTable: false,
            configuration: FieldConfiguration(
                addDividerAfter: true,
                conditionalVisibility: ConditionalVisibilityRule(
                    isEnabled: true,
                    mode: .formula,
                    formulaCondition: "{Stage} == \"In Review\""
                )
            )
        )
        let pClientTierLookup = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000013"),
            collectionID: projectsColID,
            name: "Client Tier (Lookup)",
            kind: .formula,
            sortOrder: 12,
            showInTable: false,
            configuration: FieldConfiguration(
                formulaExpression: "{Client.Account Tier}",
                sectionTitle: "Live Rollups & Financial Formulas",
                sectionDescription: "Evaluated dynamically from linked Deliverables and Client Account fields."
            )
        )
        let pHoursRollup = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000014"),
            collectionID: projectsColID,
            name: "Scoped Hours",
            kind: .summary,
            sortOrder: 13,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                rollupLinkFieldID: pDeliverablesMultiID,
                rollupTargetFieldName: "Hours",
                rollupFunction: .sum
            )
        )
        let pCompletionRollup = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000015"),
            collectionID: projectsColID,
            name: "Completion",
            kind: .summary,
            sortOrder: 14,
            showInTable: true,
            configuration: FieldConfiguration(
                formulaFormat: "percent",
                rollupLinkFieldID: pDeliverablesMultiID,
                rollupTargetFieldName: "Completed",
                rollupFunction: .percentTrue,
                showCaptionInList: true
            )
        )
        let pNetBudgetFormula = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000016"),
            collectionID: projectsColID,
            name: "Net Budget",
            kind: .formula,
            sortOrder: 15,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND({Scoped Hours} * {Hourly Rate} * (1 - {Retainer Discount %} / 100), 2)",
                showCaptionInList: true
            )
        )
        let pDurationDaysFormula = FieldDefinition(
            id: id("F2060000-0000-4000-8000-000000000017"),
            collectionID: projectsColID,
            name: "Schedule Span (Days)",
            kind: .formula,
            sortOrder: 16,
            showInTable: false,
            configuration: FieldConfiguration(
                formulaExpression: "DATE_DIFF({Kickoff Date}, {Target Launch})",
                formulaFormat: "integer"
            )
        )

        projectsCol.summaryEntries = [
            CollectionSummaryEntry(
                id: id("E9060000-0000-4000-8000-000000000001"),
                title: "Active Pipeline",
                fieldID: pNetBudgetFormula.id,
                function: .sum
            )
        ]

        // --- Deliverables & Tasks Fields ---
        let tTitle = FieldDefinition(
            id: id("F2070000-0000-4000-8000-000000000001"),
            collectionID: tasksColID,
            name: "Deliverable",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let tLead = FieldDefinition(
            id: id("F2070000-0000-4000-8000-000000000002"),
            collectionID: tasksColID,
            name: "Owner",
            kind: .text,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: false)
        )
        let tDone = FieldDefinition(
            id: id("F2070000-0000-4000-8000-000000000003"),
            collectionID: tasksColID,
            name: "Completed",
            kind: .checkbox,
            sortOrder: 2,
            showInTable: true,
            footerSummary: .percentTrue,
            configuration: FieldConfiguration(addDividerAfter: true, showCaptionInList: true)
        )
        let tHours = FieldDefinition(
            id: id("F2070000-0000-4000-8000-000000000004"),
            collectionID: tasksColID,
            name: "Hours",
            kind: .decimal,
            sortOrder: 3,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(showCaptionInList: true)
        )
        let tDeepWork = FieldDefinition(
            id: id("F2070000-0000-4000-8000-000000000005"),
            collectionID: tasksColID,
            name: "Target Focus Block",
            kind: .timeInterval,
            sortOrder: 4,
            showInTable: false
        )
        let tDueDate = FieldDefinition(
            id: id("F2070000-0000-4000-8000-000000000006"),
            collectionID: tasksColID,
            name: "Due Date",
            kind: .date,
            sortOrder: 5,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let tLinksGroup = FieldDefinition(
            id: id("F2070000-0000-4000-8000-000000000007"),
            collectionID: tasksColID,
            name: "Spec & Artifact Links",
            kind: .group,
            sortOrder: 6,
            showInTable: false,
            configuration: FieldConfiguration(
                addDividerAfter: true,
                groupItemKind: .url,
                groupRepeatMode: .dynamic,
                groupItemLabel: "Artifact URL"
            )
        )
        let tParentProjectBacklink = FieldDefinition(
            id: id("F2070000-0000-4000-8000-000000000008"),
            collectionID: tasksColID,
            name: "Parent Project",
            kind: .inverseRelationship,
            sortOrder: 7,
            showInTable: true,
            configuration: FieldConfiguration(
                inverseSourceCollectionID: projectsColID,
                inverseSourceFieldID: pDeliverablesMultiID,
                showCaptionInList: false
            )
        )

        // --- Client Documents ---
        let mediaMeridian = makeMedia(vault: mediaVault, filename: "client-meridian.png", primaryHex: "#4F46E5", secondaryHex: "#1E1B4B", badgeText: "MA", captionText: "Meridian Arch", motif: .monogram)
        let mediaVespera = makeMedia(vault: mediaVault, filename: "client-vespera.png", primaryHex: "#0D9488", secondaryHex: "#134E4A", badgeText: "VB", captionText: "Vespera BioLabs", motif: .monogram)
        let mediaKanso = makeMedia(vault: mediaVault, filename: "client-kanso.png", primaryHex: "#D97706", secondaryHex: "#78350F", badgeText: "KH", captionText: "Kanso Home", motif: .monogram)
        let mediaSolstice = makeMedia(vault: mediaVault, filename: "client-solstice.png", primaryHex: "#0284C7", secondaryHex: "#0C4A6E", badgeText: "SR", captionText: "Solstice Grid", motif: .monogram)

        let clientMeridian = DocumentRecord(
            id: id("D2050000-0000-4000-8000-000000000001"),
            collectionID: clientsColID,
            isFavorite: true,
            createdAt: baseDate.addingTimeInterval(-1500),
            updatedAt: baseDate.addingTimeInterval(-1500),
            values: [
                cCompany.id: .text("Meridian Architecture"),
                cLogo.id: mediaMeridian.map(FieldValue.media) ?? .empty,
                cTier.id: .select("Enterprise"),
                cBrandColor.id: .color("#4F46E5"),
                cEmail.id: .text("studio@meridianarch.example"),
                cPhone.id: .text("+1 (415) 890-2410"),
                cWebsite.id: .text("https://meridianarch.example"),
                cHeadquarters.id: .address(
                    AddressFieldValue(
                        address: "450 Sansome St, Suite 1100, San Francisco, CA 94111",
                        label: "Meridian Embarcadero Studio",
                        latitude: 37.7946,
                        longitude: -122.4014
                    )
                )
            ]
        )
        let clientVespera = DocumentRecord(
            id: id("D2050000-0000-4000-8000-000000000002"),
            collectionID: clientsColID,
            createdAt: baseDate.addingTimeInterval(-3500),
            updatedAt: baseDate.addingTimeInterval(-3500),
            values: [
                cCompany.id: .text("Vespera BioLabs"),
                cLogo.id: mediaVespera.map(FieldValue.media) ?? .empty,
                cTier.id: .select("Growth Retainer"),
                cBrandColor.id: .color("#0D9488"),
                cEmail.id: .text("platform@vesperabio.example"),
                cPhone.id: .text("+1 (617) 542-8830"),
                cWebsite.id: .text("https://vesperabio.example"),
                cHeadquarters.id: .address(
                    AddressFieldValue(
                        address: "300 Technology Square, Cambridge, MA 02139",
                        label: "Kendall Square Campus",
                        latitude: 42.3636,
                        longitude: -71.0918
                    )
                )
            ]
        )
        let clientKanso = DocumentRecord(
            id: id("D2050000-0000-4000-8000-000000000003"),
            collectionID: clientsColID,
            createdAt: baseDate.addingTimeInterval(-5500),
            updatedAt: baseDate.addingTimeInterval(-5500),
            values: [
                cCompany.id: .text("Kanso Living Goods"),
                cLogo.id: mediaKanso.map(FieldValue.media) ?? .empty,
                cTier.id: .select("Studio Partner"),
                cBrandColor.id: .color("#D97706"),
                cEmail.id: .text("hello@kansoliving.example"),
                cPhone.id: .text("+1 (503) 718-3092"),
                cWebsite.id: .text("https://kansoliving.example"),
                cHeadquarters.id: .address(
                    AddressFieldValue(
                        address: "1120 NW Couch St, Portland, OR 97209",
                        label: "Pearl District Showroom",
                        latitude: 45.5236,
                        longitude: -122.6824
                    )
                )
            ]
        )
        let clientSolstice = DocumentRecord(
            id: id("D2050000-0000-4000-8000-000000000004"),
            collectionID: clientsColID,
            createdAt: baseDate.addingTimeInterval(-7500),
            updatedAt: baseDate.addingTimeInterval(-7500),
            values: [
                cCompany.id: .text("Solstice Renewables"),
                cLogo.id: mediaSolstice.map(FieldValue.media) ?? .empty,
                cTier.id: .select("Advisory"),
                cBrandColor.id: .color("#0284C7"),
                cEmail.id: .text("telemetry@solsticegrid.example"),
                cPhone.id: .text("+1 (512) 604-9120"),
                cWebsite.id: .text("https://solsticegrid.example"),
                cHeadquarters.id: .address(
                    AddressFieldValue(
                        address: "401 Congress Ave, Austin, TX 78701",
                        label: "Solstice Grid Operations",
                        latitude: 30.2666,
                        longitude: -97.7429
                    )
                )
            ]
        )

        // --- Deliverables & Tasks Documents (Inserted BEFORE Projects so 1-pass link insertion always resolves) ---
        let task1 = DocumentRecord(
            id: id("D2070000-0000-4000-8000-000000000001"),
            collectionID: tasksColID,
            createdAt: baseDate.addingTimeInterval(-1100),
            updatedAt: baseDate.addingTimeInterval(-1100),
            values: [
                tTitle.id: .text("Metal CAD Viewport & Spatial Gestures"),
                tLead.id: .text("Maya Lin-Chen"),
                tDone.id: .boolean(true),
                tHours.id: .decimal(64.0),
                tDeepWork.id: .timeInterval(3 * 3600 + 30 * 60),
                tDueDate.id: .date(makeUTCDate(2026, 10, 18)),
                tLinksGroup.id: .group([
                    .text("https://meridianarch.example/specs/viewport-metal"),
                    .text("https://meridianarch.example/builds/testflight-42")
                ])
            ]
        )
        let task2 = DocumentRecord(
            id: id("D2070000-0000-4000-8000-000000000002"),
            collectionID: tasksColID,
            createdAt: baseDate.addingTimeInterval(-2100),
            updatedAt: baseDate.addingTimeInterval(-2100),
            values: [
                tTitle.id: .text("Offline Blueprint Sync & Conflict Engine"),
                tLead.id: .text("Devon Brooks"),
                tDone.id: .boolean(true),
                tHours.id: .decimal(52.5),
                tDeepWork.id: .timeInterval(4 * 3600),
                tDueDate.id: .date(makeUTCDate(2026, 11, 8)),
                tLinksGroup.id: .group([
                    .text("https://meridianarch.example/specs/offline-hlc")
                ])
            ]
        )
        let task3 = DocumentRecord(
            id: id("D2070000-0000-4000-8000-000000000003"),
            collectionID: tasksColID,
            createdAt: baseDate.addingTimeInterval(-3100),
            updatedAt: baseDate.addingTimeInterval(-3100),
            values: [
                tTitle.id: .text("Field Markup PencilKit Annotations"),
                tLead.id: .text("Maya Lin-Chen"),
                tDone.id: .boolean(false),
                tHours.id: .decimal(38.5),
                tDeepWork.id: .timeInterval(2 * 3600 + 45 * 60),
                tDueDate.id: .date(makeUTCDate(2026, 12, 4)),
                tLinksGroup.id: .group([
                    .text("https://meridianarch.example/specs/pencilkit-layers")
                ])
            ]
        )
        let task4 = DocumentRecord(
            id: id("D2070000-0000-4000-8000-000000000004"),
            collectionID: tasksColID,
            createdAt: baseDate.addingTimeInterval(-4100),
            updatedAt: baseDate.addingTimeInterval(-4100),
            values: [
                tTitle.id: .text("Sample Barcode & Cryo-Rack Assay Scanner"),
                tLead.id: .text("Elena Rostova"),
                tDone.id: .boolean(true),
                tHours.id: .decimal(72.0),
                tDeepWork.id: .timeInterval(3 * 3600),
                tDueDate.id: .date(makeUTCDate(2026, 11, 1)),
                tLinksGroup.id: .group([
                    .text("https://vesperabio.example/docs/lims-scanner"),
                    .text("https://vesperabio.example/qa/21cfr11-audit")
                ])
            ]
        )
        let task5 = DocumentRecord(
            id: id("D2070000-0000-4000-8000-000000000005"),
            collectionID: tasksColID,
            createdAt: baseDate.addingTimeInterval(-5100),
            updatedAt: baseDate.addingTimeInterval(-5100),
            values: [
                tTitle.id: .text("21 CFR Part 11 Cryptographic Audit Trail"),
                tLead.id: .text("Devon Brooks"),
                tDone.id: .boolean(false),
                tHours.id: .decimal(48.0),
                tDeepWork.id: .timeInterval(3 * 3600 + 15 * 60),
                tDueDate.id: .date(makeUTCDate(2026, 11, 29)),
                tLinksGroup.id: .group([
                    .text("https://vesperabio.example/docs/audit-signatures")
                ])
            ]
        )
        let task6 = DocumentRecord(
            id: id("D2070000-0000-4000-8000-000000000006"),
            collectionID: tasksColID,
            createdAt: baseDate.addingTimeInterval(-6100),
            updatedAt: baseDate.addingTimeInterval(-6100),
            values: [
                tTitle.id: .text("Modular Typography & Swatch Token System"),
                tLead.id: .text("Sora Takahashi"),
                tDone.id: .boolean(true),
                tHours.id: .decimal(44.0),
                tDeepWork.id: .timeInterval(2 * 3600 + 30 * 60),
                tDueDate.id: .date(makeUTCDate(2026, 10, 12)),
                tLinksGroup.id: .group([
                    .text("https://kansoliving.example/brand/tokens-v3")
                ])
            ]
        )
        let task7 = DocumentRecord(
            id: id("D2070000-0000-4000-8000-000000000007"),
            collectionID: tasksColID,
            createdAt: baseDate.addingTimeInterval(-7100),
            updatedAt: baseDate.addingTimeInterval(-7100),
            values: [
                tTitle.id: .text("Lookbook Editorial Print & Web Spec"),
                tLead.id: .text("Sora Takahashi"),
                tDone.id: .boolean(true),
                tHours.id: .decimal(36.0),
                tDeepWork.id: .timeInterval(2 * 3600),
                tDueDate.id: .date(makeUTCDate(2026, 10, 28)),
                tLinksGroup.id: .group([
                    .text("https://kansoliving.example/brand/autumn-press-proof")
                ])
            ]
        )
        let task8 = DocumentRecord(
            id: id("D2070000-0000-4000-8000-000000000008"),
            collectionID: tasksColID,
            createdAt: baseDate.addingTimeInterval(-8100),
            updatedAt: baseDate.addingTimeInterval(-8100),
            values: [
                tTitle.id: .text("Substation Inverter Telemetry Schema"),
                tLead.id: .text("Elena Rostova"),
                tDone.id: .boolean(false),
                tHours.id: .decimal(55.0),
                tDeepWork.id: .timeInterval(4 * 3600),
                tDueDate.id: .date(makeUTCDate(2026, 12, 18)),
                tLinksGroup.id: .group([
                    .text("https://solsticegrid.example/rfc/telemetry-ingest")
                ])
            ]
        )
        let task9 = DocumentRecord(
            id: id("D2070000-0000-4000-8000-000000000009"),
            collectionID: tasksColID,
            createdAt: baseDate.addingTimeInterval(-9100),
            updatedAt: baseDate.addingTimeInterval(-9100),
            values: [
                tTitle.id: .text("Monograph Archive & Wayfinding System"),
                tLead.id: .text("Sora Takahashi"),
                tDone.id: .boolean(true),
                tHours.id: .decimal(40.0),
                tDeepWork.id: .timeInterval(2 * 3600 + 15 * 60),
                tDueDate.id: .date(makeUTCDate(2026, 9, 30)),
                tLinksGroup.id: .group([
                    .text("https://meridianarch.example/wayfinding/signage-kit")
                ])
            ]
        )

        // --- Projects & SOWs Documents ---
        let proj1 = DocumentRecord(
            id: id("D2060000-0000-4000-8000-000000000001"),
            collectionID: projectsColID,
            isFavorite: true,
            createdAt: baseDate.addingTimeInterval(-1200),
            updatedAt: baseDate.addingTimeInterval(-1200),
            values: [
                pName.id: .text("Spatial Site Walkthrough App"),
                pClientRef.id: .documentRef(clientMeridian.id),
                pStage.id: .select("In Progress"),
                pDeliverablesMulti.id: .documentRefs([task1.id, task2.id, task3.id]),
                pCapabilities.id: .multiSelect(["macOS & iOS", "Data Architecture"]),
                pKickoff.id: .date(makeUTCDate(2026, 9, 15)),
                pLaunch.id: .date(makeUTCDate(2026, 12, 15)),
                pRate.id: .decimal(220.00),
                pDiscount.id: .decimal(10.0),
                pSignedSOW.id: .boolean(true),
                pHealth.id: .integer(5)
            ]
        )
        // Stage == "In Review" so Formula Conditional Visibility displays `Stakeholder Sign-Off Checklist`!
        let proj2 = DocumentRecord(
            id: id("D2060000-0000-4000-8000-000000000002"),
            collectionID: projectsColID,
            createdAt: baseDate.addingTimeInterval(-2400),
            updatedAt: baseDate.addingTimeInterval(-2400),
            values: [
                pName.id: .text("iPad Benchtop LIMS & Cryo Scanner"),
                pClientRef.id: .documentRef(clientVespera.id),
                pStage.id: .select("In Review"),
                pDeliverablesMulti.id: .documentRefs([task4.id, task5.id]),
                pCapabilities.id: .multiSelect(["macOS & iOS", "Data Architecture"]),
                pKickoff.id: .date(makeUTCDate(2026, 10, 1)),
                pLaunch.id: .date(makeUTCDate(2026, 12, 5)),
                pRate.id: .decimal(210.00),
                pDiscount.id: .decimal(5.0),
                pSignedSOW.id: .boolean(true),
                pHealth.id: .integer(4),
                pReviewSignOff.id: .text("Pending QA director sign-off on offline cryo-barcode batch export and 21 CFR Part 11 signature verification.")
            ]
        )
        let proj3 = DocumentRecord(
            id: id("D2060000-0000-4000-8000-000000000003"),
            collectionID: projectsColID,
            createdAt: baseDate.addingTimeInterval(-3600),
            updatedAt: baseDate.addingTimeInterval(-3600),
            values: [
                pName.id: .text("Autumn Showroom System & Lookbook"),
                pClientRef.id: .documentRef(clientKanso.id),
                pStage.id: .select("Delivered"),
                pDeliverablesMulti.id: .documentRefs([task6.id, task7.id]),
                pCapabilities.id: .multiSelect(["Brand Systems", "Industrial Design", "Web Platform"]),
                pKickoff.id: .date(makeUTCDate(2026, 9, 1)),
                pLaunch.id: .date(makeUTCDate(2026, 11, 1)),
                pRate.id: .decimal(185.00),
                pDiscount.id: .decimal(0.0),
                pSignedSOW.id: .boolean(true),
                pHealth.id: .integer(5)
            ]
        )
        let proj4 = DocumentRecord(
            id: id("D2060000-0000-4000-8000-000000000004"),
            collectionID: projectsColID,
            createdAt: baseDate.addingTimeInterval(-4800),
            updatedAt: baseDate.addingTimeInterval(-4800),
            values: [
                pName.id: .text("Grid Telemetry & Dispatch Console"),
                pClientRef.id: .documentRef(clientSolstice.id),
                pStage.id: .select("Discovery"),
                pDeliverablesMulti.id: .documentRefs([task8.id]),
                pCapabilities.id: .multiSelect(["Web Platform", "Data Architecture"]),
                pKickoff.id: .date(makeUTCDate(2026, 11, 10)),
                pLaunch.id: .date(makeUTCDate(2027, 1, 20)),
                pRate.id: .decimal(230.00),
                pDiscount.id: .decimal(0.0),
                pSignedSOW.id: .boolean(false),
                pHealth.id: .integer(5)
            ]
        )
        let proj5 = DocumentRecord(
            id: id("D2060000-0000-4000-8000-000000000005"),
            collectionID: projectsColID,
            createdAt: baseDate.addingTimeInterval(-6000),
            updatedAt: baseDate.addingTimeInterval(-6000),
            values: [
                pName.id: .text("Architectural Monograph & Signage Kit"),
                pClientRef.id: .documentRef(clientMeridian.id),
                pStage.id: .select("Delivered"),
                pDeliverablesMulti.id: .documentRefs([task9.id]),
                pCapabilities.id: .multiSelect(["Brand Systems", "Industrial Design"]),
                pKickoff.id: .date(makeUTCDate(2026, 8, 15)),
                pLaunch.id: .date(makeUTCDate(2026, 10, 5)),
                pRate.id: .decimal(195.00),
                pDiscount.id: .decimal(10.0),
                pSignedSOW.id: .boolean(true),
                pHealth.id: .integer(5)
            ]
        )

        let projectsBoardView = SavedViewDefinition(
            id: id("B2060000-0000-4000-8000-000000000001"),
            collectionID: projectsColID,
            name: "Delivery Board",
            layout: .kanban,
            kanbanFieldID: pStage.id
        )
        let projectsHighValueView = SavedViewDefinition(
            id: id("B2060000-0000-4000-8000-000000000002"),
            collectionID: projectsColID,
            name: "Key Scopes (>$20k)",
            layout: .table,
            sortFieldID: pNetBudgetFormula.id,
            sortAscending: false,
            filters: [FilterRule(id: id("B2060000-0000-4000-8000-000000000101"), fieldID: pNetBudgetFormula.id, op: .greaterThan, operand: "20000")]
        )

        let allCollections = [
            recipesCol,
            subsCol,
            objectsCol,
            vaultCol,
            clientsCol,
            projectsCol,
            tasksCol
        ]

        let allFields = [
            // 1. Home & Recipes
            rDish, rPhoto, rCourse, rTags, rTime, rServings, rRating, rIngredients, rMethod,
            // 2. Subscriptions & Bills
            sService, sIcon, sCategory, sAmount, sCycle, sAutoPay, sStartDate, sTrialEnds, sManageURL, sMonthlyCost, sAnnualSpend, sNextRenewal,
            // 3. Vinyl & Design Objects
            oTitle, oArt, oMaker, oColor, oTags, oDims, oYear, oValue, oNotes, oBarcode,
            // 4. Logins & API Keys
            vAccount, vEmail, vURL, vSecret, vHardware2FA, vRecoveryGroup, vNotes, vCliSnippet,
            // 5. Client Accounts
            cCompany, cLogo, cTier, cBrandColor, cEmail, cPhone, cWebsite, cHeadquarters, cEngagementsBacklink, cTotalContractRollup, cAvgHealthRollup, cStatusFormula,
            // 6. Projects & SOWs
            pName, pClientRef, pStage, pDeliverablesMulti, pCapabilities, pKickoff, pLaunch, pRate, pDiscount, pSignedSOW, pHealth, pReviewSignOff, pClientTierLookup, pHoursRollup, pCompletionRollup, pNetBudgetFormula, pDurationDaysFormula,
            // 7. Deliverables & Tasks
            tTitle, tLead, tDone, tHours, tDeepWork, tDueDate, tLinksGroup, tParentProjectBacklink
        ]

        // Order targets (`Client Accounts`, `Deliverables & Tasks`) BEFORE `Projects & SOWs` so single-pass & two-pass imports both wire every link!
        let rawDocuments: [(DocumentRecord, String)] = [
            (recipeDoc1, "RCPGN2"), (recipeDoc2, "RCPSM3"), (recipeDoc3, "RCPBL4"), (recipeDoc4, "RCPSK5"), (recipeDoc5, "RCPMT6"),
            (subDoc1, "SUBAP2"), (subDoc2, "SUBEQ3"), (subDoc3, "SUBRC4"), (subDoc4, "SUBCF5"), (subDoc5, "SUBNY6"), (subDoc6, "SUBFG7"),
            (objDoc1, "OBJRB2"), (objDoc2, "OBJBR3"), (objDoc3, "OBJKB4"), (objDoc4, "OBJAK5"),
            (vaultDoc1, "VLTCF2"), (vaultDoc2, "VLTST3"), (vaultDoc3, "VLTGH4"), (vaultDoc4, "VLTNS5"),
            (clientMeridian, "CLTMR2"), (clientVespera, "CLTVS3"), (clientKanso, "CLTKN4"), (clientSolstice, "CLTSL5"),
            (task1, "DLV02A"), (task2, "DLV03B"), (task3, "DLV04C"), (task4, "DLV05D"), (task5, "DLV06E"),
            (task6, "DLV07F"), (task7, "DLV08G"), (task8, "DLV09H"), (task9, "DLV10J"),
            (proj1, "PRJMR2"), (proj2, "PRJVS3"), (proj3, "PRJKN4"), (proj4, "PRJSL5"), (proj5, "PRJMW6")
        ]
        let allDocuments: [DocumentRecord] = rawDocuments.map { pair in
            var doc = pair.0
            doc.shortID = pair.1
            return doc
        }

        return CurioWorkspaceArchive(
            collections: allCollections,
            picklists: [billingCategoriesList, accountTiersList, capabilitiesList],
            fields: allFields,
            savedViews: [subsYearlyView, subsBoardView, projectsBoardView, projectsHighValueView],
            documents: allDocuments
        )
    }

    public static let inlineGalleryExampleCollectionID = UUID(uuidString: "C2000000-0000-4000-8000-000000000003")!

    /// Idempotently installs the example collections, picklists, fields, saved views, and documents into `database`
    /// without deleting or overwriting unrelated user collections.
    /// - Returns: Number of newly inserted or refreshed example collections.
    @discardableResult
    public static func install(
        into database: CurioDatabase,
        mediaVault: MediaVault? = nil,
        secretCipher: SecretFieldCipher? = nil,
        overwriteExisting: Bool = false
    ) throws -> Int {
        let existingCollections = try database.fetchAllCollections()
        let existingIDs = Set(existingCollections.map(\.id))
        let maxSortOrder = (existingCollections.map(\.sortOrder).max() ?? -1) + 1

        let archive = buildArchive(
            mediaVault: mediaVault,
            secretCipher: secretCipher,
            startingSortOrder: maxSortOrder
        )

        let collectionsToInstall: [CollectionSchema]
        if overwriteExisting {
            collectionsToInstall = archive.collections
        } else {
            collectionsToInstall = archive.collections.filter { !existingIDs.contains($0.id) }
        }
        guard !collectionsToInstall.isEmpty else { return 0 }

        let targetColIDs = Set(collectionsToInstall.map(\.id))
        let fieldsByCol = Dictionary(grouping: archive.fields, by: \.collectionID)
        let colsByID = Dictionary(uniqueKeysWithValues: archive.collections.map { ($0.id, $0) })

        for list in archive.picklists {
            try database.upsertPicklist(list)
        }
        for col in collectionsToInstall {
            try database.upsertCollection(col)
        }
        for field in archive.fields where targetColIDs.contains(field.collectionID) {
            try database.upsertField(field)
        }
        for view in archive.savedViews where targetColIDs.contains(view.collectionID) {
            try database.upsertSavedView(view)
        }

        let (existingDocs, _) = try database.fetchAllDocuments()
        var reservedShortIDs = Set(
            existingDocs
                .filter { !targetColIDs.contains($0.collectionID) }
                .map { $0.shortID.uppercased() }
        )

        let targetDocs: [DocumentRecord] = archive.documents
            .filter { targetColIDs.contains($0.collectionID) }
            .map { rawDoc in
                var copy = rawDoc
                if let existingMatch = existingDocs.first(where: { $0.id == copy.id }) {
                    copy.shortID = existingMatch.shortID
                } else {
                    while reservedShortIDs.contains(copy.shortID.uppercased()) {
                        copy.shortID = DocumentRecord.generateRandomShortID()
                    }
                }
                reservedShortIDs.insert(copy.shortID.uppercased())
                return copy
            }
        // Two-pass upsert guarantees cross-collection `.documentRef` and `.documentRefs` links always resolve
        for doc in targetDocs {
            var withoutLinks = doc
            withoutLinks.values = doc.values.filter { _, v in
                if case .documentRef = v { return false }
                if case .documentRefs = v { return false }
                return true
            }
            try database.upsertDocument(
                withoutLinks,
                collectionFields: fieldsByCol[doc.collectionID] ?? [],
                collectionIsLocked: colsByID[doc.collectionID]?.isLocked ?? false
            )
        }
        for doc in targetDocs {
            let hasLinks = doc.values.values.contains {
                if case .documentRef = $0 { return true }
                if case .documentRefs = $0 { return true }
                return false
            }
            if hasLinks {
                try database.upsertDocument(
                    doc,
                    collectionFields: fieldsByCol[doc.collectionID] ?? [],
                    collectionIsLocked: colsByID[doc.collectionID]?.isLocked ?? false
                )
            }
        }

        return collectionsToInstall.count
    }
}
