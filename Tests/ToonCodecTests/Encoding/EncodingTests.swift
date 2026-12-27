import Foundation
import Testing

@testable import ToonCodec

@Suite struct EncodingTests {
    @Test func keepsPrecisionThatDoubleWouldLose() throws {
        let json = #"{"id":9223372036854775807123,"rate":0.12345678901234567890123}"#
        #expect(
            try ToonCodec.encode(json: json) == "id: 9.223372036854775807123e+21\nrate: 0.12345678901234567890123")
    }

    @Test func canonicallyEquivalentKeysDoNotFormATable() throws {
        let toon = try ToonCodec.encode(json: "[{\"\u{E9}\":1},{\"e\u{301}\":2}]")
        #expect(toon == "[2]:\n  - \"\u{E9}\": 1\n  - \"e\u{301}\": 2")
    }

    @Test func dataAndStringInputAgree() throws {
        let json = #"{"a":[{"x":1},{"x":2}]}"#
        let toon = try ToonCodec.encode(json: json)
        #expect(try ToonCodec.encode(json: Data(json.utf8)) == toon)
        #expect(try ToonCodec.decode(toon: toon) == Data(json.utf8))
        #expect(try ToonCodec.decode(toon: Data(toon.utf8)) == Data(json.utf8))
        #expect(try ToonCodec.decodeToJSONString(toon: Data(toon.utf8)) == json)
    }

    @Test(arguments: [0, -1, 17, Int.max])
    func rejectsInvalidIndentation(size: Int) {
        let errors = [
            #expect(throws: TOONError.self) { try ToonCodec.encode(json: "1", options: .init(indentSize: size)) },
            #expect(throws: TOONError.self) { try ToonCodec.decode(toon: "1", options: .init(indentSize: size)) },
            #expect(throws: TOONError.self) { try TOONEncoder(options: .init(indentSize: size)).encode(1) },
            #expect(throws: TOONError.self) {
                try TOONDecoder(options: .init(indentSize: size)).decode(Int.self, from: "1")
            },
        ]
        for error in errors { #expect(error?.category == .invalidConfiguration) }
    }

    @Test func validatesJSONIndentation() throws {
        #expect(
            try ToonCodec.decodeToJSONString(toon: "a: 1", output: .init(layout: .pretty(indentSize: 0)))
                == "{\n\"a\": 1\n}")
        for size in [-1, 17] {
            #expect(throws: TOONError.self) {
                try ToonCodec.decode(toon: "a: 1", output: .init(layout: .pretty(indentSize: size)))
            }
        }
    }

    /// Checks every rule of §12 that applies to all output, on irregular data.
    @Test(arguments: TOONDelimiter.allCases)
    func outputHasNoStrayWhitespace(delimiter: TOONDelimiter) throws {
        var generator = RandomValueGenerator(seed: 11)
        for _ in 0..<500 {
            let toon = try TOONEmitter.emit(generator.value(), options: .init(delimiter: delimiter))
            #expect(!toon.utf8.contains(0x0D) && toon.utf8.last != 0x0A)
            guard !toon.isEmpty else { continue }
            for line in toon.split(separator: "\n", omittingEmptySubsequences: false) {
                #expect(!line.isEmpty && !line.hasSuffix(" "))
                #expect(line.first { $0 != " " } != "#")
            }
            try ToonCodec.validate(toon: toon)
        }
    }
}
