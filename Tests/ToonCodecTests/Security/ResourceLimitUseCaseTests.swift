import Foundation
import Testing

@testable import ToonCodec

/// A realistic typed LLM response and an exact-number JSON conversion with caller-supplied budgets.
@Suite struct ResourceLimitUseCaseTests {
    struct Order: Codable, Equatable {
        let id: Int
        let status: String
    }

    @Test func structuredAgentResponseRejectsTruncationAndExcessSize() throws {
        let expected = [Order(id: 7, status: "overdue"), Order(id: 8, status: "pending")]
        let limits = TOONResourceLimits(
            maximumInputBytes: 512, maximumOutputBytes: 128, maximumNestingDepth: 2,
            maximumCollectionCount: 16, maximumValueCount: 32)
        let encoder = TOONEncoder(options: .init(limits: limits))
        let decoder = TOONDecoder(options: .init(limits: limits))
        let document = try encoder.encode(expected)
        #expect(try decoder.decode([Order].self, from: document) == expected)

        let truncated = document.split(separator: "\n").dropLast().joined(separator: "\n")
        let error = #expect(throws: TOONError.self) { try decoder.decode([Order].self, from: truncated) }
        #expect(error?.category == .countMismatch)
        let tiny = TOONEncoder(options: .init(limits: .init(maximumOutputBytes: 8)))
        #expect(throws: TOONError.self) { try tiny.encode(expected) }
    }

    @Test func financialDataPreservesExactIntegersAndDecimals() throws {
        let json = #"{"holdings":[{"id":9007199254740993,"amount":12345678901234567890.125},{"id":2,"amount":0.25}]}"#
        let limits = TOONResourceLimits(maximumInputBytes: 1024, maximumOutputBytes: 1024, maximumNestingDepth: 3)
        let toon = try ToonCodec.encode(json: json, options: .init(limits: limits))
        #expect(try ToonCodec.decodeToJSONString(toon: toon, options: .init(limits: limits)) == json)
        #expect(throws: Never.self) { try ToonCodec.validate(toon: toon, options: .init(limits: limits)) }
    }
}
