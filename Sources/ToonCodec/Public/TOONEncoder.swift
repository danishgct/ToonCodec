import Foundation

/// Encodes `Encodable` values as TOON.
///
/// The interface follows Foundation's `JSONEncoder`, with these differences:
///
/// - It is a value type, so declare it with `var` to change its settings.
/// - NaN and the infinities encode as `null` by default, because TOON requires it.
/// - Dictionaries are written in the order of their keys' Unicode scalars, so output is deterministic.
///
/// Structures keep the order in which they encode their properties.
public struct TOONEncoder: Sendable {
    /// The format and limits of the output.
    public var options: TOONEncodingOptions
    /// How to encode dates. The default is ``DateEncodingStrategy/deferredToDate``.
    public var dateEncodingStrategy: DateEncodingStrategy = .deferredToDate
    /// How to encode data. The default is ``DataEncodingStrategy/base64``.
    public var dataEncodingStrategy: DataEncodingStrategy = .base64
    /// How to encode NaN and the infinities. The default is ``NonConformingFloatEncodingStrategy/null``.
    public var nonConformingFloatEncodingStrategy: NonConformingFloatEncodingStrategy = .null
    /// How to derive the encoded keys. The default is ``KeyEncodingStrategy/useDefaultKeys``.
    public var keyEncodingStrategy: KeyEncodingStrategy = .useDefaultKeys
    /// Context to pass to the values being encoded.
    public var userInfo: [CodingUserInfoKey: any Sendable] = [:]

    public init(options: TOONEncodingOptions = .init()) {
        self.options = options
    }

    /// Encodes a value as TOON text.
    ///
    /// - Throws: An `EncodingError` if a value cannot be encoded, a ``TOONError`` if a limit is exceeded or
    ///   an option is invalid, or any error a value's own encoding throws.
    public func encode(_ value: some Encodable) throws -> String {
        try options.validate()
        let node = ValueNode()
        let limitsState = EncodingLimitsState()
        let maximumDepth = options.limits.effectiveNestingDepth
        let encoder = ValueEncoder(
            node: node,
            options: ValueEncodingOptions(
                date: dateEncodingStrategy,
                data: dataEncodingStrategy,
                float: nonConformingFloatEncodingStrategy,
                key: keyEncodingStrategy,
                userInfo: userInfo,
                maximumDepth: maximumDepth,
                limitsState: limitsState
            ),
            codingPath: []
        )
        try encoder.encode(value)
        if limitsState.exceededDepth { throw TOONError.limit("nesting depth", maximumDepth) }
        return try TOONEmitter.emit(node.resolve(maximumDepth: maximumDepth), options: options)
    }
}
