import Foundation
import Testing

@testable import ToonCodec

@Suite struct ResourceLimitRegressionTests {
    @Test func rootContainersCountTowardLimits() throws {
        for text in ["", "# comment", "[]", "[0]:"] {
            let countError = #expect(throws: TOONError.self) {
                try ToonCodec.decode(toon: text, options: .init(limits: .init(maximumValueCount: 0)))
            }
            #expect(countError?.category == .resourceLimitExceeded)
            let depthError = #expect(throws: TOONError.self) {
                try ToonCodec.decode(toon: text, options: .init(limits: .init(maximumNestingDepth: 0)))
            }
            #expect(depthError?.category == .resourceLimitExceeded)
            #expect(throws: Never.self) {
                try ToonCodec.decode(
                    toon: text, options: .init(limits: .init(maximumNestingDepth: 1, maximumValueCount: 1)))
            }
        }
        let options = TOONDecodingOptions(limits: .init(maximumNestingDepth: 0))
        #expect(try ToonCodec.decodeToJSONString(toon: "1", options: options) == "1")
        #expect(throws: TOONError.self) { try ToonCodec.validate(toon: "[]", options: options) }
        #expect(throws: TOONError.self) { try TOONDecoder(options: options).decode([Int].self, from: "[]") }
    }

    @Test func codableContainersHonorDepthBoundary() throws {
        let limits = TOONResourceLimits(maximumNestingDepth: 1)
        let encoder = TOONEncoder(options: .init(limits: limits))
        let decoder = TOONDecoder(options: .init(limits: limits))
        #expect(try decoder.decode([Int].self, from: encoder.encode([1])) == [1])
        let error = #expect(throws: TOONError.self) { try encoder.encode([[1]]) }
        #expect(error?.category == .resourceLimitExceeded)
        let deeper = TOONEncoder(options: .init(limits: .init(maximumNestingDepth: 2)))
        #expect(throws: Never.self) { try deeper.encode([[1]]) }
        let rootScalar = TOONEncoder(options: .init(limits: .init(maximumNestingDepth: 0)))
        #expect(try rootScalar.encode(1) == "1")
        #expect(throws: TOONError.self) { try rootScalar.encode([Int]()) }
    }

    @Test func customContainerRequestsAndUnsetNodesHonorDepth() throws {
        struct Nested: Encodable {
            func encode(to encoder: any Encoder) throws {
                var root = encoder.container(keyedBy: AnyKey.self)
                var array = root.nestedUnkeyedContainer(forKey: AnyKey(stringValue: "items"))
                var child = array.nestedContainer(keyedBy: AnyKey.self)
                try child.encode(1, forKey: AnyKey(stringValue: "id"))
            }
        }
        struct Nothing: Encodable {
            func encode(to encoder: any Encoder) {}
        }
        let encoder = TOONEncoder(options: .init(limits: .init(maximumNestingDepth: 2)))
        let error = #expect(throws: TOONError.self) { try encoder.encode(Nested()) }
        #expect(error?.category == .resourceLimitExceeded)
        let deeper = TOONEncoder(options: .init(limits: .init(maximumNestingDepth: 3)))
        #expect(throws: Never.self) { try deeper.encode(Nested()) }
        let shallow = TOONEncoder(options: .init(limits: .init(maximumNestingDepth: 1)))
        #expect(throws: TOONError.self) { try shallow.encode(["x": Nothing()]) }
    }

    @Test func outputBufferNeverAppendsPastLimit() throws {
        var output = BoundedOutput(maximumBytes: 4)
        output.append(contentsOf: [1, 2])
        output.append(contentsOf: [3, 4, 5])
        output.append(6)
        #expect(output.bytes == [1, 2])
        #expect(output.exceeded)
        let error = #expect(throws: TOONError.self) { try output.checkLimit() }
        #expect(error?.category == .resourceLimitExceeded)

        var escaped = BoundedOutput(maximumBytes: 5)
        escaped.appendUnicodeEscape(0)
        #expect(escaped.bytes.isEmpty)
        #expect(escaped.exceeded)

        var number = BoundedOutput(maximumBytes: 3)
        number.appendNumber(JSONNumber(1234))
        #expect(number.bytes.isEmpty)
        #expect(number.exceeded)
    }

    @Test func exactOutputBudgetsIncludeEscapesNumbersAndDelimiters() throws {
        let json = #"{"values":[1,-123.5,9e30,"雪","x\ny","a,b","\u0000"]}"#
        let toon = try ToonCodec.encode(json: json)
        let jsonOutput = try ToonCodec.decodeToJSONString(toon: toon, output: .pretty)
        let toonBudget = toon.utf8.count
        let jsonBudget = jsonOutput.utf8.count
        #expect(
            try ToonCodec.encode(json: json, options: .init(limits: .init(maximumOutputBytes: toonBudget))) == toon)
        #expect(
            try ToonCodec.decodeToJSONString(
                toon: toon, options: .init(limits: .init(maximumOutputBytes: jsonBudget)), output: .pretty)
                == jsonOutput)
        let encodeError = #expect(throws: TOONError.self) {
            try ToonCodec.encode(json: json, options: .init(limits: .init(maximumOutputBytes: toonBudget - 1)))
        }
        #expect(encodeError?.category == .resourceLimitExceeded)
        let decodeError = #expect(throws: TOONError.self) {
            try ToonCodec.decodeToJSONString(
                toon: toon, options: .init(limits: .init(maximumOutputBytes: jsonBudget - 1)), output: .pretty)
        }
        #expect(decodeError?.category == .resourceLimitExceeded)
        let coder = TOONEncoder(options: .init(limits: .init(maximumOutputBytes: 16)))
        #expect(throws: TOONError.self) { try coder.encode(String(repeating: "\n", count: 100_000)) }
    }
}
