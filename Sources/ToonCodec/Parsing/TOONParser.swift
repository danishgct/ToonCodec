/// Parses TOON text into values.
///
/// Scopes are tracked by the depths lines actually have. A scope's *content depth* is one more than the
/// depth of the line that opens it; its *base depth* is the depth of its first line. They differ only
/// after a recovered indentation jump (§14.4), and using the base depth for all further lines of the
/// scope gives exactly the shift that recovery describes.
struct TOONParser {
    private let scanner: TokenScanner
    private let tokens: TokenParser
    private let isStrict: Bool
    private var reader: LineReader
    private var meter: ResourceMeter
    /// The number of open header scopes that have consumed a line. Blank lines are errors within them.
    private var openHeaderSpans = 0

    private var bytes: [UInt8] { scanner.bytes }

    /// - Parameter bytes: Well-formed UTF-8.
    static func parse(_ bytes: [UInt8], options: TOONDecodingOptions) throws(TOONError) -> JSONValue {
        do {
            var parser = try TOONParser(bytes: bytes, options: options)
            return try parser.parseDocument()
        } catch {
            throw error.located(in: bytes)
        }
    }

    private init(bytes: [UInt8], options: TOONDecodingOptions) throws(TOONError) {
        scanner = TokenScanner(bytes: bytes)
        tokens = TokenParser(scanner: scanner)
        isStrict = options.isStrict
        reader = try LineReader(bytes: bytes, indentSize: options.indentSize, isStrict: options.isStrict)
        meter = ResourceMeter(limits: options.limits)
    }

    // MARK: Document

    /// Determines the root form (§5) and parses the document.
    private mutating func parseDocument() throws(TOONError) -> JSONValue {
        guard let first = reader.current else {
            try meter.countValue(at: 0)
            try meter.checkDepth(1, at: 0)
            return .object(OrderedObject())
        }
        guard first.depth == 0 else { throw overIndented(first) }

        let content = first.content
        let structure = scanner.structure(of: content)

        if structure.colon != nil, let bracket = structure.bracket {
            let header = try parseHeader(content, bracket: bracket, depth: 1)
            if header.key == nil {
                try consumeLine(first)
                let value = try parseBody(of: header, lineDepth: 0, depth: 1)
                try requireEnd()
                return value
            }
        } else if bytes.matches("[]", in: content) {
            try consumeLine(first)
            try requireEnd()
            return try emptyArray(depth: 1, at: content.lowerBound)
        } else if structure.colon == nil {
            try consumeLine(first)
            guard reader.current == nil else { throw missingColon(content) }
            return try parsePrimitive(content)
        }

        try meter.countValue(at: content.lowerBound)
        try meter.checkDepth(1, at: content.lowerBound)
        var object = OrderedObject()
        try parseFields(into: &object, baseDepth: 0, depth: 1)
        // Fields consume every line at depth 0, so a remaining line is too deep.
        if let line = reader.current { throw overIndented(line) }
        return .object(object)
    }

    private func requireEnd() throws(TOONError) {
        guard let line = reader.current else { return }
        throw TOONError(
            .invalidSyntax,
            "Text follows the end of the document's root value",
            at: line.content.lowerBound,
            actual: TOONError.excerpt(bytes, line.content)
        )
    }

    // MARK: Scopes

    private mutating func consumeLine(_ line: Line) throws(TOONError) {
        if let blankLine = line.precedingBlankLine, isStrict, openHeaderSpans > 0 {
            throw TOONError(
                .unexpectedBlankLine, "A blank line stands inside an array or table", at: blankLine)
        }
        try reader.advance()
    }

    /// Returns the depth of the first line in a scope, or `nil` if the scope is empty.
    private func openScope(contentDepth: Int) throws(TOONError) -> Int? {
        guard let line = reader.current, line.depth >= contentDepth else { return nil }
        if line.depth > contentDepth, isStrict {
            throw TOONError(
                .invalidIndentation,
                "The indentation skips a level",
                at: line.content.lowerBound,
                expected: "depth \(contentDepth)",
                actual: "depth \(line.depth)"
            )
        }
        return line.depth
    }

    /// Checks that the line after a scope belongs to an enclosing one.
    private func closeScope(contentDepth: Int) throws(TOONError) {
        if let line = reader.current, line.depth >= contentDepth { throw overIndented(line) }
    }

    // MARK: Objects

    private mutating func parseFields(
        into object: inout OrderedObject, baseDepth: Int, depth: Int
    ) throws(TOONError) {
        while let line = reader.current, line.depth == baseDepth {
            try consumeLine(line)
            try parseField(line.content, lineDepth: baseDepth, into: &object, depth: depth)
        }
    }

    /// Parses a field and the content of any scope it opens.
    ///
    /// - Parameters:
    ///   - lineDepth: The depth the field stands at, which for a field on a hyphen line is one more than
    ///     the depth of the line (§10).
    ///   - depth: The nesting depth of `object`.
    private mutating func parseField(
        _ content: Range<Int>, lineDepth: Int, into object: inout OrderedObject, depth: Int
    ) throws(TOONError) {
        let structure = scanner.structure(of: content)
        guard let colon = structure.colon else { throw missingColon(content) }

        let key: String
        let value: JSONValue
        if let bracket = structure.bracket {
            let header = try parseHeader(content, bracket: bracket, depth: depth + 1)
            guard let headerKey = header.key else { throw misplacedHeader(at: content.lowerBound) }
            key = headerKey
            do {
                value = try parseBody(of: header, lineDepth: lineDepth, depth: depth + 1)
            } catch {
                throw error.nested(in: key)
            }
        } else {
            key = try tokens.key(scanner.trimmed(content.lowerBound..<colon), meter: meter)
            do {
                value = try parseFieldValue(
                    scanner.trimmed(colon + 1..<content.upperBound), lineDepth: lineDepth, depth: depth + 1)
            } catch {
                throw error.nested(in: key)
            }
        }
        try insert(value, for: key, at: content.lowerBound, into: &object)
    }

    private mutating func parseFieldValue(
        _ content: Range<Int>, lineDepth: Int, depth: Int
    ) throws(TOONError) -> JSONValue {
        if content.isEmpty { return try parseNestedObject(lineDepth: lineDepth, depth: depth, at: content.lowerBound) }
        if bytes.matches("[]", in: content) { return try emptyArray(depth: depth, at: content.lowerBound) }
        return try parsePrimitive(content)
    }

    private mutating func parseNestedObject(
        lineDepth: Int, depth: Int, at offset: Int
    ) throws(TOONError) -> JSONValue {
        try meter.countValue(at: offset)
        try meter.checkDepth(depth, at: offset)
        var object = OrderedObject()
        if let baseDepth = try openScope(contentDepth: lineDepth + 1) {
            try parseFields(into: &object, baseDepth: baseDepth, depth: depth)
            try closeScope(contentDepth: lineDepth + 1)
        }
        return .object(object)
    }

    private func insert(
        _ value: JSONValue, for key: String, at offset: Int, into object: inout OrderedObject
    ) throws(TOONError) {
        if !object.set(value, for: key), isStrict {
            throw TOONError(.duplicateKey, "The object repeats the key \(TOONError.excerpt(key))", at: offset)
        }
        try meter.checkCollection(count: object.count, at: offset)
    }

    // MARK: Arrays and tables

    private func parseHeader(
        _ content: Range<Int>, bracket: Int, depth: Int
    ) throws(TOONError) -> Header {
        try HeaderParser.parse(
            content, bracket: bracket, depth: depth, tokens: tokens, isStrict: isStrict, meter: meter)
    }

    /// Parses what a header introduces.
    ///
    /// - Parameters:
    ///   - lineDepth: The depth the header stands at.
    ///   - depth: The nesting depth of the resulting container.
    private mutating func parseBody(
        of header: Header, lineDepth: Int, depth: Int
    ) throws(TOONError) -> JSONValue {
        try meter.countValue(at: header.offset)
        try meter.checkDepth(depth, at: header.offset)

        if let fields = header.fields, header.isKeyed {
            let object = try parseEntries(header, fields: fields, lineDepth: lineDepth, depth: depth)
            try checkCount(object.rowCount, against: header, unit: "entries")
            return .object(object.value)
        }
        let elements: [JSONValue]
        let unit: String
        if let fields = header.fields {
            elements = try parseRows(header, fields: fields, lineDepth: lineDepth, depth: depth)
            unit = "rows"
        } else if !header.inlineContent.isEmpty {
            elements = try parseInlineValues(header)
            unit = "values"
        } else {
            elements = try parseListItems(lineDepth: lineDepth, depth: depth)
            unit = "items"
        }
        try checkCount(elements.count, against: header, unit: unit)
        return .array(elements)
    }

    private func checkCount(_ count: Int, against header: Header, unit: String) throws(TOONError) {
        guard isStrict, header.declaredCount != count else { return }
        throw TOONError(
            .countMismatch,
            "The declared length does not match the content",
            at: header.offset,
            expected: header.declaredCount.map { "\($0) \(unit)" } ?? "more \(unit) than can be counted",
            actual: "\(count)"
        )
    }

    private mutating func parseInlineValues(_ header: Header) throws(TOONError) -> [JSONValue] {
        var cursor = TokenCursor(header.inlineContent, delimiter: header.delimiter)
        var values: [JSONValue] = []
        while let token = cursor.next(scanner) {
            do {
                values.append(try parsePrimitive(token))
            } catch {
                throw error.nested(at: values.count)
            }
            try meter.checkCollection(count: values.count, at: token.lowerBound)
        }
        return values
    }

    private mutating func parseListItems(lineDepth: Int, depth: Int) throws(TOONError) -> [JSONValue] {
        var items: [JSONValue] = []
        guard let baseDepth = try openScope(contentDepth: lineDepth + 1) else { return items }
        while let line = reader.current, line.depth == baseDepth, isListItem(line.content) {
            try consumeLine(line)
            if items.isEmpty { openHeaderSpans += 1 }
            do {
                items.append(try parseListItem(line.content, lineDepth: baseDepth, depth: depth + 1))
            } catch {
                throw error.nested(at: items.count)
            }
            try meter.checkCollection(count: items.count, at: line.content.lowerBound)
        }
        if !items.isEmpty { openHeaderSpans -= 1 }
        try closeScope(contentDepth: lineDepth + 1)
        return items
    }

    private func isListItem(_ content: Range<Int>) -> Bool {
        bytes[content.lowerBound] == .minus
            && (content.count == 1 || bytes[content.lowerBound + 1] == .space)
    }

    /// - Parameter depth: The nesting depth of the item if it is a container.
    private mutating func parseListItem(
        _ line: Range<Int>, lineDepth: Int, depth: Int
    ) throws(TOONError) -> JSONValue {
        let content = scanner.trimmed(line.lowerBound + 1..<line.upperBound)
        if bytes.matches("[]", in: content) { return try emptyArray(depth: depth, at: content.lowerBound) }

        if !content.isEmpty {
            let structure = scanner.structure(of: content)
            guard structure.colon != nil else { return try parsePrimitive(content) }
            // An unquoted "[" directly after the hyphen is a header without a key.
            if structure.bracket == content.lowerBound {
                let header = try parseHeader(content, bracket: content.lowerBound, depth: depth)
                guard header.fields == nil else { throw misplacedHeader(at: content.lowerBound) }
                return try parseBody(of: header, lineDepth: lineDepth, depth: depth)
            }
        }

        try meter.countValue(at: line.lowerBound)
        try meter.checkDepth(depth, at: line.lowerBound)
        var object = OrderedObject()
        if !content.isEmpty {
            try parseField(content, lineDepth: lineDepth + 1, into: &object, depth: depth)
            try parseFields(into: &object, baseDepth: lineDepth + 1, depth: depth)
        }
        try closeScope(contentDepth: lineDepth + 1)
        return .object(object)
    }

    private mutating func parseRows(
        _ header: Header, fields: FieldList, lineDepth: Int, depth: Int
    ) throws(TOONError) -> [JSONValue] {
        var rows: [JSONValue] = []
        guard let baseDepth = try openScope(contentDepth: lineDepth + 1) else { return rows }
        while let line = reader.current, line.depth == baseDepth {
            // A colon before the first delimiter means the line is not a row (§9.3).
            if let first = scanner.firstUnquoted(header.delimiter, or: .colon, in: line.content),
                bytes[first] == .colon
            {
                break
            }
            try consumeLine(line)
            if rows.isEmpty { openHeaderSpans += 1 }
            do {
                rows.append(try parseCells(line.content, header: header, fields: fields, depth: depth + 1))
            } catch {
                throw error.nested(at: rows.count)
            }
            try meter.checkCollection(count: rows.count, at: line.content.lowerBound)
        }
        if !rows.isEmpty { openHeaderSpans -= 1 }
        try closeScope(contentDepth: lineDepth + 1)
        return rows
    }

    private mutating func parseEntries(
        _ header: Header, fields: FieldList, lineDepth: Int, depth: Int
    ) throws(TOONError) -> (value: OrderedObject, rowCount: Int) {
        var object = OrderedObject()
        var rowCount = 0
        guard let baseDepth = try openScope(contentDepth: lineDepth + 1) else { return (object, rowCount) }
        while let line = reader.current, line.depth == baseDepth {
            try consumeLine(line)
            if rowCount == 0 { openHeaderSpans += 1 }
            rowCount += 1
            guard let colon = scanner.structure(of: line.content).colon else { throw missingColon(line.content) }
            let key = try tokens.key(scanner.trimmed(line.content.lowerBound..<colon), meter: meter)
            let value: JSONValue
            do {
                let cells = scanner.trimmed(colon + 1..<line.content.upperBound)
                value = try parseCells(cells, header: header, fields: fields, depth: depth + 1)
            } catch {
                throw error.nested(in: key)
            }
            try insert(value, for: key, at: line.content.lowerBound, into: &object)
        }
        if rowCount > 0 { openHeaderSpans -= 1 }
        try closeScope(contentDepth: lineDepth + 1)
        return (object, rowCount)
    }

    /// Parses the cells of a row into an object with the header's fields.
    private mutating func parseCells(
        _ content: Range<Int>, header: Header, fields: FieldList, depth: Int
    ) throws(TOONError) -> JSONValue {
        let start = TokenCursor(content, delimiter: header.delimiter)
        var cursor = start
        guard let value = try parseObject(fields, cells: &cursor, at: content.lowerBound), cursor.next(scanner) == nil
        else {
            throw TOONError(
                .countMismatch,
                "The row width does not match the header",
                at: content.lowerBound,
                expected: "\(fields.leafCount) cells",
                actual: "\(start.count(scanner))"
            )
        }
        return value
    }

    /// Builds an object from the next cells, or returns `nil` if there are too few.
    private mutating func parseObject(
        _ fields: FieldList, cells: inout TokenCursor, at offset: Int
    ) throws(TOONError) -> JSONValue? {
        var values: [JSONValue] = []
        values.reserveCapacity(fields.keyList.count)
        for field in fields.fields {
            let value: JSONValue
            if let group = field.group {
                guard let object = try parseObject(group, cells: &cells, at: offset) else { return nil }
                value = object
            } else {
                guard let cell = cells.next(scanner) else { return nil }
                do {
                    value = try parsePrimitive(cell)
                } catch {
                    throw error.nested(in: fields.keyList.keys[field.slot])
                }
            }
            if field.slot < values.count {
                values[field.slot] = value
            } else {
                values.append(value)
            }
        }
        try meter.countValue(at: offset)
        return .object(OrderedObject(keyList: fields.keyList, values: values))
    }

    // MARK: Primitives

    private mutating func parsePrimitive(_ range: Range<Int>) throws(TOONError) -> JSONValue {
        try meter.countValue(at: range.lowerBound)
        return try tokens.value(range, meter: meter)
    }

    private mutating func emptyArray(depth: Int, at offset: Int) throws(TOONError) -> JSONValue {
        try meter.countValue(at: offset)
        try meter.checkDepth(depth, at: offset)
        return .array([])
    }

    // MARK: Errors

    private func missingColon(_ content: Range<Int>) -> TOONError {
        TOONError(
            .invalidSyntax,
            "The line is not a field",
            at: content.lowerBound,
            expected: "a key followed by \":\"",
            actual: TOONError.excerpt(bytes, content)
        )
    }

    private func misplacedHeader(at offset: Int) -> TOONError {
        TOONError(.malformedHeader, "A header without a key is not allowed here", at: offset)
    }

    private func overIndented(_ line: Line) -> TOONError {
        TOONError(
            .invalidIndentation,
            "The line does not belong to any object or array at its depth",
            at: line.content.lowerBound,
            actual: TOONError.excerpt(bytes, line.content)
        )
    }
}
