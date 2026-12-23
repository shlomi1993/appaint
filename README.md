<p align="center">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" alt="Appaint icon" width="80">
</p>

<h1 align="center">Appaint</h1>

<p align="center">
  <b>A native Mac paint app inspired by Windows 11 Paint.</b><br>
  Layers, transparency, dark mode and the compact toolbar, in Swift, SwiftUI and AppKit.
</p>

<p align="center">
  <a href="https://github.com/shlomi1993/appaint/releases/latest/download/Appaint.dmg">
    <img src="https://img.shields.io/badge/Download_for_macOS-Appaint.dmg-0A84FF?style=for-the-badge" alt="Download Appaint.dmg for macOS" height="48">
  </a>
</p>

<p align="center">
  <a href="https://github.com/shlomi1993/appaint/releases/latest"><img src="https://img.shields.io/github/v/release/shlomi1993/appaint?style=flat-square&label=latest&color=0A84FF" alt="Latest release"></a>
  <a href="https://github.com/shlomi1993/appaint/releases"><img src="https://img.shields.io/github/downloads/shlomi1993/appaint/total?style=flat-square&label=downloads&color=0A84FF" alt="Total downloads"></a>
  <a href="https://github.com/shlomi1993/appaint/actions/workflows/ci.yml"><img src="https://github.com/shlomi1993/appaint/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status"></a>
  <a href="#build-and-run"><img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square" alt="Swift 5.9 or later"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/shlomi1993/appaint?style=flat-square&color=555" alt="MIT license"></a>
  <a href="docs/prompt.md"><img src="https://img.shields.io/badge/built_with-Claude_Code-D97757?style=flat-square" alt="Built with Claude Code"></a>
</p>

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/appaint-light.png" alt="Appaint in light mode: the toolbar, a picture on the canvas, and the status bar"><br><sub>☀️ Light mode</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/appaint-dark.png" alt="Appaint in dark mode: the toolbar, a picture on the canvas, the layers panel and the status bar"><br><sub>🌙 Dark mode</sub></td>
  </tr>
</table>

<p align="center"><sub>Both screenshots were drawn by the app itself.</sub></p>

Appaint was built end to end by Claude Code from [this prompt](docs/prompt.md).

## Highlights

<table>
  <tr>
    <td width="33%" valign="top"><b>🖌️ Every Paint tool</b><br>Pencil, 9 brushes, fill, text, eraser, color picker and magnifier. Brushes respond to tablet pressure.</td>
    <td width="33%" valign="top"><b>🔷 23 shapes</b><br>Editable until you commit them: move, resize and rotate, with 7 outline and fill styles.</td>
    <td width="33%" valign="top"><b>🗂️ Layers</b><br>Add, reorder, hide, rename, set opacity, merge and flatten, with undo for everything.</td>
  </tr>
  <tr>
    <td valign="top"><b>✂️ Selections</b><br>Rectangle and free-form, transparent selection, resize handles, ⌥-drag to duplicate.</td>
    <td valign="top"><b>🪄 Remove Background</b><br>One click, on device, using Apple's Vision subject lift. No cloud.</td>
    <td valign="top"><b>🌗 At home on macOS</b><br>Light and dark mode, macOS shortcuts, tabs, Settings, VoiceOver labels, App Sandbox.</td>
  </tr>
  <tr>
    <td valign="top"><b>📐 Canvas and view</b><br>Drag to resize, crop, rotate, flip, skew; zoom 12.5%–1600%, rulers, gridlines, status bar.</td>
    <td valign="top"><b>🧩 Adaptive toolbar</b><br>On narrow windows, groups fold into drop-down buttons, as in Paint.</td>
    <td valign="top"><b>⚡ Fast</b><br>Brush strokes take about 1 ms per event and undo about 12 ms, even on a 4000 × 3000 canvas with 5 layers.</td>
  </tr>
</table>

<details>
<summary><b>All features</b></summary>

- **Documents**: new blank canvas (1152 × 648, white), open and save PNG, JPEG, BMP, GIF, TIFF
  and HEIC; Export with format and JPEG quality; Import to Canvas; Print; Open Recent; native
  title bar with edited state, rename, move and Revert To; tabs.
- **Canvas**: resize by dragging the edge handles, Image Properties (pixels, inches or
  centimeters at 96 DPI), Resize and Skew, rotate 90° left or right and 180°, flip, crop to
  selection.
- **Selection**: rectangle and free-form, select all, invert, delete, move, nudge with arrow keys,
  resize with handles, ⌥-drag to duplicate, transparent selection, cut, copy and paste through
  the system pasteboard (paste grows the canvas when needed).
- **Tools**: pencil, fill (exact-match flood fill), text (font, size, bold, italic, underline,
  strikethrough, alignment, background fill; editable in place until committed), eraser (erases
  to transparent, with adjustable strength), color picker, magnifier.
- **Brushes**: brush, calligraphy brush, calligraphy pen, airbrush, oil brush, crayon, marker,
  natural pencil and watercolor. All are antialiased and respond to tablet pressure.
- **Shapes**: all 23 of Paint's shapes. A shape stays editable (move, resize, rotate) until you
  commit it. Seven outline and fill styles; Shift constrains proportions and angles.
- **Size**: 1, 3, 5 and 8 px presets plus a 1–248 px slider beside the canvas that previews the
  size.
- **Colors**: color 1 and color 2 (left and right click, or Control-click), Paint's 20-color
  palette, 10 custom slots, an Edit Colors dialog (hue and saturation field, RGB, HSV, hex), and
  the color picker.
- **Layers**: add, delete, duplicate, reorder by dragging, rename, hide, opacity, merge down,
  flatten. Layers are flattened when saving.
- **View**: zoom 12.5%–1600% (slider, buttons, presets, ⌘+ and ⌘−, pinch, ⌘-scroll), fit to
  window, actual size, rulers, gridlines, status bar (cursor, selection size, canvas size, file
  size, zoom), full screen.
- **Undo and redo** for every operation, with a memory limit you can set in Settings.
- **Remove Background** using Apple's Vision subject lift (on device).
- **Drag and drop**: drop an image on the canvas to paste it, or on the Dock icon to open it.
- **Adaptive toolbar**: on narrow windows, groups fold into drop-down buttons as in Paint.
- **macOS integration**: light and dark mode (or a fixed theme in Settings), menu bar with macOS
  shortcuts, Settings window, About panel, VoiceOver labels.
- **Security**: App Sandbox, hardened runtime, ad hoc signing.

Appaint leaves out Paint's AI and cloud features (Cocreator, Image Creator, generative fill and
erase, sign-in) and phone import.

</details>

## Download

Get the latest **[Appaint.dmg](https://github.com/shlomi1993/appaint/releases/latest/download/Appaint.dmg)**
(older versions are on the [Releases](https://github.com/shlomi1993/appaint/releases) page). Open
it and drag Appaint into Applications. The app is ad hoc signed, not notarized, so macOS blocks
it the first time it opens:

1. Open Appaint once and close the warning.
2. In **System Settings > Privacy & Security**, click **Open Anyway** next to the Appaint
   message, then confirm.

Or remove the quarantine flag in Terminal: `xattr -dr com.apple.quarantine /Applications/Appaint.app`.
Other problems? See [Troubleshooting](#troubleshooting).

## Requirements

- macOS 14 Sonoma or later. The release build is a universal binary for Apple silicon and Intel.
- To build: Xcode 16 or later. [XcodeGen](https://github.com/yonaskolb/XcodeGen) is needed only to
  regenerate the project after changing `project.yml`.

## Build and run

```sh
git clone https://github.com/shlomi1993/appaint.git
cd appaint
xcodebuild -project Appaint.xcodeproj -scheme Appaint -configuration Debug \
    -derivedDataPath build/DerivedData build
open build/DerivedData/Build/Products/Debug/Appaint.app
```

You can also open `Appaint.xcodeproj` in Xcode and press ⌘R.

If `xcode-select` points at the Command Line Tools, prefix the commands with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

### Release build

```sh
scripts/build-release.sh          # dist/Appaint-<version>.zip
scripts/build-release.sh --dmg    # also dist/Appaint.dmg, the drag-to-install disk image
```

The app is ad hoc signed, not notarized. See [Download](#download) for opening it the first time.

### Publishing a release

1. Set `MARKETING_VERSION` in `project.yml` (for example `1.1.0`), run `xcodegen generate`, and
   commit.
2. Tag the commit and push the tag: `git tag v1.1.0 && git push origin v1.1.0`.

The Release workflow checks that the tag matches the version, builds the DMG and zip, and
publishes a GitHub Release with both. The README's download link always points to the latest
release.

### Tests

```sh
# Everything: core unit, golden and performance tests plus the UI tests
xcodebuild -project Appaint.xcodeproj -scheme Appaint -derivedDataPath build/DerivedData test

# Core engine only, with a coverage report (fails below 85% line coverage)
scripts/coverage.sh --min 85

# Performance budgets in an optimized build
cd Packages/AppaintCore && swift test -c release -Xswiftc -enable-testing --filter PerformanceTests
```

CI runs everything on macOS 15. GitHub no longer offers macOS 14 runners, so the oldest
supported version is only tested by hand. UI tests run in a 1000×680 window so they see the same
toolbar locally as on CI's small screen.

UI tests drive the mouse and keyboard. macOS asks for your password the first time. To allow
automation without the prompt, run once:
`sudo automationmodetool enable-automationmode-without-authentication`.

Golden images live in `Packages/AppaintCore/Tests/AppaintCoreTests/Golden/` (brushes and shapes)
and `AppUITests/Golden/` (the save-and-reopen flow). To re-record them after an intended
rendering change, set `APPAINT_RECORD_GOLDEN=1` (or `TEST_RUNNER_APPAINT_RECORD_GOLDEN=1` for UI
tests) and review the new images before committing.

### Screenshots and lint

```sh
scripts/screenshots.sh   # docs/screenshots/appaint-{light,dark}.png, drawn by the app itself
xcrun swift-format lint --strict -r App AppUITests Packages/AppaintCore/Sources Packages/AppaintCore/Tests scripts
```

## Project layout

| Path | What it holds |
|------|---------------|
| `Packages/AppaintCore` | The engine as a Swift package: bitmaps, compositing, layers, history, brushes, shapes, text, flood fill, selection, image operations, file formats, and the `Editor` that implements every tool. No UI frameworks, fully unit tested. |
| `App/` | The macOS app: SwiftUI chrome (toolbar, layers panel, status bar, dialogs, menus) and an AppKit canvas view with tiled CALayer rendering. |
| `AppUITests/` | XCUITest flows. |
| `project.yml` | The XcodeGen spec that generates `Appaint.xcodeproj`. |
| `scripts/` | Release, coverage, screenshot and icon scripts. |
| `docs/` | The [original prompt](docs/prompt.md), [research](docs/research.md), [design](docs/design.md) and the [parity report](docs/parity.md). |

### Why XcodeGen

A macOS app needs an app bundle, entitlements, an asset catalog, an Info.plist with document
types, and a UI test target. SwiftPM alone can't produce those, so an Xcode project is required.
Hand-edited `.pbxproj` files are hard to review and merge. XcodeGen generates the project from a
short, readable `project.yml`. The generated project is committed, so building needs only Xcode,
and CI checks that the committed project matches the spec. The engine stays a plain Swift
package, so `swift test` works without Xcode's project at all.

## Keyboard shortcuts

Shortcuts follow macOS conventions where they differ from Windows
([details](docs/research.md#3-where-macos-conventions-win)).

<details>
<summary><b>Show all shortcuts</b></summary>

| Action | Shortcut |
|--------|----------|
| New, Open, Save, Save As | ⌘N, ⌘O, ⌘S, ⇧⌘S |
| Export, Import to Canvas | ⇧⌘E, ⌥⌘I |
| Print, Page Setup | ⌘P, ⇧⌘P |
| Image Properties | ⌘E |
| Undo, Redo | ⌘Z, ⇧⌘Z (or ⌘Y) |
| Cut, Copy, Paste | ⌘X, ⌘C, ⌘V |
| Copy Visible Layers | ⇧⌘C |
| Select All, Deselect, Invert Selection | ⌘A, ⌘D, ⇧⌘I |
| Delete selection | Delete |
| Commit the current shape or selection | Esc or Return (click outside a text box to commit text) |
| Nudge selection or shape | Arrow keys |
| Duplicate while dragging a selection | ⌥-drag |
| Crop to Selection | ⇧⌘X |
| Resize and Skew | ⇧⌘R |
| Rotate right 90°, left 90° | ⌥⌘R, ⇧⌥⌘L |
| New Layer, Duplicate Layer, Merge Down | ⇧⌘N, ⌘J, ⌥⌘E |
| Show or hide the Layers panel | ⌥⌘L |
| Zoom in, out, actual size, fit | ⌘+, ⌘−, ⌘0, ⌘9 (also pinch and ⌘-scroll) |
| Rulers, Gridlines, Status Bar | ⌘R, ⌘', ⌘/ |
| Full screen | ⌃⌘F |
| Size −1, +1 | [, ] |
| Swap colors 1 and 2 | X |
| Tools | P pencil, B fill, T text, E eraser, I color picker, Z magnifier, S select (press again for free-form) |
| Paint with color 2 | Right-click or Control-click |
| Constrain shapes, lines and selections | Shift |

</details>

## Missing features

These Paint features are not in Appaint ([why](docs/parity.md#missing)):

- Layered project file (Paint's `.paint` format). Saving flattens the layers into the chosen
  image format, as Paint did before 2025.
- Canvas background tile (Paint's Ctrl+Shift+B and Ctrl+Shift+H).
- Set as Desktop Background.
- Thumbnail window (View > Thumbnail).

## Known limitations

- Text uses macOS fonts. Paint's default font, Segoe UI, is Microsoft's and isn't included.
- Not notarized. Gatekeeper blocks the first launch until you allow it (see [Download](#download)).

## Troubleshooting

### Using Appaint

<details>
<summary>macOS says Appaint can't be opened, or that Apple couldn't verify it</summary>

Appaint is ad hoc signed, not notarized, so Gatekeeper blocks the first launch. Open the app
once and close the warning, then go to **System Settings > Privacy & Security** and click
**Open Anyway** next to the Appaint message.

</details>

<details>
<summary>macOS says Appaint is damaged and should be moved to the Trash</summary>

The download is fine: macOS shows this for some quarantined apps that aren't notarized. Remove
the quarantine flag and open it again:

```sh
xattr -dr com.apple.quarantine /Applications/Appaint.app
```

</details>

<details>
<summary>Appaint starts without a window</summary>

Choose **File > New** (⌘N), or open a picture with **File > Open** (⌘O). Dropping an image on
the Dock icon also opens it.

</details>

<details>
<summary>My layers are gone after reopening a picture</summary>

PNG, JPEG and the other formats store a single image, so saving flattens the layers. Appaint
has no layered file format yet (see [Missing features](#missing-features)). Keep the window
open while you still need the layers, or keep each layer as its own file.

</details>

<details>
<summary>Transparent areas turned white after saving</summary>

JPEG and BMP have no transparency, so Appaint puts the picture on white when saving in those
formats. Save as PNG, TIFF, GIF or HEIC to keep transparency.

</details>

<details>
<summary>A picture won't open</summary>

Appaint opens PNG, JPEG, BMP, GIF, TIFF and HEIC pictures up to 30,000 pixels on a side. For
other formats, open the file in Preview and export it as PNG first.

</details>

<details>
<summary>Brushes ignore how hard I press</summary>

Drawing tablets always use pressure. For a Force Touch trackpad, turn on **Use trackpad force
for brush pressure** in **Appaint > Settings** (⌘,).

</details>

<details>
<summary>Remove Background says “No subject found”</summary>

Apple's Vision subject lift couldn't find a clear foreground subject in the active layer.
It works best on photos with a distinct subject, such as a person, an animal or an object. Use
the selection tools and Delete to remove the background by hand.

</details>

<details>
<summary>Undo stops before the change I want to go back to</summary>

History is capped to save memory. Raise **Undo history limit** in **Appaint > Settings**. The
new limit applies to pictures you open after the change.

</details>

<details>
<summary>Pressing a letter key switched tools</summary>

While the canvas has focus, single keys pick tools as shortcuts (P pencil, B fill, T text, E
eraser and so on, see [Keyboard shortcuts](#keyboard-shortcuts)). To type, use the Text tool:
the text box takes the keys while it's open.

</details>

<details>
<summary>macOS asks to find devices on the local network</summary>

That's the Print dialog looking for printers. Allowing it only affects printer discovery, and
Appaint works either way.

</details>

### Building and testing

<details>
<summary><code>xcodebuild</code> fails with “requires Xcode” or picks the wrong Xcode</summary>

`xcode-select` points at the Command Line Tools. Prefix the commands with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`, or switch for good with
`sudo xcode-select -s /Applications/Xcode.app`.

</details>

<details>
<summary>UI tests fail with “Timed out enabling automation mode”</summary>

macOS needs your password once to let tests control the mouse. Run the tests from a terminal
you can watch and enter it when asked, or run
`sudo automationmodetool enable-automationmode-without-authentication` once.

</details>

<details>
<summary>UI tests fail at random clicks or text boxes</summary>

UI tests drive the real mouse and keyboard. Don't use the Mac while they run, and quit apps
that may open windows or take focus during the run.

</details>

<details>
<summary>CI fails at “Check the committed Xcode project is up to date”</summary>

`project.yml` changed but `Appaint.xcodeproj` wasn't regenerated. Run `xcodegen generate` and
commit the project.

</details>

## Disclaimer

Appaint is an independent project. It is not affiliated with or endorsed by Microsoft or
Apple. It uses no Microsoft icons, bitmaps, fonts or sounds: the layout and behavior are imitated,
and the icons are Apple's SF Symbols or original artwork.

Microsoft and Windows are trademarks of the Microsoft group of companies. Apple, Mac and macOS are
trademarks of Apple Inc. They are used here only to describe what the app is modeled on and what it
runs on.

## License

[MIT](LICENSE) © 2026 Shlomi Ben Shushan
