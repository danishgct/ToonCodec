/// Writes values as JSON text.
struct JSONWriter {
    private let indentSize: Int?
    private let maximumOutputBytes: Int
    private var output: [UInt8] = []

    static func write(
        _ value: JSONValue,
        options: JSONOutputOptions,
        limits: TOONResourceLimits
    ) throws(TOONError) -> [UInt8] {
        let indentSize: Int? =
            switch options.layout {
            case .compact: nil
            case .pretty(let indentSize): indentSize
            }
        var writer = JSONWriter(indentSize: indentSize, maximumOutputBytes: limits.maximumOutputBytes)
        try writer.append(value, level: 0)
        return writer.output
    }

    private init(indentSize: Int?, maximumOutputBytes: Int) {
        self.indentSize = indentSize
        self.maximumOutputBytes = maximumOutputBytes
    }

    private mutating func append(_ value: JSONValue, level: Int) throws(TOONError) {
        switch value {
        case .null: output.append(contentsOf: "null".utf8)
        case .bool(let value): output.append(contentsOf: (value ? "true" : "false").utf8)
        case .number(let number): number.appendCanonical(to: &output)
        case .string(let string): appendQuoted(string)
        case .array(let elements):
            output.append(.openBracket)
            for (position, element) in elements.enumerated() {
                if position > 0 { output.append(.comma) }
                startLine(level: level + 1)
                try append(element, level: level + 1)
            }
            if !elements.isEmpty { startLine(level: level) }
            output.append(.closeBracket)
        case .object(let object):
            output.append(.openBrace)
            for (position, (key, member)) in zip(object.keys, object.values).enumerated() {
                if position > 0 { output.append(.comma) }
                startLine(level: level + 1)
                appendQuoted(key)
                output.append(.colon)
                if indentSize != nil { output.append(.space) }
                try append(member, level: level + 1)
            }
            if !object.isEmpty { startLine(level: level) }
            output.append(.closeBrace)
        }
        if output.count > maximumOutputBytes { throw .limit("output size", maximumOutputBytes) }
    }

    private mutating func startLine(level: Int) {
        guard let indentSize else { return }
        output.append(.lineFeed)
        output.append(contentsOf: repeatElement(.space, count: indentSize * level))
    }

    private mutating func appendQuoted(_ string: String) {
        output.append(.quote)
        for byte in string.utf8 {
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
