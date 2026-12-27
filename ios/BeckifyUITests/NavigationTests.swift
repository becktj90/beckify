import XCTest

final class NavigationTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments += ["-skipLaunchSplash"]
        app.launch()
    }

    func testSwipeBackFromToolReturnsToShelfBeforeHome() {
        let shelf = element("shelfCard.jobsite")
        reveal(shelf)
        shelf.tap()
        XCTAssertTrue(app.navigationBars["Jobsite"].waitForExistence(timeout: 5))

        let tool = element("toolTile.voltageDrop")
        XCTAssertTrue(tool.waitForExistence(timeout: 5))
        openTool("voltageDrop", from: tool)
        XCTAssertTrue(toolToolbar("voltageDrop").isHittable)
        XCTAssertFalse(app.navigationBars["Jobsite"].exists)

        swipeBack()
        XCTAssertTrue(app.navigationBars["Jobsite"].waitForExistence(timeout: 5))
        XCTAssertTrue(tool.isHittable)
        XCTAssertFalse(element("homeAreaPicker").isHittable)

        swipeBack()
        XCTAssertTrue(element("homeAreaPicker").waitForExistence(timeout: 5))
        XCTAssertTrue(element("homeAreaPicker").isHittable)
    }

    func testSwipeBackFromRelatedToolReturnsToPreviousToolThenShelf() {
        let shelf = element("shelfCard.jobsite")
        reveal(shelf)
        shelf.tap()
        let tool = element("toolTile.voltageDrop")
        XCTAssertTrue(tool.waitForExistence(timeout: 5))
        tool.tap()
        let related = app.buttons["Open related tool Wire Size & Ampacity"]
        reveal(related)
        related.tap()
        XCTAssertTrue(toolToolbar("wireAmpacity").waitForExistence(timeout: 5))
        XCTAssertTrue(toolToolbar("wireAmpacity").isHittable)

        swipeBack()
        XCTAssertTrue(toolToolbar("voltageDrop").waitForExistence(timeout: 5))
        XCTAssertTrue(toolToolbar("voltageDrop").isHittable)
        XCTAssertFalse(app.navigationBars["Jobsite"].exists)
        swipeBack()
        XCTAssertTrue(app.navigationBars["Jobsite"].waitForExistence(timeout: 5))
    }

    func testCancelledSwipeAndPinChangeKeepOnePageHistory() {
        let shelf = element("shelfCard.jobsite")
        reveal(shelf)
        shelf.tap()
        let tool = element("toolTile.voltageDrop")
        XCTAssertTrue(tool.waitForExistence(timeout: 5))
        openTool("voltageDrop", from: tool)

        let pin = app.buttons.matching(NSPredicate(
            format: "label == %@ OR label == %@",
            "Unpin Voltage Drop from home", "Pin Voltage Drop to home"
        )).firstMatch
        pin.tap()
        pin.tap()

        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5))
        start.press(forDuration: 0, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 1)
        XCTAssertTrue(toolToolbar("voltageDrop").isHittable)
        XCTAssertFalse(app.navigationBars["Jobsite"].exists)

        swipeBack()
        XCTAssertTrue(app.navigationBars["Jobsite"].waitForExistence(timeout: 5))
        XCTAssertTrue(tool.isHittable)
        app.navigationBars["Jobsite"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(element("homeAreaPicker").waitForExistence(timeout: 5))
        XCTAssertTrue(element("homeAreaPicker").isHittable)
    }

    /// A tap that lands while the shelf is still sliding in is ignored, which a
    /// slow CI simulator hits now and then. Tap once more only if the tile is still there.
    private func openTool(_ toolID: String, from tile: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        tile.tap()
        if !toolToolbar(toolID).waitForExistence(timeout: 10), tile.exists, tile.isHittable {
            tile.tap()
        }
        XCTAssertTrue(toolToolbar(toolID).waitForExistence(timeout: 10), file: file, line: line)
    }

    private func toolToolbar(_ toolID: String) -> XCUIElement {
        app.buttons.matching(identifier: "howItWorksToolbar." + toolID).firstMatch
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func reveal(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<12 {
            if target.exists && target.isHittable { return }
            app.swipeUp()
        }
        XCTFail("Could not reach \(target)", file: file, line: line)
    }

    private func swipeBack() {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        // Start inside the screen-edge region so the first touch reaches the window.
        start.press(forDuration: 0.05, thenDragTo: end)
    }
}

/// #491: a Field tool stays usable at the largest accessibility text size. Calculate must be on screen
/// and hittable, and Reset / Example must be reachable by scrolling. Runs in the navigation CI job on
/// the iPhone 16 simulator (393 pt wide), so CI does not cover the 320–375 pt compact widths; for those,
/// run it by hand on a Mac, e.g.
/// `xcodebuild -project ios/Beckify.xcodeproj -scheme Beckify -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation)' CODE_SIGNING_ALLOWED=NO test -only-testing:BeckifyUITests/LargeTextLayoutTests`.
final class LargeTextLayoutTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments += [
            "-skipLaunchSplash",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
    }

    func testVoltageDropPrimaryActionsStayReachableAtLargestText() {
        let shelf = element("shelfCard.jobsite")
        reveal(shelf)
        shelf.tap()
        let tool = element("toolTile.voltageDrop")
        reveal(tool)
        tool.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "howItWorksToolbar.voltageDrop").firstMatch.waitForExistence(timeout: 5))

        // ToolScaffold hoists Calculate into `StickyCalculateBar`, whose outer identifier
        // ("stickyCalculateBar") overrides the inner "calculateButton"; accept either.
        let calculate = app.buttons
            .matching(NSPredicate(format: "identifier IN %@", ["stickyCalculateBar", "calculateButton"]))
            .firstMatch
        XCTAssertTrue(calculate.waitForExistence(timeout: 5), "sticky Calculate is missing at AX XXXL")
        XCTAssertTrue(calculate.isHittable, "sticky Calculate is clipped at AX XXXL")

        let example = app.buttons.matching(identifier: "exampleButton").firstMatch
        reveal(example)
        example.tap()
        XCTAssertTrue(calculate.isHittable, "Calculate must stay hittable after loading the example")
        calculate.tap()
        XCTAssertTrue(element("stickyAnswerBar").waitForExistence(timeout: 5), "answer bar did not appear")
        XCTAssertTrue(calculate.isHittable, "the answer bar must not push Calculate off screen")

        // Reset sits above Example when stacked, so search back up the form.
        reveal(app.buttons.matching(identifier: "resetButton").firstMatch, scrollingUp: true)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func reveal(_ target: XCUIElement, scrollingUp: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<20 {
            if target.exists && target.isHittable { return }
            if scrollingUp { app.swipeDown() } else { app.swipeUp() }
        }
        XCTFail("Could not reach \(target)", file: file, line: line)
    }
}

/// Uses the same in-memory fixtures as the standalone dashboard. No live
/// sensors, permission prompts or writes to the real trip journal.
final class DriveTripTests: XCTestCase {
    private let app = XCUIApplication()

    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func openDrive(_ fixture: String) {
        continueAfterFailure = false
        app.launchArguments = ["-skipLaunchSplash", "-BeckifyDriveFixture", fixture]
        app.launch()
        let drive = app.tabBars.buttons["Drive"]
        XCTAssertTrue(drive.waitForExistence(timeout: 10))
        drive.tap()
        XCTAssertTrue(app.buttons["drive.trips"].waitForExistence(timeout: 5))
    }

    func testDeniedLocationStillOffersSettingsAndTrips() {
        openDrive("noAdapter")
        XCTAssertTrue(app.buttons["Enable in Settings"].waitForExistence(timeout: 5))
        capture("Location setup")
        app.buttons["drive.trips"].tap()
        XCTAssertTrue(app.navigationBars["Trips"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["drive.saveTrip"].exists)
    }

    func testBatteryReportOpensFromTheCapacityCard() {
        openDrive("fullBolt")
        let open = app.buttons["drive.batteryReport"]
        for _ in 0..<14 {
            if open.exists && open.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(open.isHittable)
        capture("Capacity card")
        open.tap()
        XCTAssertTrue(app.navigationBars["Battery report"].waitForExistence(timeout: 5), "the report did not open")
        // The sample's last reading: 163.24 Ah at 350 V is 57.1 of 65 kWh.
        XCTAssertTrue(app.staticTexts["About 88% of its published size"].exists, "wrong or missing headline")
        capture("Battery report")
    }

    /// The reply a car would send, through the real decoder.
    func testTroubleCodesAreExplainedOnTheAdapterScreen() {
        continueAfterFailure = false
        app.launchArguments = [
            "-skipLaunchSplash", "-beckify.drive.profile", "generic", "-beckify.drive.askedForCar", "YES",
            "-BeckifyDriveTroubleSample", "4302030004 57",
        ]
        app.launch()
        let drive = app.tabBars.buttons["Drive"]
        XCTAssertTrue(drive.waitForExistence(timeout: 10))
        drive.tap()
        let adapter = app.buttons["Adapter"]
        XCTAssertTrue(adapter.waitForExistence(timeout: 10), "no Adapter button")
        adapter.tap()
        XCTAssertTrue(app.navigationBars["Adapter"].waitForExistence(timeout: 5), "the Adapter screen did not open")
        let misfire = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Several cylinders are misfiring'")).firstMatch
        for _ in 0..<5 {
            if misfire.exists && misfire.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(misfire.isHittable, "the misfire is not explained")
        app.swipeUp()
        capture("Trouble codes")
    }

    func testSaveAndReopenTrip() {
        openDrive("genericEV")
        app.buttons["drive.trips"].tap()
        XCTAssertTrue(app.navigationBars["Trips"].waitForExistence(timeout: 5))
        let save = app.buttons["drive.saveTrip"]
        for _ in 0..<4 {
            if save.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(save.isHittable)
        let score = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'out of 100, Professional chauffeur'")).firstMatch
        XCTAssertTrue(score.exists, "the ride has no driver score")
        capture("Trip review")
        save.tap()
        XCTAssertTrue(app.navigationBars["Trip"].waitForExistence(timeout: 5))
        app.navigationBars["Trip"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Trips"].waitForExistence(timeout: 5))
        XCTAssertFalse(save.exists)
        let saved = app.buttons["drive.savedTrip"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.tap()
        XCTAssertTrue(app.navigationBars["Trip"].waitForExistence(timeout: 5))
        XCTAssertTrue(score.waitForExistence(timeout: 5), "the saved trip lost its driver score")
        capture("Saved trip")
    }
}

/// A new install must be asked for its car, not shown somebody else's.
final class NewDriverTests: XCTestCase {
    private let app = XCUIApplication()

    func testANewDriverIsAskedForTheirCar() {
        continueAfterFailure = false
        // Launch arguments outrank saved settings, so this is a new install
        // however the simulator was used before.
        app.launchArguments = [
            "-skipLaunchSplash",
            "-beckify.drive.profile", "",
            "-beckify.drive.vehicleSelection.v1", "",
            "-beckify.drive.askedForCar", "NO",
        ]
        app.launch()
        let drive = app.tabBars.buttons["Drive"]
        XCTAssertTrue(drive.waitForExistence(timeout: 10))
        drive.tap()

        let picker = app.navigationBars["Choose your car"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10), "a new driver was not asked for a car")
        capture("Asked for a car")
        picker.buttons["Not now"].tap()

        let card = app.buttons["drive.chooseCar"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Bolt EUV"].exists)
        XCTAssertFalse(app.staticTexts["Bolt EV"].exists)
        capture("No car yet")

        card.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let car = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mach-E'")).firstMatch
        for _ in 0..<8 where !(car.exists && car.isHittable) { app.swipeUp() }
        car.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "still asking after a car was chosen")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Adapter:' AND label CONTAINS 'Mach-E'")).firstMatch.exists, "Drive does not name the chosen car")
        capture("Car chosen")
    }

    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}

final class WorkspaceTests: XCTestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["-skipLaunchSplash", "-BeckifyDriveFixture", "noAdapter"]
        app.launch()
    }
    private func shot(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }
    func testTypedJobFillsTool() {
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("voltage drop 20a 120v 150ft 1ph")
        let card = app.buttons["quickStart"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        shot("Quick entry")
        card.tap()
        XCTAssertTrue(app.buttons["howItWorksToolbar.voltageDrop"].firstMatch.waitForExistence(timeout: 5))
        shot("Quick entry result")
    }

    /// Crew Talk’s words go to outside AI services, so it asks before the first one is sent.
    /// The answer here is no, so this test never sends anything.
    func testCrewTalkAsksBeforeSendingWords() {
        // Launch arguments outrank saved settings, so this is someone who was never asked.
        app.launchArguments = ["-skipLaunchSplash", "-beckify.crewTalk.onlineTranslation", ""]
        app.launch()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("crew talk")
        let tool = app.descendants(matching: .any)["search.spanishTranslator"].firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 5))
        tool.tap()

        let line = app.descendants(matching: .any)["spanishTranslator.composer"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        line.tap()
        line.typeText("Turn off the breaker")
        app.buttons["Translate"].firstMatch.tap()

        let question = app.alerts["Allow online translation?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5), "Crew Talk did not ask first")
        let words = question.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
        for name in ["api.beckify.com", "OpenAI", "ElevenLabs"] {
            XCTAssertTrue(words.contains(name), "the question does not name \(name)")
        }
        shot("Crew Talk asks first")
        question.buttons["Don’t Allow"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        shot("Crew Talk without online translation")
    }

    func testHomeAndWorkCanBeSetFromTheMap() {
        app.launchArguments = ["-skipLaunchSplash", "-beckify.drive.askedForCar", "YES"]
        app.launch()
        app.tabBars.buttons["Map"].tap()
        let search = app.buttons["Search for a destination"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        let home = app.descendants(matching: .any)["map.saved.Home"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["map.saved.Work"].firstMatch.exists)
        shot("Saved places")
        home.tap()
        XCTAssertTrue(app.navigationBars["Set Home"].waitForExistence(timeout: 5))
        app.navigationBars["Set Home"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Where to?"].waitForExistence(timeout: 5))
    }

    func testFavoritesCanAddTools() {
        app.tabBars.buttons["Favorites"].tap()
        app.buttons["addFavorite"].tap()
        XCTAssertTrue(app.navigationBars["Add favorites"].waitForExistence(timeout: 5))
        shot("Add favorites")
    }

    func testMainSurfaces() {
        XCTAssertTrue(app.tabBars.buttons["Toolbox"].waitForExistence(timeout: 10))
        shot("Home")
        for tab in ["Favorites", "Jobs"] {
            app.tabBars.buttons[tab].tap()
            shot(tab)
        }
        app.buttons["settingsButton"].tap()
        shot("Settings")
    }
}
