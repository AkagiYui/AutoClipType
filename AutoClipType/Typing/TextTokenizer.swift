enum TextTokenizer {
    static func tokens(for text: String) -> [TextToken] {
        // Swift treats CRLF as one Character, just like a composed emoji.
        text.map { character in
            switch character {
            case "\r", "\n", "\r\n": .returnKey
            default: .text(String(character))
            }
        }
    }
}
