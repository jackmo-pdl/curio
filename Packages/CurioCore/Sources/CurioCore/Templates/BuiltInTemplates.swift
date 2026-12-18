import Foundation

public struct CollectionTemplateBlueprint: Identifiable, Sendable {
    public var id: String
    public var name: String
    public var subtitle: String
    public var iconName: String
    public var accentHex: String
    public var defaultLayout: ViewLayoutMode
    public var catalogCategory: CatalogCategory
    public var autoFillEnabled: Bool
    public var makeSchema: @Sendable () -> (
        collection: CollectionSchema,
        fields: [FieldDefinition],
        sampleDocs: [DocumentRecord]
    )

    public init(
        id: String,
        name: String,
        subtitle: String,
        iconName: String,
        accentHex: String,
        defaultLayout: ViewLayoutMode = .table,
        catalogCategory: CatalogCategory = .generalWiki,
        autoFillEnabled: Bool = true,
        makeSchema: @escaping @Sendable () -> (
            collection: CollectionSchema,
            fields: [FieldDefinition],
            sampleDocs: [DocumentRecord]
        )
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.iconName = iconName
        self.accentHex = accentHex
        self.defaultLayout = defaultLayout
        self.catalogCategory = catalogCategory
        self.autoFillEnabled = autoFillEnabled
        self.makeSchema = makeSchema
    }
}

public enum BuiltInTemplates {
    public static let all: [CollectionTemplateBlueprint] = [
        placesTemplate,
        wishlistGiftsTemplate,
        recipesTemplate,
        subscriptionsTemplate,
        tastingLogTemplate,
        collectiblesTemplate,
        tripsTemplate,
        moviesTemplate,
        vinylTemplate,
        gamesTemplate,
        expensesTemplate,
        inventoryTemplate,
        credentialsVaultTemplate,
        hydrationHabitTemplate,
        smartHomeMatterTemplate,
        contactsTemplate,
        booksTemplate,
        notesTemplate
    ]

    public static let placesTemplate = CollectionTemplateBlueprint(
        id: "places",
        name: "Places & Restaurants",
        subtitle: "Restaurants, coffee bars & travel spots with live Apple Maps pins & go-to orders",
        iconName: "fork.knife",
        accentHex: "#FF3B30",
        defaultLayout: .table,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        let col = CollectionSchema(
            name: "Places & Restaurants",
            subtitle: "Saved spots, map pins & go-to orders",
            iconName: "fork.knife",
            accentHex: "#FF3B30",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            itemSingularName: "Place",
            itemPluralName: "Places"
        )
        let placeF = FieldDefinition(collectionID: col.id, name: "Place", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let photoF = FieldDefinition(
            collectionID: col.id,
            name: "Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let categoryF = FieldDefinition(
            collectionID: col.id,
            name: "Category",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Restaurant", colorHex: "#FF3B30", sortOrder: 0),
                    PicklistOption(name: "Coffee & Bakery", colorHex: "#FF9500", sortOrder: 1),
                    PicklistOption(name: "Cocktail Bar", colorHex: "#AF52DE", sortOrder: 2),
                    PicklistOption(name: "Weekend Spot", colorHex: "#007AFF", sortOrder: 3)
                ],
                showCaptionInList: false
            )
        )
        let statusF = FieldDefinition(
            collectionID: col.id,
            name: "Status",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Want to Try", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(name: "Booked", colorHex: "#FF9500", sortOrder: 1),
                    PicklistOption(name: "Favorite", colorHex: "#34C759", sortOrder: 2)
                ],
                showCaptionInList: false
            )
        )
        let neighborhoodF = FieldDefinition(
            collectionID: col.id,
            name: "Neighborhood",
            kind: .text,
            sortOrder: 4,
            showInTable: true,
            configuration: FieldConfiguration(showCaptionInList: false)
        )
        let locationF = FieldDefinition(
            collectionID: col.id,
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
        let tagsF = FieldDefinition(
            collectionID: col.id,
            name: "Vibe & Tags",
            kind: .multiSelect,
            sortOrder: 6,
            showInTable: false,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Date Night", colorHex: "#FF2D55", sortOrder: 0),
                PicklistOption(name: "Walk-In Friendly", colorHex: "#34C759", sortOrder: 1),
                PicklistOption(name: "Patio", colorHex: "#00C7BE", sortOrder: 2),
                PicklistOption(name: "Late Night", colorHex: "#5856D6", sortOrder: 3),
                PicklistOption(name: "Must Order", colorHex: "#FF9500", sortOrder: 4)
            ])
        )
        let priceF = FieldDefinition(
            collectionID: col.id,
            name: "Price Tier",
            kind: .select,
            sortOrder: 7,
            showInTable: false,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "$", colorHex: "#34C759", sortOrder: 0),
                PicklistOption(name: "$$", colorHex: "#007AFF", sortOrder: 1),
                PicklistOption(name: "$$$", colorHex: "#FF9500", sortOrder: 2),
                PicklistOption(name: "$$$$", colorHex: "#AF52DE", sortOrder: 3)
            ])
        )
        let ratingF = FieldDefinition(
            collectionID: col.id,
            name: "Rating",
            kind: .rating,
            sortOrder: 8,
            showInTable: false,
            footerSummary: .average,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let orderNotesF = FieldDefinition(collectionID: col.id, name: "Go-To Order & Notes", kind: .multilineText, sortOrder: 9, showInTable: false)
        let websiteF = FieldDefinition(collectionID: col.id, name: "Website / Menu", kind: .url, sortOrder: 10, showInTable: false)
        return (col, [placeF, photoF, categoryF, statusF, neighborhoodF, locationF, tagsF, priceF, ratingF, orderNotesF, websiteF], [])
    }

    public static let wishlistGiftsTemplate = CollectionTemplateBlueprint(
        id: "wishlist",
        name: "Wishlist & Gift Ideas",
        subtitle: "Grail pickups & gift ideas with photos, target prices, store links & budget totals",
        iconName: "gift",
        accentHex: "#FF2D55",
        defaultLayout: .grid,
        catalogCategory: .generalWiki,
        autoFillEnabled: true
    ) {
        var col = CollectionSchema(
            name: "Wishlist & Gift Ideas",
            subtitle: "Saved pickups, gift ideas & price targets",
            iconName: "gift",
            accentHex: "#FF2D55",
            defaultLayout: .grid,
            catalogCategory: .generalWiki,
            autoFillEnabled: true,
            showSummaryRibbon: true,
            itemSingularName: "Idea",
            itemPluralName: "Ideas",
            browsingMode: .gallery
        )
        let itemF = FieldDefinition(collectionID: col.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let photoF = FieldDefinition(
            collectionID: col.id,
            name: "Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let recipientF = FieldDefinition(collectionID: col.id, name: "For / Occasion", kind: .text, sortOrder: 2, isSubtitle: true, showInTable: true)
        let priorityF = FieldDefinition(
            collectionID: col.id,
            name: "Priority",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Grail", colorHex: "#AF52DE", sortOrder: 0),
                PicklistOption(name: "Must Get", colorHex: "#FF2D55", sortOrder: 1),
                PicklistOption(name: "Next Up", colorHex: "#007AFF", sortOrder: 2),
                PicklistOption(name: "Picked Up", colorHex: "#34C759", sortOrder: 3)
            ])
        )
        let priceF = FieldDefinition(
            collectionID: col.id,
            name: "Price",
            kind: .currency,
            sortOrder: 4,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let targetF = FieldDefinition(
            collectionID: col.id,
            name: "Target Price",
            kind: .currency,
            sortOrder: 5,
            showInTable: false,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let savingsF = FieldDefinition(
            collectionID: col.id,
            name: "Drop Alert Savings",
            kind: .formula,
            sortOrder: 6,
            showInTable: false,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "IF({Price} > {Target Price}, ROUND({Price} - {Target Price}, 2), 0)",
                addDividerAfter: true
            )
        )
        let purchasedF = FieldDefinition(collectionID: col.id, name: "Purchased", kind: .checkbox, sortOrder: 7, showInTable: false, footerSummary: .percentTrue)
        let storeURLF = FieldDefinition(collectionID: col.id, name: "Store Link", kind: .url, sortOrder: 8, showInTable: false)
        let notesF = FieldDefinition(collectionID: col.id, name: "Size & Notes", kind: .multilineText, sortOrder: 9, showInTable: false)
        col.summaryEntries = [
            CollectionSummaryEntry(title: "Total Planned", fieldID: priceF.id, function: .sum)
        ]
        return (col, [itemF, photoF, recipientF, priorityF, priceF, targetF, savingsF, purchasedF, storeURLF, notesF], [])
    }

    public static let recipesTemplate = CollectionTemplateBlueprint(
        id: "recipes",
        name: "Recipes & Kitchen",
        subtitle: "Go-to dishes & drinks with photos, prep timers, tags & repeating ingredient lists",
        iconName: "flame",
        accentHex: "#FF9500",
        defaultLayout: .grid,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        let col = CollectionSchema(
            name: "Recipes & Kitchen",
            subtitle: "Cooking box, prep timers & ingredients",
            iconName: "flame",
            accentHex: "#FF9500",
            defaultLayout: .grid,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            itemSingularName: "Recipe",
            itemPluralName: "Recipes",
            browsingMode: .gallery
        )
        let dishF = FieldDefinition(collectionID: col.id, name: "Dish", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let photoF = FieldDefinition(
            collectionID: col.id,
            name: "Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let courseF = FieldDefinition(
            collectionID: col.id,
            name: "Course",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Weeknight Dinner", colorHex: "#FF3B30", sortOrder: 0),
                    PicklistOption(name: "Weekend Project", colorHex: "#FF9500", sortOrder: 1),
                    PicklistOption(name: "Breakfast & Brunch", colorHex: "#007AFF", sortOrder: 2),
                    PicklistOption(name: "Coffee & Drinks", colorHex: "#34C759", sortOrder: 3),
                    PicklistOption(name: "Dessert", colorHex: "#AF52DE", sortOrder: 4)
                ],
                showCaptionInList: false
            )
        )
        let tagsF = FieldDefinition(
            collectionID: col.id,
            name: "Tags",
            kind: .multiSelect,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Under 30 Min", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(name: "High Protein", colorHex: "#FF9500", sortOrder: 1),
                    PicklistOption(name: "One-Pan", colorHex: "#00C7BE", sortOrder: 2),
                    PicklistOption(name: "Vegetarian", colorHex: "#34C759", sortOrder: 3),
                    PicklistOption(name: "Crowd Pleaser", colorHex: "#FF2D55", sortOrder: 4)
                ],
                showCaptionInList: false
            )
        )
        let prepTimeF = FieldDefinition(collectionID: col.id, name: "Prep & Cook Time", kind: .timeInterval, sortOrder: 4, showInTable: true, footerSummary: .average)
        let servingsF = FieldDefinition(collectionID: col.id, name: "Servings", kind: .integer, sortOrder: 5, showInTable: false)
        let ratingF = FieldDefinition(
            collectionID: col.id,
            name: "Rating",
            kind: .rating,
            sortOrder: 6,
            showInTable: false,
            footerSummary: .average,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let ingredientsF = FieldDefinition(
            collectionID: col.id,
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
        let methodF = FieldDefinition(collectionID: col.id, name: "Method & Tweaks", kind: .multilineText, sortOrder: 8, showInTable: false)
        let sourceF = FieldDefinition(collectionID: col.id, name: "Source Link", kind: .url, sortOrder: 9, showInTable: false)
        return (col, [dishF, photoF, courseF, tagsF, prepTimeF, servingsF, ratingF, ingredientsF, methodF, sourceF], [])
    }

    public static let tastingLogTemplate = CollectionTemplateBlueprint(
        id: "tasting",
        name: "Coffee, Wine & Tasting",
        subtitle: "Specialty beans, bottles, matcha & spirits with origin, flavor notes & ratings",
        iconName: "cup.and.saucer",
        accentHex: "#AF52DE",
        defaultLayout: .grid,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        let col = CollectionSchema(
            name: "Coffee, Wine & Tasting",
            subtitle: "Roasters, vintages, flavor profiles & ratings",
            iconName: "cup.and.saucer",
            accentHex: "#AF52DE",
            defaultLayout: .grid,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            itemSingularName: "Tasting",
            itemPluralName: "Tastings",
            browsingMode: .gallery
        )
        let titleF = FieldDefinition(collectionID: col.id, name: "Bottle / Roast", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let photoF = FieldDefinition(
            collectionID: col.id,
            name: "Label Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let producerF = FieldDefinition(collectionID: col.id, name: "Roaster / Producer", kind: .text, sortOrder: 2, isSubtitle: true, showInTable: true)
        let typeF = FieldDefinition(
            collectionID: col.id,
            name: "Category",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Coffee & Espresso", colorHex: "#FF9500", sortOrder: 0),
                PicklistOption(name: "Wine", colorHex: "#FF2D55", sortOrder: 1),
                PicklistOption(name: "Matcha & Tea", colorHex: "#34C759", sortOrder: 2),
                PicklistOption(name: "Spirits & Craft Beer", colorHex: "#5856D6", sortOrder: 3)
            ])
        )
        let originF = FieldDefinition(collectionID: col.id, name: "Origin / Region", kind: .text, sortOrder: 4, showInTable: false)
        let flavorF = FieldDefinition(
            collectionID: col.id,
            name: "Flavor Notes",
            kind: .multiSelect,
            sortOrder: 5,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Citrus & Bright", colorHex: "#FFCC00", sortOrder: 0),
                    PicklistOption(name: "Berry & Jammy", colorHex: "#FF2D55", sortOrder: 1),
                    PicklistOption(name: "Chocolate & Nutty", colorHex: "#FF9500", sortOrder: 2),
                    PicklistOption(name: "Floral", colorHex: "#AF52DE", sortOrder: 3),
                    PicklistOption(name: "Crisp & Mineral", colorHex: "#00C7BE", sortOrder: 4)
                ],
                showCaptionInList: false
            )
        )
        let priceF = FieldDefinition(
            collectionID: col.id,
            name: "Price",
            kind: .currency,
            sortOrder: 6,
            showInTable: false,
            footerSummary: .average,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let ratingF = FieldDefinition(
            collectionID: col.id,
            name: "Rating",
            kind: .rating,
            sortOrder: 7,
            showInTable: false,
            footerSummary: .average,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let rebuyF = FieldDefinition(collectionID: col.id, name: "Would Rebuy", kind: .checkbox, sortOrder: 8, showInTable: false, footerSummary: .percentTrue)
        let notesF = FieldDefinition(collectionID: col.id, name: "Brew / Pour Notes", kind: .multilineText, sortOrder: 9, showInTable: false)
        return (col, [titleF, photoF, producerF, typeF, originF, flavorF, priceF, ratingF, rebuyF, notesF], [])
    }

    public static let collectiblesTemplate = CollectionTemplateBlueprint(
        id: "collectibles",
        name: "Watches, Sneakers & Grails",
        subtitle: "Collector pieces with photos, reference numbers, condition & live market gain/loss",
        iconName: "sparkles",
        accentHex: "#00C7BE",
        defaultLayout: .grid,
        catalogCategory: .generalWiki,
        autoFillEnabled: true
    ) {
        var col = CollectionSchema(
            name: "Watches, Sneakers & Grails",
            subtitle: "Collector vault, provenance & market valuation",
            iconName: "sparkles",
            accentHex: "#00C7BE",
            defaultLayout: .grid,
            catalogCategory: .generalWiki,
            autoFillEnabled: true,
            showSummaryRibbon: true,
            itemSingularName: "Piece",
            itemPluralName: "Pieces",
            browsingMode: .gallery
        )
        let pieceF = FieldDefinition(collectionID: col.id, name: "Piece", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let photoF = FieldDefinition(
            collectionID: col.id,
            name: "Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let brandF = FieldDefinition(collectionID: col.id, name: "Brand / Maker", kind: .text, sortOrder: 2, isSubtitle: true, showInTable: true)
        let conditionF = FieldDefinition(
            collectionID: col.id,
            name: "Status / Condition",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Deadstock / Mint", colorHex: "#34C759", sortOrder: 0),
                PicklistOption(name: "Daily Rotation", colorHex: "#007AFF", sortOrder: 1),
                PicklistOption(name: "Vintage / Patina", colorHex: "#FF9500", sortOrder: 2),
                PicklistOption(name: "Grail Hunt", colorHex: "#AF52DE", sortOrder: 3)
            ])
        )
        let refF = FieldDefinition(collectionID: col.id, name: "Reference / SKU", kind: .text, sortOrder: 4, showInTable: false)
        let paidF = FieldDefinition(
            collectionID: col.id,
            name: "Paid Price",
            kind: .currency,
            sortOrder: 5,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let marketF = FieldDefinition(
            collectionID: col.id,
            name: "Market Value",
            kind: .currency,
            sortOrder: 6,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let gainLossF = FieldDefinition(
            collectionID: col.id,
            name: "Gain / Loss",
            kind: .formula,
            sortOrder: 7,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND({Market Value} - {Paid Price}, 2)",
                addDividerAfter: true
            )
        )
        let acquiredF = FieldDefinition(collectionID: col.id, name: "Acquired Date", kind: .date, sortOrder: 8, showInTable: false)
        let notesF = FieldDefinition(collectionID: col.id, name: "Box, Papers & Provenance", kind: .multilineText, sortOrder: 9, showInTable: false)
        col.summaryEntries = [
            CollectionSummaryEntry(title: "Market Value", fieldID: marketF.id, function: .sum),
            CollectionSummaryEntry(title: "Net Gain / Loss", fieldID: gainLossF.id, function: .sum)
        ]
        return (col, [pieceF, photoF, brandF, conditionF, refF, paidF, marketF, gainLossF, acquiredF, notesF], [])
    }

    public static let tripsTemplate = CollectionTemplateBlueprint(
        id: "trips",
        name: "Trips & Bucket List",
        subtitle: "Plan getaways with destination map pins, nights formulas, budgets & highlights",
        iconName: "airplane",
        accentHex: "#30B0C7",
        defaultLayout: .kanban,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        var col = CollectionSchema(
            name: "Trips & Bucket List",
            subtitle: "Getaways, itineraries & travel pins",
            iconName: "airplane",
            accentHex: "#30B0C7",
            defaultLayout: .kanban,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            itemSingularName: "Trip",
            itemPluralName: "Trips"
        )
        let destF = FieldDefinition(collectionID: col.id, name: "Destination", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let photoF = FieldDefinition(
            collectionID: col.id,
            name: "Cover Photo",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let regionF = FieldDefinition(collectionID: col.id, name: "Country / Region", kind: .text, sortOrder: 2, isSubtitle: true, showInTable: true)
        let stageF = FieldDefinition(
            collectionID: col.id,
            name: "Stage",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Dreaming", colorHex: "#AF52DE", sortOrder: 0),
                PicklistOption(name: "Planning", colorHex: "#FF9500", sortOrder: 1),
                PicklistOption(name: "Booked", colorHex: "#007AFF", sortOrder: 2),
                PicklistOption(name: "Traveled", colorHex: "#34C759", sortOrder: 3)
            ])
        )
        let mapPinF = FieldDefinition(
            collectionID: col.id,
            name: "Destination Pin",
            kind: .address,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(
                addDividerAfter: true,
                documentMapDisplay: .small,
                collectionMapDisplay: .small
            )
        )
        let startF = FieldDefinition(collectionID: col.id, name: "Start Date", kind: .date, sortOrder: 5, showInTable: true)
        let endF = FieldDefinition(collectionID: col.id, name: "End Date", kind: .date, sortOrder: 6, showInTable: false)
        let nightsF = FieldDefinition(
            collectionID: col.id,
            name: "Nights",
            kind: .formula,
            sortOrder: 7,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                formulaExpression: "IF(EMPTY({Start Date}), 0, IF(EMPTY({End Date}), 0, MAX(0, DATE_DIFF({Start Date}, {End Date}))))",
                formulaFormat: "integer"
            )
        )
        let budgetF = FieldDefinition(
            collectionID: col.id,
            name: "Est. Budget",
            kind: .currency,
            sortOrder: 8,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let highlightsF = FieldDefinition(
            collectionID: col.id,
            name: "Must-Do Highlights",
            kind: .group,
            sortOrder: 9,
            showInTable: false,
            configuration: FieldConfiguration(
                addDividerAfter: true,
                groupItemKind: .text,
                groupRepeatMode: .dynamic,
                groupItemLabel: "Highlight"
            )
        )
        let notesF = FieldDefinition(collectionID: col.id, name: "Bookings & Notes", kind: .multilineText, sortOrder: 10, showInTable: false)
        col.summaryEntries = [
            CollectionSummaryEntry(title: "Planned Travel Budget", fieldID: budgetF.id, function: .sum)
        ]
        return (col, [destF, photoF, regionF, stageF, mapPinF, startF, endF, nightsF, budgetF, highlightsF, notesF], [])
    }

    public static let subscriptionsTemplate = CollectionTemplateBlueprint(
        id: "subscriptions",
        name: "Subscriptions",
        subtitle: "Recurring services with live Weekly, Monthly & Yearly expense formulas",
        iconName: "clock.arrow.circlepath",
        accentHex: "#007AFF",
        defaultLayout: .table,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        var col = CollectionSchema(
            name: "Subscriptions",
            subtitle: "Recurring services & billing cycles",
            iconName: "clock.arrow.circlepath",
            accentHex: "#007AFF",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true
        )
        let serviceF = FieldDefinition(
            collectionID: col.id,
            name: "Service",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let iconF = FieldDefinition(
            collectionID: col.id,
            name: "Icon",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let amountF = FieldDefinition(
            collectionID: col.id,
            name: "Amount",
            kind: .currency,
            sortOrder: 2,
            showInTable: true,
            configuration: FieldConfiguration(currencyCode: "USD", showCaptionInList: true)
        )
        let durationF = FieldDefinition(
            collectionID: col.id,
            name: "Duration",
            kind: .select,
            sortOrder: 3,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Month", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(name: "Year", colorHex: "#34C759", sortOrder: 1),
                    PicklistOption(name: "Week", colorHex: "#FF9500", sortOrder: 2)
                ],
                addDividerAfter: true,
                showCaptionInList: true
            )
        )
        let weeklyF = FieldDefinition(
            collectionID: col.id,
            name: "Weekly expense",
            kind: .formula,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "IF({Duration} == \"Week\", {Amount}, IF({Duration} == \"Year\", ROUND({Amount} / 52, 2), ROUND({Amount} / 4, 2)))"
            )
        )
        let monthlyF = FieldDefinition(
            collectionID: col.id,
            name: "Monthly expense",
            kind: .formula,
            sortOrder: 5,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "IF({Duration} == \"Month\", {Amount}, IF({Duration} == \"Year\", ROUND({Amount} / 12, 2), ROUND({Amount} * 4, 2)))"
            )
        )
        let yearlyF = FieldDefinition(
            collectionID: col.id,
            name: "Yearly expense",
            kind: .formula,
            sortOrder: 6,
            showInTable: false,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "IF({Duration} == \"Year\", {Amount}, IF({Duration} == \"Month\", ROUND({Amount} * 12, 2), ROUND({Amount} * 52, 2)))"
            )
        )
        col.summaryEntries = [
            CollectionSummaryEntry(title: "Monthly expense", fieldID: monthlyF.id, function: .sum)
        ]
        return (col, [serviceF, iconF, amountF, durationF, weeklyF, monthlyF, yearlyF], [])
    }

    public static let booksTemplate = CollectionTemplateBlueprint(
        id: "books",
        name: "Books",
        subtitle: "Library catalog with OpenLibrary auto-fill, reading status & page totals",
        iconName: "book.closed",
        accentHex: "#FF9500",
        defaultLayout: .grid,
        catalogCategory: .books
    ) {
        let col = CollectionSchema(
            name: "Books",
            subtitle: "Personal reading library",
            iconName: "book.closed",
            accentHex: "#FF9500",
            defaultLayout: .grid,
            catalogCategory: .books,
            browsingMode: .gallery
        )
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let authorF = FieldDefinition(collectionID: col.id, name: "Author", kind: .text, sortOrder: 1, isSubtitle: true, showInTable: true)
        let coverF = FieldDefinition(
            collectionID: col.id,
            name: "Cover",
            kind: .image,
            sortOrder: 2,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let statusF = FieldDefinition(
            collectionID: col.id,
            name: "Status",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "To Read", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(name: "Reading", colorHex: "#FF9500", sortOrder: 1),
                    PicklistOption(name: "Finished", colorHex: "#34C759", sortOrder: 2)
                ]
            )
        )
        let ratingF = FieldDefinition(
            collectionID: col.id,
            name: "Rating",
            kind: .rating,
            sortOrder: 4,
            showInTable: false,
            footerSummary: .average,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let yearF = FieldDefinition(collectionID: col.id, name: "Year", kind: .integer, sortOrder: 5, showInTable: false)
        let pagesF = FieldDefinition(collectionID: col.id, name: "Pages", kind: .integer, sortOrder: 6, showInTable: false, footerSummary: .sum)
        let isbnF = FieldDefinition(
            collectionID: col.id,
            name: "ISBN",
            kind: .text,
            sortOrder: 7,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let notesF = FieldDefinition(collectionID: col.id, name: "Notes", kind: .multilineText, sortOrder: 8, showInTable: false, showInCard: false)
        return (col, [titleF, authorF, coverF, statusF, ratingF, yearF, pagesF, isbnF, notesF], [])
    }

    public static let contactsTemplate = CollectionTemplateBlueprint(
        id: "contacts",
        name: "Contacts",
        subtitle: "Directory of people, companies, emails, phone numbers & notes",
        iconName: "person.crop.circle",
        accentHex: "#5856D6",
        defaultLayout: .table,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        let col = CollectionSchema(
            name: "Contacts",
            subtitle: "People & organizations",
            iconName: "person.crop.circle",
            accentHex: "#5856D6",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false
        )
        let nameF = FieldDefinition(collectionID: col.id, name: "Name", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let companyF = FieldDefinition(collectionID: col.id, name: "Company", kind: .text, sortOrder: 1, isSubtitle: true, showInTable: true)
        let avatarF = FieldDefinition(
            collectionID: col.id,
            name: "Photo",
            kind: .image,
            sortOrder: 2,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let emailF = FieldDefinition(collectionID: col.id, name: "Email", kind: .email, sortOrder: 3, showInTable: true)
        let phoneF = FieldDefinition(
            collectionID: col.id,
            name: "Phone",
            kind: .phone,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let notesF = FieldDefinition(collectionID: col.id, name: "Notes", kind: .multilineText, sortOrder: 5, showInTable: false)
        return (col, [nameF, companyF, avatarF, emailF, phoneF, notesF], [])
    }

    public static let expensesTemplate = CollectionTemplateBlueprint(
        id: "expenses",
        name: "Expenses",
        subtitle: "Track purchases, categories, receipts, dates & running totals",
        iconName: "creditcard",
        accentHex: "#34C759",
        defaultLayout: .table,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        var col = CollectionSchema(
            name: "Expenses",
            subtitle: "Receipts & spending log",
            iconName: "creditcard",
            accentHex: "#34C759",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true
        )
        let descF = FieldDefinition(collectionID: col.id, name: "Description", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let amountF = FieldDefinition(
            collectionID: col.id,
            name: "Amount",
            kind: .currency,
            sortOrder: 1,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let categoryF = FieldDefinition(
            collectionID: col.id,
            name: "Category",
            kind: .select,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Software", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Hardware", colorHex: "#5856D6", sortOrder: 1),
                PicklistOption(name: "Travel", colorHex: "#FF9500", sortOrder: 2),
                PicklistOption(name: "Dining", colorHex: "#FF2D55", sortOrder: 3)
            ])
        )
        let dateF = FieldDefinition(
            collectionID: col.id,
            name: "Date",
            kind: .date,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let receiptF = FieldDefinition(collectionID: col.id, name: "Receipt", kind: .image, sortOrder: 4, showInTable: false)
        col.summaryEntries = [
            CollectionSummaryEntry(title: "Total spent", fieldID: amountF.id, function: .sum)
        ]
        return (col, [descF, amountF, categoryF, dateF, receiptF], [])
    }

    public static let vinylTemplate = CollectionTemplateBlueprint(
        id: "vinyl",
        name: "Music & Vinyl",
        subtitle: "Track pressings, artists, release years, sleeve condition & value",
        iconName: "opticaldisc",
        accentHex: "#AF52DE",
        defaultLayout: .grid,
        catalogCategory: .musicAndVinyl
    ) {
        let col = CollectionSchema(
            name: "Music & Vinyl",
            subtitle: "Record crate & pressings",
            iconName: "opticaldisc",
            accentHex: "#AF52DE",
            defaultLayout: .grid,
            catalogCategory: .musicAndVinyl,
            browsingMode: .gallery
        )
        let albumF = FieldDefinition(collectionID: col.id, name: "Album", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let artistF = FieldDefinition(collectionID: col.id, name: "Artist", kind: .text, sortOrder: 1, isSubtitle: true, showInTable: true)
        let coverF = FieldDefinition(
            collectionID: col.id,
            name: "Sleeve Art",
            kind: .image,
            sortOrder: 2,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let formatF = FieldDefinition(
            collectionID: col.id,
            name: "Condition",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Mint (M)", colorHex: "#34C759", sortOrder: 0),
                PicklistOption(name: "Near Mint (NM)", colorHex: "#00C7BE", sortOrder: 1),
                PicklistOption(name: "Very Good+ (VG+)", colorHex: "#007AFF", sortOrder: 2),
                PicklistOption(name: "Wishlist", colorHex: "#FF9500", sortOrder: 3)
            ])
        )
        let yearF = FieldDefinition(collectionID: col.id, name: "Year", kind: .integer, sortOrder: 4, showInTable: false)
        let ratingF = FieldDefinition(collectionID: col.id, name: "Rating", kind: .rating, sortOrder: 5, showInTable: false, footerSummary: .average)
        let valueF = FieldDefinition(
            collectionID: col.id,
            name: "Est. Value",
            kind: .currency,
            sortOrder: 6,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        return (col, [albumF, artistF, coverF, formatF, yearF, ratingF, valueF], [])
    }

    public static let moviesTemplate = CollectionTemplateBlueprint(
        id: "movies",
        name: "Movies & TV",
        subtitle: "Cinema log with IMDb/TMDB posters, cast, watch status & ratings",
        iconName: "film",
        accentHex: "#FF2D55",
        defaultLayout: .grid,
        catalogCategory: .moviesAndTV
    ) {
        let col = CollectionSchema(
            name: "Movies & TV",
            subtitle: "Cinema diary & watchlist",
            iconName: "film",
            accentHex: "#FF2D55",
            defaultLayout: .grid,
            catalogCategory: .moviesAndTV,
            browsingMode: .gallery
        )
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let dirF = FieldDefinition(collectionID: col.id, name: "Director", kind: .text, sortOrder: 1, isSubtitle: true, showInTable: true)
        let posterF = FieldDefinition(
            collectionID: col.id,
            name: "Poster",
            kind: .image,
            sortOrder: 2,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let statusF = FieldDefinition(
            collectionID: col.id,
            name: "Watch Status",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Watchlist", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Watched", colorHex: "#34C759", sortOrder: 1),
                PicklistOption(name: "Rewatching", colorHex: "#FF9500", sortOrder: 2)
            ])
        )
        let ratingF = FieldDefinition(collectionID: col.id, name: "Rating", kind: .rating, sortOrder: 4, showInTable: false, footerSummary: .average)
        let yearF = FieldDefinition(collectionID: col.id, name: "Year", kind: .integer, sortOrder: 5, showInTable: false)
        let genreF = FieldDefinition(collectionID: col.id, name: "Genre", kind: .text, sortOrder: 6, showInTable: false)
        return (col, [titleF, dirF, posterF, statusF, ratingF, yearF, genreF], [])
    }

    public static let gamesTemplate = CollectionTemplateBlueprint(
        id: "games",
        name: "Video Games",
        subtitle: "Organize platforms, backlog status, hours played & ratings",
        iconName: "gamecontroller",
        accentHex: "#007AFF",
        defaultLayout: .kanban,
        catalogCategory: .videoGames
    ) {
        let col = CollectionSchema(
            name: "Video Games",
            subtitle: "Backlog & completed titles",
            iconName: "gamecontroller",
            accentHex: "#007AFF",
            defaultLayout: .kanban,
            catalogCategory: .videoGames
        )
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let platF = FieldDefinition(collectionID: col.id, name: "Platform", kind: .text, sortOrder: 1, isSubtitle: true, showInTable: true)
        let coverF = FieldDefinition(
            collectionID: col.id,
            name: "Box Art",
            kind: .image,
            sortOrder: 2,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let stageF = FieldDefinition(
            collectionID: col.id,
            name: "Progress",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Backlog", colorHex: "#8E8E93", sortOrder: 0),
                PicklistOption(name: "Playing", colorHex: "#007AFF", sortOrder: 1),
                PicklistOption(name: "Completed", colorHex: "#34C759", sortOrder: 2),
                PicklistOption(name: "100% Mastered", colorHex: "#FF9500", sortOrder: 3)
            ])
        )
        let hoursF = FieldDefinition(collectionID: col.id, name: "Hours Played", kind: .decimal, sortOrder: 4, showInTable: false, footerSummary: .sum)
        let ratingF = FieldDefinition(collectionID: col.id, name: "Rating", kind: .rating, sortOrder: 5, showInTable: false, footerSummary: .average)
        return (col, [titleF, platF, coverF, stageF, hoursF, ratingF], [])
    }

    public static let inventoryTemplate = CollectionTemplateBlueprint(
        id: "inventory",
        name: "Inventory",
        subtitle: "Studio gear & home inventory with live Quantity × Unit Price formulas",
        iconName: "shippingbox",
        accentHex: "#00C7BE",
        defaultLayout: .table,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        let col = CollectionSchema(
            name: "Inventory",
            subtitle: "Hardware, serials & computed valuation",
            iconName: "shippingbox",
            accentHex: "#00C7BE",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false
        )
        let itemF = FieldDefinition(collectionID: col.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let brandF = FieldDefinition(collectionID: col.id, name: "Brand", kind: .text, sortOrder: 1, isSubtitle: true, showInTable: true)
        let photoF = FieldDefinition(
            collectionID: col.id,
            name: "Photo",
            kind: .image,
            sortOrder: 2,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let qtyF = FieldDefinition(collectionID: col.id, name: "Quantity", kind: .integer, sortOrder: 3, showInTable: true, footerSummary: .sum)
        let unitF = FieldDefinition(
            collectionID: col.id,
            name: "Unit Price",
            kind: .currency,
            sortOrder: 4,
            showInTable: true,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let totalF = FieldDefinition(
            collectionID: col.id,
            name: "Total Value",
            kind: .formula,
            sortOrder: 5,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND({Quantity} * {Unit Price}, 2)",
                addDividerAfter: true
            )
        )
        let serialF = FieldDefinition(collectionID: col.id, name: "Serial Number", kind: .text, sortOrder: 6, showInTable: false, showInCard: false)
        let insuredF = FieldDefinition(collectionID: col.id, name: "Insured", kind: .checkbox, sortOrder: 7, showInTable: false, footerSummary: .percentTrue)
        return (col, [itemF, brandF, photoF, qtyF, unitF, totalF, serialF, insuredF], [])
    }

    public static let smartHomeMatterTemplate = CollectionTemplateBlueprint(
        id: "smarthome",
        name: "Smart Home & Matter",
        subtitle: "Matter & HomeKit devices, QR sticker photos, encrypted pairing codes & battery health formulas",
        iconName: "house.badge.wifi",
        accentHex: "#00C7BE",
        defaultLayout: .table,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        var col = CollectionSchema(
            name: "Smart Home & Matter",
            subtitle: "Matter & HomeKit setup codes, rooms & battery maintenance",
            iconName: "house.badge.wifi",
            accentHex: "#00C7BE",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            itemSingularName: "Device",
            itemPluralName: "Devices"
        )
        let deviceF = FieldDefinition(
            collectionID: col.id,
            name: "Device",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let roomF = FieldDefinition(
            collectionID: col.id,
            name: "Room",
            kind: .select,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Living Room", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Bedroom", colorHex: "#5856D6", sortOrder: 1),
                PicklistOption(name: "Kitchen", colorHex: "#FF9500", sortOrder: 2),
                PicklistOption(name: "Office", colorHex: "#00C7BE", sortOrder: 3),
                PicklistOption(name: "Entryway", colorHex: "#34C759", sortOrder: 4),
                PicklistOption(name: "Outdoor", colorHex: "#30B0C7", sortOrder: 5)
            ])
        )
        let stickerPhotoF = FieldDefinition(
            collectionID: col.id,
            name: "Setup Sticker / QR Photo",
            kind: .image,
            sortOrder: 2,
            isCoverImage: true,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let protocolF = FieldDefinition(
            collectionID: col.id,
            name: "Protocol",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Matter over Thread", colorHex: "#00C7BE", sortOrder: 0),
                PicklistOption(name: "Matter over Wi-Fi", colorHex: "#007AFF", sortOrder: 1),
                PicklistOption(name: "Apple HomeKit", colorHex: "#FF9500", sortOrder: 2),
                PicklistOption(name: "Zigbee / Bridge", colorHex: "#AF52DE", sortOrder: 3),
                PicklistOption(name: "Wi-Fi / LAN", colorHex: "#34C759", sortOrder: 4)
            ])
        )
        let hubF = FieldDefinition(
            collectionID: col.id,
            name: "Hub / Ecosystem",
            kind: .select,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Apple Home / Thread Border Router", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Home Assistant", colorHex: "#32ADE6", sortOrder: 1),
                PicklistOption(name: "Hue Bridge", colorHex: "#FF9500", sortOrder: 2),
                PicklistOption(name: "Aqara Hub", colorHex: "#5856D6", sortOrder: 3),
                PicklistOption(name: "Direct Wi-Fi", colorHex: "#34C759", sortOrder: 4)
            ])
        )
        let pairingCodeF = FieldDefinition(
            collectionID: col.id,
            name: "Matter / Pairing Code",
            kind: .secret,
            sortOrder: 5,
            showInTable: false
        )
        let localURLF = FieldDefinition(
            collectionID: col.id,
            name: "Local Hub / Manual URL",
            kind: .url,
            sortOrder: 6,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let brandModelF = FieldDefinition(
            collectionID: col.id,
            name: "Brand & Model",
            kind: .text,
            sortOrder: 7,
            showInTable: false
        )
        let serialF = FieldDefinition(
            collectionID: col.id,
            name: "Serial / MAC",
            kind: .text,
            sortOrder: 8,
            showInTable: false,
            showInCard: false
        )
        let batteryTypeF = FieldDefinition(
            collectionID: col.id,
            name: "Power / Battery",
            kind: .select,
            sortOrder: 9,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Mains / Wired", colorHex: "#34C759", sortOrder: 0),
                PicklistOption(name: "CR2032", colorHex: "#007AFF", sortOrder: 1),
                PicklistOption(name: "CR2450", colorHex: "#5856D6", sortOrder: 2),
                PicklistOption(name: "CR123A", colorHex: "#FF9500", sortOrder: 3),
                PicklistOption(name: "AA / AAA", colorHex: "#00C7BE", sortOrder: 4),
                PicklistOption(name: "USB-C Rechargeable", colorHex: "#AF52DE", sortOrder: 5)
            ])
        )
        let lastBatterySwapF = FieldDefinition(
            collectionID: col.id,
            name: "Last Battery Swap",
            kind: .date,
            sortOrder: 10,
            showInTable: false
        )
        let daysSinceSwapF = FieldDefinition(
            collectionID: col.id,
            name: "Days Since Battery Swap",
            kind: .formula,
            sortOrder: 11,
            showInTable: true,
            configuration: FieldConfiguration(
                formulaExpression: "IF(EMPTY({Last Battery Swap}), 0, DAYS_SINCE({Last Battery Swap}))"
            )
        )
        let batteryHealthF = FieldDefinition(
            collectionID: col.id,
            name: "Battery Health",
            kind: .formula,
            sortOrder: 12,
            showInTable: true,
            configuration: FieldConfiguration(
                formulaExpression: "IF({Power / Battery} == \"Mains / Wired\", \"Wired\", IF(EMPTY({Last Battery Swap}), \"Set Swap Date\", IF(DAYS_SINCE({Last Battery Swap}) >= 300, \"Replace Soon\", \"Good\")))"
            )
        )
        let priceF = FieldDefinition(
            collectionID: col.id,
            name: "Purchase Price",
            kind: .currency,
            sortOrder: 13,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let resetNotesF = FieldDefinition(
            collectionID: col.id,
            name: "Reset & Re-Pairing Steps",
            kind: .multilineText,
            sortOrder: 14,
            showInTable: false,
            showInCard: false
        )
        col.summaryEntries = [
            CollectionSummaryEntry(title: "Total Hardware Value", fieldID: priceF.id, function: .sum)
        ]
        return (
            col,
            [
                deviceF,
                roomF,
                stickerPhotoF,
                protocolF,
                hubF,
                pairingCodeF,
                localURLF,
                brandModelF,
                serialF,
                batteryTypeF,
                lastBatterySwapF,
                daysSinceSwapF,
                batteryHealthF,
                priceF,
                resetNotesF
            ],
            []
        )
    }

    public static let hydrationHabitTemplate = CollectionTemplateBlueprint(
        id: "hydration",
        name: "Water & Habit Log",
        subtitle: "Daily hydration & habit tracker with live mL conversion, 64 oz goal % & Shortcuts rollups",
        iconName: "drop.fill",
        accentHex: "#0A84FF",
        defaultLayout: .table,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        var col = CollectionSchema(
            name: "Water & Habit Log",
            subtitle: "Hydration & daily habit tracking",
            iconName: "drop.fill",
            accentHex: "#0A84FF",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: true,
            itemSingularName: "Drink",
            itemPluralName: "Drinks"
        )
        let entryF = FieldDefinition(
            collectionID: col.id,
            name: "Entry",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let beverageF = FieldDefinition(
            collectionID: col.id,
            name: "Beverage",
            kind: .select,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Water", colorHex: "#0A84FF", sortOrder: 0),
                PicklistOption(name: "Sparkling Water", colorHex: "#32ADE6", sortOrder: 1),
                PicklistOption(name: "Electrolytes", colorHex: "#34C759", sortOrder: 2),
                PicklistOption(name: "Tea", colorHex: "#FF9500", sortOrder: 3),
                PicklistOption(name: "Coffee", colorHex: "#AF52DE", sortOrder: 4)
            ])
        )
        let amountOzF = FieldDefinition(
            collectionID: col.id,
            name: "Amount (oz)",
            kind: .decimal,
            sortOrder: 2,
            showInTable: true,
            footerSummary: .sum
        )
        let amountMlF = FieldDefinition(
            collectionID: col.id,
            name: "Amount (mL)",
            kind: .formula,
            sortOrder: 3,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                formulaExpression: "ROUND({Amount (oz)} * 29.5735, 0)"
            )
        )
        let goalShareF = FieldDefinition(
            collectionID: col.id,
            name: "Share of 64 oz Goal",
            kind: .formula,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(
                formulaExpression: "PERCENT({Amount (oz)} / 64, 0)",
                addDividerAfter: true
            )
        )
        let loggedAtF = FieldDefinition(
            collectionID: col.id,
            name: "Logged At",
            kind: .date,
            sortOrder: 5,
            showInTable: true
        )
        let timeOfDayF = FieldDefinition(
            collectionID: col.id,
            name: "Time of Day",
            kind: .select,
            sortOrder: 6,
            showInTable: false,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Morning", colorHex: "#FF9500", sortOrder: 0),
                PicklistOption(name: "Midday", colorHex: "#0A84FF", sortOrder: 1),
                PicklistOption(name: "Afternoon", colorHex: "#32ADE6", sortOrder: 2),
                PicklistOption(name: "Evening", colorHex: "#5856D6", sortOrder: 3),
                PicklistOption(name: "Post-Workout", colorHex: "#34C759", sortOrder: 4)
            ])
        )
        let sourceF = FieldDefinition(
            collectionID: col.id,
            name: "Source",
            kind: .text,
            sortOrder: 7,
            showInTable: false
        )
        let goalHitF = FieldDefinition(
            collectionID: col.id,
            name: "Goal Hit",
            kind: .checkbox,
            sortOrder: 8,
            showInTable: false,
            footerSummary: .percentTrue
        )
        col.summaryEntries = [
            CollectionSummaryEntry(title: "Total Intake (oz)", fieldID: amountOzF.id, function: .sum),
            CollectionSummaryEntry(title: "Total Intake (mL)", fieldID: amountMlF.id, function: .sum)
        ]
        return (
            col,
            [entryF, beverageF, amountOzF, amountMlF, goalShareF, loggedAtF, timeOfDayF, sourceF, goalHitF],
            []
        )
    }

    public static let credentialsVaultTemplate = CollectionTemplateBlueprint(
        id: "vault",
        name: "Credentials",
        subtitle: "Touch ID lockable accounts, logins & AES-256-GCM encrypted passwords",
        iconName: "key",
        accentHex: "#FF9500",
        defaultLayout: .table,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        let col = CollectionSchema(
            name: "Credentials",
            subtitle: "AES-256-GCM encrypted accounts & keys",
            iconName: "key",
            accentHex: "#FF9500",
            isLocked: false,
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false
        )
        let appF = FieldDefinition(collectionID: col.id, name: "Service", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let userF = FieldDefinition(
            collectionID: col.id,
            name: "Username",
            kind: .text,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let secretF = FieldDefinition(
            collectionID: col.id,
            name: "Password",
            kind: .secret,
            sortOrder: 2,
            showInTable: false,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let urlF = FieldDefinition(collectionID: col.id, name: "Website", kind: .url, sortOrder: 3, showInTable: false)
        let notesF = FieldDefinition(collectionID: col.id, name: "Notes", kind: .multilineText, sortOrder: 4, showInTable: false)
        return (col, [appF, userF, secretF, urlF, notesF], [])
    }

    public static let notesTemplate = CollectionTemplateBlueprint(
        id: "notes",
        name: "Notes",
        subtitle: "Clean structured notes with tags, dates & attachments",
        iconName: "note.text",
        accentHex: "#FFCC00",
        defaultLayout: .table,
        catalogCategory: .generalWiki,
        autoFillEnabled: false
    ) {
        let col = CollectionSchema(
            name: "Notes",
            subtitle: "Structured notes & clippings",
            iconName: "note.text",
            accentHex: "#FFCC00",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false
        )
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let dateF = FieldDefinition(
            collectionID: col.id,
            name: "Date",
            kind: .date,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(addDividerAfter: true, showCaptionInList: false)
        )
        let bodyF = FieldDefinition(collectionID: col.id, name: "Body", kind: .multilineText, sortOrder: 2, showInTable: true, configuration: FieldConfiguration(showCaptionInList: false))
        return (col, [titleF, dateF, bodyF], [])
    }

    // MARK: - First-Launch Linked Showcase Workspace

    /// Builds Curio's engaging first-launch starter workspace (`Places to Try`, `Wishlist & Gift Ideas` + `People & Occasions`,
    /// `Recipes & Drinks`, and `Subscriptions & Trials`) with live Apple Maps pins, Gallery artwork, cross-collection links,
    /// rollup summaries, and formulas immediately on first launch.
    public static func makeStarterShowcaseWorkspace(mediaVault: MediaVault? = nil) -> CurioWorkspaceArchive {
        StarterWorkspaceShowcase.buildArchive(mediaVault: mediaVault)
    }
}
