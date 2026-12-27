/// Converts tokens to keys and primitive values (TOON §4 and §7).
struct TokenParser {
    let scanner: TokenScanner
    private var bytes: [UInt8] { scanner.bytes }

    func value(_ range: Range<Int>, meter: borrowing ResourceMeter) throws(TOONError) -> JSONValue {
        guard let first = range.isEmpty ? nil : bytes[range.lowerBound] else { return .string("") }
        switch first {
        case .quote:
            return .string(try quotedString(range, meter: meter))
        case UInt8(ascii: "t") where bytes.matches("true", in: range):
            return .bool(true)
        case UInt8(ascii: "f") where bytes.matches("false", in: range):
            return .bool(false)
        case UInt8(ascii: "n") where bytes.matches("null", in: range):
            return .null
        case .minus, .zero...UInt8(ascii: "9"):
            switch JSONNumber.parse(bytes, in: range) {
            case .number(let number):
                try meter.checkNumber(range)
                return .number(number)
            case .exponentOutOfRange:
                throw TOONError(
                    .numberOutOfRange, "The exponent of the number is out of range", at: range.lowerBound)
            case .notANumber:
                return .string(try literal(range, meter: meter))
            }
        default:
            return .string(try literal(range, meter: meter))
        }
    }

    /// Decodes a trimmed key token. Any unquoted text is a valid key (§7.4).
    func key(_ range: Range<Int>, meter: borrowing ResourceMeter) throws(TOONError) -> String {
        if !range.isEmpty, bytes[range.lowerBound] == .quote { return try quotedString(range, meter: meter) }
        return try literal(range, meter: meter)
    }

    private func literal(_ range: Range<Int>, meter: borrowing ResourceMeter) throws(TOONError) -> String {
        try meter.checkString(range)
        return String(decoding: bytes[range], as: UTF8.self)
    }

    /// Decodes a token that starts with a quote and must end with the matching one.
    private func quotedString(
        _ range: Range<Int>, meter: borrowing ResourceMeter
    ) throws(TOONError) -> String {
        try meter.checkString(range)
        var unescaped: [UInt8] = []
        var index = range.lowerBound + 1
        var runStart = index

        while index < range.upperBound {
            switch bytes[index] {
            case .quote:
                guard index + 1 == range.upperBound else {
                    throw TOONError(
                        .invalidString,
                        "Characters follow the closing quote",
                        at: index + 1,
                        actual: TOONError.excerpt(bytes, index + 1..<range.upperBound)
                    )
                }
                let run = bytes[runStart..<index]
                if unescaped.isEmpty { return String(decoding: run, as: UTF8.self) }
                unescaped.append(contentsOf: run)
                return String(decoding: unescaped, as: UTF8.self)
            case .backslash:
                unescaped.append(contentsOf: bytes[runStart..<index])
                let (scalar, end) = try escape(at: index, limit: range.upperBound)
                unescaped.append(contentsOf: String(scalar).utf8)
                index = end
                runStart = end
            default:
                index += 1
            }
        }
        throw TOONError(.invalidString, "The string is not terminated", at: range.lowerBound)
    }

    /// Decodes one of the escapes TOON allows: `\\`, `\"`, `\n`, `\r`, `\t` and `\uXXXX`.
    private func escape(at start: Int, limit: Int) throws(TOONError) -> (Unicode.Scalar, end: Int) {
        let marker = start + 1 < limit ? bytes[start + 1] : 0
        switch marker {
        case .backslash, .quote: return (Unicode.Scalar(marker), start + 2)
        case UInt8(ascii: "n"): return ("\n", start + 2)
        case UInt8(ascii: "r"): return ("\r", start + 2)
        case UInt8(ascii: "t"): return ("\t", start + 2)
        case UInt8(ascii: "u"):
            let end = start + 6
            guard end <= limit else { break }
            var value: UInt32 = 0
            for index in start + 2..<end {
                guard let digit = bytes[index].hexDigitValue else { throw invalidEscape(at: start, limit) }
                value = value << 4 | digit
            }
            guard let scalar = Unicode.Scalar(value) else {
                throw TOONError(.invalidString, "TOON does not allow escaped surrogates", at: start)
            }
            return (scalar, end)
        default: break
        }
        throw invalidEscape(at: start, limit)
    }

    private func invalidEscape(at start: Int, _ limit: Int) -> TOONError {
        TOONError(
            .invalidString,
            "The string has an invalid escape sequence",
            at: start,
            expected: #"one of \\, \", \n, \r, \t or \uXXXX"#,
            actual: TOONError.excerpt(bytes, start..<min(start + 2, limit))
        )
    }
}
