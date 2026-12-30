/// Writes values as canonical TOON.
///
/// The form of each value follows from its shape and position alone (TOON §9), so the same value and
/// options always give the same text.
struct TOONEmitter {
    private let formatter: TOONTextFormatter
    private let delimiter: TOONDelimiter
    private let indentSize: Int
    private var output: BoundedOutput

    static func emit(_ value: JSONValue, options: TOONEncodingOptions) throws(TOONError) -> String {
        var emitter = TOONEmitter(options: options)
        try emitter.emitRoot(value)
        try emitter.checkOutputSize()
        return String(decoding: emitter.output.bytes, as: UTF8.self)
    }

    private init(options: TOONEncodingOptions) {
        formatter = TOONTextFormatter(delimiter: options.delimiter.byte)
        delimiter = options.delimiter
        indentSize = options.indentSize
        output = BoundedOutput(maximumBytes: options.limits.maximumOutputBytes)
    }

    // MARK: Root and fields

    private mutating func emitRoot(_ value: JSONValue) throws(TOONError) {
        switch value {
        case .object(let object):
            if let shape = Self.keyedShape(of: object) {
                try emitKeyedTable(object, shape: shape, depth: 0)
            } else {
                try emitFields(of: object, depth: 0)
            }
        case .array(let elements):
            if elements.isEmpty {
                appendEmptyArray()
            } else {
                try emitArray(elements, depth: 0, allowsTable: true)
            }
        case .null, .bool, .number, .string:
            formatter.append(primitive: value, to: &output, isRoot: true)
        }
    }

    private mutating func emitFields(of object: OrderedObject, depth: Int) throws(TOONError) {
        for (key, value) in zip(object.keys, object.values) {
            try startLine(depth: depth)
            try emitField(key, value, depth: depth)
            try checkOutputSize()
        }
    }

    /// Emits a field whose line has been started, including the content of any scope it opens.
    private mutating func emitField(_ key: String, _ value: JSONValue, depth: Int) throws(TOONError) {
        formatter.append(key: key, to: &output)
        switch value {
        case .object(let object):
            if let shape = Self.keyedShape(of: object) {
                try emitKeyedTable(object, shape: shape, depth: depth)
            } else {
                output.append(.colon)
                try emitFields(of: object, depth: depth + 1)
            }
        case .array(let elements):
            if elements.isEmpty {
                output.append(contentsOf: [.colon, .space])
                appendEmptyArray()
            } else {
                try emitArray(elements, depth: depth, allowsTable: true)
            }
        case .null, .bool, .number, .string:
            output.append(contentsOf: [.colon, .space])
            formatter.append(primitive: value, to: &output)
        }
    }

    // MARK: Arrays

    /// Emits the header of an array at the current position, then its content.
    ///
    /// - Parameter allowsTable: Whether the position permits a header with a field list. An array that is
    ///   itself a list item must use list form (§9.4).
    private mutating func emitArray(
        _ elements: [JSONValue], depth: Int, allowsTable: Bool
    ) throws(TOONError) {
        if elements.allSatisfy(\.isPrimitive) {
            appendHeader(count: elements.count)
            for (position, element) in elements.enumerated() {
                output.append(position == 0 ? .space : delimiter.byte)
                formatter.append(primitive: element, to: &output)
                try checkOutputSize()
            }
        } else if allowsTable, let shape = TableShape(of: elements) {
            appendHeader(count: elements.count, shape: shape)
            for element in elements {
                try startLine(depth: depth + 1)
                var isFirst = true
                appendCells(of: element, shape: shape, isFirst: &isFirst)
            }
        } else {
            appendHeader(count: elements.count)
            for element in elements {
                try startLine(depth: depth + 1)
                try emitListItem(element, depth: depth + 1)
            }
        }
    }

    private mutating func emitListItem(_ value: JSONValue, depth: Int) throws(TOONError) {
        output.append(.minus)
        switch value {
        case .object(let object):
            guard let firstKey = object.keys.first, let firstValue = object.values.first else { return }
            output.append(.space)
            // The first field shares the hyphen's line but stands one level deeper (§10).
            try emitField(firstKey, firstValue, depth: depth + 1)
            for (key, value) in zip(object.keys, object.values).dropFirst() {
                try startLine(depth: depth + 1)
                try emitField(key, value, depth: depth + 1)
            }
        case .array(let elements):
            output.append(.space)
            if elements.isEmpty {
                appendHeader(count: 0)
            } else {
                try emitArray(elements, depth: depth, allowsTable: false)
            }
        case .null, .bool, .number, .string:
            output.append(.space)
            formatter.append(primitive: value, to: &output)
        }
    }

    // MARK: Tables

    private static func keyedShape(of object: OrderedObject) -> TableShape? {
        object.count >= 2 ? TableShape(of: object.values) : nil
    }

    private mutating func emitKeyedTable(
        _ object: OrderedObject, shape: TableShape, depth: Int
    ) throws(TOONError) {
        appendHeader(count: object.count, isKeyed: true, shape: shape)
        for (key, value) in zip(object.keys, object.values) {
            try startLine(depth: depth + 1)
            formatter.append(key: key, to: &output)
            output.append(contentsOf: [.colon, .space])
            var isFirst = true
            appendCells(of: value, shape: shape, isFirst: &isFirst)
        }
    }

    private mutating func appendCells(of value: JSONValue, shape: TableShape, isFirst: inout Bool) {
        guard case .object(let object) = value else { return }
        for (position, column) in shape.columns.enumerated() {
            if output.exceeded { return }
            guard let member = object.member(column.key, likelyAt: position) else { continue }
            if let group = column.group {
                appendCells(of: member, shape: group, isFirst: &isFirst)
            } else {
                if !isFirst { output.append(delimiter.byte) }
                isFirst = false
                formatter.append(primitive: member, to: &output)
            }
        }
    }

    // MARK: Pieces

    private mutating func appendHeader(count: Int, isKeyed: Bool = false, shape: TableShape? = nil) {
        output.append(.openBracket)
        output.appendDigits(of: UInt64(count))
        if isKeyed { output.append(.colon) }
        if delimiter != .comma { output.append(delimiter.byte) }
        output.append(.closeBracket)
        if let shape { appendFieldList(shape) }
        output.append(.colon)
    }

    private mutating func appendFieldList(_ shape: TableShape) {
        output.append(.openBrace)
        for (position, column) in shape.columns.enumerated() {
            if output.exceeded { return }
            if position > 0 { output.append(delimiter.byte) }
            formatter.append(key: column.key, to: &output)
            if let group = column.group { appendFieldList(group) }
        }
        output.append(.closeBrace)
    }

    private mutating func appendEmptyArray() {
        output.append(contentsOf: [.openBracket, .closeBracket])
    }

    private mutating func startLine(depth: Int) throws(TOONError) {
        if !output.isEmpty { output.append(.lineFeed) }
        output.append(contentsOf: repeatElement(.space, count: indentSize * depth))
        try checkOutputSize()
    }

    private func checkOutputSize() throws(TOONError) {
        try output.checkLimit()
    }
}
