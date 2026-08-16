import XCTest

@MainActor
final class FuzzyAuthUITests: XCTestCase {
    func testFirstLaunchShowsDashboard() throws {
        let app = try makeApp()
        app.launch()

        XCTAssertTrue(app.buttons["dashboard.allItems"].waitForExistence(timeout: 5))
    }

    func testAddAccountFlow() throws {
        let app = try makeApp()
        app.launch()
        waitForDashboard(app)
        let account = "add-\(UUID().uuidString.prefix(8))@example.com"

        app.buttons["toolbar.add"].tap()
        app.textFields["add.issuer"].tap()
        app.textFields["add.issuer"].typeText("Example")
        app.textFields["add.accountName"].tap()
        app.textFields["add.accountName"].typeText(account)
        app.textFields["add.secret"].tap()
        app.textFields["add.secret"].typeText("JBSWY3DPEHPK3PXP")
        app.buttons["add.save"].tap()

        XCTAssertTrue(app.buttons["dashboard.allItems"].waitForExistence(timeout: 5))
    }

    func testImportAccountFlow() throws {
        let app = try makeApp()
        app.launch()
        waitForDashboard(app)
        let account = "import-\(UUID().uuidString.prefix(8))@example.com"

        app.buttons["toolbar.import"].tap()
        app.textViews["import.payload"].tap()
        app.textViews["import.payload"].typeText("otpauth://totp/Example:\(account)?secret=JBSWY3DPEHPK3PXP&issuer=Example")
        app.buttons["import.preview"].tap()
        app.buttons["import.confirm"].tap()
        app.swipeUp()

        XCTAssertTrue(app.staticTexts["import.summary"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["import.summary"].label, "Imported 1, skipped 0, failed 0")
    }

    func testEmptyFolderShowsMessage() throws {
        let app = try makeApp()
        app.launch()
        waitForDashboard(app)
        let folderName = "Empty \(UUID().uuidString.prefix(6))"

        app.buttons["dashboard.newFolder"].tap()
        app.textFields["Folder name"].tap()
        app.textFields["Folder name"].typeText(folderName)
        app.buttons["Save"].tap()

        XCTAssertTrue(app.buttons[folderName].waitForExistence(timeout: 5))
        app.buttons[folderName].tap()

        XCTAssertTrue(app.staticTexts["itemList.empty"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["itemList.empty"].label, "No items in this folder yet.")
    }

    func testSettingsButtonOpensSettings() throws {
        let app = try makeApp()
        app.launch()
        XCTAssertTrue(app.buttons["toolbar.settings"].waitForExistence(timeout: 5))
        app.buttons["toolbar.settings"].tap()

        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    private func makeApp() throws -> XCUIApplication {
        continueAfterFailure = false
        guard Bundle.main.bundlePath.contains("FuzzyAuthUITests-Runner.app") else {
            throw XCTSkip("Run these flows from the FuzzyAuth iOS UI-test scheme.")
        }
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-state"]
        return app
    }

    private func waitForDashboard(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["dashboard.allItems"].waitForExistence(timeout: 5))
    }

    private func addSampleAccount(in app: XCUIApplication) {
        let account = "sample-\(UUID().uuidString.prefix(8))@example.com"
        app.buttons["toolbar.add"].tap()
        app.textFields["add.issuer"].tap()
        app.textFields["add.issuer"].typeText("Example")
        app.textFields["add.accountName"].tap()
        app.textFields["add.accountName"].typeText(account)
        app.textFields["add.secret"].tap()
        app.textFields["add.secret"].typeText("JBSWY3DPEHPK3PXP")
        app.buttons["add.save"].tap()
        XCTAssertTrue(app.buttons["dashboard.allItems"].waitForExistence(timeout: 5))
    }
}
