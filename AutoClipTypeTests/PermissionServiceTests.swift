import XCTest
@testable import AutoClipType

final class PermissionServiceTests: XCTestCase {
    @MainActor
    func testUntrustedOpensSettingsEvenWhenRequestReturnsFalse() {
        var actions: [String] = []
        let opened = PermissionService.openAccessibilitySettings(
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
        let opened = PermissionService.openAccessibilitySettings(
            trusted: true,
            request: { XCTFail("Unexpected permission prompt"); return true },
            open: { urls.append($0.absoluteString); return urls.count == 2 }
        )
        XCTAssertTrue(opened)
        XCTAssertEqual(urls.last, "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension")
    }

    @MainActor
    func testFailedNavigationReportsFailureForManualInstructions() {
        XCTAssertFalse(PermissionService.openAccessibilitySettings(
            trusted: false, request: { false }, open: { _ in false }
        ))
        XCTAssertFalse(PermissionService.settingsInstructions.isEmpty)
    }
}
