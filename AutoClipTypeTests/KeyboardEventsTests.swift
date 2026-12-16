import Carbon
import CoreGraphics
import XCTest
@testable import AutoClipType

final class KeyboardEventsTests: XCTestCase {
    @MainActor
    func testPipeAndUppercaseHaveShiftAndText() {
        for (text, code) in [("|", kVK_ANSI_Backslash), ("A", kVK_ANSI_A), ("Z", kVK_ANSI_Z)] {
            let events = KeyboardEvents.make(for: .text(text))
            XCTAssertEqual(events.map(\.type), [.flagsChanged, .keyDown, .keyUp, .flagsChanged])
            XCTAssertEqual(events.map { Int($0.getIntegerValueField(.keyboardEventKeycode)) },
                           [kVK_Shift, code, code, kVK_Shift])
            XCTAssertEqual(events.map(\.flags), [.maskShift, .maskShift, .maskShift, []])
            XCTAssertEqual(events.dropFirst().dropLast().map(unicodeText), [text, text])
        }
    }

    @MainActor
    func testMixedTextPreservesCharactersAndReleasesLastKey() {
        let text = "z你🙂e\u{301}z"
        let events = TextTokenizer.tokens(for: text).flatMap { KeyboardEvents.make(for: $0) }
        XCTAssertEqual(events.map(\.type), Array(repeating: [CGEventType.keyDown, .keyUp], count: text.count).flatMap { $0 })
        XCTAssertEqual(events.map(unicodeText), text.flatMap { [String($0), String($0)] })
        XCTAssertTrue(events.allSatisfy { $0.flags.isEmpty && $0.getIntegerValueField(.keyboardEventAutorepeat) == 0 })
        XCTAssertEqual(events.last?.getIntegerValueField(.keyboardEventKeycode), Int64(kVK_ANSI_Z))
    }

    @MainActor
    func testTabAndNewlinesUsePhysicalKeyPairs() {
        let tokens = TextTokenizer.tokens(for: "\t\r\r\n\n")
        XCTAssertEqual(tokens, [.text("\t"), .returnKey, .returnKey, .returnKey])
        for token in tokens {
            let events = KeyboardEvents.make(for: token)
            let code = token == .returnKey ? kVK_Return : kVK_Tab
            XCTAssertEqual(events.map(\.type), [.keyDown, .keyUp])
            XCTAssertEqual(events.map { Int($0.getIntegerValueField(.keyboardEventKeycode)) }, [code, code])
            XCTAssertTrue(events.allSatisfy { $0.flags.isEmpty })
        }
    }

    private func unicodeText(_ event: CGEvent) -> String {
        var units = [UniChar](repeating: 0, count: 64)
        var length = 0
        event.keyboardGetUnicodeString(maxStringLength: units.count, actualStringLength: &length, unicodeString: &units)
        return String(decoding: units.prefix(length), as: UTF16.self)
    }
}
