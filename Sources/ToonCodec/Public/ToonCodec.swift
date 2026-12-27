import Foundation

/// Converts between JSON and TOON (Token-Oriented Object Notation).
///
/// Conversions keep member order and exact decimal numbers. To convert Swift values, use
/// ``TOONEncoder`` and ``TOONDecoder``.
public enum ToonCodec {
    /// The version of the TOON specification this library implements.
    public static let specificationVersion = "4.4"

    // MARK: JSON to TOON

    /// Converts JSON text to TOON.
    ///
    /// - Parameters:
    ///   - json: A JSON document with any root value.
    ///   - options: Options for the output, and limits.
    /// - Returns: Canonical TOON, without a trailing newline.
    public static func encode(
        json: String, options: TOONEncodingOptions = .init()
    ) throws(TOONError) -> String {
        try encode(json: UTF8Validation.bytes(of: json, limits: options.limits), options: options)
    }

    /// Converts UTF-8 JSON data to TOON.
    ///
    /// - Parameters:
    ///   - json: A JSON document with any root value.
    ///   - options: Options for the output, and limits.
    /// - Returns: Canonical TOON, without a trailing newline.
    public static func encode(
        json: Data, options: TOONEncodingOptions = .init()
    ) throws(TOONError) -> String {
        try encode(json: UTF8Validation.bytes(of: json, limits: options.limits), options: options)
    }

    private static func encode(json: [UInt8], options: TOONEncodingOptions) throws(TOONError) -> String {
        try options.validate()
        let value = try JSONParser.parse(
            json, duplicateKeys: options.duplicateJSONKeys, limits: options.limits)
        return try TOONEmitter.emit(value, options: options)
    }

    // MARK: TOON to JSON

    /// Converts TOON text to UTF-8 JSON data.
    ///
    /// - Parameters:
    ///   - toon: A TOON document.
    ///   - options: Options for reading the document, and limits.
    ///   - output: Options for the JSON text.
    public static func decode(
        toon: String, options: TOONDecodingOptions = .init(), output: JSONOutputOptions = .compact
    ) throws(TOONError) -> Data {
        Data(try decode(toon: UTF8Validation.bytes(of: toon, limits: options.limits), options, output))
    }

    /// Converts UTF-8 TOON data to UTF-8 JSON data.
    ///
    /// - Parameters:
    ///   - toon: A TOON document.
    ///   - options: Options for reading the document, and limits.
    ///   - output: Options for the JSON text.
    public static func decode(
        toon: Data, options: TOONDecodingOptions = .init(), output: JSONOutputOptions = .compact
    ) throws(TOONError) -> Data {
        Data(try decode(toon: UTF8Validation.bytes(of: toon, limits: options.limits), options, output))
    }

    /// Converts TOON text to JSON text.
    ///
    /// - Parameters:
    ///   - toon: A TOON document.
    ///   - options: Options for reading the document, and limits.
    ///   - output: Options for the JSON text.
    public static func decodeToJSONString(
        toon: String, options: TOONDecodingOptions = .init(), output: JSONOutputOptions = .compact
    ) throws(TOONError) -> String {
        let bytes = try UTF8Validation.bytes(of: toon, limits: options.limits)
        return String(decoding: try decode(toon: bytes, options, output), as: UTF8.self)
    }

    /// Converts UTF-8 TOON data to JSON text.
    ///
    /// - Parameters:
    ///   - toon: A TOON document.
    ///   - options: Options for reading the document, and limits.
    ///   - output: Options for the JSON text.
    public static func decodeToJSONString(
        toon: Data, options: TOONDecodingOptions = .init(), output: JSONOutputOptions = .compact
    ) throws(TOONError) -> String {
        let bytes = try UTF8Validation.bytes(of: toon, limits: options.limits)
        return String(decoding: try decode(toon: bytes, options, output), as: UTF8.self)
    }

    private static func decode(
        toon: [UInt8], _ options: TOONDecodingOptions, _ output: JSONOutputOptions
    ) throws(TOONError) -> [UInt8] {
        try options.validate()
        try output.validate()
        let value = try TOONParser.parse(toon, options: options)
        return try JSONWriter.write(value, options: output, limits: options.limits)
    }

    // MARK: Validation

    /// Checks that a TOON document is valid, and that no line ends in spaces.
    ///
    /// Validation is always strict; ``TOONDecodingOptions/isStrict`` is ignored.
    ///
    /// - Throws: A ``TOONError`` that describes the first problem.
    public static func validate(toon: String, options: TOONDecodingOptions = .init()) throws(TOONError) {
        try options.validate()
        try TOONValidator.validate(UTF8Validation.bytes(of: toon, limits: options.limits), options: options)
    }

    /// Checks that UTF-8 TOON data is a valid document, and that no line ends in spaces.
    ///
    /// Validation is always strict; ``TOONDecodingOptions/isStrict`` is ignored.
    ///
    /// - Throws: A ``TOONError`` that describes the first problem.
    public static func validate(toon: Data, options: TOONDecodingOptions = .init()) throws(TOONError) {
        try options.validate()
        try TOONValidator.validate(UTF8Validation.bytes(of: toon, limits: options.limits), options: options)
    }
}
