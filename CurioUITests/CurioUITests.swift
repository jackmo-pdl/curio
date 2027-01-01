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
        if !app.launchArguments.contains("-FASTLANE_SNAPSHOT") {
            app.launchArguments += ["-FASTLANE_SNAPSHOT", "YES", "-ui_testing"]
        }
        app.launch()

        ensureSidebarVisibleIfPad(in: app, isPad: isPad)

        // 1. Hero Workspace (4-tab Collections Home on iPhone / 3-column SplitView on iPad)
        let placesRow = collectionRowElement(named: "Places to Try", in: app)
        XCTAssertTrue(placesRow.waitForExistence(timeout: 15), "Expected showcase collections to load")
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

        // 4. Optical Barcode Auto-Fill Scanner
        navigateBackToCollectionsRootIfNeeded(in: app, isPad: isPad)
        openCollection(named: "Wishlist & Gift Ideas", in: app, isPad: isPad)

        let wishlistOptionsButton = app.buttons["Collection Options"].firstMatch
        XCTAssertTrue(wishlistOptionsButton.waitForExistence(timeout: 5), "Expected Collection Options menu button")
        wishlistOptionsButton.tap()

        let scanBarcodeButton = app.buttons["Scan Barcode"].firstMatch
        XCTAssertTrue(scanBarcodeButton.waitForExistence(timeout: 5), "Expected Scan Barcode menu action")
        scanBarcodeButton.tap()

        let cancelScannerButton = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancelScannerButton.waitForExistence(timeout: 5), "Expected Barcode Scanner sheet")
        snapshot("04_Barcode_Scanner")
        cancelScannerButton.tap()
        _ = cancelScannerButton.waitForNonExistence(timeout: 4)
        navigateBackToCollectionsRootIfNeeded(in: app, isPad: isPad)

        // 5. Post-Quantum QR Sync Hub (Paired with Studio MacBook Pro)
        selectTab(named: "Sync", in: app)
        XCTAssertTrue(app.staticTexts["Scan QR Code"].firstMatch.waitForExistence(timeout: 5))
        snapshot("05_QR_Sync")

        // 6. Zero-Cloud Privacy & Face ID Vault Settings
        selectTab(named: "Settings", in: app)
        let privacyRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Privacy & Security'")).firstMatch
        if privacyRow.waitForExistence(timeout: 5) {
            if !privacyRow.isHittable && app.collectionViews.firstMatch.exists {
                app.collectionViews.firstMatch.swipeUp()
            }
            privacyRow.tap()
        } else {
            let privacyText = app.staticTexts["Privacy & Security"].firstMatch
            XCTAssertTrue(privacyText.waitForExistence(timeout: 5))
            privacyText.tap()
        }
        XCTAssertTrue(app.switches["Offline Mode"].firstMatch.waitForExistence(timeout: 5))
        snapshot("06_Privacy_Security")
    }

    func testSeparatedSearchTabAndRecencyCards() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        guard !isPad else { return }

        let app = XCUIApplication()
        app.launchArguments += ["-FASTLANE_SNAPSHOT", "YES", "-ui_testing"]
        app.launch()

        let homeTab = app.tabBars.buttons["Home"].firstMatch
        let collectionsTab = app.tabBars.buttons["Collections"].firstMatch
        let notesTab = app.tabBars.buttons["Notes"].firstMatch
        let barcodesTab = app.tabBars.buttons["Barcodes"].firstMatch
        let searchTab = app.tabBars.buttons["Search"].firstMatch
        XCTAssertTrue(homeTab.waitForExistence(timeout: 15))
        XCTAssertTrue(collectionsTab.waitForExistence(timeout: 5))
        XCTAssertTrue(notesTab.waitForExistence(timeout: 5))
        XCTAssertTrue(barcodesTab.waitForExistence(timeout: 5))
        XCTAssertTrue(searchTab.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(
            searchTab.frame.minX,
            barcodesTab.frame.maxX,
            "Expected Search button to be visually separated to the right of the main 4-tab group"
        )

        searchTab.tap()

        XCTAssertTrue(app.navigationBars["Search"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Expected keyboard to remain closed on initial Search tab open")
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5), "Expected Search field to be visible")

        let colCards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'searchCard.collection.'"))
        let docCards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'searchCard.document.'"))
        XCTAssertTrue(colCards.firstMatch.waitForExistence(timeout: 5), "Expected collection cards in Search recency grid")
        XCTAssertGreaterThan(docCards.count, 0, "Expected document cards in unified Search recency grid")

        let card0 = colCards.element(boundBy: 0)
        let card1 = colCards.element(boundBy: 1)
        if card0.exists && card1.exists {
            XCTAssertLessThan(abs(card0.frame.minY - card1.frame.minY), 4, "Expected 2-column side-by-side card row")
            XCTAssertGreaterThan(card1.frame.minX, card0.frame.minX)
        }

        // Verify live search filtering works when tapping the search bar
        searchField.tap()
        searchField.typeText("Rigatoni")
        let filteredDoc = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rigatoni'")).firstMatch
        XCTAssertTrue(filteredDoc.waitForExistence(timeout: 5), "Expected matching document card when filtering Search")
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
        let row = collectionRowElement(named: "Places to Try", in: app)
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
        let row = collectionRowElement(named: "Places to Try", in: app)
        if row.exists && row.isHittable {
            return
        }
        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        if backButton.waitForExistence(timeout: 3) && backButton.isHittable {
            backButton.tap()
        }
    }

    private func selectTab(named name: String, in app: XCUIApplication) {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            ensureSidebarVisibleIfPad(in: app, isPad: true)
        } else if name == "Sync" || name == "Settings" {
            let doneButton = app.navigationBars.buttons["Done"].firstMatch
            if doneButton.exists && doneButton.isHittable {
                doneButton.tap()
                _ = doneButton.waitForNonExistence(timeout: 3)
            }
            selectTab(named: "Home", in: app)
            let topBarID = name == "Sync" ? "curio.home.syncStatusPill" : "curio.home.settingsButton"
            let topButton = app.buttons[topBarID].firstMatch
            if topButton.waitForExistence(timeout: 5) {
                topButton.tap()
            }
            return
        }

        let tabBarButton = app.tabBars.buttons[name].firstMatch
        if tabBarButton.waitForExistence(timeout: 1.5) && tabBarButton.isHittable {
            tabBarButton.tap()
            return
        }

        // Expand iOS 26 minimized tab bar (.tabBarMinimizeBehavior(.onScrollDown)) if collapsed after scrolling
        if !isPad && app.tabBars.firstMatch.exists {
            if app.collectionViews.firstMatch.exists {
                app.collectionViews.firstMatch.swipeDown()
            }
            if tabBarButton.waitForExistence(timeout: 1.5) && tabBarButton.isHittable {
                tabBarButton.tap()
                return
            }
            let collapsedActivePill = app.tabBars.buttons.element(boundBy: 0)
            if collapsedActivePill.exists && collapsedActivePill.isHittable {
                collapsedActivePill.tap()
            }
            if tabBarButton.waitForExistence(timeout: 2.5) && tabBarButton.isHittable {
                tabBarButton.tap()
                return
            }
        }

        // iPadOS sidebar / floating top tab bar exposes tab items as buttons outside classic UITabBar
        let floatingTab = app.buttons[name].firstMatch
        if floatingTab.waitForExistence(timeout: 5) {
            floatingTab.tap()
        }
    }
}
