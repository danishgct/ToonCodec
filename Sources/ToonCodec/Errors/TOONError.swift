import Foundation

/// An error found while converting between JSON and TOON.
///
/// The error describes the input or the configuration; the library has no error that reports a fault of
/// its own. Messages quote short parts of the input, and ``path`` holds whole keys, so treat errors as sensitive
/// if the input is.
public struct TOONError: Error, Sendable, Hashable {
    /// The kind of problem.
    public enum Category: Sendable, Hashable, CaseIterable {
        /// JSON input does not match the JSON grammar.
        case invalidJSON
        /// TOON input has a line or token that is not allowed where it stands.
        case invalidSyntax
        /// A TOON array or keyed header does not match the header grammar.
        case malformedHeader
        /// Indentation is not a multiple of the indent size, contains tabs, or skips a level.
        case invalidIndentation
        /// A blank line stands inside an array or table.
        case unexpectedBlankLine
        /// A quoted string is unterminated, or has an invalid escape or trailing characters.
        case invalidString
        /// Byte input is not well-formed UTF-8.
        case invalidUTF8
        /// A declared length or a row width differs from the actual count.
        case countMismatch
        /// An object or field list repeats a key.
        case duplicateKey
        /// A number is outside the supported exponent range.
        case numberOutOfRange
        /// A line ends in spaces. Only validation reports this.
        case trailingWhitespace
        /// A configured resource limit was exceeded.
        case resourceLimitExceeded
        /// An option has a value outside its allowed range.
        case invalidConfiguration
    }

    /// The error's fields, kept behind one reference.
    ///
    /// Typed throws reserve space for the error in the frame of every caller. The parsers are recursive, so
    /// storing the fields inline would multiply the stack each nesting level needs.
    private final class Storage: Sendable {
        let fields: Fields
        init(_ fields: Fields) { self.fields = fields }
    }

    private struct Fields: Sendable, Hashable {
        var category: Category
        var message: String
        var line: Int?
        var column: Int?
        var path: [String] = []
        var expected: String?
        var actual: String?
        /// The byte offset of the problem until it is resolved to a line and column.
        var offset: Int?
    }

    private let storage: Storage

    /// The kind of problem.
    public var category: Category { storage.fields.category }
    /// A description of the problem for people.
    public var message: String { storage.fields.message }
    /// The 1-based line, if the problem has a position in the input.
    public var line: Int? { storage.fields.line }
    /// The 1-based column, counted in Unicode scalars, if the problem has a position in the input.
    public var column: Int? { storage.fields.column }
    /// The keys and `[index]` components leading to the value that contains the problem.
    public var path: [String] { storage.fields.path }
    /// What the grammar or limit called for, if that can be stated.
    public var expected: String? { storage.fields.expected }
    /// What was found instead, if that can be stated.
    public var actual: String? { storage.fields.actual }

    init(
        _ category: Category,
        _ message: String,
        at offset: Int? = nil,
        expected: String? = nil,
        actual: String? = nil
    ) {
        storage = Storage(
            Fields(category: category, message: message, expected: expected, actual: actual, offset: offset))
    }

    private init(_ fields: Fields) { storage = Storage(fields) }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.storage.fields == rhs.storage.fields }
    public func hash(into hasher: inout Hasher) { hasher.combine(storage.fields) }
}

extension TOONError {
    /// Adds an enclosing key while the error propagates outward.
    func nested(in key: String) -> TOONError {
        var fields = storage.fields
        fields.path.insert(key, at: 0)
        return TOONError(fields)
    }

    func nested(at index: Int) -> TOONError { nested(in: "[\(index)]") }

    /// Converts the byte offset to a line and column. Doing so only on failure keeps parsing free of
    /// position bookkeeping.
    func located(in bytes: [UInt8]) -> TOONError {
        guard let offset = storage.fields.offset else { return self }
        let end = min(offset, bytes.count)
        var line = 1
        var lineStart = 0
        for index in 0..<end where bytes[index] == .lineFeed {
            line += 1
            lineStart = index + 1
        }
        var fields = storage.fields
        fields.offset = nil
        fields.line = line
        // Every scalar has exactly one byte that is not a UTF-8 continuation byte.
        fields.column = 1 + bytes[lineStart..<end].count { $0 & 0xC0 != 0x80 }
        return TOONError(fields)
    }

    /// A short, printable form of a key for use in messages.
    static func excerpt(_ key: String) -> String {
        let bytes = Array(key.utf8.prefix(121))
        return excerpt(bytes, bytes.indices)
    }

    /// A short, printable form of input for use in messages.
    static func excerpt(_ bytes: [UInt8], _ range: Range<Int>) -> String {
        let text = String(decoding: bytes[range.prefix(120)], as: UTF8.self)
        let shortened = text.prefix(40)
        return shortened.debugDescription + (shortened.utf8.count < range.count ? "…" : "")
    }
}

extension TOONError: CustomStringConvertible {
    public var description: String {
        var text = message
        switch (expected, actual) {
        case (let expected?, let actual?): text += " (expected \(expected), found \(actual))"
        case (let expected?, nil): text += " (expected \(expected))"
        case (nil, let actual?): text += " (found \(actual))"
        case (nil, nil): break
        }
        if let line, let column { text += " at line \(line), column \(column)" }
        if !path.isEmpty { text += " in \(path.joined(separator: "."))" }
        return text
    }
}

extension TOONError: LocalizedError {
    public var errorDescription: String? { description }
}
