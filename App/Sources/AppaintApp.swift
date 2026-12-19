import AppKit
import AppaintCore
import SwiftUI

@main
struct AppaintApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        DocumentGroup(newDocument: { PaintDocument() }) { file in
            DocumentWindow(model: file.document.model, fileURL: file.fileURL)
        }
        .defaultSize(width: 1280, height: 860)
        .commands { AppCommands() }

        Settings {
            SettingsView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Theme.apply(UserDefaults.standard.string(forKey: SettingsKeys.theme))
        // UI tests pass -AppaintUITesting to start from a clean state.
        if ProcessInfo.processInfo.arguments.contains("-AppaintUITesting") {
            UserDefaults.standard.removeObject(forKey: SettingsKeys.defaultWidth)
            UserDefaults.standard.removeObject(forKey: SettingsKeys.defaultHeight)
        }
    }

    /// Paint opens with a blank canvas; do the same instead of showing an Open panel.
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { true }

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        NSDocumentController.shared.newDocument(nil)
        return true
    }
}

enum Theme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Use system setting"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    @MainActor static func apply(_ raw: String?) {
        switch Theme(rawValue: raw ?? "") ?? .system {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
