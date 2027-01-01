import Foundation
import Testing
@testable import CurioCore

@Suite("On-Device Apple Intelligence Schema, Formula & Receipt/Shelf Extraction Tests")
struct OnDeviceIntelligenceEngineTests {
    @MainActor
    @Test("Describe Collection -> Auto-Generate Schema & Materialize")
    func schemaGenerationAndMaterialization() throws {
        let blueprint = CurioSchemaIntelligenceGenerator.generateDeterministicSchema(
            fromPrompt: "Track my specialty espresso beans with roaster, origin country, roast date, bag price, and warranty expires"
        )
        #expect(blueprint.collectionName.contains("Espresso"))
        #expect(blueprint.fields.first?.isPrimaryTitle == true)
        #expect(blueprint.fields.contains(where: { $0.name == "Bag Price" && $0.kind == .currency }))
        #expect(blueprint.fields.contains(where: { $0.name == "Roast Date" && $0.kind == .date }))
        #expect(blueprint.fields.contains(where: { $0.name == "Warranty Expires" && $0.kind == .date && $0.enableDateAlert == true }))

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ai-schema-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpDir)
        let created = try CurioSchemaIntelligenceGenerator.materializeCollection(from: blueprint, in: store)
        let savedFields = store.fields(for: created.id)
        #expect(savedFields.count == blueprint.fields.count)
        let expiryField = try #require(savedFields.first(where: { $0.name == "Warranty Expires" }))
        #expect(expiryField.configuration.dateAlertEnabled == true)
    }

    @Test("Natural-Language Formula Assistant produces AST-valid Curio formulas")
    func formulaIntelligenceAssistant() {
        let colID = UUID()
        let fields: [FieldDefinition] = [
            FieldDefinition(collectionID: colID, name: "Service", kind: .text, sortOrder: 0, isPrimaryTitle: true),
            FieldDefinition(collectionID: colID, name: "Price", kind: .currency, sortOrder: 1),
            FieldDefinition(collectionID: colID, name: "Cost", kind: .currency, sortOrder: 2),
            FieldDefinition(collectionID: colID, name: "Billing Cycle", kind: .select, sortOrder: 3),
            FieldDefinition(collectionID: colID, name: "Warranty Expires", kind: .date, sortOrder: 4),
            FieldDefinition(collectionID: colID, name: "API Secret", kind: .secret, sortOrder: 5)
        ]

        let tax = CurioFormulaIntelligenceAssistant.generateDeterministicFormula(
            prompt: "Price with 8.25% sales tax",
            fields: fields
        )
        #expect(tax.expression == "ROUND({Price} * 1.0825, 2)")
        #expect(CurioFormulaIntelligenceAssistant.isValidFormulaSyntax(tax.expression, fields: fields))

        let countdown = CurioFormulaIntelligenceAssistant.generateDeterministicFormula(
            prompt: "days until warranty expires",
            fields: fields
        )
        #expect(countdown.expression == "DAYS_UNTIL({Warranty Expires})")
        #expect(CurioFormulaIntelligenceAssistant.isValidFormulaSyntax(countdown.expression, fields: fields))

        let monthly = CurioFormulaIntelligenceAssistant.generateDeterministicFormula(
            prompt: "monthly equivalent cost from price and billing cycle",
            fields: fields
        )
        #expect(monthly.expression == "MONTHLY_COST({Price}, {Billing Cycle})")
        #expect(CurioFormulaIntelligenceAssistant.isValidFormulaSyntax(monthly.expression, fields: fields))
    }

    @Test("Receipt & Shelf OCR Field Extraction maps structured fields and excludes Secret fields")
    func receiptAndShelfExtraction() {
        let colID = UUID()
        let fields: [FieldDefinition] = [
            FieldDefinition(collectionID: colID, name: "Merchant", kind: .text, sortOrder: 0, isPrimaryTitle: true),
            FieldDefinition(collectionID: colID, name: "Total Paid", kind: .currency, sortOrder: 1),
            FieldDefinition(collectionID: colID, name: "Purchase Date", kind: .date, sortOrder: 2),
            FieldDefinition(collectionID: colID, name: "Serial Number", kind: .barcode, sortOrder: 3),
            FieldDefinition(collectionID: colID, name: "Support Email", kind: .email, sortOrder: 4),
            FieldDefinition(collectionID: colID, name: "Recovery PIN", kind: .secret, sortOrder: 5)
        ]

        let sampleReceipt = """
        RECEIPT
        Blue Bottle Coffee Roasters
        Purchase Date: 2026-10-14
        Serial Number: SN-884920-BB
        Subtotal $38.00
        Tax $3.14
        Total $41.14
        Questions? support@bluebottlecoffee.com
        Recovery PIN: 9999
        """

        let eligible = fields.filter { $0.kind != .secret }
        let candidates = CurioReceiptAndShelfExtractor.extractDeterministicCandidates(
            from: sampleReceipt,
            fields: eligible
        )

        #expect(candidates.contains(where: { $0.fieldName == "Merchant" && $0.value == .text("Blue Bottle Coffee Roasters") }))
        #expect(candidates.contains(where: { $0.fieldName == "Total Paid" && $0.value == .currency(Decimal(string: "41.14")!) }))
        #expect(candidates.contains(where: { $0.fieldName == "Serial Number" && $0.displayPreview == "SN-884920-BB" }))
        #expect(candidates.contains(where: { $0.fieldName == "Support Email" && $0.value == .text("support@bluebottlecoffee.com") }))
        #expect(!candidates.contains(where: { $0.fieldKind == .secret }))
    }
}
