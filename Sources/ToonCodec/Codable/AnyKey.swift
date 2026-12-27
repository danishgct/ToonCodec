/// A coding key for positions and names that have no static key type.
struct AnyKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    static let `super` = AnyKey(stringValue: "super")

    init(stringValue: String) {
        self.stringValue = stringValue
        intValue = nil
    }

    init(intValue: Int) {
        stringValue = String(intValue)
        self.intValue = intValue
    }

    init(index: Int) {
        stringValue = "Index \(index)"
        intValue = index
    }
}

/// Identifies dictionaries, whose keyed members have no inherent order.
protocol DictionaryMarker {}
extension Dictionary: DictionaryMarker {}

/// Identifies dictionaries whose keys are data rather than names that a key strategy may change.
protocol StringKeyedDictionaryMarker {}
extension Dictionary: StringKeyedDictionaryMarker where Key == String {}
