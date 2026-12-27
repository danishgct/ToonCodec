/// Names for the ASCII bytes the JSON and TOON grammars give meaning to.
///
/// Both grammars are matched on UTF-8 bytes. Matching on `Character` would be wrong as well as
/// slower: a combining mark after a delimiter would change the `Character`, whereas TOON §1.2
/// requires syntax characters to match as single scalars.
extension UInt8 {
    static var tab: UInt8 { 0x09 }
    static var lineFeed: UInt8 { 0x0A }
    static var carriageReturn: UInt8 { 0x0D }
    static var space: UInt8 { 0x20 }
    static var quote: UInt8 { 0x22 }
    static var hash: UInt8 { 0x23 }
    static var plus: UInt8 { 0x2B }
    static var comma: UInt8 { 0x2C }
    static var minus: UInt8 { 0x2D }
    static var period: UInt8 { 0x2E }
    static var zero: UInt8 { 0x30 }
    static var colon: UInt8 { 0x3A }
    static var openBracket: UInt8 { 0x5B }
    static var backslash: UInt8 { 0x5C }
    static var closeBracket: UInt8 { 0x5D }
    static var underscore: UInt8 { 0x5F }
    static var openBrace: UInt8 { 0x7B }
    static var pipe: UInt8 { 0x7C }
    static var closeBrace: UInt8 { 0x7D }

    var isASCIIDigit: Bool { self &- 0x30 < 10 }
    var isASCIILetter: Bool { (self | 0x20) &- 0x61 < 26 }
    var isExponentMarker: Bool { self | 0x20 == 0x65 }

    var hexDigitValue: UInt32? {
        if isASCIIDigit { return UInt32(self &- 0x30) }
        let offset = (self | 0x20) &- 0x61
        return offset < 6 ? UInt32(offset) + 10 : nil
    }
}

extension [UInt8] {
    /// Whether `range` holds exactly the bytes of `literal`.
    func matches(_ literal: StaticString, in range: Range<Int>) -> Bool {
        guard range.count == literal.utf8CodeUnitCount else { return false }
        return literal.withUTF8Buffer { expected in
            for offset in 0..<expected.count where self[range.lowerBound + offset] != expected[offset] {
                return false
            }
            return true
        }
    }

    /// Appends `\uXXXX` with lowercase hexadecimal digits.
    mutating func appendUnicodeEscape(_ byte: UInt8) {
        func hex(_ nibble: UInt8) -> UInt8 { nibble < 10 ? 0x30 + nibble : 0x57 + nibble }
        append(contentsOf: [.backslash, 0x75, .zero, .zero, hex(byte >> 4), hex(byte & 0xF)])
    }
}
