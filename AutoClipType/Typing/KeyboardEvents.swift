import Carbon
import CoreGraphics

enum KeyboardEvents {
    // Only momentary modifiers from a trigger hotkey should delay typing;
    // toggle states like Caps Lock (.maskAlphaShift) must not block input.
    nonisolated static let transientModifiers: CGEventFlags = [
        .maskCommand,
        .maskShift,
        .maskAlternate,
        .maskControl
    ]

    nonisolated static func hasTransientModifiers(_ flags: CGEventFlags) -> Bool {
        !flags.intersection(transientModifiers).isEmpty
    }

    nonisolated static func currentModifierFlags() -> CGEventFlags {
        CGEventSource.flagsState(.hidSystemState)
    }

    nonisolated static func makeEventSource() -> CGEventSource? {
        CGEventSource(stateID: .privateState)
    }

    static func make(for token: TextToken, source: CGEventSource? = nil) -> [CGEvent] {
        guard let source = source ?? makeEventSource() else { return [] }

        let stroke: PhysicalKeyStroke
        let text: String?
        switch token {
        case .returnKey:
            stroke = PhysicalKeyStroke(keyCode: CGKeyCode(kVK_Return), usesShift: false)
            text = nil
        case .text(let character):
            // Provide both a physical key for remote clients and the intended text
            // for apps that honor Unicode, without touching the current input source.
            stroke = PhysicalKeyboardMapper.keyStroke(for: character)
                ?? PhysicalKeyStroke(keyCode: 0, usesShift: false)
            text = character == "\t" ? nil : character
        }

        // Allocate the entire sequence up front so a failed allocation cannot
        // leave a key pressed. Clear any modifiers left over from the hotkey.
        let shift = CGKeyCode(kVK_Shift)
        let shiftDown = stroke.usesShift ? CGEvent(keyboardEventSource: source, virtualKey: shift, keyDown: true) : nil
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: false) else {
            return []
        }
        down.flags = stroke.usesShift ? .maskShift : []
        up.flags = down.flags
        if let text {
            let units = Array(text.utf16)
            down.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            up.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        }

        guard stroke.usesShift else { return [down, up] }
        guard let shiftDown,
              let shiftUp = CGEvent(keyboardEventSource: source, virtualKey: shift, keyDown: false) else {
            return []
        }
        shiftDown.flags = .maskShift
        shiftUp.flags = []
        return [shiftDown, down, up, shiftUp]
    }
}
