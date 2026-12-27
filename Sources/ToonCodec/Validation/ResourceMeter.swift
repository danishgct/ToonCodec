/// Counts what a parser produces and enforces ``TOONResourceLimits``.
struct ResourceMeter {
    let limits: TOONResourceLimits
    private let maximumDepth: Int
    private var valueCount = 0

    init(limits: TOONResourceLimits) {
        self.limits = limits
        maximumDepth = limits.effectiveNestingDepth
    }

    mutating func countValue(at offset: Int) throws(TOONError) {
        valueCount += 1
        if valueCount > limits.maximumValueCount {
            throw .limit("number of values", limits.maximumValueCount, at: offset)
        }
    }

    /// Checks a container at `depth`, where a root container has depth 1.
    func checkDepth(_ depth: Int, at offset: Int) throws(TOONError) {
        if depth > maximumDepth { throw .limit("nesting depth", maximumDepth, at: offset) }
    }

    func checkCollection(count: Int, at offset: Int) throws(TOONError) {
        if count > limits.maximumCollectionCount {
            throw .limit("collection size", limits.maximumCollectionCount, at: offset)
        }
    }

    func checkString(_ range: Range<Int>) throws(TOONError) {
        if range.count > limits.maximumStringBytes {
            throw .limit("string length", limits.maximumStringBytes, at: range.lowerBound)
        }
    }

    func checkNumber(_ range: Range<Int>) throws(TOONError) {
        if range.count > limits.maximumNumberBytes {
            throw .limit("number length", limits.maximumNumberBytes, at: range.lowerBound)
        }
    }
}

extension TOONError {
    static func limit(_ subject: String, _ maximum: Int, at offset: Int? = nil) -> TOONError {
        TOONError(
            .resourceLimitExceeded,
            "The \(subject) exceeds the configured limit",
            at: offset,
            expected: "at most \(maximum)"
        )
    }
}
