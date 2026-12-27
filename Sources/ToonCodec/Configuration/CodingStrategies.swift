import Foundation

extension TOONEncoder {
    /// How to encode `Date` values.
    public enum DateEncodingStrategy: Sendable {
        /// Use the encoding `Date` defines itself, which is the seconds since January 1, 2001.
        case deferredToDate
        /// Encode as seconds since January 1, 1970.
        case secondsSince1970
        /// Encode as milliseconds since January 1, 1970.
        case millisecondsSince1970
        /// Encode as an ISO 8601 string in UTC. Fractions of a second are dropped, as `JSONEncoder` does.
        case iso8601
        /// Encode with a custom function.
        case custom(@Sendable (Date, any Encoder) throws -> Void)
    }

    /// How to encode `Data` values.
    public enum DataEncodingStrategy: Sendable {
        /// Use the encoding `Data` defines itself, which is an array of bytes.
        case deferredToData
        /// Encode as a Base64 string.
        case base64
        /// Encode with a custom function.
        case custom(@Sendable (Data, any Encoder) throws -> Void)
    }

    /// How to encode floating-point values that JSON and TOON have no number for.
    public enum NonConformingFloatEncodingStrategy: Sendable, Hashable {
        /// Encode NaN and the infinities as `null`, as TOON §3 requires.
        case null
        /// Throw an `EncodingError`.
        case `throw`
        /// Encode as the given strings.
        case convertToString(positiveInfinity: String, negativeInfinity: String, nan: String)
    }

    /// How to derive the encoded keys from coding keys.
    ///
    /// The keys of `[String: Value]` dictionaries are data, so no strategy changes them.
    public enum KeyEncodingStrategy: Sendable {
        /// Use the keys as they are.
        case useDefaultKeys
        /// Convert `camelCaseKeys` to `snake_case_keys`.
        case convertToSnakeCase
        /// Convert with a custom function, which receives the full coding path of the key.
        case custom(@Sendable (_ codingPath: [any CodingKey]) -> any CodingKey)
    }
}

extension TOONDecoder {
    /// How to decode `Date` values.
    public enum DateDecodingStrategy: Sendable {
        /// Use the decoding `Date` defines itself, which expects the seconds since January 1, 2001.
        case deferredToDate
        /// Decode from seconds since January 1, 1970.
        case secondsSince1970
        /// Decode from milliseconds since January 1, 1970.
        case millisecondsSince1970
        /// Decode from an ISO 8601 string, with or without fractional seconds.
        case iso8601
        /// Decode with a custom function.
        case custom(@Sendable (any Decoder) throws -> Date)
    }

    /// How to decode `Data` values.
    public enum DataDecodingStrategy: Sendable {
        /// Use the decoding `Data` defines itself, which expects an array of bytes.
        case deferredToData
        /// Decode from a Base64 string.
        case base64
        /// Decode with a custom function.
        case custom(@Sendable (any Decoder) throws -> Data)
    }

    /// How to decode floating-point values that JSON and TOON have no number for.
    public enum NonConformingFloatDecodingStrategy: Sendable, Hashable {
        /// Throw a `DecodingError`.
        case `throw`
        /// Decode from the given strings.
        case convertFromString(positiveInfinity: String, negativeInfinity: String, nan: String)
    }

    /// How to match the keys in a document with coding keys.
    ///
    /// The keys of `[String: Value]` dictionaries are data, so no strategy changes them.
    public enum KeyDecodingStrategy: Sendable {
        /// Use the keys as they are.
        case useDefaultKeys
        /// Convert `snake_case_keys` to `camelCaseKeys` before matching.
        case convertFromSnakeCase
        /// Convert with a custom function, which receives the full coding path of the key.
        case custom(@Sendable (_ codingPath: [any CodingKey]) -> any CodingKey)
    }
}
