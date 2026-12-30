/// An output buffer that never appends bytes beyond the configured serialized size.
/// The failure is sticky so non-throwing formatter helpers can share this sink.
struct BoundedOutput {
    let maximumBytes: Int
    private(set) var bytes: [UInt8] = []
    private(set) var exceeded = false

    init(maximumBytes: Int) { self.maximumBytes = maximumBytes }

    var isEmpty: Bool { bytes.isEmpty }

    private mutating func permits(_ count: Int) -> Bool {
        guard !exceeded, maximumBytes >= bytes.count, count <= maximumBytes - bytes.count else {
            exceeded = true
            return false
        }
        return true
    }

    mutating func append(_ byte: UInt8) {
        if permits(1) { bytes.append(byte) }
    }

    mutating func append(contentsOf newBytes: some Collection<UInt8>) {
        if permits(newBytes.count) { bytes.append(contentsOf: newBytes) }
    }

    mutating func appendUnicodeEscape(_ byte: UInt8) {
        if permits(6) { bytes.appendUnicodeEscape(byte) }
    }

    mutating func appendNumber(_ number: JSONNumber) {
        if permits(number.canonicalByteCount) { number.appendCanonical(to: &bytes) }
    }

    mutating func appendDigits(of value: UInt64) {
        if permits(JSONNumber.digitCount(value)) { JSONNumber.appendDigits(of: value, to: &bytes) }
    }

    func checkLimit() throws(TOONError) {
        if exceeded || maximumBytes < bytes.count { throw .limit("output size", maximumBytes) }
    }
}
