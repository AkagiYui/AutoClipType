import CoreGraphics
import XCTest
@testable import AutoClipType

final class ModifierReleaseWaitTests: XCTestCase {
    @MainActor
    func testWaitsUntilAllTransientModifiersAreReleased() async throws {
        let fixture = try Fixture(initialFlags: [.maskCommand, .maskShift])
        defer { fixture.cleanUp() }

        fixture.start(TextTokenizer.tokens(for: "Kwxf"))
        try await Task.sleep(for: .milliseconds(25))
        XCTAssertTrue(fixture.typer.isTyping)
        XCTAssertEqual(fixture.output, [])

        // Simulate releasing Command first while Shift is still held.
        fixture.flags = [.maskShift]
        try await Task.sleep(for: .milliseconds(25))
        XCTAssertTrue(fixture.typer.isTyping)
        XCTAssertEqual(fixture.output, [])

        // Release Shift; typing should now proceed in order.
        fixture.flags = []
        try await waitUntil { !fixture.typer.isTyping }
        XCTAssertEqual(fixture.output, TextTokenizer.tokens(for: "Kwxf"))
    }

    @MainActor
    func testCapsLockDoesNotBlockTyping() async throws {
        let fixture = try Fixture(
            initialFlags: [.maskAlphaShift],
            timeout: .seconds(5),
            pollInterval: .milliseconds(5)
        )
        defer { fixture.cleanUp() }

        fixture.start([.text("x"), .text("f")])
        try await waitUntil { !fixture.typer.isTyping }
        XCTAssertEqual(fixture.output, [.text("x"), .text("f")])
    }

    @MainActor
    func testCancelDuringModifierWaitStopsWithoutTyping() async throws {
        let fixture = try Fixture(
            initialFlags: [.maskCommand, .maskShift],
            timeout: .seconds(5),
            pollInterval: .milliseconds(5)
        )
        defer { fixture.cleanUp() }

        fixture.start([.text("a"), .text("b")])
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertTrue(fixture.typer.isTyping)
        XCTAssertEqual(fixture.output, [])

        fixture.typer.stopTyping()
        try await waitUntil { !fixture.typer.isTyping }
        XCTAssertFalse(fixture.state.isTyping)
        XCTAssertNil(fixture.escape.registeredID)
        XCTAssertEqual(fixture.output, [])
    }

    @MainActor
    func testModifierWaitTimesOutAndProceeds() async throws {
        let fixture = try Fixture(
            initialFlags: [.maskShift],
            timeout: .milliseconds(40),
            pollInterval: .milliseconds(5)
        )
        defer { fixture.cleanUp() }

        fixture.start([.text("x"), .text("f")])
        try await waitUntil { !fixture.typer.isTyping }
        XCTAssertEqual(fixture.output, [.text("x"), .text("f")])
    }

    @MainActor
    func testStartDelayRunsAfterModifiersAreReleased() async throws {
        let fixture = try Fixture(
            initialFlags: [.maskShift],
            timeout: .seconds(1),
            pollInterval: .milliseconds(5)
        )
        defer { fixture.cleanUp() }

        fixture.settings.startDelay = 0.06
        fixture.start([.text("x")])
        try await Task.sleep(for: .milliseconds(25))
        XCTAssertEqual(fixture.output, [])

        let releasedAt = ContinuousClock.now
        fixture.flags = []
        try await waitUntil { !fixture.typer.isTyping }
        let elapsedSinceRelease = ContinuousClock.now - releasedAt

        XCTAssertEqual(fixture.output, [.text("x")])
        XCTAssertGreaterThanOrEqual(elapsedSinceRelease, .milliseconds(45))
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
        var flags: CGEventFlags
        lazy var typer = AutoClipType(
            settings: settings,
            appState: state,
            notificationService: NotificationService(),
            escapeHotKey: escape,
            modifierFlagsProvider: { [weak self] in self?.flags ?? [] },
            modifierReleaseTimeout: timeout,
            modifierPollInterval: pollInterval
        )
        var output: [TextToken] = []
        private let timeout: Duration
        private let pollInterval: Duration

        init(
            initialFlags: CGEventFlags,
            timeout: Duration = .seconds(1),
            pollInterval: Duration = .milliseconds(5)
        ) throws {
            defaults = try XCTUnwrap(UserDefaults(suiteName: name))
            settings = SettingsStore(defaults: defaults)
            settings.startDelay = 0
            settings.characterDelay = 0
            flags = initialFlags
            self.timeout = timeout
            self.pollInterval = pollInterval
        }

        func start(_ tokens: [TextToken]) {
            typer.startTyping(tokens) { [weak self] in self?.output.append($0) }
        }

        func cleanUp() {
            typer.stopTyping()
            defaults.removePersistentDomain(forName: name)
        }
    }
}
