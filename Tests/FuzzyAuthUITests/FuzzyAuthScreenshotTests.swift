import XCTest

@MainActor
final class FuzzyAuthScreenshotTests: XCTestCase {
    func testGenerateAppStoreScreenshots() throws {
        guard Bundle.main.bundlePath.contains("FuzzyAuthUITests-Runner.app") else {
            throw XCTSkip("Run screenshot capture from the FuzzyAuth iOS UI-test scheme.")
        }

        let outputDirectory = ProcessInfo.processInfo.environment["FUZZY_AUTH_SCREENSHOT_DIR"]
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("fuzzy-auth-app-store-screenshots")
                .path

        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-state", "--screenshot-demo"]
        app.launch()

        waitForDashboard(app)
        capture("01-dashboard", outputDirectory: outputDirectory)

        app.buttons["Other"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "authItem.")).firstMatch.waitForExistence(timeout: 5))
        capture("03-unfiled-codes", outputDirectory: outputDirectory)

        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["toolbar.add"].tap()
        XCTAssertTrue(app.buttons["scanner.close"].waitForExistence(timeout: 5))
        capture("04-qr-scanner", outputDirectory: outputDirectory)
    }

    private func waitForDashboard(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Authenticator"].waitForExistence(timeout: 5))
    }

    private func capture(_ name: String, outputDirectory: String) {
        let url = URL(fileURLWithPath: outputDirectory).appendingPathComponent("\(name).png")
        try? FileManager.default.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
    }
}
