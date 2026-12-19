import XCTest

/// Image > Remove background runs Apple's Vision subject lift on the active layer.
final class AppaintBackgroundRemovalUITests: XCTestCase {
    func testRemoveBackgroundOnDemoPicture() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppaintUITesting", "YES", "-AppaintDemo", "YES", "-ApplePersistenceIgnoreState", "YES", "-theme", "light"]
        app.launch()
        defer { app.terminate() }
        let canvas = app.descendants(matching: .any)["canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 15))
        // The demo draws for about two seconds and leaves Layer 2 active; work on the background.
        let deadline = Date().addingTimeInterval(10)
        while !((canvas.value as? String) ?? "").contains("2 layers"), Date() < deadline { sleep(1) }
        sleep(2)
        app.typeKey(.escape, modifierFlags: [])
        let background = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Background'")).firstMatch
        XCTAssertTrue(background.waitForExistence(timeout: 5), "layers panel lists the background")
        background.click()

        app.menuBars.menuBarItems["Image"].click()
        app.menuBars.menuItems["Remove Background"].click()

        // Either the subject is kept (an undoable step) or Appaint explains that none was found.
        var outcome = ""
        let end = Date().addingTimeInterval(30)
        while outcome.isEmpty && Date() < end {
            if app.sheets.firstMatch.exists || app.dialogs.firstMatch.exists || app.staticTexts["No subject found"].exists {
                outcome = "alert"
            } else {
                app.menuBars.menuBarItems["Edit"].click()
                if app.menuBars.menuItems["Undo Remove background"].waitForExistence(timeout: 1) { outcome = "removed" }
                app.typeKey(.escape, modifierFlags: [])
            }
            if outcome.isEmpty { sleep(1) }
        }
        print("Remove background outcome: \(outcome)")
        XCTAssertFalse(outcome.isEmpty, "background removal finished")
    }
}
