import UIKit
import XCTest

@MainActor
final class CurioUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testTakeScreenshots() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            // Launch iPad Pro 13-inch in Landscape so all 3 NavigationSplitView columns render side-by-side
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        defer {
            if isPad {
                XCUIDevice.shared.orientation = .portrait
            }
        }

        let app = XCUIApplication()
        setupSnapshot(app)
        app.launch()

        ensureSidebarVisibleIfPad(in: app, isPad: isPad)

        // 1. Hero Workspace (4-tab Collections Home on iPhone / 3-column SplitView on iPad)
        let libraryRow = collectionRowElement(named: "Personal Library", in: app)
        XCTAssertTrue(libraryRow.waitForExistence(timeout: 15), "Expected showcase collections to load")
        snapshot("01_Collections_Workspace")

        // 2. Subscriptions & Bills — Summary Rollups & Live AST Formulas
        openCollection(named: "Subscriptions & Bills", in: app, isPad: isPad)
        snapshot("02_Formulas_And_Rollups")

        // 3. Collection Explorer & Native Swift Charts
        let optionsButton = app.buttons["Collection Options"].firstMatch
        XCTAssertTrue(optionsButton.waitForExistence(timeout: 5), "Expected Collection Options menu button")
        optionsButton.tap()

        let chartsMenuButton = app.buttons["Charts"].firstMatch
        XCTAssertTrue(chartsMenuButton.waitForExistence(timeout: 5), "Expected Charts option in menu")
        chartsMenuButton.tap()

        let doneButton = app.buttons["Done"].firstMatch
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5), "Expected Explorer sheet to present")
        snapshot("03_Explorer_Charts")
        doneButton.tap()

        // 4. Optical ISBN & Barcode Auto-Fill Scanner
        navigateBackToCollectionsRootIfNeeded(in: app, isPad: isPad)
        openCollection(named: "Personal Library", in: app, isPad: isPad)

        let scanBarcodeButton = app.buttons["Scan Barcode"].firstMatch
        XCTAssertTrue(scanBarcodeButton.waitForExistence(timeout: 5), "Expected Scan Barcode toolbar button")
        scanBarcodeButton.tap()

        let cancelScannerButton = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancelScannerButton.waitForExistence(timeout: 5), "Expected Barcode Scanner sheet")
        snapshot("04_Barcode_Scanner")
        cancelScannerButton.tap()

        // 5. Post-Quantum QR Sync Hub (Paired with Studio MacBook Pro)
        selectTab(named: "Sync", in: app)
        XCTAssertTrue(app.staticTexts["Scan QR Code"].firstMatch.waitForExistence(timeout: 5))
        snapshot("05_QR_Sync")

        // 6. Zero-Cloud Privacy & Face ID Vault Settings
        selectTab(named: "Settings", in: app)
        let privacyRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Privacy & Security'")).firstMatch
        if privacyRow.waitForExistence(timeout: 5) {
            privacyRow.tap()
        } else {
            let privacyText = app.staticTexts["Privacy & Security"].firstMatch
            XCTAssertTrue(privacyText.waitForExistence(timeout: 5))
            privacyText.tap()
        }
        XCTAssertTrue(app.switches["Offline Mode"].firstMatch.waitForExistence(timeout: 5))
        snapshot("06_Privacy_Security")
    }

    // MARK: - Adaptive iPhone / iPad Navigation Helpers

    private func collectionRowElement(named name: String, in app: XCUIApplication) -> XCUIElement {
        // Use matching(...) on the button itself (never containing(...), which matches child StaticTexts inside Pinned rows)
        let idMatch = app.buttons["collectionRow.\(name)"].firstMatch
        if idMatch.exists {
            return idMatch
        }
        return app.buttons.matching(
            NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@", "collectionRow.\(name)", "\(name),")
        ).firstMatch
    }

    private func ensureSidebarVisibleIfPad(in app: XCUIApplication, isPad: Bool) {
        guard isPad else { return }
        let row = collectionRowElement(named: "Personal Library", in: app)
        if row.waitForExistence(timeout: 4) && row.isHittable {
            return
        }
        for label in ["Show Sidebar", "ToggleSidebar", "Sidebar"] {
            let toggle = app.buttons[label].firstMatch
            if toggle.exists && toggle.isHittable {
                toggle.tap()
                return
            }
        }
    }

    private func openCollection(named name: String, in app: XCUIApplication, isPad: Bool) {
        ensureSidebarVisibleIfPad(in: app, isPad: isPad)
        let row = collectionRowElement(named: name, in: app)

        for _ in 0..<4 {
            if row.exists && row.isHittable {
                row.tap()
                return
            }
            app.collectionViews.firstMatch.swipeUp()
        }

        if row.waitForExistence(timeout: 5) {
            row.tap()
        }
    }

    private func navigateBackToCollectionsRootIfNeeded(in app: XCUIApplication, isPad: Bool) {
        if isPad {
            ensureSidebarVisibleIfPad(in: app, isPad: true)
            return
        }
        let row = collectionRowElement(named: "Personal Library", in: app)
        if row.exists && row.isHittable {
            return
        }
        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        if backButton.waitForExistence(timeout: 3) && backButton.isHittable {
            backButton.tap()
        }
    }

    private func selectTab(named name: String, in app: XCUIApplication) {
        let tabBarButton = app.tabBars.buttons[name].firstMatch
        if tabBarButton.exists && tabBarButton.isHittable {
            tabBarButton.tap()
            return
        }
        // iPadOS floating top tab bar exposes tab items as buttons outside classic UITabBar
        let floatingTab = app.buttons[name].firstMatch
        if floatingTab.waitForExistence(timeout: 5) {
            floatingTab.tap()
        }
    }
}
