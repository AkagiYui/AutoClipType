import AppKit
import SwiftUI

enum SettingsWindowLayout {
    static let defaultContentSize = NSSize(width: 560, height: 540)
    static let minimumContentSize = NSSize(width: 520, height: 420)
}

@MainActor
final class SettingsWindowController {
    private let services: AppServices
    private var window: NSWindow?

    init(services: AppServices) {
        self.services = services
    }

    func show() {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let rootView = SettingsView()
            .environment(\.settingsStore, services.settingsStore)
            .environment(services.appState)

        let hostingController = NSHostingController(rootView: rootView)
        // Don't let SwiftUI drive the window size continuously: with a grouped
        // (scroll-backed) Form, `.preferredContentSize` re-invalidates layout on
        // every constraint pass and AppKit aborts with an "Update Constraints in
        // Window" loop. Measure the content once instead and size the window to it.
        hostingController.sizingOptions = []

        let window = NSWindow(contentViewController: hostingController)
        window.title = String(localized: "settings.title")
        #if SANDBOX_TEST
        window.title += " (Sandbox)"
        #endif
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.contentMinSize = SettingsWindowLayout.minimumContentSize
        window.setContentSize(fittingContentSize())
        window.center()

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Height the settings form needs to show every row without scrolling,
    /// measured once at the default width.
    private func fittingContentSize() -> NSSize {
        let measuringView = SettingsView()
            .environment(\.settingsStore, services.settingsStore)
            .environment(services.appState)
            .fixedSize(horizontal: false, vertical: true)
        let width = SettingsWindowLayout.defaultContentSize.width
        let fitting = NSHostingController(rootView: measuringView)
            .sizeThatFits(in: NSSize(width: width, height: .greatestFiniteMagnitude))
        let height = fitting.height.isFinite && fitting.height > 0
            ? fitting.height
            : SettingsWindowLayout.defaultContentSize.height
        return NSSize(
            width: width,
            height: max(ceil(height), SettingsWindowLayout.minimumContentSize.height)
        )
    }
}
