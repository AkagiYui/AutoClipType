import AppKit
#if SANDBOX_TEST
import CoreGraphics
#else
import ApplicationServices
#endif

struct PermissionService {
    static var canPostEvents: Bool {
        #if SANDBOX_TEST
        CGPreflightPostEventAccess()
        #else
        AXIsProcessTrusted()
        #endif
    }

    /// macOS decides whether to display a prompt. A request alone may show no UI.
    @discardableResult
    static func requestEventPosting() -> Bool {
        #if SANDBOX_TEST
        return CGRequestPostEventAccess()
        #else
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
        #endif
    }

    static var settingsInstructions: String {
        if #available(macOS 27.3, *) {
            return String(localized: "permissions.instructions.protectionOverride")
        } else if #available(macOS 27, *) {
            return String(localized: "permissions.instructions.deviceControl")
        } else {
            return String(localized: "permissions.instructions.accessibility")
        }
    }

    static func openEventPostingSettings(
        trusted: Bool,
        request: () -> Bool = { requestEventPosting() },
        open: (URL) -> Bool = { NSWorkspace.shared.open($0) }
    ) -> Bool {
        // Register the request so the app can appear under Recently Requested.
        // Always follow it with the explicit navigation the user asked for.
        if !trusted {
            _ = request()
        }
        let destinations = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
        ]
        for destination in destinations {
            if let url = URL(string: destination), open(url) {
                return true
            }
        }
        return false
    }
}
