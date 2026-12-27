import Foundation

enum UTF8Validation {
    /// Copies `data` into an array after checking its size and that it is well-formed UTF-8.
    static func bytes(of data: Data, limits: TOONResourceLimits) throws(TOONError) -> [UInt8] {
        try checkInputSize(data.count, limits: limits)
        let bytes = [UInt8](data)
        if let offset = firstInvalidOffset(in: bytes) {
            // Everything before `offset` is valid, so the position can be resolved from it.
            throw TOONError(.invalidUTF8, "The input is not well-formed UTF-8", at: offset).located(in: bytes)
        }
        return bytes
    }

    static func bytes(of text: String, limits: TOONResourceLimits) throws(TOONError) -> [UInt8] {
        try checkInputSize(text.utf8.count, limits: limits)
        return Array(text.utf8)
    }

    private static func checkInputSize(_ count: Int, limits: TOONResourceLimits) throws(TOONError) {
        if count > limits.maximumInputBytes { throw .limit("input size", limits.maximumInputBytes) }
    }

    /// The offset of the first ill-formed sequence (Unicode Table 3-7), or `nil` if there is none.
    static func firstInvalidOffset(in bytes: [UInt8]) -> Int? {
        var index = 0
        while index < bytes.count {
            let lead = bytes[index]
            if lead < 0x80 {
                index += 1
                continue
            }
            // The second byte's range excludes overlong forms, surrogates and values above U+10FFFF.
            let (length, second): (Int, ClosedRange<UInt8>)
            switch lead {
            case 0xC2...0xDF: (length, second) = (2, 0x80...0xBF)
            case 0xE0: (length, second) = (3, 0xA0...0xBF)
            case 0xE1...0xEC, 0xEE...0xEF: (length, second) = (3, 0x80...0xBF)
            case 0xED: (length, second) = (3, 0x80...0x9F)
            case 0xF0: (length, second) = (4, 0x90...0xBF)
            case 0xF1...0xF3: (length, second) = (4, 0x80...0xBF)
            case 0xF4: (length, second) = (4, 0x80...0x8F)
            default: return index
            }
            guard index + length <= bytes.count, second.contains(bytes[index + 1]) else { return index }
            for offset in 2..<max(length, 2) where bytes[index + offset] & 0xC0 != 0x80 { return index }
            index += length
        }
        return nil
    }
}
