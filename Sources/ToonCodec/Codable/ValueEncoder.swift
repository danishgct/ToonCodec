import Foundation

/// The options a ``TOONEncoder`` passes to its containers.
struct ValueEncodingOptions {
    let date: TOONEncoder.DateEncodingStrategy
    let data: TOONEncoder.DataEncodingStrategy
    let float: TOONEncoder.NonConformingFloatEncodingStrategy
    let key: TOONEncoder.KeyEncodingStrategy
    let userInfo: [CodingUserInfoKey: any Sendable]
    let maximumDepth: Int
    let limitsState: EncodingLimitsState
}

/// Shared by all containers so a non-throwing container request can report an exceeded depth.
final class EncodingLimitsState {
    var exceededDepth = false
}

/// A value under construction. Containers are handed out while incomplete, so they share a reference.
final class ValueNode {
    private enum Storage {
        case unset
        case value(JSONValue)
        case array([ValueNode])
        case object(KeyList, [ValueNode])
    }

    private var storage = Storage.unset
    /// The first misuse of the `Encoder` API, which its non-throwing requirements cannot report directly.
    private var misuse: String?

    init() {}

    var isUnset: Bool { if case .unset = storage { true } else { false } }
    var count: Int { if case .array(let elements) = storage { elements.count } else { 0 } }

    func set(_ value: JSONValue) {
        guard isUnset else { return recordMisuse("A value was encoded where one was already encoded") }
        storage = .value(value)
    }

    func becomeArray() {
        switch storage {
        case .unset: storage = .array([])
        case .array: break
        default: recordMisuse("An unkeyed container was requested after another kind of value was encoded")
        }
    }

    func becomeObject() {
        switch storage {
        case .unset: storage = .object(KeyList(), [])
        case .object: break
        default: recordMisuse("A keyed container was requested after another kind of value was encoded")
        }
    }

    func appendElement() -> ValueNode {
        let node = ValueNode()
        if case .array(var elements) = storage {
            storage = .unset
            elements.append(node)
            storage = .array(elements)
        }
        return node
    }

    /// Returns a new node for `key`, replacing any earlier one.
    func member(_ key: String) -> ValueNode {
        let node = ValueNode()
        if case .object(var keys, var values) = storage {
            storage = .unset
            if let position = keys.position(of: key) {
                values[position] = node
            } else {
                keys.append(key)
                values.append(node)
            }
            storage = .object(keys, values)
        }
        return node
    }

    /// Returns the existing node for `key`, so that nested containers for one key are merged.
    func existingMember(_ key: String) -> ValueNode? {
        guard case .object(let keys, let values) = storage else { return nil }
        return keys.position(of: key).map { values[$0] }
    }

    /// Gives the members of a dictionary a deterministic order.
    func sortMembers() {
        guard case .object(let keys, let values) = storage else { return }
        var sortedKeys = KeyList()
        var sortedValues: [ValueNode] = []
        sortedValues.reserveCapacity(values.count)
        for (key, value) in zip(keys.keys, values).sorted(by: { $0.0.precedesByScalars($1.0) }) {
            sortedKeys.append(key)
            sortedValues.append(value)
        }
        storage = .object(sortedKeys, sortedValues)
    }

    private func recordMisuse(_ message: String) {
        if misuse == nil { misuse = message }
    }

    /// Converts the finished tree. A node that nothing was encoded into becomes an empty object.
    func resolve(depth: Int = 1, maximumDepth: Int) throws -> JSONValue {
        if let misuse {
            throw EncodingError.invalidValue(self, .init(codingPath: [], debugDescription: misuse))
        }
        func checkDepth() throws {
            guard depth <= maximumDepth else { throw TOONError.limit("nesting depth", maximumDepth) }
        }
        switch storage {
        case .unset:
            try checkDepth()
            return .object(OrderedObject())
        case .value(let value): return value
        case .array(let elements):
            try checkDepth()
            return .array(try elements.map { try $0.resolve(depth: depth + 1, maximumDepth: maximumDepth) })
        case .object(let keys, let values):
            try checkDepth()
            return .object(
                OrderedObject(
                    keyList: keys,
                    values: try values.map { try $0.resolve(depth: depth + 1, maximumDepth: maximumDepth) }
                ))
        }
    }
}

/// Encodes one value into a node.
struct ValueEncoder: Encoder {
    let node: ValueNode
    let options: ValueEncodingOptions
    let codingPath: [any CodingKey]
    /// Whether keys are dictionary data that the key strategy must not change.
    var keepsKeys = false

    var userInfo: [CodingUserInfoKey: Any] { options.userInfo }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        if permitsContainer { node.becomeObject() }
        return KeyedEncodingContainer(KeyedValueEncodingContainer(encoder: self))
    }

    func unkeyedContainer() -> any UnkeyedEncodingContainer {
        if permitsContainer { node.becomeArray() }
        return UnkeyedValueEncodingContainer(encoder: self)
    }

    // A container has depth one greater than its coding path. The protocol cannot throw here, so
    // retain the failure and leave the node unset instead of allocating a deeper container.
    private var permitsContainer: Bool {
        guard codingPath.count < options.maximumDepth else {
            options.limitsState.exceededDepth = true
            return false
        }
        return true
    }

    func singleValueContainer() -> any SingleValueEncodingContainer {
        SingleValueContainer(encoder: self)
    }

    func nested(_ node: ValueNode, _ key: any CodingKey) -> ValueEncoder {
        ValueEncoder(node: node, options: options, codingPath: codingPath + [key])
    }

    func name(for key: any CodingKey) -> String {
        if keepsKeys { return key.stringValue }
        switch options.key {
        case .useDefaultKeys: return key.stringValue
        case .convertToSnakeCase: return SnakeCase.fromCamelCase(key.stringValue)
        case .custom(let convert): return convert(codingPath + [key]).stringValue
        }
    }

    // MARK: Values

    func encodeFloatingPoint(_ value: some BinaryFloatingPoint & LosslessStringConvertible) throws {
        if let number = JSONNumber(value) { return node.set(.number(number)) }
        switch options.float {
        case .null:
            node.set(.null)
        case .convertToString(let positiveInfinity, let negativeInfinity, let nan):
            node.set(.string(value.isNaN ? nan : value < 0 ? negativeInfinity : positiveInfinity))
        case .throw:
            throw invalid(value, "\(value) cannot be represented as a number in TOON")
        }
    }

    func encode<Value: Encodable>(_ value: Value) throws {
        switch value {
        case let value as String: node.set(.string(value))
        case let value as Date: try encode(value)
        case let value as Data: try encode(value)
        case let value as URL: node.set(.string(value.absoluteString))
        case let value as Decimal:
            if case .number(let number) = JSONNumber.parse(value.description) {
                node.set(.number(number))
            } else {
                try encodeFloatingPoint(Double.nan)
            }
        default:
            // Recursive models, including reference cycles, must fail before the stack overflows.
            guard codingPath.count <= options.maximumDepth else {
                throw TOONError.limit("nesting depth", options.maximumDepth)
            }
            var encoder = self
            encoder.keepsKeys = value is any StringKeyedDictionaryMarker
            try value.encode(to: encoder)
            if value is any DictionaryMarker { node.sortMembers() }
        }
    }

    private func encode(_ date: Date) throws {
        switch options.date {
        case .deferredToDate: try date.encode(to: self)
        case .secondsSince1970: try encodeFloatingPoint(date.timeIntervalSince1970)
        case .millisecondsSince1970: try encodeFloatingPoint(date.timeIntervalSince1970 * 1000)
        case .iso8601: node.set(.string(date.formatted(.iso8601)))
        case .custom(let encode): try encode(date, self)
        }
    }

    private func encode(_ data: Data) throws {
        switch options.data {
        case .deferredToData: try data.encode(to: self)
        case .base64: node.set(.string(data.base64EncodedString()))
        case .custom(let encode): try encode(data, self)
        }
    }

    private func invalid(_ value: Any, _ description: String) -> EncodingError {
        .invalidValue(value, .init(codingPath: codingPath, debugDescription: description))
    }
}

// MARK: - Containers

private struct KeyedValueEncodingContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let encoder: ValueEncoder
    var codingPath: [any CodingKey] { encoder.codingPath }

    private func node(_ key: Key) -> ValueNode { encoder.node.member(encoder.name(for: key)) }

    private func member(_ key: any CodingKey) -> ValueEncoder {
        encoder.nested(encoder.node.member(encoder.name(for: key)), key)
    }

    private func container(_ key: any CodingKey) -> ValueEncoder {
        let name = encoder.name(for: key)
        return encoder.nested(encoder.node.existingMember(name) ?? encoder.node.member(name), key)
    }

    func encodeNil(forKey key: Key) { node(key).set(.null) }
    func encode(_ value: Bool, forKey key: Key) { node(key).set(.bool(value)) }
    func encode(_ value: String, forKey key: Key) { node(key).set(.string(value)) }
    func encode(_ value: Double, forKey key: Key) throws { try member(key).encodeFloatingPoint(value) }
    func encode(_ value: Float, forKey key: Key) throws { try member(key).encodeFloatingPoint(value) }
    func encode(_ value: Int, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: Int8, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: Int16, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: Int32, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: Int64, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: UInt, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: UInt8, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: UInt16, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: UInt32, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: UInt64, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func encode(_ value: Int128, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func encode(_ value: UInt128, forKey key: Key) { node(key).set(.number(JSONNumber(value))) }
    func encode(_ value: some Encodable, forKey key: Key) throws { try member(key).encode(value) }

    func nestedContainer<NestedKey: CodingKey>(
        keyedBy keyType: NestedKey.Type, forKey key: Key
    ) -> KeyedEncodingContainer<NestedKey> {
        container(key).container(keyedBy: keyType)
    }

    func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        container(key).unkeyedContainer()
    }

    func superEncoder() -> any Encoder { member(AnyKey.super) }
    func superEncoder(forKey key: Key) -> any Encoder { member(key) }
}

private struct UnkeyedValueEncodingContainer: UnkeyedEncodingContainer {
    let encoder: ValueEncoder
    var codingPath: [any CodingKey] { encoder.codingPath }
    var count: Int { encoder.node.count }

    private func newElement() -> ValueNode { encoder.node.appendElement() }

    private func element() -> ValueEncoder {
        let index = count
        return encoder.nested(newElement(), AnyKey(index: index))
    }

    func encodeNil() { newElement().set(.null) }
    func encode(_ value: Bool) { newElement().set(.bool(value)) }
    func encode(_ value: String) { newElement().set(.string(value)) }
    func encode(_ value: Double) throws { try element().encodeFloatingPoint(value) }
    func encode(_ value: Float) throws { try element().encodeFloatingPoint(value) }
    func encode(_ value: Int) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: Int8) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: Int16) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: Int32) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: Int64) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: UInt) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: UInt8) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: UInt16) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: UInt32) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: UInt64) { newElement().set(.number(JSONNumber(value))) }
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func encode(_ value: Int128) { newElement().set(.number(JSONNumber(value))) }
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func encode(_ value: UInt128) { newElement().set(.number(JSONNumber(value))) }
    func encode(_ value: some Encodable) throws { try element().encode(value) }

    func nestedContainer<NestedKey: CodingKey>(
        keyedBy keyType: NestedKey.Type
    ) -> KeyedEncodingContainer<NestedKey> {
        element().container(keyedBy: keyType)
    }

    func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer { element().unkeyedContainer() }
    func superEncoder() -> any Encoder { element() }
}

private struct SingleValueContainer: SingleValueEncodingContainer {
    let encoder: ValueEncoder
    var codingPath: [any CodingKey] { encoder.codingPath }

    func encodeNil() { encoder.node.set(.null) }
    func encode(_ value: Bool) { encoder.node.set(.bool(value)) }
    func encode(_ value: String) { encoder.node.set(.string(value)) }
    func encode(_ value: Double) throws { try encoder.encodeFloatingPoint(value) }
    func encode(_ value: Float) throws { try encoder.encodeFloatingPoint(value) }
    func encode(_ value: Int) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: Int8) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: Int16) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: Int32) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: Int64) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: UInt) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: UInt8) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: UInt16) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: UInt32) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: UInt64) { encoder.node.set(.number(JSONNumber(value))) }
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func encode(_ value: Int128) { encoder.node.set(.number(JSONNumber(value))) }
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func encode(_ value: UInt128) { encoder.node.set(.number(JSONNumber(value))) }
    func encode(_ value: some Encodable) throws { try encoder.encode(value) }
}
