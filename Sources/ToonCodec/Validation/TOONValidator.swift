/// Checks conformance beyond what decoding enforces (TOON §13.3).
enum TOONValidator {
    static func validate(_ bytes: [UInt8], options: TOONDecodingOptions) throws(TOONError) {
        var options = options
        options.isStrict = true
        _ = try TOONParser.parse(bytes, options: options)

        for index in bytes.indices where bytes[index] == .space {
            let next = index + 1
            let endsLine =
                next == bytes.count || bytes[next] == .lineFeed
                || (bytes[next] == .carriageReturn && (next + 1 == bytes.count || bytes[next + 1] == .lineFeed))
            if endsLine {
                throw TOONError(.trailingWhitespace, "The line ends in spaces", at: index).located(in: bytes)
            }
        }
    }
}
