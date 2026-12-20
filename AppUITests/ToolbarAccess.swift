import XCTest

extension XCUIApplication {
    /// Drop-downs the adaptive toolbar folds groups into on narrow windows, in folding order.
    static let foldedToolbarGroups = ["Shapes", "Colors", "Image", "Tools"]

    /// A toolbar control by accessibility label, wherever it is. UI tests run in a window
    /// sized for CI's small screen, where some groups are folded: this opens the drop-down
    /// holding the control and returns the control inside the popover.
    func toolbarControl(_ label: String) -> XCUIElement {
        // Buttons in the document window only: the menu bar has a Window > Fill item, and the
        // shapes' Fill style is a pop-up menu.
        let direct = windows.firstMatch.buttons[label].firstMatch
        if direct.exists, direct.isHittable { return direct }
        for group in Self.foldedToolbarGroups {
            let toggle = buttons[group].firstMatch
            guard toggle.exists else { continue }
            toggle.click()
            let inside = popovers.buttons[label].firstMatch
            if inside.waitForExistence(timeout: 2) { return inside }
            typeKey(.escape, modifierFlags: [])
        }
        return direct
    }

    /// Clicks a toolbar control (see `toolbarControl`) and closes the popover it was in,
    /// unless the click opened a sheet (Escape would cancel that instead).
    func clickToolbarControl(_ label: String) {
        let control = toolbarControl(label)
        let fromPopover = popovers.count > 0
        control.click()
        if fromPopover, sheets.count == 0, popovers.count > 0 { typeKey(.escape, modifierFlags: []) }
    }

    /// Whether the toolbar shows a control with this label, folded or not. Leaves no popover open.
    func toolbarHas(_ label: String) -> Bool {
        let found = toolbarControl(label).exists
        if popovers.count > 0 { typeKey(.escape, modifierFlags: []) }
        return found
    }
}
