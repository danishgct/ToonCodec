/// The character that separates inline array values, row cells and field names in encoded TOON.
public enum TOONDelimiter: Sendable, Hashable, CaseIterable {
    /// A comma. This is the default, and headers do not mark it.
    case comma
    /// A horizontal tab.
    case tab
    /// A vertical bar.
    case pipe

    var byte: UInt8 {
        switch self {
        case .comma: .comma
        case .tab: .tab
        case .pipe: .pipe
        }
    }
}
