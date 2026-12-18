import CryptoKit
@testable import CurioCore
import Foundation
import Testing

@Suite("Audit CSV Handling Critical & High Bug Regressions")
struct AuditCSVHandlingBugTests {

    // MARK: - Helpers

    @MainActor
    private static func makeIsolatedStore(at rootURL: URL) throws -> CurioVaultSessionStore {
        try CurioVaultSessionStore(
            storageRootURL: rootURL,
            secretStore: InMemorySecretStore()
        )
    }

    // MARK: - CURIO-011 (Critical): Mid-cell unquoted double quotes swallow subsequent rows & delimiters

    @Test("CURIO-011: SpreadsheetBridgeCodec.parseDelimitedRows treats mid-cell inch quotes as literal characters")
    func curio011_parseDelimitedRowsMidCellInchQuoteDoesNotSwallowFollowingRows() throws {
        // Baseline: standard RFC-4180 cell-start quotes with embedded delimiter & escaped quote must work
        let rfcQuoted = "Title,Note\r\n\"MacBook, Pro\",\"16\"\" display\""
        let baselineRows = try SpreadsheetBridgeCodec.parseDelimitedRows(Data(rfcQuoted.utf8))
        #expect(baselineRows == [
            ["Title", "Note"],
            ["MacBook, Pro", "16\" display"]
        ])

        // Bug reproduction: Apple Numbers / TSV paste containing unquoted 27" inch mark mid-cell
        let numbersTSV = "Title\tSpec\nStudio Display\t27\" 5K Retina\nMacBook Pro\t16-inch M4"
        do {
            let rows = try SpreadsheetBridgeCodec.parseDelimitedRows(Data(numbersTSV.utf8))
            #expect(rows.count == 3)
            if rows.count == 3 {
                #expect(rows[0] == ["Title", "Spec"])
                #expect(rows[1] == ["Studio Display", "27\" 5K Retina"])
                #expect(rows[2] == ["MacBook Pro", "16-inch M4"])
            }
        }
    }

    @Test("CURIO-011: CSVAndJSONCodec.parseCSVRows and detectDelimiter ignore unquoted mid-cell double quotes")
    func curio011_parseCSVRowsAndDetectDelimiterIgnoreUnquotedMidCellQuotes() throws {
        let csvWithInchMark = "Title,Spec\r\nStudio Display,27\" 5K Retina\r\nMacBook Pro,16-inch M4"
        do {
            let rows = try CSVAndJSONCodec.parseCSVRows(Data(csvWithInchMark.utf8))
            #expect(rows.count == 3)
            if rows.count == 3 {
                #expect(rows[1] == ["Studio Display", "27\" 5K Retina"])
                #expect(rows[2] == ["MacBook Pro", "16-inch M4"])
            }
        }

        // Unquoted mid-cell quote in header line causes detectDelimiter to scan past newline into comma-heavy body
        let headerWithMidQuoteSample = "Display 27\"\tPrice\n100,200,300\n400,500,600"
        do {
            let detected = SpreadsheetBridgeCodec.detectDelimiter(in: headerWithMidQuoteSample)
            #expect(detected == "\t")
        }
    }

    // MARK: - CURIO-045 (High): Spreadsheet upsert wipes unchanged .address GPS coordinates, labels & map overrides

    @Test("CURIO-045: planSpreadsheetUpsert preserves unchanged .address coordinates, label, and mapDisplayOverride on round-trip")
    func curio045_planSpreadsheetUpsertPreservesUnchangedAddressMetadataOnRoundTrip() throws {
        let col = CollectionSchema(name: "Places")
        let nameField = FieldDefinition(
            collectionID: col.id,
            name: "Name",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let addressField = FieldDefinition(
            collectionID: col.id,
            name: "Location",
            kind: .address,
            sortOrder: 1
        )
        let notesField = FieldDefinition(
            collectionID: col.id,
            name: "Notes",
            kind: .text,
            sortOrder: 2
        )
        let fields = [nameField, addressField, notesField]

        let richAddress = AddressFieldValue(
            address: "One Apple Park Way",
            label: "Apple Park",
            latitude: 37.3349,
            longitude: -122.0090,
            mapDisplayOverride: .large
        )
        let doc = DocumentRecord(
            shortID: "PLAC01",
            collectionID: col.id,
            values: [
                nameField.id: .text("HQ Visit"),
                addressField.id: .address(richAddress),
                notesField.id: .text("Before sync")
            ]
        )
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: fields],
            documentsByID: [doc.id: doc]
        )

        // Simulate Copy Table -> Paste Spreadsheet Rows without touching the Location cell
        let exportedTSV = SpreadsheetBridgeCodec.exportTable(
            collection: col,
            fields: fields,
            documents: [doc],
            context: ctx,
            format: .tsv
        )
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(exportedTSV.utf8),
            into: col,
            existingFields: fields,
            existingDocuments: [doc],
            context: ctx
        )
        let updatedDoc = try #require(plan.updatedDocuments.first)

        do {
            if case .address(let afterAddr) = updatedDoc.values[addressField.id] {
                #expect(afterAddr.label == "Apple Park")
                #expect(afterAddr.address == "One Apple Park Way")
                #expect(afterAddr.latitude == 37.3349)
                #expect(afterAddr.longitude == -122.0090)
                #expect(afterAddr.mapDisplayOverride == .large)
            } else {
                Issue.record("Expected .address FieldValue to remain populated")
            }
        }
    }

    @Test("CURIO-045: AddressFieldValue.parse splits 'Label · Street' summary and .group(.address) round-trip keeps coordinates")
    func curio045_addressParseSplitsMiddleDotLabelAndGroupAddressRoundTripPreservesCoordinates() throws {
        do {
            let parsed = AddressFieldValue.parse(from: "Apple Park · One Apple Park Way")
            #expect(parsed.label == "Apple Park")
            #expect(parsed.address == "One Apple Park Way")
        }

        let col = CollectionSchema(name: "Itineraries")
        let titleField = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let stopsField = FieldDefinition(
            collectionID: col.id,
            name: "Stops",
            kind: .group,
            sortOrder: 1,
            configuration: FieldConfiguration(groupItemKind: .address)
        )
        let fields = [titleField, stopsField]
        let stopA = AddressFieldValue(
            address: "1 Infinite Loop",
            label: "Campus",
            latitude: 37.3318,
            longitude: -122.0312,
            mapDisplayOverride: .small
        )
        let doc = DocumentRecord(
            shortID: "TRIP01",
            collectionID: col.id,
            values: [
                titleField.id: .text("Cupertino Walk"),
                stopsField.id: .group([.address(stopA)])
            ]
        )
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: fields],
            documentsByID: [doc.id: doc]
        )

        let exportedCSV = SpreadsheetBridgeCodec.exportTable(
            collection: col,
            fields: fields,
            documents: [doc],
            context: ctx,
            format: .csvUTF8
        )
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(exportedCSV.utf8),
            into: col,
            existingFields: fields,
            existingDocuments: [doc],
            context: ctx
        )
        let updated = try #require(plan.updatedDocuments.first)

        do {
            if case .group(let items) = updated.values[stopsField.id],
               let first = items.first,
               case .address(let hydrated) = first {
                #expect(hydrated.label == "Campus")
                #expect(hydrated.address == "1 Infinite Loop")
                #expect(hydrated.latitude == 37.3318)
                #expect(hydrated.longitude == -122.0312)
                #expect(hydrated.mapDisplayOverride == .small)
            } else {
                Issue.record("Expected .group([.address]) to survive round-trip")
            }
        }
    }

    // MARK: - CURIO-046 (High): Formula-injection neutralization bypasses & incomplete stripFormulaEscapePrefix

    @Test("CURIO-046: neutralizeFormulaInjection prefixes non-finite floats, hex floats, fullwidth triggers, and CRLF prefixes")
    func curio046_neutralizeFormulaInjectionBlocksNonFiniteFloatsHexFloatsFullwidthAndCRLFBypasses() {
        // Baseline: finite base-10 signed numeric literals remain unprefixed
        #expect(CSVAndJSONCodec.neutralizeFormulaInjection("-19.99") == "-19.99")
        #expect(CSVAndJSONCodec.neutralizeFormulaInjection("+42.5") == "+42.5")

        do {
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("+inf").hasPrefix("'"))
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("-nan").hasPrefix("'"))
        }

        do {
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("+0x1p4").hasPrefix("'"))
        }

        do {
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("\u{FF0B}1+1").hasPrefix("'"))
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("\u{FF0D}2+3").hasPrefix("'"))
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("\u{FF20}SUM(A1)").hasPrefix("'"))
        }

        do {
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("\r\ncmd").hasPrefix("'"))
        }
    }

    @Test("CURIO-046: stripFormulaEscapePrefix unescapes '= cells, '@ headers, and '@ link tokens on spreadsheet round-trip")
    func curio046_stripFormulaEscapePrefixRestoresEqualsCellsPrefixedHeadersAndLinkedTitlesOnRoundTrip() throws {
        do {
            #expect(FieldValue.stripFormulaEscapePrefix("'=SUM(A1)") == "=SUM(A1)")
            #expect(FieldValue.stripFormulaEscapePrefix("'\u{FF1D}SUM(A1)") == "\u{FF1D}SUM(A1)")
            #expect(FieldValue.stripFormulaEscapePrefix("'\tTabbed") == "\tTabbed")
            #expect(FieldValue.stripFormulaEscapePrefix("'\rCarriage") == "\rCarriage")
        }

        // End-to-end spreadsheet round-trip with field named "@Author", target titled "@alice", and cell "=SUM(A1)"
        let usersCol = CollectionSchema(name: "Handles")
        let handleField = FieldDefinition(collectionID: usersCol.id, name: "Handle", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let aliceDoc = DocumentRecord(
            shortID: "USER01",
            collectionID: usersCol.id,
            values: [handleField.id: .text("@alice")]
        )

        let notesCol = CollectionSchema(name: "Snippets")
        let titleField = FieldDefinition(collectionID: notesCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let authorField = FieldDefinition(
            collectionID: notesCol.id,
            name: "@Author",
            kind: .text,
            sortOrder: 1
        )
        let reviewerLinkField = FieldDefinition(
            collectionID: notesCol.id,
            name: "Reviewer",
            kind: .documentReference,
            sortOrder: 2,
            configuration: FieldConfiguration(targetCollectionID: usersCol.id)
        )
        let exprField = FieldDefinition(collectionID: notesCol.id, name: "Snippet", kind: .text, sortOrder: 3)
        let noteFields = [titleField, authorField, reviewerLinkField, exprField]

        let snippetDoc = DocumentRecord(
            shortID: "SNIP01",
            collectionID: notesCol.id,
            values: [
                titleField.id: .text("Sheet Formula"),
                authorField.id: .text("Ada"),
                reviewerLinkField.id: .documentRef(aliceDoc.id),
                exprField.id: .text("=SUM(A1)")
            ]
        )

        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [
                usersCol.id: [handleField],
                notesCol.id: noteFields
            ],
            documentsByID: [
                aliceDoc.id: aliceDoc,
                snippetDoc.id: snippetDoc
            ]
        )

        let exported = SpreadsheetBridgeCodec.exportTable(
            collection: notesCol,
            fields: noteFields,
            documents: [snippetDoc],
            context: ctx,
            format: .csvUTF8,
            neutralizeFormulas: true
        )
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(exported.utf8),
            into: notesCol,
            existingFields: noteFields,
            existingDocuments: [snippetDoc],
            context: ctx,
            addNewColumns: true
        )
        let updated = try #require(plan.updatedDocuments.first)

        do {
            #expect(plan.createdFields.isEmpty)
        }
        do {
            #expect(updated.values[reviewerLinkField.id] == .documentRef(aliceDoc.id))
        }
        do {
            #expect(updated.values[exprField.id] == .text("=SUM(A1)"))
        }
    }

    // MARK: - CURIO-047 (High): Locale-dependent & 4-decimal-capped .decimal / .currency CSV export

    @Test("CURIO-047: .decimal and .currency CSV/TSV export preserves >4 decimal digits and emits grouping-free POSIX decimals")
    func curio047_decimalAndCurrencyCSVExportPreservesPrecisionAndUsesLocaleIndependentPOSIXFormat() throws {
        let col = CollectionSchema(name: "Measurements")
        let titleField = FieldDefinition(collectionID: col.id, name: "Sample", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let decField = FieldDefinition(collectionID: col.id, name: "Ratio", kind: .decimal, sortOrder: 1)
        let largeDecField = FieldDefinition(collectionID: col.id, name: "Mass", kind: .decimal, sortOrder: 2)
        let curField = FieldDefinition(
            collectionID: col.id,
            name: "Unit Price",
            kind: .currency,
            sortOrder: 3,
            configuration: FieldConfiguration(currencyCode: "EUR")
        )
        let fields = [titleField, decField, largeDecField, curField]

        let exactRate = try #require(Decimal(string: "12.345678", locale: Locale(identifier: "en_US_POSIX")))
        let doc = DocumentRecord(
            shortID: "MEAS01",
            collectionID: col.id,
            values: [
                titleField.id: .text("Calibration"),
                decField.id: .decimal(0.000045),
                largeDecField.id: .decimal(1255.5),
                curField.id: .currency(exactRate)
            ]
        )
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: fields],
            documentsByID: [doc.id: doc]
        )

        // 1. Sub-4-digit decimal (0.000045) and 6-decimal currency (12.345678) must survive CSV export -> upsert losslessly
        let exportedCSV = CSVAndJSONCodec.exportCSV(
            collection: col,
            fields: fields,
            documents: [doc],
            context: ctx
        )
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(exportedCSV.utf8),
            into: col,
            existingFields: fields,
            existingDocuments: [doc],
            context: ctx
        )
        let roundTripped = try #require(plan.updatedDocuments.first)

        do {
            if case .decimal(let d) = roundTripped.values[decField.id] {
                #expect(abs(d - 0.000045) < 1e-12)
            } else {
                Issue.record("Expected .decimal value")
            }
            #expect(roundTripped.values[curField.id] == .currency(exactRate))
        }

        // 2. formattedCellString for .decimal(1255.5) must emit canonical POSIX "1255.5" without locale grouping separators
        do {
            let rawMassCell = SpreadsheetBridgeCodec.formattedCellString(field: largeDecField, doc: doc, context: ctx)
            #expect(rawMassCell == "1255.5")
        }
    }

    // MARK: - CURIO-048 (High): parseFlexibleNumberString negative sign flip, arbitrary date/text coercion & NaN/Inf

    @Test("CURIO-048: parseFlexibleNumberString preserves negative sign when currency symbol or ISO code precedes minus")
    func curio048_parseFlexibleNumberStringPreservesNegativeLeadingSymbolCurrency() throws {
        let expectedNeg45 = try #require(Decimal(string: "-45.00", locale: Locale(identifier: "en_US_POSIX")))

        do {
            #expect(FieldValue.parseFlexibleNumberString("$-45.00") == "-45.00")
            #expect(FieldValue.parseFlexibleNumberString("USD -45.00") == "-45.00")
            #expect(FieldValue.parseCSVCell("USD -45.00", as: .currency) == .currency(expectedNeg45))
        }
    }

    @Test("CURIO-048: parseFlexibleNumberString and CSV schema inference reject ISO dates, hyphenated IDs, and NaN/Infinity")
    func curio048_parseFlexibleNumberStringAndSchemaInferenceRejectDatesIdentifiersAndNonFiniteFloats() throws {
        do {
            #expect(FieldValue.parseFlexibleNumberString("2026-01-15") == nil)
            #expect(FieldValue.parseFlexibleNumberString("AES-256") == nil)
        }

        do {
            #expect(FieldValue.parseFlexibleNumberString("NaN") == nil)
            #expect(FieldValue.parseFlexibleNumberString("Inf") == nil)
            #expect(FieldValue.parseFlexibleNumberString("-Infinity") == nil)
            #expect(FieldValue.parseCSVCell("NaN", as: .decimal) == .empty)
        }

        // Full CSV import reproduction from CURIO-048
        let csv = "Title,Amount,Default Value,Score\r\nRefund,\"USD -45.00\",2026-01-15,NaN"
        let imported = try CSVAndJSONCodec.importCSVAsNewCollection(data: Data(csv.utf8), suggestedName: "Transactions")
        let defaultValField = try #require(imported.fields.first(where: { $0.name == "Default Value" }))
        let scoreField = try #require(imported.fields.first(where: { $0.name == "Score" }))
        let rowDoc = try #require(imported.documents.first)

        do {
            #expect(defaultValField.kind != .currency)
            #expect(rowDoc.values[defaultValField.id] == .text("2026-01-15"))
        }

        do {
            #expect(scoreField.kind == .text)
            if case .decimal(let d) = rowDoc.values[scoreField.id] {
                #expect(d.isFinite)
            }
        }
    }

    // MARK: - CURIO-049 (High): Multi-document (.documents) round-trip splits on commas in linked titles

    @Test("CURIO-049: .documents relationship round-trip preserves links to records whose titles contain commas")
    func curio049_multiDocumentRelationshipRoundTripPreservesTargetsContainingCommas() throws {
        let placesCol = CollectionSchema(name: "Places")
        let placeTitle = FieldDefinition(collectionID: placesCol.id, name: "City", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let paris = DocumentRecord(shortID: "CITY01", collectionID: placesCol.id, values: [placeTitle.id: .text("Paris, France")])
        let tokyo = DocumentRecord(shortID: "CITY02", collectionID: placesCol.id, values: [placeTitle.id: .text("Tokyo, Japan")])

        let tripsCol = CollectionSchema(name: "Trips")
        let tripTitle = FieldDefinition(collectionID: tripsCol.id, name: "Trip", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let destinationsField = FieldDefinition(
            collectionID: tripsCol.id,
            name: "Destinations",
            kind: .documents,
            sortOrder: 1,
            configuration: FieldConfiguration(targetCollectionID: placesCol.id)
        )
        let tripFields = [tripTitle, destinationsField]

        let singleStopTrip = DocumentRecord(
            shortID: "TRIP10",
            collectionID: tripsCol.id,
            values: [
                tripTitle.id: .text("Spring Getaway"),
                destinationsField.id: .documentRefs([paris.id])
            ]
        )
        let multiStopTrip = DocumentRecord(
            shortID: "TRIP20",
            collectionID: tripsCol.id,
            values: [
                tripTitle.id: .text("World Tour"),
                destinationsField.id: .documentRefs([paris.id, tokyo.id])
            ]
        )

        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [
                placesCol.id: [placeTitle],
                tripsCol.id: tripFields
            ],
            documentsByID: [
                paris.id: paris,
                tokyo.id: tokyo,
                singleStopTrip.id: singleStopTrip,
                multiStopTrip.id: multiStopTrip
            ]
        )

        let exportedTSV = SpreadsheetBridgeCodec.exportTable(
            collection: tripsCol,
            fields: tripFields,
            documents: [singleStopTrip, multiStopTrip],
            context: ctx,
            format: .tsv
        )
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(exportedTSV.utf8),
            into: tripsCol,
            existingFields: tripFields,
            existingDocuments: [singleStopTrip, multiStopTrip],
            context: ctx
        )
        let updatedByID = Dictionary(uniqueKeysWithValues: plan.updatedDocuments.map { ($0.id, $0) })

        do {
            #expect(updatedByID[singleStopTrip.id]?.values[destinationsField.id] == .documentRefs([paris.id]))
        }
        do {
            #expect(updatedByID[multiStopTrip.id]?.values[destinationsField.id] == .documentRefs([paris.id, tokyo.id]))
        }
    }

    // MARK: - CURIO-050 (High): UTF-16 BOMs, Windows-1252 (€), binary rejection, and European semicolon CSVs

    @Test("CURIO-050: CSV/delimited decoders handle UTF-16 BOMs, Windows-1252 €, reject binary files, and split semicolon CSVs")
    func curio050_utf16BOMWindows1252BinaryRejectionAndEuropeanSemicolonCSVImport() throws {
        // 1. Excel UTF-16 LE ("Unicode Text") with FF FE BOM
        let sampleTSV = "Title\tPrice\nEspresso\t3.50"
        var utf16LEData = Data([255, 254])
        utf16LEData.append(try #require(sampleTSV.data(using: .utf16LittleEndian)))

        do {
            let rows = try SpreadsheetBridgeCodec.parseDelimitedRows(utf16LEData)
            #expect(rows == [["Title", "Price"], ["Espresso", "3.50"]])
        }

        // 2. UTF-16 BE with FE FF BOM in parseCSVRows
        let sampleCSV = "Title,Price\nMacchiato,4.25"
        var utf16BEData = Data([254, 255])
        utf16BEData.append(try #require(sampleCSV.data(using: .utf16BigEndian)))

        do {
            let rows = try CSVAndJSONCodec.parseCSVRows(utf16BEData)
            #expect(rows == [["Title", "Price"], ["Macchiato", "4.25"]])
        }

        // 3. Windows-1252 (CP1252) 0x80 Euro sign (€) must decode to U+20AC rather than C1 control U+0080
        let cp1252Bytes = try #require("Title,Price\r\nEspresso,3.50 €".data(using: .windowsCP1252))
        do {
            let rows = try CSVAndJSONCodec.parseCSVRows(cp1252Bytes)
            #expect(rows == [["Title", "Price"], ["Espresso", "3.50 €"]])
        }

        // 4. Binary ZIP/XLSX payload (PK\x03\x04 + NUL bytes) must be rejected instead of imported as Latin-1 garbage
        let fakeXLSXZipHeader = Data([80, 75, 3, 4, 20, 0, 0, 0, 8, 0, 0, 0, 33, 0])
        do {
            #expect(throws: (any Error).self) {
                _ = try SpreadsheetBridgeCodec.parseDelimitedRows(fakeXLSXZipHeader)
            }
        }

        // 5. European semicolon-delimited CSV in importCSVAsNewCollection
        let euroSemicolonCSV = "Title;Origin;Roast\r\nEspresso;Italy;Dark"
        do {
            let imported = try CSVAndJSONCodec.importCSVAsNewCollection(
                data: Data(euroSemicolonCSV.utf8),
                suggestedName: "Coffee"
            )
            #expect(imported.fields.map(\.name) == ["Title", "Origin", "Roast"])
        }
    }

    // MARK: - CURIO-051 (High): Two-digit year CSV dates -> 0026 AD & UTC ISO midnight date shift

    @Test("CURIO-051: Two-digit year CSV dates parse into 2000s century and midnight UTC ISO dates preserve calendar day")
    func curio051_twoDigitYearCSVDatesAndMidnightUTCISODatesPreserveCalendarDay() {
        do {
            let parsed = FieldValue.parseCSVCell("5/1/26", as: .date)
            if case .date(let dt) = parsed {
                #expect(FieldValue.formatISODateOnly(dt) == "2026-05-01")
            } else {
                Issue.record("Expected '5/1/26' to parse as .date")
            }
        }

        do {
            let parsedISO = FieldValue.parseCSVCell("2026-05-01T00:00:00Z", as: .date)
            if case .date(let dt) = parsedISO {
                #expect(FieldValue.formatISODateOnly(dt) == "2026-05-01")
            } else {
                Issue.record("Expected ISO timestamp to parse as .date")
            }
        }
    }

    // MARK: - CURIO-052 (High): Key: URL?a=b corruption, JSON array envelopes, and NextSTEP plist stringifyJSONValue

    @Test("CURIO-052: parseKeyValueAssignments and parseKeyValueOrDelimitedClipboard preserve 'Key: https://...?a=b' and ';'-separated pairs")
    func curio052_keyValueParsersPreserveURLQueryEqualsAndSemicolonPairs() {
        let urlAssignment = "Title: Launch Keynote\nWebsite: https://youtube.com/watch?v=abc"

        do {
            let kv = SpreadsheetBridgeCodec.parseKeyValueAssignments(urlAssignment)
            #expect(kv["Title"] == "Launch Keynote")
            #expect(kv["Website"] == "https://youtube.com/watch?v=abc")
        }

        do {
            let batch = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard(urlAssignment)
            #expect(batch.mode == .keyValueRecord)
            #expect(batch.records.first?["Website"] == "https://youtube.com/watch?v=abc")
        }

        do {
            let inlinePairs = SpreadsheetBridgeCodec.parseKeyValueAssignments("Amount = 12.99; Duration: Month")
            #expect(inlinePairs["Amount"] == "12.99")
            #expect(inlinePairs["Duration"] == "Month")
        }
    }

    @Test("CURIO-052: encodeJSONRecordsData array envelopes and nested .address JSON objects round-trip without NextSTEP plist corruption")
    @MainActor
    func curio052_jsonArrayEnvelopeUnwrappingAndNestedObjectStringificationPreventPlistCorruption() throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioAudit052-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try Self.makeIsolatedStore(at: tmpRoot)
        defer { store.close() }

        let col = try store.shortcutsCreateCollection(name: "Offices", templateID: nil)
        let locField = try store.shortcutsUpsertField(in: col.id, name: "Location", kind: .address)
        let stepsField = try store.shortcutsUpsertField(in: col.id, name: "Checkpoints", kind: .group)
        let doc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "HQ",
            namedFields: ["Location": "1 Infinite Loop (37.3318, -122.0312)"],
            isPinned: false
        )

        // 1. Export via encodeJSONRecordsData (produces top-level JSON Array `[{"fields": {...}}]`)
        let colFields = store.fields(for: col.id)
        let exportedJSONData = SpreadsheetBridgeCodec.encodeJSONRecordsData(
            collection: col,
            fields: colFields,
            documents: [doc],
            context: store.formulaContext
        )
        let exportedJSONString = try #require(String(data: exportedJSONData, encoding: .utf8))

        do {
            let parsedKV = SpreadsheetBridgeCodec.parseKeyValueAssignments(exportedJSONString)
            #expect(parsedKV["Title"] == "HQ")
        }

        do {
            _ = try store.shortcutsUpdateDocumentWithDictionaryJSON(docID: doc.id, jsonData: exportedJSONData)
        }

        // 2. Nested .address JSON object in shortcutsUpdateDocumentWithDictionaryJSON must not stringify to NextSTEP plist `{ address = ...; }`
        let nestedPayload: [String: Any] = [
            "Location": [
                "address": "One Apple Park Way",
                "label": "Apple Park",
                "latitude": 37.3349,
                "longitude": -122.0090
            ]
        ]
        let nestedData = try JSONSerialization.data(withJSONObject: nestedPayload)
        let afterNested = try store.shortcutsUpdateDocumentWithDictionaryJSON(docID: doc.id, jsonData: nestedData)

        do {
            if case .address(let addr) = afterNested.values[locField.id] {
                #expect(!addr.address.contains("{"))
                #expect(addr.latitude == 37.3349)
                #expect(addr.longitude == -122.0090)
            } else {
                Issue.record("Expected valid .address value")
            }
        }

        // 3. Array stringification in parseKeyValueAssignments joins with ', ' instead of '; ', collapsing .group items
        let jsonWithGroupArray = #"{"Checkpoints": ["Gate A", "Gate B"]}"#
        let kvFromJSON = SpreadsheetBridgeCodec.parseKeyValueAssignments(jsonWithGroupArray)
        let resolvedGroup = SpreadsheetBridgeCodec.resolveIncomingFieldValue(
            kvFromJSON["Checkpoints"] ?? "",
            for: stepsField,
            in: store.formulaContext
        )
        do {
            #expect(resolvedGroup == .group([.text("Gate A"), .text("Gate B")]))
        }
    }

    // MARK: - Cross-Boundary CSV Handling Caller & Integration Regressions

    @Test("CURIO-042: Intra-batch duplicate Primary Title in CSV upsert must not emit duplicate UUID or clobber final row")
    @MainActor
    func curio042_intraBatchDuplicateTitleInSpreadsheetUpsertDoesNotEmitDuplicateUUIDOrClobberFinalRow() throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioAudit042-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try Self.makeIsolatedStore(at: tmpRoot)
        defer { store.close() }

        let col = try store.shortcutsCreateCollection(name: "Vendors", templateID: nil)
        let stageField = try store.shortcutsUpsertField(in: col.id, name: "Stage", kind: .text)
        let amountField = try store.shortcutsUpsertField(in: col.id, name: "Amount", kind: .integer)

        let csv = "Title,Stage,Amount\r\nAcme Hosting,Initial,10\r\nAcme Hosting,Final,25"
        let plan = try store.upsertSpreadsheetData(Data(csv.utf8), into: col.id, addNewColumns: false, scheduleSync: false)

        do {
            let insertedIDs = Set(plan.insertedDocuments.map(\.id))
            let updatedIDs = Set(plan.updatedDocuments.map(\.id))
            #expect(insertedIDs.isDisjoint(with: updatedIDs))

            let persisted = try #require(store.documents(in: col.id).first)
            #expect(persisted.values[stageField.id] == .text("Final"))
            #expect(persisted.values[amountField.id] == .integer(25))
        }
    }

    @Test("CURIO-043: upsertSpreadsheetData preserves forward intra-batch links and avoids over-stamping HLCs on unchanged columns")
    @MainActor
    func curio043_upsertSpreadsheetDataPreservesForwardIntraBatchLinksAndUnchangedFieldHLCs() throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioAudit043-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try Self.makeIsolatedStore(at: tmpRoot)
        defer { store.close() }

        let col = try store.shortcutsCreateCollection(name: "Roadmap", templateID: nil)
        let statusField = try store.shortcutsUpsertField(in: col.id, name: "Status", kind: .text)
        let notesField = try store.shortcutsUpsertField(in: col.id, name: "Notes", kind: .text)
        let parentField = try store.shortcutsUpsertField(
            in: col.id,
            name: "Parent",
            kind: .documentReference,
            targetCollectionID: col.id
        )

        // 1. Existing record with populated Status + Notes; sync a partial CSV updating ONLY Status
        let existingDoc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Milestone Alpha",
            namedFields: ["Status": "Draft", "Notes": "Peer-owned note"],
            isPinned: false
        )
        let beforeHLC = try store.database.fetchFieldHLCMap(for: existingDoc.id)
        let originalNotesStamp = try #require(beforeHLC[notesField.id])

        let partialUpdateCSV = "Title,Status\r\nMilestone Alpha,Shipped"
        _ = try store.upsertSpreadsheetData(Data(partialUpdateCSV.utf8), into: col.id, addNewColumns: false, scheduleSync: false)
        let afterHLC = try store.database.fetchFieldHLCMap(for: existingDoc.id)

        do {
            #expect(afterHLC[notesField.id] == originalNotesStamp)
            #expect(afterHLC[statusField.id] != beforeHLC[statusField.id])
        }

        // 2. Forward intra-batch self-collection link in CSV (Row 1 references Short ID of newly inserted Row 2)
        let forwardBatchCSV = "Short ID,Title,Parent\r\nROAD01,Child Deliverable,ROAD02\r\nROAD02,Parent Initiative,"
        _ = try store.upsertSpreadsheetData(Data(forwardBatchCSV.utf8), into: col.id, addNewColumns: false, scheduleSync: false)

        let docsInRoadmap = store.documents(in: col.id)
        let childDoc = try #require(docsInRoadmap.first(where: { $0.shortID == "ROAD01" }))
        let parentDoc = try #require(docsInRoadmap.first(where: { $0.shortID == "ROAD02" }))

        do {
            #expect(childDoc.values[parentField.id] == .documentRef(parentDoc.id))
        }
    }

    @Test("CURIO-044: Cross-collection Short ID collision during CSV upsert keeps in-memory shortID synchronized with SQLite")
    @MainActor
    func curio044_crossCollectionShortIDCollisionInSpreadsheetUpsertKeepsMemoryAndSQLiteSynchronized() throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioAudit044-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try Self.makeIsolatedStore(at: tmpRoot)
        defer { store.close() }

        let colA = try store.shortcutsCreateCollection(name: "Collection A", templateID: nil)
        let colB = try store.shortcutsCreateCollection(name: "Collection B", templateID: nil)

        let docInA = try store.shortcutsCreateDocument(
            in: colA.id,
            primaryTitle: "Record in A",
            namedFields: [:],
            isPinned: false
        )
        let collidingShortID = docInA.shortID

        let csvForB = "Short ID,Title\r\n\(collidingShortID),Imported Into B"
        let plan = try store.upsertSpreadsheetData(Data(csvForB.utf8), into: colB.id, addNewColumns: false, scheduleSync: false)
        let insertedInB = try #require(plan.insertedDocuments.first)

        let memoryShortID = try #require(store.documentsByID[insertedInB.id]?.shortID)
        let (sqliteDocs, _) = try store.database.fetchAllDocuments()
        let sqliteShortID = try #require(sqliteDocs.first(where: { $0.id == insertedInB.id })?.shortID)

        do {
            #expect(memoryShortID == sqliteShortID)
            #expect(memoryShortID != collidingShortID)
            #expect(memoryShortID.count == 6)
        }
    }

    @Test("CURIO-033: Unhydrated pending remote HTTPS image URLs from offline CSV import survive JSON and CSV exports")
    func curio033_offlineImportedCSVRemoteImageURLSurvivesJSONAndSpreadsheetExports() throws {
        let remoteCoverURL = "https://cdn.example.com/covers/dune.jpg"
        let csv = "Title,Cover Image\r\nDune,\(remoteCoverURL)"
        let imported = try CSVAndJSONCodec.importCSVAsNewCollection(data: Data(csv.utf8), suggestedName: "Books")
        let coverField = try #require(imported.fields.first(where: { $0.name == "Cover Image" }))
        #expect(coverField.kind == .image)

        let doc = try #require(imported.documents.first)
        #expect(doc.values[coverField.id] == .text(remoteCoverURL))

        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [imported.collection.id: imported.fields],
            documentsByID: [doc.id: doc]
        )

        let jsonData = SpreadsheetBridgeCodec.encodeJSONRecordsData(
            collection: imported.collection,
            fields: imported.fields,
            documents: [doc],
            context: ctx
        )
        let jsonArray = try #require(try JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]])
        let fieldsObj = try #require(jsonArray.first?["fields"] as? [String: Any])

        do {
            #expect(fieldsObj["Cover Image"] as? String == remoteCoverURL)
        }

        let exportedTableCSV = SpreadsheetBridgeCodec.exportTable(
            collection: imported.collection,
            fields: imported.fields,
            documents: [doc],
            context: ctx,
            format: .csvUTF8
        )
        do {
            #expect(exportedTableCSV.contains(remoteCoverURL))
        }
    }

    @Test("CURIO-036: CSV export of unlocked collection must not leak Short IDs of linked documents in locked collections")
    @MainActor
    func curio036_csvExportExcludesLockedTargetCollectionDocumentShortIDs() throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioAudit036-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try Self.makeIsolatedStore(at: tmpRoot)
        defer { store.close() }

        var protectedCol = try store.shortcutsCreateCollection(name: "Compensation", templateID: nil)
        let protectedDoc = try store.shortcutsCreateDocument(
            in: protectedCol.id,
            primaryTitle: "Confidential Offer",
            namedFields: [:],
            isPinned: false
        )
        protectedCol.isLocked = true
        try store.updateCollection(protectedCol, scheduleSync: false)

        let publicCol = try store.shortcutsCreateCollection(name: "Projects", templateID: nil)
        let refField = try store.shortcutsUpsertField(
            in: publicCol.id,
            name: "Comp Ref",
            kind: .documentReference,
            targetCollectionID: protectedCol.id
        )
        var publicDoc = try store.shortcutsCreateDocument(
            in: publicCol.id,
            primaryTitle: "Q4 Launch",
            namedFields: [:],
            isPinned: false
        )
        publicDoc.values[refField.id] = .documentRef(protectedDoc.id)
        _ = try store.upsertDocument(publicDoc, scheduleSync: false)

        // Lock protected collections and export the unlocked public collection to CSV
        store.lockAllProtectedCollections()
        #expect(store.isCollectionUnlocked(protectedCol) == false)

        let exported = try #require(store.exportCollectionTable(collectionID: publicCol.id, format: .csvUTF8))
        do {
            #expect(!exported.content.contains(protectedDoc.shortID))
        }
    }

    @Test("CURIO-041: FieldValue.parseCSVCell accepts localized date+time strings without erasing .date fields to .empty")
    func curio041_parseCSVCellAcceptsLocalizedDateWithTimeStringsWithoutErasingDateField() {
        do {
            let parsed = FieldValue.parseCSVCell("Dec 13, 2026 at 9:41 AM", as: .date)
            if case .date(let dt) = parsed {
                #expect(FieldValue.formatISODateOnly(dt) == "2026-12-13")
            } else {
                Issue.record("Expected localized date+time token to parse into .date rather than .empty")
            }
        }
    }

    @Test("CURIO-002: CSVAndJSONCodec.decodeEncryptedWorkspaceArchive restores >25 MB decompressed JSON within 250 MB archive cap")
    func curio002_encryptedWorkspaceArchiveCodecRestoresDecompressedJSONAbove25MBCSVLimit() throws {
        let col = CollectionSchema(name: "Large Backup")
        let bodyField = FieldDefinition(collectionID: col.id, name: "Payload", kind: .multilineText, sortOrder: 0, isPrimaryTitle: true)
        // 26 MB repetitive string compresses via LZFSE to < 200 KB in .curioarchive, exceeding only CSV's 25 MB maxImportBytes
        let largeText = String(repeating: "CurioArchiveBlock-", count: 1_500_000)
        let doc = DocumentRecord(collectionID: col.id, values: [bodyField.id: .text(largeText)])
        let archive = CurioWorkspaceArchive(
            collections: [col],
            picklists: [],
            fields: [bodyField],
            savedViews: [],
            documents: [doc]
        )

        let secret = "AuditTestBackupPassphrase!2026"
        let sealed = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(
            archive,
            secret: secret,
            iterations: CSVAndJSONCodec.minArchivePBKDF2Iterations
        )
        #expect(sealed.count < CSVAndJSONCodec.maxImportBytes)

        do {
            let restored = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(sealed, secret: secret)
            #expect(restored.documents.count == 1)
        }
    }

    @Test("CURIO-007: drainPendingShareCSVSpool surfaces CSV ingestion errors instead of swallowing them after wiping spool files")
    @MainActor
    func curio007_drainPendingShareCSVSpoolPropagatesIngestionErrorsAndPreservesFailedSpoolFiles() throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioAudit007-\(UUID().uuidString)", isDirectory: true)
        let spoolDir = tmpRoot.appendingPathComponent("SpoolGroup", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try Self.makeIsolatedStore(at: tmpRoot.appendingPathComponent("Vault", isDirectory: true))
        defer { store.close() }

        let queue = WebClipSpoolQueue(
            overrideDirectoryURL: spoolDir,
            overrideSymmetricKey: SymmetricKey(size: .bits256)
        )

        // Enqueue a whitespace-only CSV draft that throws CurioCodecError.emptyTable during importCSVDataAsCollection
        let failingDraft = ShareCSVImportDraftPayload(
            suggestedName: "Broken Share CSV",
            csvData: Data("   \r\n   ".utf8)
        )
        try queue.enqueueCSVImportDraft(failingDraft)

        do {
            #expect(throws: (any Error).self) {
                _ = try store.drainPendingShareCSVSpool(queue: queue)
            }
        }
    }
}
