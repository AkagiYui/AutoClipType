import Carbon
import XCTest
@testable import AutoClipType

final class EscapeStopTests: XCTestCase {
    @MainActor
    func testDefaultIsOnAndDisablingPersists() throws {
        let name = "AutoClipTypeTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SettingsStore(defaults: defaults)
        XCTAssertTrue(settings.stopOnEscape)
        settings.stopOnEscape = false
        XCTAssertFalse(SettingsStore(defaults: defaults).stopOnEscape)
        XCTAssertFalse(HotKey(keyCode: UInt32(kVK_Escape), modifiers: []).isValid)
    }

    @MainActor
    func testEscapeDuringStartDelayCancelsOnlyCurrentRun() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        fixture.settings.startDelay = 5
        fixture.start()
        let id = try XCTUnwrap(fixture.escape.registeredID)
        try sendHotKey(id)
        try await waitUntil { !fixture.typer.isTyping }
        XCTAssertFalse(fixture.state.isTyping)
        XCTAssertNil(fixture.escape.registeredID)
        XCTAssertEqual(fixture.output, [])

        fixture.settings.startDelay = 0
        fixture.settings.characterDelay = 0
        fixture.start()
        try await waitUntil { !fixture.typer.isTyping }
        XCTAssertEqual(fixture.output, [.text("a"), .text("b")])
        XCTAssertNil(fixture.escape.registeredID)
    }

    @MainActor
    func testEscapeBetweenCharactersAndLiveToggle() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        fixture.settings.characterDelay = 5
        fixture.settings.stopOnEscape = false
        fixture.start()
        XCTAssertNil(fixture.escape.registeredID)
        try await waitUntil { fixture.output.count == 1 }
        fixture.settings.stopOnEscape = true
        fixture.typer.updateEscapeHotKey()
        let id = try XCTUnwrap(fixture.escape.registeredID)
        try sendHotKey(id)
        try await waitUntil { !fixture.typer.isTyping }
        XCTAssertEqual(fixture.output, [.text("a")])
        XCTAssertNil(fixture.escape.registeredID)
    }

    @MainActor
    func testQueuedEscapeCannotCancelNextRun() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        fixture.settings.stopOnEscape = true
        fixture.settings.startDelay = 5
        fixture.start()
        let oldID = try XCTUnwrap(fixture.escape.registeredID)
        try sendHotKey(oldID)
        fixture.typer.stopTyping()
        fixture.settings.startDelay = 0
        fixture.settings.characterDelay = 0
        fixture.start()
        XCTAssertNotEqual(fixture.escape.registeredID?.id, oldID.id)
        try await waitUntil { !fixture.typer.isTyping }
        XCTAssertEqual(fixture.output, [.text("a"), .text("b")])
        XCTAssertNil(fixture.escape.registeredID)
    }

    @MainActor
    func testTriggerAndEscapeDoNotInterceptEachOther() throws {
        let fixture = try Fixture()
        let trigger = HotKeyRegistrar()
        defer { trigger.unregister(); fixture.cleanUp() }
        trigger.register(HotKey(keyCode: UInt32(kVK_F18), modifiers: [.command, .shift])) {
            fixture.typer.stopTyping()
        }
        fixture.settings.startDelay = 5
        fixture.settings.stopOnEscape = true
        fixture.start()
        XCTAssertNotNil(fixture.escape.registeredID)
        try sendHotKey(XCTUnwrap(trigger.registeredID))
        XCTAssertFalse(fixture.typer.isTyping)
        XCTAssertNil(fixture.escape.registeredID)

        fixture.start()
        fixture.settings.stopOnEscape = false
        fixture.typer.updateEscapeHotKey()
        XCTAssertTrue(fixture.typer.isTyping)
        XCTAssertNil(fixture.escape.registeredID)
    }

    // Dispatch a Carbon notification inside the test app without sending a
    // physical key to another application or accessing the system clipboard.
    @MainActor
    private func sendHotKey(_ identifier: EventHotKeyID) throws {
        var event: EventRef?
        var id = identifier
        XCTAssertEqual(CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed),
                                   GetCurrentEventTime(), 0, &event), noErr)
        let press = try XCTUnwrap(event)
        defer { ReleaseEvent(press) }
        XCTAssertEqual(SetEventParameter(press, EventParamName(kEventParamDirectObject),
                                         EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id), noErr)
        XCTAssertEqual(SendEventToEventTarget(press, GetApplicationEventTarget()), noErr)
    }

    @MainActor
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Timed out waiting for typing state to change")
    }

    @MainActor
    private final class Fixture {
        let name = "AutoClipTypeTests.\(UUID())"
        let defaults: UserDefaults
        let settings: SettingsStore
        let state = AppState()
        let escape = HotKeyRegistrar()
        let typer: AutoClipType
        var output: [TextToken] = []

        init() throws {
            defaults = try XCTUnwrap(UserDefaults(suiteName: name))
            settings = SettingsStore(defaults: defaults)
            typer = AutoClipType(settings: settings, appState: state,
                                 notificationService: NotificationService(), escapeHotKey: escape)
        }

        func start() {
            typer.startTyping([.text("a"), .text("b")]) { [weak self] in self?.output.append($0) }
        }

        func cleanUp() {
            typer.stopTyping()
            defaults.removePersistentDomain(forName: name)
        }
    }
}
