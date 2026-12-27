/// The common structure of uniform objects, which decides whether they can be written as a table.
///
/// Implements the column classification of TOON §9.3, which §9.5 shares.
struct TableShape {
    struct Column {
        let key: String
        /// The shape of a nested-uniform column, or `nil` for a column of primitives.
        let group: TableShape?
    }

    /// The columns, in the first object's key order.
    let columns: [Column]

    /// Detects the shape shared by all `values`, or returns `nil` if they are not uniform objects.
    init?(of values: [JSONValue]) {
        guard case .object(let first)? = values.first, !first.isEmpty else { return nil }

        var columns: [Column] = []
        columns.reserveCapacity(first.count)
        for position in first.values.indices {
            let key = first.keys[position]
            switch first.values[position] {
            case .array:
                return nil
            case .null, .bool, .number, .string:
                for value in values {
                    guard let member = Self.member(key, at: position, of: value, memberCount: first.count),
                        member.isPrimitive
                    else { return nil }
                }
                columns.append(Column(key: key, group: nil))
            case .object:
                var members: [JSONValue] = []
                members.reserveCapacity(values.count)
                for value in values {
                    guard let member = Self.member(key, at: position, of: value, memberCount: first.count)
                    else { return nil }
                    members.append(member)
                }
                guard let group = TableShape(of: members) else { return nil }
                columns.append(Column(key: key, group: group))
            }
        }
        self.columns = columns
    }

    /// Looks up a member of an object that has `memberCount` members.
    ///
    /// With equal counts and unique keys, finding every key of the first object proves the key sets equal.
    private static func member(
        _ key: String, at position: Int, of value: JSONValue, memberCount: Int
    ) -> JSONValue? {
        guard case .object(let object) = value, object.count == memberCount else { return nil }
        return object.member(key, likelyAt: position)
    }
}

extension OrderedObject {
    /// Looks up a key, first trying the position it has in similar objects.
    func member(_ key: String, likelyAt position: Int) -> JSONValue? {
        if keys[position].hasSameScalars(as: key) { return values[position] }
        return self[key]
    }
}
