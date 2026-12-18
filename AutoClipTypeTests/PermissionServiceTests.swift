import XCTest
import CoreGraphics
import Security
@testable import AutoClipType

final class PermissionServiceTests: XCTestCase {
    func testMainAppIsSignedWithSandboxEnabled() throws {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.akagiyui.AutoClipType")
        let task = try XCTUnwrap(SecTaskCreateFromSelf(nil))
        let enabled = SecTaskCopyValueForEntitlement(
            task, "com.apple.security.app-sandbox" as CFString, nil
        ) as? Bool
        XCTAssertEqual(enabled, true)
    }

    @MainActor
    func testPermissionCheckUsesEventPostingAccess() {
        XCTAssertEqual(PermissionService.canPostEvents, CGPreflightPostEventAccess())
    }

    @MainActor
    func testUntrustedOpensSettingsEvenWhenRequestReturnsFalse() {
        var actions: [String] = []
        let opened = PermissionService.openEventPostingSettings(
            trusted: false,
            request: { actions.append("request"); return false },
            open: { actions.append($0.absoluteString); return true }
        )
        XCTAssertTrue(opened)
        XCTAssertEqual(actions, ["request", "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"])
    }

    @MainActor
    func testTrustedSkipsPromptAndFallsBackToPrivacySettings() {
        var urls: [String] = []
        let opened = PermissionService.openEventPostingSettings(
            trusted: true,
            request: { XCTFail("Unexpected permission prompt"); return true },
            open: { urls.append($0.absoluteString); return urls.count == 2 }
        )
        XCTAssertTrue(opened)
        XCTAssertEqual(urls.last, "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension")
    }

    @MainActor
    func testFailedNavigationReportsFailureForManualInstructions() {
        XCTAssertFalse(PermissionService.openEventPostingSettings(
            trusted: false, request: { false }, open: { _ in false }
        ))
        XCTAssertFalse(PermissionService.settingsInstructions.isEmpty)
    }
}
