import Foundation
import Testing
@testable import CurioCore

@Suite("Opt-In Local macOS MCP Server Security & JSON-RPC 2.0 Router Tests")
struct LocalMCPServerEngineTests {
    @MainActor
    @Test("Enforces App Lock (SEC-01), CollectionShortcutsPolicy, Biometric Gate, Secret Redaction & Write Gate")
    func securityGatesAndToolsLifecycle() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mcp-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpDir)

        // 1. Public collection (.allowed) with a Secret field that MUST be redacted
        let allowedCol = try store.createBlankCollection(
            name: "Espresso Log",
            shortcutsPolicy: .allowed,
            scheduleSync: false
        )
        let priceField = FieldDefinition(collectionID: allowedCol.id, name: "Price", kind: .currency, sortOrder: 1)
        let secretField = FieldDefinition(collectionID: allowedCol.id, name: "Roaster API Key", kind: .secret, sortOrder: 2)
        try store.saveField(priceField, scheduleSync: false)
        try store.saveField(secretField, scheduleSync: false)

        // 2. Hidden collection (.disabled) — must NEVER appear in MCP responses
        let hiddenCol = try store.createBlankCollection(
            name: "Private Diary",
            shortcutsPolicy: .disabled,
            scheduleSync: false
        )

        // 3. Biometric-gated collection (.requireBiometrics)
        let bioCol = try store.createBlankCollection(
            name: "Tax Records",
            shortcutsPolicy: .requireBiometrics,
            scheduleSync: false
        )

        // A. App Lock ON (SEC-01) -> blocks tools/list with -32001
        let lockedSec = CurioLocalMCPSecurityContext(isServerEnabled: true, allowWriteOperations: false, isAppLocked: true)
        let lockedResp = CurioLocalMCPRouter.handleSingleMessage(
            ["jsonrpc": "2.0", "id": 1, "method": "tools/list"],
            in: store,
            security: lockedSec
        )
        let lockedErr = (lockedResp?["error"] as? [String: Any])?["code"] as? Int
        #expect(lockedErr == -32001)

        // B. Unlocked read-only session without biometric approval for bioCol
        let readOnlySec = CurioLocalMCPSecurityContext(isServerEnabled: true, allowWriteOperations: false, isAppLocked: false)
        let listResp = try #require(CurioLocalMCPRouter.handleSingleMessage(
            [
                "jsonrpc": "2.0",
                "id": 2,
                "method": "tools/call",
                "params": ["name": "curio_list_collections", "arguments": [:] as [String: Any]]
            ],
            in: store,
            security: readOnlySec
        ))
        let listText = extractToolText(from: listResp)
        #expect(listText.contains("Espresso Log"))
        #expect(!listText.contains("Private Diary"))
        #expect(!listText.contains(hiddenCol.id.uuidString))
        #expect(!listText.contains("Tax Records"))
        #expect(!listText.contains("Roaster API Key"))

        // C. Write attempt while allowWriteOperations == false is denied
        let writeDenied = try #require(CurioLocalMCPRouter.handleSingleMessage(
            [
                "jsonrpc": "2.0",
                "id": 3,
                "method": "tools/call",
                "params": [
                    "name": "curio_create_item",
                    "arguments": [
                        "collection_id": allowedCol.id.uuidString,
                        "fields": ["Title": "Kenya AA", "Price": "22.50"]
                    ]
                ]
            ],
            in: store,
            security: readOnlySec
        ))
        #expect(isToolError(writeDenied) == true)

        // D. Enable writes + approve bioCol via biometrics; verify Secret field write is STILL rejected!
        let writeSec = CurioLocalMCPSecurityContext(
            isServerEnabled: true,
            allowWriteOperations: true,
            isAppLocked: false,
            biometricAuthorizedCollectionIDs: [bioCol.id]
        )
        let secretWriteAttempt = try #require(CurioLocalMCPRouter.handleSingleMessage(
            [
                "jsonrpc": "2.0",
                "id": 4,
                "method": "tools/call",
                "params": [
                    "name": "curio_create_item",
                    "arguments": [
                        "collection_id": allowedCol.id.uuidString,
                        "fields": ["Title": "Kenya AA", "Roaster API Key": "sk-123"]
                    ]
                ]
            ],
            in: store,
            security: writeSec
        ))
        #expect(isToolError(secretWriteAttempt) == true)

        // E. Valid create_item + query_items + biometric-approved Tax Records visibility
        let createdResp = try #require(CurioLocalMCPRouter.handleSingleMessage(
            [
                "jsonrpc": "2.0",
                "id": 5,
                "method": "tools/call",
                "params": [
                    "name": "curio_create_item",
                    "arguments": [
                        "collection_id": allowedCol.id.uuidString,
                        "fields": ["Title": "Ethiopia Yirgacheffe", "Price": "24.00"],
                        "page_notes_markdown": "Floral jasmine & bergamot."
                    ]
                ]
            ],
            in: store,
            security: writeSec
        ))
        #expect(isToolError(createdResp) == false)
        #expect(extractToolText(from: createdResp).contains("Ethiopia Yirgacheffe"))

        let bioSchemaResp = try #require(CurioLocalMCPRouter.handleSingleMessage(
            [
                "jsonrpc": "2.0",
                "id": 6,
                "method": "tools/call",
                "params": [
                    "name": "curio_get_collection_schema",
                    "arguments": ["collection_id": bioCol.id.uuidString]
                ]
            ],
            in: store,
            security: writeSec
        ))
        #expect(isToolError(bioSchemaResp) == false)
        #expect(extractToolText(from: bioSchemaResp).contains("Tax Records"))
    }

    @Test("Constant-time Bearer token & valid Claude Desktop / Cursor JSON config snippets")
    func configGeneratorAndConstantTimeAuth() throws {
        let tok = CurioLocalMCPConfigGenerator.generateRandomBearerToken()
        #expect(tok.count == 64)
        #expect(CurioLocalMCPConfigGenerator.constantTimeTokensMatch(tok, tok))
        #expect(!CurioLocalMCPConfigGenerator.constantTimeTokensMatch(tok, tok + "a"))
        #expect(!CurioLocalMCPConfigGenerator.constantTimeTokensMatch(tok, String(repeating: "0", count: 64)))

        let claudeJSON = CurioLocalMCPConfigGenerator.claudeDesktopStdioConfigJSON(port: 49321, bearerToken: tok)
        let cursorJSON = CurioLocalMCPConfigGenerator.streamableHTTPConfigJSON(port: 49321, bearerToken: tok)
        #expect((try? JSONSerialization.jsonObject(with: Data(claudeJSON.utf8))) != nil)
        #expect((try? JSONSerialization.jsonObject(with: Data(cursorJSON.utf8))) != nil)
    }

    private func extractToolText(from response: [String: Any]) -> String {
        guard let res = response["result"] as? [String: Any],
              let content = res["content"] as? [[String: Any]],
              let text = content.first?["text"] as? String else {
            return ""
        }
        return text
    }

    private func isToolError(_ response: [String: Any]) -> Bool {
        guard let res = response["result"] as? [String: Any],
              let flag = res["isError"] as? Bool else {
            return true
        }
        return flag
    }
}
