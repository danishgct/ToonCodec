/// A strict RFC 8259 parser that keeps member order and exact numbers.
///
/// Foundation's `JSONSerialization` does neither, which is why it is not used here.
struct JSONParser {
    private let bytes: [UInt8]
    private let duplicateKeys: TOONEncodingOptions.DuplicateKeyPolicy
    private var meter: ResourceMeter
    private var index = 0

    /// - Parameter bytes: Well-formed UTF-8.
    static func parse(
        _ bytes: [UInt8],
        duplicateKeys: TOONEncodingOptions.DuplicateKeyPolicy,
        limits: TOONResourceLimits
    ) throws(TOONError) -> JSONValue {
        var parser = JSONParser(bytes: bytes, duplicateKeys: duplicateKeys, limits: limits)
        do {
            return try parser.parseDocument()
        } catch {
            throw error.located(in: bytes)
        }
    }

    private init(
        bytes: [UInt8],
        duplicateKeys: TOONEncodingOptions.DuplicateKeyPolicy,
        limits: TOONResourceLimits
    ) {
        self.bytes = bytes
        self.duplicateKeys = duplicateKeys
        meter = ResourceMeter(limits: limits)
    }

    private mutating func parseDocument() throws(TOONError) -> JSONValue {
        // RFC 8259 §8.1 lets parsers ignore a byte-order mark.
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { index = 3 }
        skipWhitespace()
        let value = try parseValue(depth: 1)
        skipWhitespace()
        guard index == bytes.count else { throw unexpected("the end of the input") }
        return value
    }

    // MARK: Values

    /// - Parameter depth: The depth the value has if it is a container.
    private mutating func parseValue(depth: Int) throws(TOONError) -> JSONValue {
        try meter.countValue(at: index)
        switch peek() {
        case .openBrace: return try parseObject(depth: depth)
        case .openBracket: return try parseArray(depth: depth)
        case .quote: return .string(try parseString())
        case .some(let byte) where byte == .minus || byte.isASCIIDigit: return .number(try parseNumber())
        default:
            if consume("true") { return .bool(true) }
            if consume("false") { return .bool(false) }
            if consume("null") { return .null }
            throw unexpected("a JSON value")
        }
    }

    private mutating func parseObject(depth: Int) throws(TOONError) -> JSONValue {
        try meter.checkDepth(depth, at: index)
        index += 1
        var object = OrderedObject()
        skipWhitespace()
        if consume(.closeBrace) { return .object(object) }

        while true {
            guard peek() == .quote else { throw unexpected("a quoted object key") }
            let keyOffset = index
            let key = try parseString()
            skipWhitespace()
            guard consume(.colon) else { throw unexpected("\":\"") }
            skipWhitespace()

            let value: JSONValue
            do {
                value = try parseValue(depth: depth + 1)
            } catch {
                throw error.nested(in: key)
            }
            if !object.set(value, for: key), duplicateKeys == .reject {
                throw TOONError(
                    .duplicateKey, "The object repeats the key \(TOONError.excerpt(key))", at: keyOffset)
            }
            try meter.checkCollection(count: object.count, at: keyOffset)

            skipWhitespace()
            if consume(.closeBrace) { return .object(object) }
            guard consume(.comma) else { throw unexpected("\",\" or \"}\"") }
            skipWhitespace()
        }
    }

    private mutating func parseArray(depth: Int) throws(TOONError) -> JSONValue {
        try meter.checkDepth(depth, at: index)
        index += 1
        var elements: [JSONValue] = []
        skipWhitespace()
        if consume(.closeBracket) { return .array(elements) }

        while true {
            let elementOffset = index
            do {
                elements.append(try parseValue(depth: depth + 1))
            } catch {
                throw error.nested(at: elements.count)
            }
            try meter.checkCollection(count: elements.count, at: elementOffset)

            skipWhitespace()
            if consume(.closeBracket) { return .array(elements) }
            guard consume(.comma) else { throw unexpected("\",\" or \"]\"") }
            skipWhitespace()
        }
    }

    private mutating func parseNumber() throws(TOONError) -> JSONNumber {
        let start = index
        while let byte = peek(),
            byte.isASCIIDigit || byte == .minus || byte == .plus || byte == .period || byte.isExponentMarker
        { index += 1 }
        let range = start..<index
        try meter.checkNumber(range)

        switch JSONNumber.parse(bytes, in: range) {
        case .number(let number): return number
        case .exponentOutOfRange:
            throw TOONError(.numberOutOfRange, "The exponent of the number is out of range", at: start)
        case .notANumber:
            throw TOONError(
                .invalidJSON, "The number is malformed", at: start, actual: TOONError.excerpt(bytes, range))
        }
    }

    // MARK: Strings

    private mutating func parseString() throws(TOONError) -> String {
        let quoteOffset = index
        index += 1
        var runStart = index
        var unescaped: [UInt8] = []

        while let byte = peek() {
            switch byte {
            case .quote:
                try meter.checkString(quoteOffset + 1..<index)
                let run = bytes[runStart..<index]
                index += 1
                if unescaped.isEmpty { return String(decoding: run, as: UTF8.self) }
                unescaped.append(contentsOf: run)
                return String(decoding: unescaped, as: UTF8.self)
            case .backslash:
                unescaped.append(contentsOf: bytes[runStart..<index])
                unescaped.append(contentsOf: String(try parseEscape()).utf8)
                runStart = index
            case 0..<0x20:
                throw TOONError(.invalidJSON, "A control character in a string must be escaped", at: index)
            default:
                index += 1
            }
        }
        throw TOONError(.invalidString, "The string is not terminated", at: quoteOffset)
    }

    private mutating func parseEscape() throws(TOONError) -> Unicode.Scalar {
        let start = index
        index += 1
        guard let byte = peek() else { throw invalidEscape(at: start) }
        index += 1
        switch byte {
        case .quote, .backslash, UInt8(ascii: "/"): return Unicode.Scalar(byte)
        case UInt8(ascii: "b"): return "\u{08}"
        case UInt8(ascii: "f"): return "\u{0C}"
        case UInt8(ascii: "n"): return "\n"
        case UInt8(ascii: "r"): return "\r"
        case UInt8(ascii: "t"): return "\t"
        case UInt8(ascii: "u"):
            let first = try parseHexDigits(escapeStart: start)
            if let scalar = Unicode.Scalar(first) { return scalar }
            // Only surrogates are not scalars here; a pair of them encodes one supplementary scalar.
            guard first < 0xDC00, consume(.backslash), consume(UInt8(ascii: "u")) else {
                throw unpairedSurrogate(at: start)
            }
            let second = try parseHexDigits(escapeStart: start)
            guard (0xDC00...0xDFFF).contains(second),
                let scalar = Unicode.Scalar(0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00))
            else { throw unpairedSurrogate(at: start) }
            return scalar
        default:
            throw invalidEscape(at: start)
        }
    }

    private mutating func parseHexDigits(escapeStart: Int) throws(TOONError) -> UInt32 {
        var value: UInt32 = 0
        for _ in 0..<4 {
            guard let digit = peek()?.hexDigitValue else { throw invalidEscape(at: escapeStart) }
            value = value << 4 | digit
            index += 1
        }
        return value
    }

    // MARK: Scanning

    private func peek() -> UInt8? { index < bytes.count ? bytes[index] : nil }

    private mutating func consume(_ byte: UInt8) -> Bool {
        guard peek() == byte else { return false }
        index += 1
        return true
    }

    private mutating func consume(_ literal: StaticString) -> Bool {
        let end = index + literal.utf8CodeUnitCount
        guard end <= bytes.count, bytes.matches(literal, in: index..<end) else { return false }
        index = end
        return true
    }

    private mutating func skipWhitespace() {
        while let byte = peek(),
            byte == .space || byte == .lineFeed || byte == .carriageReturn || byte == .tab
        { index += 1 }
    }

    // MARK: Errors

    private func unexpected(_ expected: String) -> TOONError {
        let actual =
            index < bytes.count ? TOONError.excerpt(bytes, index..<bytes.count) : "the end of the input"
        return TOONError(.invalidJSON, "The JSON is malformed", at: index, expected: expected, actual: actual)
    }

    private func invalidEscape(at offset: Int) -> TOONError {
        TOONError(.invalidString, "The string has an invalid escape sequence", at: offset)
    }

    private func unpairedSurrogate(at offset: Int) -> TOONError {
        TOONError(
            .invalidString, "The string escapes an unpaired surrogate, which TOON cannot represent", at: offset)
    }
}
