/// A line of TOON after the preparation steps of §12.
struct Line {
    /// The bytes after the indentation and before any trailing spaces.
    let content: Range<Int>
    let depth: Int
    /// The offset of the first blank line between the previous line and this one, if there is one.
    let precedingBlankLine: Int?
}

/// Splits a document into lines, removing the byte-order mark, comments and blank lines.
///
/// Lines are produced on demand so that memory use does not grow with their number.
struct LineReader {
    private let bytes: [UInt8]
    private let indentSize: Int
    private let isStrict: Bool
    private var position: Int

    /// The next line that has not been consumed.
    private(set) var current: Line?

    init(bytes: [UInt8], indentSize: Int, isStrict: Bool) throws(TOONError) {
        self.bytes = bytes
        self.indentSize = indentSize
        self.isStrict = isStrict
        position = bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0
        try advance()
    }

    mutating func advance() throws(TOONError) {
        var precedingBlankLine: Int? = nil
        while position < bytes.count {
            let start = position
            var end = start
            while end < bytes.count, bytes[end] != .lineFeed { end += 1 }
            position = end + 1

            if end > start, bytes[end - 1] == .carriageReturn { end -= 1 }
            while end > start, bytes[end - 1] == .space { end -= 1 }

            var contentStart = start
            while contentStart < end, bytes[contentStart] == .space { contentStart += 1 }
            // Only spaces may precede the "#" of a comment (§5.1).
            if contentStart < end, bytes[contentStart] == .hash { continue }

            var spaces = contentStart - start
            var tabs = 0
            while contentStart < end, bytes[contentStart] == .space || bytes[contentStart] == .tab {
                if bytes[contentStart] == .tab { tabs += 1 } else { spaces += 1 }
                contentStart += 1
            }

            // A line with tabs only is blank just in non-strict mode (§14.4).
            if contentStart == end, tabs == 0 || !isStrict {
                precedingBlankLine = precedingBlankLine ?? start
                continue
            }
            if isStrict {
                if tabs > 0 {
                    throw TOONError(.invalidIndentation, "Indentation must not contain tabs", at: start)
                }
                if spaces % indentSize != 0 {
                    throw TOONError(
                        .invalidIndentation,
                        "The indentation is not a whole number of levels",
                        at: contentStart,
                        expected: "a multiple of \(indentSize) spaces",
                        actual: "\(spaces)"
                    )
                }
            }
            current = Line(
                content: contentStart..<end,
                depth: tabs + spaces / indentSize,
                precedingBlankLine: precedingBlankLine
            )
            return
        }
        current = nil
    }
}
