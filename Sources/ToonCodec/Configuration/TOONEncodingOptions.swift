/// Options that control how TOON is written.
public struct TOONEncodingOptions: Sendable, Hashable {
    /// What to do when a JSON object repeats a key.
    public enum DuplicateKeyPolicy: Sendable, Hashable {
        /// Throw a ``TOONError`` with the category ``TOONError/Category/duplicateKey``.
        case reject
        /// Keep the last value, at the position of the first occurrence, as JavaScript does.
        case keepLast
    }

    /// The number of spaces per indentation level, from 1 through 16. The default is 2.
    public var indentSize: Int
    /// The document delimiter. The default is ``TOONDelimiter/comma``.
    public var delimiter: TOONDelimiter
    /// How repeated keys in JSON input are handled. The default is ``DuplicateKeyPolicy/reject``.
    ///
    /// Codable values cannot repeat keys, so ``TOONEncoder`` ignores this option.
    public var duplicateJSONKeys: DuplicateKeyPolicy
    /// The resource limits to enforce.
    public var limits: TOONResourceLimits

    public init(
        indentSize: Int = 2,
        delimiter: TOONDelimiter = .comma,
        duplicateJSONKeys: DuplicateKeyPolicy = .reject,
        limits: TOONResourceLimits = .default
    ) {
        self.indentSize = indentSize
        self.delimiter = delimiter
        self.duplicateJSONKeys = duplicateJSONKeys
        self.limits = limits
    }
}
