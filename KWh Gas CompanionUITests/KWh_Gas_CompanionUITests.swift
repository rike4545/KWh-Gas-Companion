//
//  KWh_Gas_CompanionUITests.swift
//  KWh Gas CompanionUITests
//
//  Created by Bryan on 6/29/25.
//

import XCTest

final class KWh_Gas_CompanionUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testMainTabsNavigate() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarding.v2.completed", "YES"]
        app.launch()

        let charging = app.tabBars.buttons["Charging"]
        XCTAssertTrue(charging.waitForExistence(timeout: 15))
        charging.tap()
        XCTAssertTrue(app.navigationBars["Charging"].waitForExistence(timeout: 15))
        let tools = app.tabBars.buttons["Tools"]
        tools.tap()
        XCTAssertTrue(app.navigationBars["Tools"].waitForExistence(timeout: 15))
        let home = app.tabBars.buttons["Home"]
        home.tap()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 15))
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
