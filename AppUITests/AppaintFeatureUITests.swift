import XCTest

/// Quick checks of menus, dialogs and view options in the running app.
final class AppaintFeatureUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppaintUITesting", "YES", "-ApplePersistenceIgnoreState", "YES", "-theme", "light"]
        app.launch()
        XCTAssertTrue(canvas.waitForExistence(timeout: 15), "a blank document opens at launch")
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    // MARK: Helpers

    var canvas: XCUIElement { app.descendants(matching: .any)["canvas"].firstMatch }
    var canvasDescription: String { canvas.value as? String ?? "" }

    func element(_ label: String) -> XCUIElement { app.descendants(matching: .any)[label].firstMatch }

    func value(of label: String) -> String { element(label).value as? String ?? "" }

    /// The reading of a status bar item, e.g. "1152 × 648px" for "Canvas size".
    func status(_ label: String) -> String {
        let full = app.descendants(matching: .any)["status.\(label)"].firstMatch.label
        return full.components(separatedBy: ": ").dropFirst().joined(separator: ": ")
    }

    func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        canvas.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 32 + x + 0.5, dy: 32 + y + 0.5))
    }

    func waitFor(timeout: TimeInterval = 5, _ condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }

    func menu(_ bar: String, _ item: String) {
        app.menuBars.menuBarItems[bar].click()
        app.menuBars.menuItems[item].click()
    }

    /// Opens a menu, reports whether an item exists, and closes the menu again.
    func menuHasItem(_ bar: String, _ item: String) -> Bool {
        app.menuBars.menuBarItems[bar].click()
        let exists = app.menuBars.menuItems[item].waitForExistence(timeout: 2)
        app.typeKey(.escape, modifierFlags: [])
        return exists
    }

    func setCanvasSize(width: Int, height: Int) {
        app.typeKey("e", modifierFlags: .command)
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        for (label, value) in [("Width", width), ("Height", height)] {
            let field = sheet.textFields[label].firstMatch
            field.doubleClick()
            field.typeKey("a", modifierFlags: .command)
            field.typeText("\(value)\t")
        }
        sheet.buttons["OK"].click()
        XCTAssertTrue(waitFor { self.canvasDescription.hasPrefix("\(width) by \(height) pixels") }, canvasDescription)
        app.typeKey("0", modifierFlags: .command)
    }

    // MARK: Tests

    func testZoomCommandsAndStatusBar() {
        app.typeKey("0", modifierFlags: .command)
        XCTAssertTrue(waitFor { self.value(of: "Zoom level") == "100%" }, value(of: "Zoom level"))
        app.typeKey("=", modifierFlags: .command)
        XCTAssertTrue(waitFor { self.value(of: "Zoom level") == "200%" }, value(of: "Zoom level"))
        element("Zoom out").click()
        XCTAssertTrue(waitFor { self.value(of: "Zoom level") == "100%" }, "zoom out button")
        app.typeKey("9", modifierFlags: .command)
        XCTAssertTrue(waitFor { self.value(of: "Zoom level") != "100%" }, "fit to window")
        XCTAssertEqual(status("Canvas size"), "1152 × 648px")
        // Hovering the canvas reports the cursor position.
        app.typeKey("0", modifierFlags: .command)
        point(10, 20).hover()
        XCTAssertTrue(waitFor { self.status("Cursor position") == "10, 20px" }, status("Cursor position"))
    }

    func testRulersAndStatusBarToggle() {
        XCTAssertFalse(element("ruler.horizontal").exists)
        app.typeKey("r", modifierFlags: .command)
        XCTAssertTrue(element("ruler.horizontal").waitForExistence(timeout: 3))
        XCTAssertTrue(element("ruler.vertical").exists)
        app.typeKey("r", modifierFlags: .command)
        XCTAssertTrue(waitFor { !self.element("ruler.horizontal").exists })
        app.typeKey("/", modifierFlags: .command)
        XCTAssertTrue(waitFor { !self.element("Status bar").exists }, "status bar hides")
        app.typeKey("/", modifierFlags: .command)
        XCTAssertTrue(element("Status bar").waitForExistence(timeout: 3), "status bar shows")
        // Gridlines toggle without disturbing the document.
        app.typeKey("'", modifierFlags: .command)
        app.typeKey("'", modifierFlags: .command)
        XCTAssertTrue(canvasDescription.hasPrefix("1152 by 648"))
    }

    func testRotateCropAndResizeDialog() {
        setCanvasSize(width: 300, height: 200)
        menu("Image", "Rotate Right 90°")
        XCTAssertTrue(waitFor { self.canvasDescription.hasPrefix("200 by 300 pixels") }, canvasDescription)
        menu("Image", "Flip Horizontal")
        app.typeKey("z", modifierFlags: .command)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor { self.canvasDescription.hasPrefix("300 by 200 pixels") }, "undo restores the rotation")

        // Select a 100 × 50 rectangle and crop to it.
        app.buttons["Select (Rectangle)"].firstMatch.click()
        point(10, 10).press(forDuration: 0.1, thenDragTo: point(110, 60))
        XCTAssertTrue(waitFor { self.status("Selection size") == "100 × 50px" }, status("Selection size"))
        app.typeKey("x", modifierFlags: [.command, .shift])
        XCTAssertTrue(waitFor { self.canvasDescription.hasPrefix("100 by 50 pixels") }, canvasDescription)

        // Resize to 200% with the Resize and skew dialog.
        app.typeKey("r", modifierFlags: [.command, .shift])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        let field = sheet.textFields["Horizontal"].firstMatch
        field.doubleClick()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("200\t")
        sheet.buttons["OK"].click()
        XCTAssertTrue(waitFor { self.canvasDescription.hasPrefix("200 by 100 pixels") }, canvasDescription)
    }

    func testTextToolCommitsToHistory() {
        app.typeKey("0", modifierFlags: .command)
        app.clickToolbarControl("Text")
        point(40, 40).press(forDuration: 0.1, thenDragTo: point(300, 120))
        let box = app.textViews.firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 3), "text box appears")
        // The contextual Text group offers formatting while editing.
        let bold = app.descendants(matching: .any)["Bold"].firstMatch
        XCTAssertTrue(bold.exists, "text options group")
        XCTAssertTrue(app.popUpButtons["Font"].exists && app.popUpButtons["Font size"].exists && app.radioGroups["Alignment"].exists)
        bold.click()
        saveWindowScreenshot("text-options")
        box.click()
        app.typeText("Hello")
        XCTAssertTrue(waitFor { (box.value as? String) == "Hello" }, "typing goes into the box")
        // Switching tools commits the text, as in Paint (independent of screen size).
        app.clickToolbarControl("Pencil")
        let committed = waitFor(timeout: 15) { self.menuHasItem("Edit", "Undo Text") }
        if !committed {
            app.menuBars.menuBarItems["Edit"].click()
            let titles = app.menuBars.menuItems.allElementsBoundByIndex.map(\.title).filter { $0.hasPrefix("Undo") || $0.hasPrefix("Redo") }
            print("Edit menu: \(titles); canvas: \(canvasDescription); window: \(app.windows.firstMatch.frame)")
            app.typeKey(.escape, modifierFlags: [])
        }
        XCTAssertTrue(committed, "text committed as one undo step")
    }

    func testSavingCommitsOpenTextBox() {
        app.typeKey("0", modifierFlags: .command)
        app.clickToolbarControl("Text")
        point(40, 40).press(forDuration: 0.1, thenDragTo: point(300, 120))
        let box = app.textViews.firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 3), "text box appears")
        box.click()
        app.typeText("Saved")
        XCTAssertTrue(waitFor { (box.value as? String) == "Saved" })
        // ⌘S with the text box still open: the text goes into the picture before saving.
        app.typeKey("s", modifierFlags: .command)
        XCTAssertTrue(waitFor(timeout: 8) { self.app.sheets.count > 0 }, "Save panel")
        app.sheets.firstMatch.buttons["Cancel"].firstMatch.click()
        XCTAssertTrue(waitFor { self.app.sheets.count == 0 }, "save cancelled")
        XCTAssertTrue(waitFor(timeout: 10) { self.menuHasItem("Edit", "Undo Text") }, "text committed before saving")
    }

    func testEraserStrengthOption() {
        XCTAssertFalse(element("Eraser strength").exists, "only shown for the eraser")
        app.clickToolbarControl("Eraser")
        let slider = app.sliders["Eraser strength"].firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 3))
        slider.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertTrue(waitFor { (slider.normalizedSliderPosition) < 0.9 }, "strength changes")
        saveWindowScreenshot("eraser-options")
    }

    /// Saves a window screenshot to the runner's temporary folder for manual review.
    func saveWindowScreenshot(_ name: String) {
        let shot = app.windows.firstMatch.screenshot()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AppaintScreens/\(name).png")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? shot.pngRepresentation.write(to: url)
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        add(attachment)
    }

    func testCanvasResizeHandle() {
        setCanvasSize(width: 300, height: 200)
        // The bottom-right handle sits 4 points outside the canvas corner.
        point(303.5, 203.5).press(forDuration: 0.2, thenDragTo: point(403.5, 253.5))
        XCTAssertTrue(waitFor { self.canvasDescription.hasPrefix("400 by 250 pixels") }, canvasDescription)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor { self.canvasDescription.hasPrefix("300 by 200 pixels") }, "undo restores the size")
    }

    func testSettingsAboutAndPrintPanels() {
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows.matching(NSPredicate(format: "title CONTAINS[c] 'Settings' OR title CONTAINS[c] 'General'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Settings window")
        XCTAssertTrue(element("Default width in pixels").exists)
        app.typeKey("w", modifierFlags: .command)

        menu("Appaint", "About Appaint")
        XCTAssertTrue(waitFor { self.app.windows.count >= 2 || self.app.dialogs.count > 0 }, "About panel")
        app.typeKey("w", modifierFlags: .command)

        canvas.click()
        app.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(waitFor(timeout: 8) { self.app.sheets.count > 0 }, "Print panel")
        app.sheets.firstMatch.buttons["Cancel"].firstMatch.click()
        XCTAssertTrue(waitFor { self.app.sheets.count == 0 }, "print cancelled")
    }

    func testToolbarCollapsesOnNarrowWindow() {
        let window = app.windows.firstMatch
        // Widen the window as far as the screen allows. On a large screen that unfolds every
        // group; CI's 1024-point screen keeps the shapes folded.
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -2, dy: -2))
        corner.press(forDuration: 0.3, thenDragTo: corner.withOffset(CGVector(dx: 700, dy: 0)))
        let wide = app.buttons["Rectangle"].waitForExistence(timeout: 3)
        XCTAssertEqual(app.buttons["Shapes"].exists, !wide, "the shapes show either as a gallery or as a drop-down")
        // Drag the bottom-right corner to make the window as narrow as it goes.
        let wideCorner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -2, dy: -2))
        wideCorner.press(forDuration: 0.3, thenDragTo: wideCorner.withOffset(CGVector(dx: -1200, dy: 0)))
        XCTAssertTrue(app.buttons["Shapes"].waitForExistence(timeout: 5), "shapes fold into a drop-down")
        XCTAssertTrue(app.buttons["Colors"].exists, "the palette folds too")
        XCTAssertFalse(app.buttons["Rectangle"].exists)
        saveWindowScreenshot("toolbar-narrow")
        // The folded gallery still works.
        app.buttons["Shapes"].click()
        let rectangle = app.popovers.buttons["Rectangle"].firstMatch
        XCTAssertTrue(rectangle.waitForExistence(timeout: 3), "gallery in a popover")
        rectangle.click()
        app.typeKey(.escape, modifierFlags: [])
        guard wide else { return }
        // Widening the window again unfolds the groups.
        let narrowCorner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -2, dy: -2))
        narrowCorner.press(forDuration: 0.3, thenDragTo: narrowCorner.withOffset(CGVector(dx: 1200, dy: 0)))
        XCTAssertTrue(app.buttons["Rectangle"].waitForExistence(timeout: 5), "gallery unfolds in a wide window")
        XCTAssertFalse(app.buttons["Shapes"].exists)
    }

    func testEditColorsDialogSetsHex() {
        app.clickToolbarControl("Edit colors")
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Edit colors dialog")
        let hex = sheet.textFields["Hex color"].firstMatch
        hex.doubleClick()
        hex.typeKey("a", modifierFlags: .command)
        hex.typeText("123456\r")
        if sheet.exists, sheet.buttons["OK"].exists { sheet.buttons["OK"].click() }
        XCTAssertTrue(waitFor { self.app.toolbarHas("Color 1, #123456") }, "color 1 updated from the dialog")
    }

    func testSelectAllCopyPaste() {
        app.typeKey("a", modifierFlags: .command)
        XCTAssertTrue(waitFor { self.status("Selection size") == "1152 × 648px" }, status("Selection size"))
        app.typeKey("c", modifierFlags: .command)
        app.typeKey("d", modifierFlags: .command)
        XCTAssertTrue(waitFor { self.status("Selection size") == "none" }, "deselect")
        // Fill the canvas red so pasting the white copy actually changes pixels.
        app.typeKey("0", modifierFlags: .command)
        app.clickToolbarControl("Red")
        app.clickToolbarControl("Fill")
        point(5, 5).click()
        app.typeKey("v", modifierFlags: .command)
        XCTAssertTrue(waitFor { self.status("Selection size") == "1152 × 648px" }, "paste floats the pasteboard image")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitFor(timeout: 15) { self.menuHasItem("Edit", "Undo Paste") }, "committed paste is undoable")
    }

    func testLayersPanelAndExportPanel() {
        app.typeKey("l", modifierFlags: [.command, .option])
        XCTAssertTrue(element("Add layer").waitForExistence(timeout: 3), "layers panel")
        element("Add layer").click()
        XCTAssertTrue(waitFor { self.canvasDescription.contains("2 layers") })
        let listed = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Layer 2'")).firstMatch
        XCTAssertTrue(listed.waitForExistence(timeout: 3), "new layer listed")

        app.typeKey("e", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 5), "export panel")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitFor { self.app.sheets.count == 0 }, "export cancelled")
    }
}
