import Foundation

@testable import ToonCodec

extension JSONValue {
    var string: String? { if case .string(let value) = self { value } else { nil } }
    var array: [JSONValue]? { if case .array(let value) = self { value } else { nil } }
    var object: OrderedObject? { if case .object(let value) = self { value } else { nil } }
    var number: JSONNumber? { if case .number(let value) = self { value } else { nil } }
    var int: Int? { number?.integer() }
    subscript(_ key: String) -> JSONValue? { object?[key] }
}

func parseJSON(_ text: String, limits: TOONResourceLimits = .default) throws -> JSONValue {
    try JSONParser.parse(Array(text.utf8), duplicateKeys: .reject, limits: limits)
}

func parseTOON(_ text: String, options: TOONDecodingOptions = .init()) throws -> JSONValue {
    try TOONParser.parse(Array(text.utf8), options: options)
}

/// SplitMix64, so that randomized tests are reproducible.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var result = state
        result = (result ^ (result >> 30)) &* 0xBF58_476D_1CE4_E5B9
        result = (result ^ (result >> 27)) &* 0x94D0_49BB_1331_11EB
        return result ^ (result >> 31)
    }
}
