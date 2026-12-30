/// Formats keys and primitive values, applying the quoting rules of TOON §7.
struct TOONTextFormatter {
    /// The document delimiter, which strings are quoted against in every position (§11.1).
    let delimiter: UInt8

    func append(primitive value: JSONValue, to output: inout BoundedOutput, isRoot: Bool = false) {
        switch value {
        case .null: output.append(contentsOf: "null".utf8)
        case .bool(let value): output.append(contentsOf: (value ? "true" : "false").utf8)
        case .number(let number): output.appendNumber(number)
        case .string(let string): append(string: string, to: &output, isRoot: isRoot)
        case .array, .object: assertionFailure("Containers are not primitives")
        }
    }

    func append(string: String, to output: inout BoundedOutput, isRoot: Bool) {
        var string = string
        string.withUTF8 { bytes in
            if needsQuotes(bytes, isRoot: isRoot) {
                Self.appendQuoted(bytes, to: &output)
            } else {
                output.append(contentsOf: bytes)
            }
        }
    }

    /// Appends an object key, entry key or field name (§7.3).
    func append(key: String, to output: inout BoundedOutput) {
        var key = key
        key.withUTF8 { bytes in
            if Self.isUnquotedKey(bytes) {
                output.append(contentsOf: bytes)
            } else {
                Self.appendQuoted(bytes, to: &output)
            }
        }
    }

    // MARK: Rules

    /// The conditions of §7.2.
    private func needsQuotes(_ bytes: UnsafeBufferPointer<UInt8>, isRoot: Bool) -> Bool {
        guard let first = bytes.first, let last = bytes.last else { return true }
        if first == .space || last == .space || first == .minus || first == .hash { return true }
        for byte in bytes {
            switch byte {
            case 0..<0x20, .colon, .quote, .backslash, .openBracket, .closeBracket, .openBrace, .closeBrace:
                return true
            case delimiter:
                return true
            default:
                continue
            }
        }
        if isRoot, bytes.starts(with: [0xEF, 0xBB, 0xBF]) { return true }
        if first.isASCIIDigit || first == .plus { return Self.isNumericLike(bytes) }
        return bytes.elementsEqual("true".utf8) || bytes.elementsEqual("false".utf8)
            || bytes.elementsEqual("null".utf8)
    }

    /// `/^[+-]?[0-9]+(?:\.[0-9]+)?(?:e[+-]?[0-9]+)?$/i`, which is wider than the number grammar.
    ///
    /// A leading `-` always forces quotes, so it is not handled here.
    private static func isNumericLike(_ bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        var index = bytes.first == .plus ? 1 : 0

        func skipDigits() -> Bool {
            let start = index
            while index < bytes.count, bytes[index].isASCIIDigit { index += 1 }
            return index > start
        }

        guard skipDigits() else { return false }
        if index < bytes.count, bytes[index] == .period {
            index += 1
            guard skipDigits() else { return false }
        }
        if index < bytes.count, bytes[index].isExponentMarker {
            index += 1
            if index < bytes.count, bytes[index] == .plus || bytes[index] == .minus { index += 1 }
            guard skipDigits() else { return false }
        }
        return index == bytes.count
    }

    /// `/^[A-Za-z_][A-Za-z0-9_.]*$/`
    private static func isUnquotedKey(_ bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        guard let first = bytes.first, first.isASCIILetter || first == .underscore else { return false }
        return bytes.allSatisfy { $0.isASCIILetter || $0.isASCIIDigit || $0 == .underscore || $0 == .period }
    }

    private static func appendQuoted(_ bytes: UnsafeBufferPointer<UInt8>, to output: inout BoundedOutput) {
        output.append(.quote)
        for byte in bytes {
            if output.exceeded { return }
            switch byte {
            case .quote, .backslash: output.append(contentsOf: [.backslash, byte])
            case .lineFeed: output.append(contentsOf: [.backslash, UInt8(ascii: "n")])
            case .carriageReturn: output.append(contentsOf: [.backslash, UInt8(ascii: "r")])
            case .tab: output.append(contentsOf: [.backslash, UInt8(ascii: "t")])
            case 0..<0x20: output.appendUnicodeEscape(byte)
            default: output.append(byte)
            }
        }
        output.append(.quote)
    }
}
