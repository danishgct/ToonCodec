/// A string wrapper that compares by Unicode scalars instead of by canonical equivalence.
///
/// Swift's `String ==` treats `"é"` and `"e\u{301}"` as equal. TOON §2 and §16 define them as distinct
/// keys, so using `String` directly as a dictionary key would merge members.
struct ScalarString: Hashable, Sendable {
    let value: String

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.value.hasSameScalars(as: rhs.value) }

    func hash(into hasher: inout Hasher) {
        var copy = value
        copy.withUTF8 { hasher.combine(bytes: UnsafeRawBufferPointer($0)) }
    }
}

extension String {
    func hasSameScalars(as other: String) -> Bool {
        // The canonical comparison is the fast path; the byte comparison removes its false positives.
        utf8.count == other.utf8.count && self == other && utf8.elementsEqual(other.utf8)
    }

    func precedesByScalars(_ other: String) -> Bool {
        utf8.lexicographicallyPrecedes(other.utf8)
    }
}

/// An ordered list of unique keys with fast lookup.
///
/// It is separate from the values so that all rows of a tabular array can share one copy-on-write
/// instance rather than each storing its own keys.
struct KeyList: Sendable {
    /// Below this size a linear scan is faster than hashing.
    private static let indexingThreshold = 12

    private(set) var keys: [String] = []
    private var positions: [ScalarString: Int] = [:]

    var count: Int { keys.count }

    func position(of key: String) -> Int? {
        if keys.count > Self.indexingThreshold { return positions[ScalarString(value: key)] }
        return keys.firstIndex { $0.hasSameScalars(as: key) }
    }

    /// Appends a key the caller knows to be absent.
    mutating func append(_ key: String) {
        keys.append(key)
        if keys.count > Self.indexingThreshold + 1 {
            positions[ScalarString(value: key)] = keys.count - 1
        } else if keys.count == Self.indexingThreshold + 1 {
            for (position, key) in keys.enumerated() { positions[ScalarString(value: key)] = position }
        }
    }
}

/// A JSON object that keeps its members in insertion order.
struct OrderedObject: Sendable {
    private(set) var keyList: KeyList
    private(set) var values: [JSONValue]

    init() {
        keyList = KeyList()
        values = []
    }

    /// Creates an object from a shared key list and values in the same order.
    init(keyList: KeyList, values: [JSONValue]) {
        assert(keyList.count == values.count)
        self.keyList = keyList
        self.values = values
    }

    var count: Int { values.count }
    var isEmpty: Bool { values.isEmpty }
    var keys: [String] { keyList.keys }

    subscript(_ key: String) -> JSONValue? {
        keyList.position(of: key).map { values[$0] }
    }

    /// Sets a member. An existing key keeps its position and takes the new value.
    ///
    /// - Returns: `false` if the key was already present.
    @discardableResult
    mutating func set(_ value: JSONValue, for key: String) -> Bool {
        if let position = keyList.position(of: key) {
            values[position] = value
            return false
        }
        keyList.append(key)
        values.append(value)
        return true
    }
}

extension OrderedObject: Equatable {
    /// Ordered equality, as TOON §2 defines it.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.count == rhs.count
            && zip(lhs.keys, rhs.keys).allSatisfy { $0.hasSameScalars(as: $1) }
            && lhs.values == rhs.values
    }
}
