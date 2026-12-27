import Foundation

/// Decodes `Decodable` values from TOON.
///
/// The interface follows Foundation's `JSONDecoder`, except that this is a value type, so declare it with
/// `var` to change its settings.
///
/// Numbers are never rounded to fit an integer or `Decimal`. If a number does not fit, decoding throws.
public struct TOONDecoder: Sendable {
    /// How to read the document, and the limits to enforce.
    public var options: TOONDecodingOptions
    /// How to decode dates. The default is ``DateDecodingStrategy/deferredToDate``.
    public var dateDecodingStrategy: DateDecodingStrategy = .deferredToDate
    /// How to decode data. The default is ``DataDecodingStrategy/base64``.
    public var dataDecodingStrategy: DataDecodingStrategy = .base64
    /// How to decode NaN and the infinities. The default is ``NonConformingFloatDecodingStrategy/throw``.
    public var nonConformingFloatDecodingStrategy: NonConformingFloatDecodingStrategy = .throw
    /// How to match keys. The default is ``KeyDecodingStrategy/useDefaultKeys``.
    public var keyDecodingStrategy: KeyDecodingStrategy = .useDefaultKeys
    /// Context to pass to the values being decoded.
    public var userInfo: [CodingUserInfoKey: any Sendable] = [:]

    public init(options: TOONDecodingOptions = .init()) {
        self.options = options
    }

    /// Decodes a value from TOON text.
    ///
    /// - Throws: A ``TOONError`` if the document is invalid, a `DecodingError` if it does not match `type`,
    ///   or any error a value's own decoding throws.
    public func decode<Value: Decodable>(_ type: Value.Type, from toon: String) throws -> Value {
        try decode(type, from: UTF8Validation.bytes(of: toon, limits: options.limits))
    }

    /// Decodes a value from UTF-8 TOON data.
    ///
    /// - Throws: A ``TOONError`` if the document is invalid, a `DecodingError` if it does not match `type`,
    ///   or any error a value's own decoding throws.
    public func decode<Value: Decodable>(_ type: Value.Type, from toon: Data) throws -> Value {
        try decode(type, from: UTF8Validation.bytes(of: toon, limits: options.limits))
    }

    private func decode<Value: Decodable>(_ type: Value.Type, from bytes: [UInt8]) throws -> Value {
        try options.validate()
        let decoder = ValueDecoder(
            value: try TOONParser.parse(bytes, options: options),
            options: ValueDecodingOptions(
                date: dateDecodingStrategy,
                data: dataDecodingStrategy,
                float: nonConformingFloatDecodingStrategy,
                key: keyDecodingStrategy,
                userInfo: userInfo
            ),
            codingPath: []
        )
        return try decoder.decode(type)
    }
}
