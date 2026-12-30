import XCTest
import Carbon
@testable import AutoClipType

final class HotKeyTests: XCTestCase {
    func testDefaultHotKeyIsCommandShiftV() {
        let hotKey = HotKey.defaultTrigger

        XCTAssertEqual(hotKey.keyCode, 9)
        XCTAssertEqual(hotKey.modifiers, [.command, .shift])
        XCTAssertEqual(hotKey.carbonModifiers, UInt32(cmdKey | shiftKey))
        XCTAssertEqual(hotKey.displayString, "⌘⇧V")
    }

    @MainActor
    func testDefaultHotKeyDoesNotOverrideSavedShortcut() throws {
        let name = "AutoClipTypeTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SettingsStore(defaults: defaults)
        XCTAssertEqual(settings.hotKey, .defaultTrigger)
        let previous = HotKey(keyCode: UInt32(kVK_ANSI_V), modifiers: [.control, .option])
        settings.hotKey = previous
        XCTAssertEqual(SettingsStore(defaults: defaults).hotKey, previous)
    }

    func testHotKeyRequiresAtLeastOneModifier() {
        XCTAssertFalse(HotKey(keyCode: 9, modifiers: []).isValid)
        XCTAssertTrue(HotKey(keyCode: 9, modifiers: [.command]).isValid)
        XCTAssertTrue(HotKey(keyCode: 9, modifiers: [.control, .option, .shift]).isValid)
    }

    func testStandaloneFunctionKeyIsValid() {
        let hotKey = HotKey(keyCode: UInt32(kVK_F7), modifiers: [])

        XCTAssertTrue(hotKey.isValid)
        XCTAssertEqual(hotKey.displayString, "F7")
    }
}
