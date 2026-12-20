import CoreGraphics
import ImageIO
import XCTest

/// End-to-end flows through the real app: launch, draw, colors, fill, layers, undo and redo,
/// save, reopen, and a golden comparison of the saved file.
///
/// Requires macOS UI automation to be allowed for this user (on a fresh machine run
/// `sudo automationmodetool enable-automationmode-without-authentication` once, or accept
/// the password prompt when the tests start). GitHub's macOS runners allow it already.
final class AppaintUITests: XCTestCase {
    var app: XCUIApplication!

    /// Margin around the canvas inside the canvas view, in points (CanvasView.margin).
    let margin: CGFloat = 32

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppaintUITesting", "YES", "-ApplePersistenceIgnoreState", "YES", "-theme", "light"]
        app.launch()
        if !canvas.waitForExistence(timeout: 15) {
            print("Accessibility hierarchy:\n\(app.debugDescription)")
            XCTFail("a blank document opens at launch")
        }
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    // MARK: Helpers

    var canvas: XCUIElement { app.descendants(matching: .any)["canvas"].firstMatch }

    var canvasDescription: String { canvas.value as? String ?? "" }

    /// Screen coordinate of a canvas pixel at 100% zoom.
    func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        canvas.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: margin + x + 0.5, dy: margin + y + 0.5))
    }

    func drag(_ from: (CGFloat, CGFloat), _ to: (CGFloat, CGFloat)) {
        point(from.0, from.1).press(forDuration: 0.1, thenDragTo: point(to.0, to.1))
    }

    func click(_ x: CGFloat, _ y: CGFloat) {
        point(x, y).click()
    }

    func button(_ label: String) -> XCUIElement {
        app.buttons[label].firstMatch
    }

    /// Sets the canvas size through Image Properties (⌘E).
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
        app.typeKey("0", modifierFlags: .command)  // Actual size: 1 image pixel = 1 point.
    }

    func waitFor(timeout: TimeInterval = 5, _ condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }

    /// Navigates an open or save panel to `path` with Go to Folder (⇧⌘G).
    func goToPath(_ path: String) {
        app.typeKey("g", modifierFlags: [.command, .shift])
        sleep(1)
        app.typeText(path)
        app.typeKey(.return, modifierFlags: [])
        sleep(1)
    }

    var workDirectory: URL!

    func makeWorkDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("AppaintUITests-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    // MARK: Tests

    func testLaunchShowsPaintLayout() {
        XCTAssertTrue(canvasDescription.hasPrefix("1152 by 648 pixels, 1 layer"), canvasDescription)
        for label in ["Pencil", "Fill", "Text", "Eraser", "Color picker", "Magnifier", "Crop", "Layers"] {
            XCTAssertTrue(button(label).exists, "\(label) button")
        }
        // The colors group may be folded into a drop-down in the test window.
        for label in ["Color 1, #000000", "Color 2, #FFFFFF", "Edit colors"] {
            XCTAssertTrue(app.toolbarHas(label), "\(label) button")
        }
        XCTAssertTrue(app.descendants(matching: .any)["Status bar"].exists)
    }

    func testChangeColors() {
        app.clickToolbarControl("Red")
        XCTAssertTrue(waitFor { self.app.toolbarHas("Color 1, #ED1C24") }, "palette click sets color 1")
        // Make color 2 active, then pick blue for it.
        app.clickToolbarControl("Color 2, #FFFFFF")
        app.clickToolbarControl("Turquoise")
        XCTAssertTrue(waitFor { self.app.toolbarHas("Color 2, #00A2E8") }, "active slot receives the palette color")
        // X swaps the colors while the canvas has focus.
        click(5, 5)
        app.typeKey("x", modifierFlags: [])
        XCTAssertTrue(waitFor { self.app.toolbarHas("Color 1, #00A2E8") }, "X swaps")
    }

    func testAddLayerUndoRedo() {
        app.typeKey("n", modifierFlags: [.command, .shift])
        XCTAssertTrue(waitFor { self.canvasDescription.contains("2 layers, Layer 2 active") }, canvasDescription)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor { self.canvasDescription.contains("1 layer") }, "undo removes the layer")
        app.typeKey("z", modifierFlags: [.command, .shift])
        XCTAssertTrue(waitFor { self.canvasDescription.contains("2 layers") }, "redo restores it")
    }

    /// Draws a known picture with the mouse, saves it as PNG, compares it with the golden
    /// image, closes the window and reopens the file.
    func testDrawFillSaveReopenMatchesGolden() throws {
        let dir = try makeWorkDirectory()
        setCanvasSize(width: 240, height: 160)

        // Fill the white canvas with red.
        app.clickToolbarControl("Red")
        app.clickToolbarControl("Fill")
        click(10, 10)

        // A black rectangle outline, committed with Return.
        app.clickToolbarControl("Black")
        app.clickToolbarControl("Rectangle")
        drag((40, 30), (140, 110))
        app.typeKey(.return, modifierFlags: [])

        // A pencil line on a new layer.
        app.typeKey("n", modifierFlags: [.command, .shift])
        XCTAssertTrue(waitFor { self.canvasDescription.contains("2 layers") })
        app.clickToolbarControl("Pencil")
        drag((170, 20), (220, 140))

        // Undo the line, then redo it.
        app.typeKey("z", modifierFlags: .command)
        app.typeKey("z", modifierFlags: [.command, .shift])

        // Save as PNG.
        app.typeKey("s", modifierFlags: .command)
        let panel = app.sheets.firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "save panel")
        app.typeKey("a", modifierFlags: .command)
        app.typeText("flow")
        goToPath(dir.path)
        app.typeKey(.return, modifierFlags: [])
        let saved = dir.appendingPathComponent("flow.png")
        XCTAssertTrue(waitFor(timeout: 10) { FileManager.default.fileExists(atPath: saved.path) }, "file saved to \(saved.path)")
        sleep(1)

        try GoldenImage.assertMatches(contentsOf: saved, golden: "flow")

        // Close and reopen.
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(waitFor { !self.canvas.exists }, "window closed")
        app.typeKey("o", modifierFlags: .command)
        let openPanelShown = waitFor(timeout: 8) {
            self.app.sheets.count > 0 || self.app.dialogs.count > 0 || self.app.windows["Open"].exists
                || self.app.buttons["Open"].exists
        }
        if !openPanelShown { print("Accessibility hierarchy:\n\(app.debugDescription)") }
        XCTAssertTrue(openPanelShown, "open panel")
        goToPath(saved.path)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "document reopened")
        XCTAssertTrue(waitFor { self.canvasDescription.hasPrefix("240 by 160 pixels, 1 layer") }, canvasDescription)
        let titled = app.windows.matching(NSPredicate(format: "title CONTAINS 'flow'")).firstMatch
        XCTAssertTrue(titled.waitForExistence(timeout: 3), "window titled after the file")
    }
}

/// Compares an image file with `AppUITests/Golden/<name>.png`, which is bundled with the tests
/// (the sandboxed UI test runner can't read the source tree).
///
/// To re-record, run with `TEST_RUNNER_APPAINT_RECORD_GOLDEN=1` on the xcodebuild command line; the
/// image is written to the runner's temporary folder (the path is printed) for you to review and
/// copy into `AppUITests/Golden/`.
enum GoldenImage {
    private final class BundleToken {}

    static func assertMatches(
        contentsOf url: URL, golden name: String, tolerance: Int = 16, maxDifferingFraction: Double = 0.01,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        if ProcessInfo.processInfo.environment["APPAINT_RECORD_GOLDEN"] == "1" {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("AppaintGolden")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let out = dir.appendingPathComponent("\(name).png")
            try? FileManager.default.removeItem(at: out)
            try FileManager.default.copyItem(at: url, to: out)
            print("Recorded golden image at \(out.path)")
            return
        }
        let goldenURL = try XCTUnwrap(
            Bundle(for: BundleToken.self).url(forResource: name, withExtension: "png"), "missing golden \(name).png", file: file, line: line)
        let actual = try XCTUnwrap(pixels(of: url), "decode \(url.path)", file: file, line: line)
        let expected = try XCTUnwrap(pixels(of: goldenURL), "decode golden \(name).png", file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, file: file, line: line)
        guard actual.width == expected.width, actual.height == expected.height else { return }
        var differing = 0
        for i in stride(from: 0, to: actual.bytes.count, by: 4) {
            for c in 0..<4 where abs(Int(actual.bytes[i + c]) - Int(expected.bytes[i + c])) > tolerance {
                differing += 1
                break
            }
        }
        let fraction = Double(differing) / Double(actual.width * actual.height)
        XCTAssertLessThanOrEqual(fraction, maxDifferingFraction, "\(name): \(differing) pixels differ", file: file, line: line)
    }

    static func pixels(of url: URL) -> (width: Int, height: Int, bytes: [UInt8])? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = img.width, h = img.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ok = bytes.withUnsafeMutableBytes { buf -> Bool in
            guard
                let ctx = CGContext(
                    data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? (w, h, bytes) : nil
    }
}
