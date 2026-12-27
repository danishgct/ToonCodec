/// An array header, or the header of a keyed table (TOON §6).
///
/// A class because the recursive parsing functions hold headers, and inline storage would enlarge the stack
/// each nesting level needs.
final class Header {
    let key: String?
    /// The declared length, or `nil` if it exceeds `Int` and so cannot match any actual count.
    let declaredCount: Int?
    let isKeyed: Bool
    let delimiter: UInt8
    let fields: FieldList?
    /// The trimmed text after the header's colon.
    let inlineContent: Range<Int>
    let offset: Int

    init(
        key: String?, declaredCount: Int?, isKeyed: Bool, delimiter: UInt8, fields: FieldList?,
        inlineContent: Range<Int>, offset: Int
    ) {
        self.key = key
        self.declaredCount = declaredCount
        self.isKeyed = isKeyed
        self.delimiter = delimiter
        self.fields = fields
        self.inlineContent = inlineContent
        self.offset = offset
    }
}

/// The field list of a table header.
struct FieldList {
    struct Field {
        /// The field's index in `keyList`. Differs from its position only after a duplicate.
        let slot: Int
        let group: FieldList?
    }

    private(set) var fields: [Field] = []
    private(set) var keyList = KeyList()
    private(set) var leafCount = 0

    /// - Returns: `false` if the list already had the key.
    mutating func append(_ key: String, group: FieldList?) -> Bool {
        leafCount += group?.leafCount ?? 1
        if let slot = keyList.position(of: key) {
            fields.append(Field(slot: slot, group: group))
            return false
        }
        fields.append(Field(slot: keyList.count, group: group))
        keyList.append(key)
        return true
    }
}

/// Parses a line that has been classified as a header line, so failing the grammar is an error.
struct HeaderParser {
    private let tokens: TokenParser
    private let isStrict: Bool
    private let meter: ResourceMeter
    private let line: Range<Int>
    private var index: Int
    private var delimiter: UInt8 = .comma

    private var bytes: [UInt8] { tokens.scanner.bytes }

    /// - Parameter bracket: The first unquoted `[` of the line.
    static func parse(
        _ line: Range<Int>,
        bracket: Int,
        depth: Int,
        tokens: TokenParser,
        isStrict: Bool,
        meter: ResourceMeter
    ) throws(TOONError) -> Header {
        var parser = HeaderParser(tokens: tokens, isStrict: isStrict, meter: meter, line: line, index: bracket)
        return try parser.parseHeader(depth: depth)
    }

    private init(tokens: TokenParser, isStrict: Bool, meter: ResourceMeter, line: Range<Int>, index: Int) {
        self.tokens = tokens
        self.isStrict = isStrict
        self.meter = meter
        self.line = line
        self.index = index
    }

    private mutating func parseHeader(depth: Int) throws(TOONError) -> Header {
        let keyRange = line.lowerBound..<index
        var key: String? = nil
        if !keyRange.isEmpty {
            try rejectWhitespace(before: index)
            key = try tokens.key(keyRange, meter: meter)
        }

        index += 1
        let declaredCount = try parseLength()
        let isKeyed = consume(.colon)
        if consume(.tab) {
            delimiter = .tab
        } else if consume(.pipe) {
            delimiter = .pipe
        }
        guard consume(.closeBracket) else { throw malformed("\"]\"") }

        var fields: FieldList? = nil
        if peek() == .openBrace {
            fields = try parseFieldList(depth: depth + 1)
        } else if isKeyed {
            throw malformed("a field list, which keyed headers require")
        }
        guard consume(.colon) else { throw malformed("\":\"") }

        let inlineContent = tokens.scanner.trimmed(index..<line.upperBound)
        if fields != nil, !inlineContent.isEmpty {
            throw TOONError(
                .malformedHeader,
                "Text follows a header with a field list",
                at: inlineContent.lowerBound,
                actual: TOONError.excerpt(bytes, inlineContent)
            )
        }
        return Header(
            key: key,
            declaredCount: declaredCount,
            isKeyed: isKeyed,
            delimiter: delimiter,
            fields: fields,
            inlineContent: inlineContent,
            offset: line.lowerBound
        )
    }

    private mutating func parseLength() throws(TOONError) -> Int? {
        let start = index
        while let byte = peek(), byte.isASCIIDigit { index += 1 }
        guard index > start else { throw malformed("a length") }
        if index - start > 1, bytes[start] == .zero {
            index = start
            throw malformed("a length without leading zeros")
        }

        var length: Int? = 0
        for position in start..<index {
            guard let value = length else { break }
            let (product, productOverflow) = value.multipliedReportingOverflow(by: 10)
            let (sum, sumOverflow) = product.addingReportingOverflow(Int(bytes[position] - .zero))
            length = productOverflow || sumOverflow ? nil : sum
        }
        if let maximum = meter.limits.maximumDeclaredLength, length ?? .max > maximum {
            throw .limit("declared length", maximum, at: start)
        }
        return length
    }

    /// Parses `{…}` with the index at the opening brace.
    ///
    /// - Parameter depth: The nesting depth of the objects this list describes.
    private mutating func parseFieldList(depth: Int) throws(TOONError) -> FieldList {
        try meter.checkDepth(depth, at: index)
        index += 1
        var list = FieldList()

        while true {
            let (nameRange, terminator) = try scanFieldName()
            if terminator == .openBrace { try rejectWhitespace(before: index) }
            let trimmedName = tokens.scanner.trimmed(nameRange)
            guard !trimmedName.isEmpty else {
                index = nameRange.lowerBound
                throw malformed("a field name")
            }
            let name = try tokens.key(trimmedName, meter: meter)

            var group: FieldList? = nil
            if terminator == .openBrace {
                group = try parseFieldList(depth: depth + 1)
                while peek() == .space { index += 1 }
            }
            if !list.append(name, group: group), isStrict {
                throw TOONError(
                    .duplicateKey,
                    "The field list repeats the field \(TOONError.excerpt(name))",
                    at: trimmedName.lowerBound
                )
            }
            try meter.checkCollection(count: list.fields.count, at: trimmedName.lowerBound)

            if consume(.closeBrace) { return list }
            guard consume(delimiter) else { throw malformed("the active delimiter or \"}\"") }
        }
    }

    /// Scans to the byte that ends a field name, and leaves the index there.
    private mutating func scanFieldName() throws(TOONError) -> (Range<Int>, terminator: UInt8) {
        let start = index
        while let byte = peek() {
            switch byte {
            case .quote:
                index = tokens.scanner.endOfQuotedSpan(at: index, limit: line.upperBound)
            case delimiter, .openBrace, .closeBrace:
                return (start..<index, byte)
            case .comma, .tab, .pipe:
                throw malformed("only the active delimiter between fields")
            default:
                index += 1
            }
        }
        throw malformed("\"}\"")
    }

    // MARK: Helpers

    private func peek() -> UInt8? { index < line.upperBound ? bytes[index] : nil }

    private mutating func consume(_ byte: UInt8) -> Bool {
        guard peek() == byte else { return false }
        index += 1
        return true
    }

    /// Whitespace between a name and its bracket or brace is an error rather than trimmed (§6).
    private func rejectWhitespace(before offset: Int) throws(TOONError) {
        guard offset > line.lowerBound, bytes[offset - 1] == .space || bytes[offset - 1] == .tab else { return }
        throw TOONError(
            .malformedHeader, "Whitespace must not separate a name from its bracket or brace", at: offset - 1)
    }

    private func malformed(_ expected: String) -> TOONError {
        let actual = index < line.upperBound ? TOONError.excerpt(bytes, index..<line.upperBound) : "the end of the line"
        return TOONError(
            .malformedHeader, "The array header is malformed", at: index, expected: expected, actual: actual)
    }
}
