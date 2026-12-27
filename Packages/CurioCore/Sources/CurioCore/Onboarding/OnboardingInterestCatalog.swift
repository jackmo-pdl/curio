import Foundation

// MARK: - Pre-Tutorial User Interest Tracks & Pre-Populated Demo Blueprints (`CurioCore`)

public enum CurioOnboardingInterest: String, CaseIterable, Codable, Identifiable, Sendable {
    case businessInventory = "business_inventory"
    case placeSaving = "place_saving"
    case collecting = "collecting"
    case organizingNotes = "organizing_notes"

    public var id: String { rawValue }

    public var pickerTitle: String {
        switch self {
        case .businessInventory:
            return "Business & Inventory"
        case .placeSaving:
            return "Personal & Places"
        case .collecting:
            return "Collector"
        case .organizingNotes:
            return "Notes & Study"
        }
    }

    public var pickerSubtitle: String {
        switch self {
        case .businessInventory:
            return "Equipment, stock status, asset values & labels"
        case .placeSaving:
            return "Personal spots, routines, photos & budgets"
        case .collecting:
            return "Sneakers, vinyl, condition & collection value"
        case .organizingNotes:
            return "Reading lists, study notes & two-way [[Notes]]"
        }
    }

    public var shortLabel: String {
        switch self {
        case .businessInventory:
            return "Business"
        case .placeSaving:
            return "Personal"
        case .collecting:
            return "Collector"
        case .organizingNotes:
            return "Notes"
        }
    }

    public var symbolName: String {
        switch self {
        case .businessInventory:
            return "shippingbox.fill"
        case .placeSaving:
            return "fork.knife"
        case .collecting:
            return "shoe.fill"
        case .organizingNotes:
            return "book.pages.fill"
        }
    }

    public var accentHex: String {
        blueprint.accentHex
    }

    public var previewBannerText: String {
        let bp = blueprint
        return "Opens \"\(bp.collectionName)\" pre-filled with \(bp.starterItems.count) \(bp.itemPluralName), photos, \(bp.categoryFieldName) tags, and \(bp.formattedInitialTotal) \(bp.summaryTotalTitle)."
    }

    public var startDemoButtonTitle: String {
        "Explore \(blueprint.collectionName) Demo"
    }

    /// Matching `BuiltInTemplates` blueprint IDs surfaced first when the user finishes the demo and creates their own collection.
    public var recommendedTemplateIDs: [String] {
        switch self {
        case .businessInventory:
            return ["inventory", "expenses", "contacts"]
        case .placeSaving:
            return ["places", "trips", "tastingLog"]
        case .collecting:
            return ["collectibles", "vinyl", "books"]
        case .organizingNotes:
            return ["notes", "books", "recipes"]
        }
    }

    public var blueprint: OnboardingInterestBlueprint {
        OnboardingInterestCatalog.blueprint(for: self)
    }
}

public enum OnboardingDemoPhotoSource: Equatable, Sendable {
    case showcasePhoto(filename: String)
    case sneakerIllustration(colorway: SneakerTutorialArtworkRenderer.Colorway, filename: String)
}

public struct OnboardingDemoItemSeed: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let amount: Decimal
    public let categoryOption: String
    public let barcodeSKU: String?
    public let photoSource: OnboardingDemoPhotoSource

    public init(
        title: String,
        subtitle: String,
        amount: Decimal,
        categoryOption: String,
        barcodeSKU: String?,
        photoSource: OnboardingDemoPhotoSource
    ) {
        self.title = title
        self.subtitle = subtitle
        self.amount = amount
        self.categoryOption = categoryOption
        self.barcodeSKU = barcodeSKU
        self.photoSource = photoSource
    }
}

public struct OnboardingInterestBlueprint: Equatable, Sendable {
    public let interest: CurioOnboardingInterest
    public let collectionName: String
    public let collectionSubtitle: String
    public let iconName: String
    public let accentHex: String
    public let itemSingularName: String
    public let itemPluralName: String
    public let primaryTitleFieldName: String
    public let subtitleFieldName: String
    public let amountFieldName: String
    public let categoryFieldName: String
    public let photoFieldName: String
    public let barcodeFieldName: String
    public let barcodeSymbology: BarcodeSymbologyKind
    public let barcodePrefix: String
    public let summaryTotalTitle: String
    public let categoryOptions: [PicklistOption]
    public let starterItems: [OnboardingDemoItemSeed]
    public let interactiveDraftItem: OnboardingDemoItemSeed
    public let interactiveDraftTargetBarcodeSKU: String
    public let starterLinkedNoteTitle: String
    public let starterLinkedNoteBody: String
    public let addItemModalTitle: String
    public let barcodeModalTitle: String

    public var initialTotalAmount: Decimal {
        starterItems.reduce(Decimal.zero) { $0 + $1.amount }
    }

    public var afterAddTotalAmount: Decimal {
        initialTotalAmount + interactiveDraftItem.amount
    }

    public var formattedSuggestedAmountInt: String {
        "\(NSDecimalNumber(decimal: interactiveDraftItem.amount).intValue)"
    }

    public var formattedInitialTotal: String {
        Self.formatWholeUSD(initialTotalAmount)
    }

    public var formattedAfterAddTotal: String {
        Self.formatWholeUSD(afterAddTotalAmount)
    }

    public static func formatWholeUSD(_ amount: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.maximumFractionDigits = 0
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSDecimalNumber(decimal: amount))
            ?? "$\(NSDecimalNumber(decimal: amount).intValue)"
    }
}

public enum OnboardingInterestCatalog {
    public static func blueprint(for interest: CurioOnboardingInterest) -> OnboardingInterestBlueprint {
        switch interest {
        case .businessInventory:
            return businessInventoryBlueprint
        case .placeSaving:
            return placeSavingBlueprint
        case .collecting:
            return collectingSneakerBlueprint
        case .organizingNotes:
            return organizingNotesBlueprint
        }
    }

    public static let businessInventoryBlueprint = OnboardingInterestBlueprint(
        interest: .businessInventory,
        collectionName: "Studio Gear & Inventory",
        collectionSubtitle: "Equipment tracking, stock locations, asset values & labels",
        iconName: "shippingbox",
        accentHex: "#0A84FF",
        itemSingularName: "item",
        itemPluralName: "items",
        primaryTitleFieldName: "Item Name",
        subtitleFieldName: "Location & Serial",
        amountFieldName: "Unit Value",
        categoryFieldName: "Stock Status",
        photoFieldName: "Photo",
        barcodeFieldName: "Asset Tag",
        barcodeSymbology: .code128,
        barcodePrefix: "INV-",
        summaryTotalTitle: "Total Inventory",
        categoryOptions: [
            PicklistOption(name: "In Stock", colorHex: "#34C759", sortOrder: 0),
            PicklistOption(name: "Checked Out", colorHex: "#007AFF", sortOrder: 1),
            PicklistOption(name: "Reorder Soon", colorHex: "#FF9500", sortOrder: 2)
        ],
        starterItems: [
            OnboardingDemoItemSeed(
                title: "Braun Studio Monitor System",
                subtitle: "Audio Bay A — Serial #BR-401",
                amount: Decimal(850),
                categoryOption: "In Stock",
                barcodeSKU: "INV-BRN-0850",
                photoSource: .showcasePhoto(filename: "obj-braun-audio.jpg")
            ),
            OnboardingDemoItemSeed(
                title: "Technics Direct-Drive Turntable",
                subtitle: "Sound Room B — Serial #TC-120",
                amount: Decimal(1100),
                categoryOption: "In Stock",
                barcodeSKU: "INV-TEC-1100",
                photoSource: .showcasePhoto(filename: "starter-wish-technics.jpg")
            ),
            OnboardingDemoItemSeed(
                title: "Fellow Ode Studio Brewer",
                subtitle: "Client Lounge — Asset #CL-08",
                amount: Decimal(350),
                categoryOption: "Checked Out",
                barcodeSKU: nil,
                photoSource: .showcasePhoto(filename: "starter-wish-ode.jpg")
            )
        ],
        interactiveDraftItem: OnboardingDemoItemSeed(
            title: "Akari 1A Diffuser Lamp",
            subtitle: "Lighting Rack C — Asset #LT-14",
            amount: Decimal(300),
            categoryOption: "In Stock",
            barcodeSKU: nil,
            photoSource: .showcasePhoto(filename: "obj-paper-lantern.jpg")
        ),
        interactiveDraftTargetBarcodeSKU: "INV-AKR-0300",
        starterLinkedNoteTitle: "Q4 Equipment Audit & Warranty Log",
        starterLinkedNoteBody: "Verified calibration and replacement coverage for [[Braun Studio Monitor System]]. Keep printed asset barcodes inside flight cases for instant scan check-in.",
        addItemModalTitle: "Add Inventory Item",
        barcodeModalTitle: "Printable Asset Tag"
    )

    public static let placeSavingBlueprint = OnboardingInterestBlueprint(
        interest: .placeSaving,
        collectionName: "Saved Places & Cafes",
        collectionSubtitle: "Neighborhood favorites, go-to orders, photos & dining budget",
        iconName: "fork.knife",
        accentHex: "#FF3B30",
        itemSingularName: "place",
        itemPluralName: "places",
        primaryTitleFieldName: "Place Name",
        subtitleFieldName: "Neighborhood & Order",
        amountFieldName: "Avg Spend",
        categoryFieldName: "Visit Status",
        photoFieldName: "Photo",
        barcodeFieldName: "Share Pass",
        barcodeSymbology: .qr,
        barcodePrefix: "PLC-",
        summaryTotalTitle: "Dining Total",
        categoryOptions: [
            PicklistOption(name: "Favorite", colorHex: "#34C759", sortOrder: 0),
            PicklistOption(name: "Date Night", colorHex: "#AF52DE", sortOrder: 1),
            PicklistOption(name: "Want to Try", colorHex: "#007AFF", sortOrder: 2)
        ],
        starterItems: [
            OnboardingDemoItemSeed(
                title: "Maru Coffee Arts District",
                subtitle: "DTLA — Cream Top Iced Latte",
                amount: Decimal(18),
                categoryOption: "Favorite",
                barcodeSKU: "PLC-MARU-018",
                photoSource: .showcasePhoto(filename: "starter-place-maru.jpg")
            ),
            OnboardingDemoItemSeed(
                title: "Ceres Wood-Fired Bistro",
                subtitle: "West Loop — Handmade Rigatoni",
                amount: Decimal(62),
                categoryOption: "Date Night",
                barcodeSKU: "PLC-CERE-062",
                photoSource: .showcasePhoto(filename: "starter-place-ceres.jpg")
            ),
            OnboardingDemoItemSeed(
                title: "Shiru Counter Omakase",
                subtitle: "Midtown — Seasonal 12-Course",
                amount: Decimal(95),
                categoryOption: "Favorite",
                barcodeSKU: nil,
                photoSource: .showcasePhoto(filename: "starter-place-shiru.jpg")
            )
        ],
        interactiveDraftItem: OnboardingDemoItemSeed(
            title: "Sonoratown Taqueria",
            subtitle: "Downtown — Chivichanga & Aguas",
            amount: Decimal(25),
            categoryOption: "Want to Try",
            barcodeSKU: nil,
            photoSource: .showcasePhoto(filename: "starter-place-tacos.jpg")
        ),
        interactiveDraftTargetBarcodeSKU: "PLC-SONO-025",
        starterLinkedNoteTitle: "Weekend Coffee & Dinner Picks",
        starterLinkedNoteBody: "Arrive before 9:30 AM at [[Maru Coffee Arts District]] for patio seating—pair the espresso tonic with their seasonal pastry.",
        addItemModalTitle: "Add Saved Place",
        barcodeModalTitle: "Shareable Place QR Code"
    )

    public static let collectingSneakerBlueprint = OnboardingInterestBlueprint(
        interest: .collecting,
        collectionName: SneakerTutorialSpec.defaultCollectionName,
        collectionSubtitle: "Curated pairs, condition grading, photos & live vault value",
        iconName: SneakerTutorialSpec.defaultIconName,
        accentHex: SneakerTutorialSpec.defaultAccentHex,
        itemSingularName: SneakerTutorialSpec.singularItemName,
        itemPluralName: SneakerTutorialSpec.pluralItemName,
        primaryTitleFieldName: SneakerTutorialSpec.modelNameFieldTitle,
        subtitleFieldName: SneakerTutorialSpec.designerFieldTitle,
        amountFieldName: SneakerTutorialSpec.costFieldTitle,
        categoryFieldName: SneakerTutorialSpec.conditionFieldTitle,
        photoFieldName: SneakerTutorialSpec.photoFieldTitle,
        barcodeFieldName: SneakerTutorialSpec.barcodeFieldTitle,
        barcodeSymbology: .code128,
        barcodePrefix: "SNK-",
        summaryTotalTitle: SneakerTutorialSpec.summaryTotalTitle,
        categoryOptions: SneakerTutorialSpec.conditionOptions,
        starterItems: [
            OnboardingDemoItemSeed(
                title: "Air Jordan 1 Retro High OG \"Chicago\"",
                subtitle: "Nike — Peter Moore",
                amount: Decimal(420),
                categoryOption: "Deadstock",
                barcodeSKU: "SNK-AJ1-0420",
                photoSource: .sneakerIllustration(colorway: .chicagoHighTop, filename: "aj1-chicago.png")
            ),
            OnboardingDemoItemSeed(
                title: "New Balance 990v6 Made in USA",
                subtitle: "New Balance — Teddy Santis",
                amount: Decimal(210),
                categoryOption: "Lightly Worn",
                barcodeSKU: "SNK-NB6-0210",
                photoSource: .sneakerIllustration(colorway: .greyRunner, filename: "nb-990v6.png")
            ),
            OnboardingDemoItemSeed(
                title: "Nike Dunk Low \"Cobalt Archive\"",
                subtitle: "Nike — Peter Moore",
                amount: Decimal(170),
                categoryOption: "Deadstock",
                barcodeSKU: nil,
                photoSource: .sneakerIllustration(colorway: .cobaltRetroLow, filename: "dunk-cobalt.png")
            )
        ],
        interactiveDraftItem: OnboardingDemoItemSeed(
            title: "Adidas Samba Wales Bonner",
            subtitle: "Adidas × Grace Wales Bonner",
            amount: Decimal(300),
            categoryOption: "Deadstock",
            barcodeSKU: nil,
            photoSource: .sneakerIllustration(colorway: .creamBurgundyTrainer, filename: "samba-wales-bonner.png")
        ),
        interactiveDraftTargetBarcodeSKU: SneakerTutorialSpec.thirdSneakerBarcodeSKU,
        starterLinkedNoteTitle: "Rotation & Leather Care Guide",
        starterLinkedNoteBody: "Keep cedar shoe trees inside [[Air Jordan 1 Retro High OG \"Chicago\"]] and store away from direct sunlight.",
        addItemModalTitle: "Add Sneaker",
        barcodeModalTitle: "Printable Shoebox Barcode"
    )

    public static let organizingNotesBlueprint = OnboardingInterestBlueprint(
        interest: .organizingNotes,
        collectionName: "Research & Reading Hub",
        collectionSubtitle: "Books, key takeaways, reading stages & bidirectional [[Notes]]",
        iconName: "book.pages",
        accentHex: "#AF52DE",
        itemSingularName: "reference",
        itemPluralName: "references",
        primaryTitleFieldName: "Title",
        subtitleFieldName: "Author & Core Idea",
        amountFieldName: "Cost",
        categoryFieldName: "Reading Stage",
        photoFieldName: "Cover",
        barcodeFieldName: "Reference Code",
        barcodeSymbology: .code128,
        barcodePrefix: "REF-",
        summaryTotalTitle: "Library Total",
        categoryOptions: [
            PicklistOption(name: "Key Reference", colorHex: "#34C759", sortOrder: 0),
            PicklistOption(name: "Reading Now", colorHex: "#007AFF", sortOrder: 1),
            PicklistOption(name: "Up Next", colorHex: "#FF9500", sortOrder: 2)
        ],
        starterItems: [
            OnboardingDemoItemSeed(
                title: "How Buildings Learn",
                subtitle: "Stewart Brand — Adaptive Spatial Layers",
                amount: Decimal(36),
                categoryOption: "Key Reference",
                barcodeSKU: "REF-HBL-0036",
                photoSource: .showcasePhoto(filename: "client-architecture.jpg")
            ),
            OnboardingDemoItemSeed(
                title: "Visual Explanations",
                subtitle: "Edward Tufte — Clarity & Evidence",
                amount: Decimal(44),
                categoryOption: "Key Reference",
                barcodeSKU: "REF-VEX-0044",
                photoSource: .showcasePhoto(filename: "sub-newspaper.jpg")
            ),
            OnboardingDemoItemSeed(
                title: "A Pattern Language",
                subtitle: "Christopher Alexander — Living Structure",
                amount: Decimal(50),
                categoryOption: "Reading Now",
                barcodeSKU: nil,
                photoSource: .showcasePhoto(filename: "client-interiors.jpg")
            )
        ],
        interactiveDraftItem: OnboardingDemoItemSeed(
            title: "The Design of Everyday Things",
            subtitle: "Don Norman — Mental Models & Signifiers",
            amount: Decimal(30),
            categoryOption: "Up Next",
            barcodeSKU: nil,
            photoSource: .showcasePhoto(filename: "client-solar.jpg")
        ),
        interactiveDraftTargetBarcodeSKU: "REF-DET-0030",
        starterLinkedNoteTitle: "Spatial Mental Models Synthesis",
        starterLinkedNoteBody: "Comparing physical lobby wayfinding in [[How Buildings Learn]] with low-friction digital spaces: clear signifiers reduce cognitive load immediately.",
        addItemModalTitle: "Add Reference",
        barcodeModalTitle: "Reference Barcode Label"
    )
}

// MARK: - Pre-Populated Interest Demo Seeder & Cleanup Operations (`CurioVaultSessionStore`)

public struct PrepopulatedInterestDemoResult: Equatable, Sendable {
    public let collection: CollectionSchema
    public let seededDocuments: [DocumentRecord]
    public let focusDocumentID: UUID?
    public let starterNoteID: UUID?

    public init(
        collection: CollectionSchema,
        seededDocuments: [DocumentRecord],
        focusDocumentID: UUID?,
        starterNoteID: UUID?
    ) {
        self.collection = collection
        self.seededDocuments = seededDocuments
        self.focusDocumentID = focusDocumentID
        self.starterNoteID = starterNoteID
    }
}

@MainActor
public extension CurioVaultSessionStore {
    /// Materializes a completely filled-out, visual demo collection tailored to `interest` so the user
    /// immediately experiences a populated database (items, photos, dropdown groups, live summary ribbon,
    /// inline barcodes, and a linked Quick Note) with zero empty-spreadsheet friction.
    @discardableResult
    func createPrepopulatedInterestDemoCollection(
        for interest: CurioOnboardingInterest,
        scheduleSync: Bool = false
    ) throws -> PrepopulatedInterestDemoResult {
        let bp = interest.blueprint

        var created = try createBlankCollection(
            name: bp.collectionName,
            iconName: bp.iconName,
            showsIcon: true,
            accentHex: bp.accentHex,
            parentID: nil,
            itemSingularName: bp.itemSingularName,
            itemPluralName: bp.itemPluralName,
            browsingMode: .list,
            galleryCardStyle: .framed,
            scheduleSync: scheduleSync
        )
        created.subtitle = bp.collectionSubtitle

        // 1. Primary Title
        var resolvedTitleFieldID: UUID?
        if var primaryField = fields(for: created.id).first(where: \.isPrimaryTitle) {
            primaryField.name = bp.primaryTitleFieldName
            primaryField.sortOrder = 0
            primaryField.showInList = true
            primaryField.showInDocument = true
            primaryField.showInTable = true
            try saveField(primaryField, scheduleSync: scheduleSync)
            resolvedTitleFieldID = primaryField.id
        }

        // 2. Cover Photo (Image)
        let photoField = FieldDefinition(
            collectionID: created.id,
            name: bp.photoFieldName,
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: true,
            showInCard: true
        )
        try saveField(photoField, scheduleSync: scheduleSync)

        // 3. Grouping Category / Status (Single-Select Dropdown)
        var categoryCfg = FieldConfiguration()
        categoryCfg.inlineOptions = bp.categoryOptions
        let categoryField = FieldDefinition(
            collectionID: created.id,
            name: bp.categoryFieldName,
            kind: .select,
            sortOrder: 2,
            showInTable: true,
            showInCard: true,
            configuration: categoryCfg
        )
        try saveField(categoryField, scheduleSync: scheduleSync)

        // 4. Subtitle (Text)
        let subtitleField = FieldDefinition(
            collectionID: created.id,
            name: bp.subtitleFieldName,
            kind: .text,
            sortOrder: 3,
            isSubtitle: true,
            showInTable: true,
            showInCard: true
        )
        try saveField(subtitleField, scheduleSync: scheduleSync)

        // 5. Currency Value
        var amountCfg = FieldConfiguration()
        amountCfg.currencyCode = "USD"
        let amountField = FieldDefinition(
            collectionID: created.id,
            name: bp.amountFieldName,
            kind: .currency,
            sortOrder: 4,
            showInTable: true,
            showInCard: true,
            configuration: amountCfg
        )
        try saveField(amountField, scheduleSync: scheduleSync)

        // 6. Barcode / QR Code Field
        var barcodeCfg = FieldConfiguration()
        barcodeCfg.barcodeSymbology = bp.barcodeSymbology
        barcodeCfg.barcodeDisplaySize = .standard
        let barcodeField = FieldDefinition(
            collectionID: created.id,
            name: bp.barcodeFieldName,
            kind: .barcode,
            sortOrder: 5,
            showInTable: true,
            showInCard: false,
            configuration: barcodeCfg
        )
        try saveField(barcodeField, scheduleSync: scheduleSync)

        // 7. Enable Live Summary Ribbon + Default Grouping on Category
        created.showSummaryRibbon = true
        created.showItemCountInSummary = true
        created.summaryEntries = [
            CollectionSummaryEntry(
                title: bp.summaryTotalTitle,
                fieldID: amountField.id,
                function: .sum
            )
        ]
        try updateCollection(created, scheduleSync: scheduleSync)

        // 8. Seed 3 Rich Starter Items Immediately (Zero Empty Database!)
        var seededDocs: [DocumentRecord] = []
        for seed in bp.starterItems {
            var vals: [UUID: FieldValue] = [:]
            if let titleID = resolvedTitleFieldID {
                vals[titleID] = .text(seed.title)
            }
            vals[subtitleField.id] = .text(seed.subtitle)
            vals[amountField.id] = .currency(seed.amount)
            vals[categoryField.id] = .select(seed.categoryOption)
            if let mediaRef = ingestOnboardingDemoPhoto(seed.photoSource) {
                vals[photoField.id] = .media(mediaRef)
            }
            if let sku = seed.barcodeSKU, !sku.isEmpty {
                vals[barcodeField.id] = .text(sku)
            }
            let rec = DocumentRecord(collectionID: created.id, values: vals)
            let saved = try upsertDocument(rec, scheduleSync: scheduleSync)
            seededDocs.append(saved)
        }

        // 9. Pre-seed 1 Starter Linked Quick Note connected to Item 1
        var starterNoteID: UUID?
        if let firstDoc = seededDocs.first {
            let note = try? createNote(
                in: nil,
                title: bp.starterLinkedNoteTitle,
                bodyMarkdown: bp.starterLinkedNoteBody,
                tags: ["demo", interest.shortLabel.lowercased()],
                explicitLinkedDocumentIDs: [firstDoc.id],
                scheduleSync: scheduleSync
            )
            starterNoteID = note?.id
        }

        let focusDocID = seededDocs.last(where: { ($0.values[barcodeField.id]?.stringValue ?? "").isEmpty })?.id
            ?? seededDocs.last?.id
        let refreshedCol = collections.first(where: { $0.id == created.id }) ?? created
        return PrepopulatedInterestDemoResult(
            collection: refreshedCol,
            seededDocuments: seededDocs,
            focusDocumentID: focusDocID,
            starterNoteID: starterNoteID
        )
    }

    /// Builds a pre-filled interactive draft item for `interest` with all fields populated except Currency Value
    /// so the user can type (or 1-tap Quick-Fill) the value and watch the live Summary Ribbon update.
    func makeInterestTutorialInteractiveDraft(
        in collectionID: UUID,
        for interest: CurioOnboardingInterest
    ) -> DocumentRecord {
        if interest == .collecting {
            let colFields = fields(for: collectionID)
            let hasSneakerFields = colFields.contains { $0.name == SneakerTutorialSpec.modelNameFieldTitle }
            if hasSneakerFields && documents(in: collectionID).count <= 2 {
                return makeTutorialThirdSneakerDraft(in: collectionID)
            }
        }

        let bp = interest.blueprint
        let seed = bp.interactiveDraftItem
        let colFields = fields(for: collectionID)
        let titleField = colFields.first(where: \.isPrimaryTitle)
        let subtitleField = colFields.first { !$0.isPrimaryTitle && $0.kind == .text }
        let categoryField = colFields.first { $0.kind == .select }
        let imageField = colFields.first { $0.kind == .image }

        var vals: [UUID: FieldValue] = [:]
        if let titleField {
            vals[titleField.id] = .text(seed.title)
        }
        if let subtitleField {
            vals[subtitleField.id] = .text(seed.subtitle)
        }
        if let categoryField {
            let available = resolvedOptions(for: categoryField).map(\.name)
            let resolvedCat = available.first { $0.caseInsensitiveCompare(seed.categoryOption) == .orderedSame }
                ?? available.first ?? seed.categoryOption
            vals[categoryField.id] = .select(resolvedCat)
        }
        if let imageField, let mediaRef = ingestOnboardingDemoPhoto(seed.photoSource) {
            vals[imageField.id] = .media(mediaRef)
        }
        // Leave currency field intentionally unset so entering or quick-filling triggers the live summary jump!
        return DocumentRecord(collectionID: collectionID, values: vals)
    }

    /// Backfills scannable barcode payloads on any remaining items in the demo collection after Step 5 (`Generate Barcode`).
    func backfillCompanionInterestDemoBarcodesIfNeeded(
        in collectionID: UUID,
        for interest: CurioOnboardingInterest,
        barcodeFieldID: UUID,
        excludingDocID: UUID,
        scheduleSync: Bool = false
    ) {
        if interest == .collecting {
            backfillCompanionTutorialSneakerBarcodesIfNeeded(
                in: collectionID,
                barcodeFieldID: barcodeFieldID,
                excludingDocID: excludingDocID,
                scheduleSync: scheduleSync
            )
            return
        }
        let bp = interest.blueprint
        for (idx, doc) in documents(in: collectionID).enumerated() where doc.id != excludingDocID {
            let current = doc.values[barcodeFieldID]?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard current.isEmpty else { continue }
            let code = String(format: "%@%03d", bp.barcodePrefix, idx + 101)
            try? updateDocumentValue(
                docID: doc.id,
                fieldID: barcodeFieldID,
                value: .text(code),
                scheduleSync: scheduleSync
            )
        }
    }

    /// Cleanly deletes the onboarding demo collection and any demo linked Quick Notes when the user picks "Remove Demo Collection".
    func removeOnboardingDemoArtifacts(
        collectionID: UUID?,
        noteIDs: Set<UUID>,
        scheduleSync: Bool = true
    ) {
        let existingNoteIDs = noteIDs.filter { documentsByID[$0] != nil }
        if !existingNoteIDs.isEmpty {
            try? deleteDocuments(ids: Array(existingNoteIDs), scheduleSync: scheduleSync)
        }
        if let collectionID, collections.contains(where: { $0.id == collectionID }) {
            try? deleteCollection(collectionID, scheduleSync: scheduleSync)
        }
    }

    private func ingestOnboardingDemoPhoto(_ source: OnboardingDemoPhotoSource) -> MediaReference? {
        switch source {
        case .showcasePhoto(let filename):
            if let photo = ShowcasePhotoLibrary.loadRealPhoto(forFilename: filename) {
                return try? mediaVault.ingestImageData(
                    photo.data,
                    originalFilename: photo.resolvedFilename,
                    stripMetadata: false
                )
            }
            let slug = (filename as NSString).deletingPathExtension
            let directURL = Bundle.module.url(forResource: slug, withExtension: "jpg")
                ?? Bundle.module.url(forResource: slug, withExtension: "jpg", subdirectory: "ShowcasePhotos")
            guard let directURL, let data = try? Data(contentsOf: directURL), !data.isEmpty else {
                return nil
            }
            return try? mediaVault.ingestImageData(
                data,
                originalFilename: "\(slug).jpg",
                stripMetadata: false
            )
        case .sneakerIllustration(let colorway, let filename):
            guard let pngData = SneakerTutorialArtworkRenderer.renderPNGData(for: colorway) else {
                return nil
            }
            return try? mediaVault.ingestImageData(pngData, originalFilename: filename)
        }
    }
}
