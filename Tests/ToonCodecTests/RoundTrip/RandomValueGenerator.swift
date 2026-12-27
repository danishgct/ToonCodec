@testable import ToonCodec

/// Generates values that exercise quoting, tables and nesting.
struct RandomValueGenerator {
    private var random: SeededGenerator
    init(seed: UInt64) { random = SeededGenerator(seed: seed) }

    private static let strings = [
        "", " ", "a", "Ada Lovelace", " x", "x ", "\t", "a,b", "a|b", "a\tb", "k: v", "-", "- x", "-1", "007", "+1",
        "1e5", ".5",
        "true", "null", "TRUE", "#", "[]", "[2]: 1,2", "{x}", "\"", "\\", "\\n", "\n", "\r\n", "\r", "\0", "\u{1F}",
        "\u{7F}",
        "\u{A0}x", "\u{FEFF}x", "é", "e\u{301}", ",\u{301}", "\u{2028}", "世界", "👩‍👩‍👧", "\u{10FFFF}", "\u{FFFF}",
    ]
    private static let numbers = [
        "0", "1", "-1", "0.1", "-2.50", "1e-6", "1e-7", "1e20", "1e21", "1E400", "123456789012345678901234567890.123",
        "9007199254740993", "-0.000000000000000000000000001",
    ]

    mutating func primitive() -> JSONValue {
        switch Int.random(in: 0..<6, using: &random) {
        case 0: return .null
        case 1: return .bool(.random(using: &random))
        case 2, 3:
            guard case .number(let number) = JSONNumber.parse(Self.numbers.randomElement(using: &random)!) else {
                preconditionFailure("The list holds only numbers")
            }
            return .number(number)
        default: return .string(string())
        }
    }

    private mutating func string() -> String {
        let first = Self.strings.randomElement(using: &random)!
        return Bool.random(using: &random) ? first : first + Self.strings.randomElement(using: &random)!
    }

    mutating func value(depth: Int = 4) -> JSONValue {
        guard depth > 0 else { return primitive() }
        let count = Int.random(in: 0...4, using: &random)
        switch Int.random(in: 0..<6, using: &random) {
        case 0: return primitive()
        case 1: return .array((0..<count).map { _ in primitive() })
        case 2: return .array((0..<count).map { _ in value(depth: depth - 1) })
        case 3:
            let template = value(depth: min(2, depth - 1))
            return .array((0...count).map { _ in reshaped(template) })
        case 4:
            let template = value(depth: min(2, depth - 1))
            var object = OrderedObject()
            for _ in 0...count { object.set(reshaped(template), for: string()) }
            return .object(object)
        default:
            var object = OrderedObject()
            for _ in 0..<count { object.set(value(depth: depth - 1), for: string()) }
            return .object(object)
        }
    }

    /// A value with the same structure and different leaves.
    private mutating func reshaped(_ value: JSONValue) -> JSONValue {
        switch value {
        case .array(let elements): return .array(elements.map { reshaped($0) })
        case .object(let object):
            return .object(OrderedObject(keyList: object.keyList, values: object.values.map { reshaped($0) }))
        default: return primitive()
        }
    }
}
