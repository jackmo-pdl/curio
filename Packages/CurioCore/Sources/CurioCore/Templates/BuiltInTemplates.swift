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
        subscriptionsTemplate,
        booksTemplate,
        contactsTemplate,
        expensesTemplate,
        inventoryTemplate,
        credentialsVaultTemplate,
        vinylTemplate,
        moviesTemplate,
        gamesTemplate,
        notesTemplate
    ]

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
            catalogCategory: .books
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
            catalogCategory: .musicAndVinyl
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
        subtitle: "Cinema log with iTunes/TMDB posters, directors, watch status & ratings",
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
            catalogCategory: .moviesAndTV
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

    /// Builds a clean, pre-linked initial workspace demonstrating Sub-collections, Cross-Document References,
    /// Inverse Backlinks, Rollup Summaries, and Live Formulas immediately on first launch.
    public static func makeStarterShowcaseWorkspace() -> CurioWorkspaceArchive {
        // 1. Parent Collection: Personal Library
        let booksCol = CollectionSchema(
            name: "Personal Library",
            subtitle: "Books linked to Authors with live cross-collection references & rollups",
            iconName: "book.closed",
            accentHex: "#007AFF",
            defaultLayout: .table,
            catalogCategory: .books,
            showSummaryRibbon: false,
            sortOrder: 0
        )

        // 2. Sub-collection under Personal Library: Authors
        let authorsCol = CollectionSchema(
            parentID: booksCol.id,
            name: "Authors",
            subtitle: "Sub-collection with automatic backlinks & average rating rollup",
            iconName: "person.2",
            accentHex: "#5856D6",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            sortOrder: 1
        )

        // 3. Studio & Gear Inventory (Formula showcase)
        let gearCol = CollectionSchema(
            name: "Studio & Gear",
            subtitle: "Hardware inventory with live Quantity × Unit Price formulas",
            iconName: "shippingbox",
            accentHex: "#00C7BE",
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            sortOrder: 2
        )

        // Books fields (grouped cleanly with dividers)
        let bTitle = FieldDefinition(collectionID: booksCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let bCover = FieldDefinition(
            collectionID: booksCol.id,
            name: "Cover",
            kind: .image,
            sortOrder: 1,
            isCoverImage: true,
            showInTable: false
        )
        let bAuthorRef = FieldDefinition(
            collectionID: booksCol.id,
            name: "Author",
            kind: .documentReference,
            sortOrder: 2,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(targetCollectionID: authorsCol.id, addDividerAfter: true)
        )
        let bStatus = FieldDefinition(
            collectionID: booksCol.id,
            name: "Reading Status",
            kind: .select,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "To Read", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Reading", colorHex: "#FF9500", sortOrder: 1),
                PicklistOption(name: "Finished", colorHex: "#34C759", sortOrder: 2)
            ])
        )
        let bRating = FieldDefinition(collectionID: booksCol.id, name: "Rating", kind: .rating, sortOrder: 4, showInTable: false, footerSummary: .average)
        let bYear = FieldDefinition(collectionID: booksCol.id, name: "Year", kind: .integer, sortOrder: 5, showInTable: false)
        let bPages = FieldDefinition(
            collectionID: booksCol.id,
            name: "Pages",
            kind: .integer,
            sortOrder: 6,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let bOriginFormula = FieldDefinition(
            collectionID: booksCol.id,
            name: "Author Country",
            kind: .formula,
            sortOrder: 7,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(formulaExpression: "REF({Author}, \"Country\")")
        )
        let bReadingTier = FieldDefinition(
            collectionID: booksCol.id,
            name: "Length Tier",
            kind: .formula,
            sortOrder: 8,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(formulaExpression: "IF({Pages} >= 450, \"Epic\", \"Standard\")")
        )

        // Authors fields
        let aName = FieldDefinition(collectionID: authorsCol.id, name: "Name", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let aCountry = FieldDefinition(
            collectionID: authorsCol.id,
            name: "Country",
            kind: .text,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(addDividerAfter: true)
        )
        let aBooksBacklink = FieldDefinition(
            collectionID: authorsCol.id,
            name: "Books in Library",
            kind: .inverseRelationship,
            sortOrder: 2,
            showInTable: false,
            configuration: FieldConfiguration(
                inverseSourceCollectionID: booksCol.id,
                inverseSourceFieldID: bAuthorRef.id,
                addDividerAfter: true
            )
        )
        let aTotalPagesRollup = FieldDefinition(
            collectionID: authorsCol.id,
            name: "Total Pages Owned",
            kind: .summary,
            sortOrder: 3,
            showInTable: true,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                rollupLinkFieldID: aBooksBacklink.id,
                rollupTargetFieldName: "Pages",
                rollupFunction: .sum
            )
        )
        let aAvgRatingRollup = FieldDefinition(
            collectionID: authorsCol.id,
            name: "Avg Book Rating",
            kind: .summary,
            sortOrder: 4,
            showInTable: false,
            configuration: FieldConfiguration(
                rollupLinkFieldID: aBooksBacklink.id,
                rollupTargetFieldName: "Rating",
                rollupFunction: .average
            )
        )

        // Gear fields
        let gItem = FieldDefinition(collectionID: gearCol.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let gCategory = FieldDefinition(
            collectionID: gearCol.id,
            name: "Category",
            kind: .select,
            sortOrder: 1,
            isSubtitle: true,
            showInTable: true,
            configuration: FieldConfiguration(
                inlineOptions: [
                    PicklistOption(name: "Compute", colorHex: "#007AFF", sortOrder: 0),
                    PicklistOption(name: "Audio", colorHex: "#AF52DE", sortOrder: 1),
                    PicklistOption(name: "Optics", colorHex: "#FF9500", sortOrder: 2)
                ],
                addDividerAfter: true
            )
        )
        let gQty = FieldDefinition(collectionID: gearCol.id, name: "Quantity", kind: .integer, sortOrder: 2, showInTable: true, footerSummary: .sum)
        let gPrice = FieldDefinition(
            collectionID: gearCol.id,
            name: "Unit Price",
            kind: .currency,
            sortOrder: 3,
            showInTable: true,
            configuration: FieldConfiguration(currencyCode: "USD", addDividerAfter: true)
        )
        let gSubtotal = FieldDefinition(
            collectionID: gearCol.id,
            name: "Line Total",
            kind: .formula,
            sortOrder: 4,
            showInTable: false,
            footerSummary: .sum,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND({Quantity} * {Unit Price}, 2)",
                addDividerAfter: true
            )
        )
        let gInsured = FieldDefinition(collectionID: gearCol.id, name: "Insured", kind: .checkbox, sortOrder: 5, showInTable: false, footerSummary: .percentTrue)

        // Sample Authors
        let leGuin = DocumentRecord(
            collectionID: authorsCol.id,
            isFavorite: true,
            values: [aName.id: .text("Ursula K. Le Guin"), aCountry.id: .text("United States")]
        )
        let herbert = DocumentRecord(
            collectionID: authorsCol.id,
            values: [aName.id: .text("Frank Herbert"), aCountry.id: .text("United States")]
        )
        let calvino = DocumentRecord(
            collectionID: authorsCol.id,
            values: [aName.id: .text("Italo Calvino"), aCountry.id: .text("Italy")]
        )

        // Sample Linked Books
        let leftHand = DocumentRecord(
            collectionID: booksCol.id,
            isFavorite: true,
            values: [
                bTitle.id: .text("The Left Hand of Darkness"),
                bAuthorRef.id: .documentRef(leGuin.id),
                bStatus.id: .select("Finished"),
                bRating.id: .integer(5),
                bYear.id: .integer(1969),
                bPages.id: .integer(304)
            ]
        )
        let dispossessed = DocumentRecord(
            collectionID: booksCol.id,
            values: [
                bTitle.id: .text("The Dispossessed"),
                bAuthorRef.id: .documentRef(leGuin.id),
                bStatus.id: .select("Reading"),
                bRating.id: .integer(5),
                bYear.id: .integer(1974),
                bPages.id: .integer(387)
            ]
        )
        let dune = DocumentRecord(
            collectionID: booksCol.id,
            isFavorite: true,
            values: [
                bTitle.id: .text("Dune"),
                bAuthorRef.id: .documentRef(herbert.id),
                bStatus.id: .select("Finished"),
                bRating.id: .integer(5),
                bYear.id: .integer(1965),
                bPages.id: .integer(658)
            ]
        )
        let invisibleCities = DocumentRecord(
            collectionID: booksCol.id,
            values: [
                bTitle.id: .text("Invisible Cities"),
                bAuthorRef.id: .documentRef(calvino.id),
                bStatus.id: .select("To Read"),
                bRating.id: .integer(4),
                bYear.id: .integer(1972),
                bPages.id: .integer(165)
            ]
        )

        // Sample Gear
        let macStudio = DocumentRecord(
            collectionID: gearCol.id,
            isFavorite: true,
            values: [
                gItem.id: .text("MacBook Pro 16-inch M4 Max"),
                gCategory.id: .select("Compute"),
                gQty.id: .integer(1),
                gPrice.id: .decimal(3499.00),
                gInsured.id: .boolean(true)
            ]
        )
        let monitors = DocumentRecord(
            collectionID: gearCol.id,
            values: [
                gItem.id: .text("Neumann KH 120 II Studio Monitor"),
                gCategory.id: .select("Audio"),
                gQty.id: .integer(2),
                gPrice.id: .decimal(999.00),
                gInsured.id: .boolean(true)
            ]
        )
        let camera = DocumentRecord(
            collectionID: gearCol.id,
            values: [
                gItem.id: .text("Fujifilm X100VI"),
                gCategory.id: .select("Optics"),
                gQty.id: .integer(1),
                gPrice.id: .decimal(1599.00),
                gInsured.id: .boolean(false)
            ]
        )

        let fiveStarView = SavedViewDefinition(
            collectionID: booksCol.id,
            name: "5-Star Picks",
            layout: .table,
            sortFieldID: bYear.id,
            sortAscending: true,
            filters: [FilterRule(fieldID: bRating.id, op: .equals, operand: "5")]
        )

        let readingBoardView = SavedViewDefinition(
            collectionID: booksCol.id,
            name: "Reading Board",
            layout: .kanban,
            kanbanFieldID: bStatus.id
        )

        return CurioWorkspaceArchive(
            collections: [booksCol, authorsCol, gearCol],
            picklists: [],
            fields: [
                bTitle, bCover, bAuthorRef, bStatus, bRating, bYear, bPages, bOriginFormula, bReadingTier,
                aName, aCountry, aBooksBacklink, aTotalPagesRollup, aAvgRatingRollup,
                gItem, gCategory, gQty, gPrice, gSubtotal, gInsured
            ],
            savedViews: [fiveStarView, readingBoardView],
            documents: [
                leGuin, herbert, calvino,
                leftHand, dispossessed, dune, invisibleCities,
                macStudio, monitors, camera
            ]
        )
    }
}
