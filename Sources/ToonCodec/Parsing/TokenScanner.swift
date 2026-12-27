/// Finds tokens within a single line. Quoted spans follow the definition in TOON §5.2.
struct TokenScanner {
    let bytes: [UInt8]

    /// The positions that decide what kind of line a range holds.
    struct Structure {
        /// The first unquoted `:`.
        var colon: Int?
        /// The first unquoted `[`, if it precedes the first unquoted `:`.
        var bracket: Int?
    }

    func structure(of range: Range<Int>) -> Structure {
        var result = Structure()
        var index = range.lowerBound
        while index < range.upperBound {
            switch bytes[index] {
            case .quote:
                index = endOfQuotedSpan(at: index, limit: range.upperBound)
                continue
            case .colon:
                result.colon = index
                return result
            case .openBracket where result.bracket == nil:
                result.bracket = index
            default:
                break
            }
            index += 1
        }
        return result
    }

    /// The first unquoted occurrence of either byte.
    func firstUnquoted(_ first: UInt8, or second: UInt8, in range: Range<Int>) -> Int? {
        var index = range.lowerBound
        while index < range.upperBound {
            let byte = bytes[index]
            if byte == first || byte == second { return index }
            index = byte == .quote ? endOfQuotedSpan(at: index, limit: range.upperBound) : index + 1
        }
        return nil
    }

    /// The offset just past the closing quote, or `limit` if the span is not closed.
    func endOfQuotedSpan(at quote: Int, limit: Int) -> Int {
        var index = quote + 1
        while index < limit {
            switch bytes[index] {
            case .quote: return index + 1
            case .backslash: index += 2
            default: index += 1
            }
        }
        return limit
    }

    /// Removes surrounding spaces, and no other whitespace (§12).
    func trimmed(_ range: Range<Int>) -> Range<Int> {
        var start = range.lowerBound
        var end = range.upperBound
        while start < end, bytes[start] == .space { start += 1 }
        while end > start, bytes[end - 1] == .space { end -= 1 }
        return start..<end
    }
}

/// Iterates over the delimiter-separated tokens of a range. Empty tokens are preserved.
struct TokenCursor {
    private var remaining: Range<Int>?
    private let delimiter: UInt8

    /// - Parameter range: The text to split. If it is empty, there are no tokens.
    init(_ range: Range<Int>, delimiter: UInt8) {
        remaining = range.isEmpty ? nil : range
        self.delimiter = delimiter
    }

    mutating func next(_ scanner: TokenScanner) -> Range<Int>? {
        guard let range = remaining else { return nil }
        guard let end = scanner.firstUnquoted(delimiter, or: delimiter, in: range) else {
            remaining = nil
            return scanner.trimmed(range)
        }
        remaining = end + 1..<range.upperBound
        return scanner.trimmed(range.lowerBound..<end)
    }

    func count(_ scanner: TokenScanner) -> Int {
        var cursor = self
        var count = 0
        while cursor.next(scanner) != nil { count += 1 }
        return count
    }
}
