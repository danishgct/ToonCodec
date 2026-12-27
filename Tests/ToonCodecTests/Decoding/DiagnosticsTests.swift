import Foundation
import Testing

@testable import ToonCodec

@Suite struct DiagnosticsTests {
    struct Example: Sendable {
        let toon: String
        let category: TOONError.Category
        let line: Int
        let column: Int
        var path: [String] = []
    }

    @Test(arguments: [
        Example(toon: "a: 1\nb", category: .invalidSyntax, line: 2, column: 1),
        Example(toon: "a:\n  b: \"x", category: .invalidString, line: 2, column: 6, path: ["a", "b"]),
        Example(toon: "é: \"\\x\"", category: .invalidString, line: 1, column: 5, path: ["é"]),
        Example(toon: "a:\n   b: 1", category: .invalidIndentation, line: 2, column: 4),
        Example(toon: "a:\n    b: 1", category: .invalidIndentation, line: 2, column: 5, path: ["a"]),
        Example(toon: "a:\n\tb: 1", category: .invalidIndentation, line: 2, column: 1),
        Example(toon: "x:\n  t[3]: 1,2", category: .countMismatch, line: 2, column: 3, path: ["x", "t"]),
        Example(toon: "t[2]{a,b}:\n  1,2\n  3", category: .countMismatch, line: 3, column: 3, path: ["t", "[1]"]),
        Example(toon: "t[1]{a}:\n  \"x\"y", category: .invalidString, line: 2, column: 6, path: ["t", "[0]", "a"]),
        Example(toon: "t[2]:\n  - 1\n\n  - 2", category: .unexpectedBlankLine, line: 3, column: 1, path: ["t"]),
        Example(toon: "t[01]: 1", category: .malformedHeader, line: 1, column: 3),
        Example(toon: "t[1]{a,a}:\n  1,2", category: .duplicateKey, line: 1, column: 8),
        Example(toon: "a: 1\r\na: 2", category: .duplicateKey, line: 2, column: 1),
        Example(toon: "[1]: 1\nx", category: .invalidSyntax, line: 2, column: 1),
        Example(toon: "a: 1e9999999999", category: .numberOutOfRange, line: 1, column: 4, path: ["a"]),
    ])
    func reportsPosition(example: Example) {
        let error = #expect(throws: TOONError.self) { try parseTOON(example.toon) }
        #expect(error?.category == example.category)
        #expect(error?.line == example.line)
        #expect(error?.column == example.column)
        #expect(error?.path == example.path)
    }

    @Test func describesTheProblem() {
        let error = #expect(throws: TOONError.self) { try parseTOON("users[3]{id}:\n  1\n  2") }
        #expect(
            error?.description == """
                The declared length does not match the content (expected 3 rows, found 2) at line 1, column 1 in users
                """)
        #expect(error?.localizedDescription == error?.description)
        #expect(error?.expected == "3 rows")
        #expect(error?.actual == "2")
    }

    @Test func excerptsAreShort() throws {
        let line = String(repeating: "x", count: 100_000)
        let error = try #require(#expect(throws: TOONError.self) { try parseTOON("a: 1\n\(line)") })
        #expect(error.description.count < 250)
        for input in ["\(line): 1\n\(line): 2", "[1]{\(line),\(line)}:"] {
            let duplicate = try #require(#expect(throws: TOONError.self) { try parseTOON(input) })
            #expect(duplicate.category == .duplicateKey && duplicate.message.count < 250)
        }
    }

    @Test(
        arguments: [
            [0xFF], [0xC0, 0x80], [0xC3], [0xE2, 0x82], [0xED, 0xA0, 0x80], [0xF4, 0x90, 0x80, 0x80],
            [0xF0, 0x80, 0x80, 0x80],
            [0x80], [0xE0, 0x80, 0x80], [0xF5, 0x80, 0x80, 0x80], [0xE2, 0x28, 0xA1],
        ] as [[UInt8]])
    func rejectsIllFormedUTF8(sequence: [UInt8]) {
        let data = Data("a: 1\nb: ".utf8) + Data(sequence)
        for isStrict in [true, false] {
            let error = #expect(throws: TOONError.self) {
                try ToonCodec.decode(toon: data, options: .init(isStrict: isStrict))
            }
            #expect(error?.category == .invalidUTF8)
            #expect(error?.line == 2 && error?.column == 4)
        }
        #expect(throws: TOONError.self) { try ToonCodec.encode(json: data) }
        #expect(throws: TOONError.self) { try TOONDecoder().decode([String: String].self, from: data) }
        #expect(throws: TOONError.self) { try ToonCodec.validate(toon: data) }
    }

    /// The validator must agree with the standard library on every sequence it could mistake.
    @Test func utf8ValidationMatchesTheStandardLibrary() {
        let interesting: [UInt8] = [
            0x00, 0x41, 0x7F, 0x80, 0x8F, 0x90, 0x9F, 0xA0, 0xBF, 0xC0, 0xC1, 0xC2, 0xDF, 0xE0, 0xE1, 0xEC, 0xED, 0xEE,
            0xEF, 0xF0, 0xF1, 0xF3, 0xF4, 0xF5, 0xFF,
        ]
        var mismatches = 0
        for a in interesting {
            for b in interesting {
                for c in interesting {
                    for d in interesting {
                        let bytes = [a, b, c, d]
                        let isValid =
                            String(validatingCString: bytes.map { CChar(bitPattern: $0 == 0 ? 1 : $0) } + [0]) != nil
                        if (UTF8Validation.firstInvalidOffset(in: bytes) == nil) != isValid { mismatches += 1 }
                    }
                }
            }
        }
        #expect(mismatches == 0)
    }

    @Test func validatesTrailingSpaces() throws {
        try ToonCodec.validate(toon: "a: 1\nb: \"x \"\n")
        for toon in ["a: 1 \nb: 2", "a: 1  \r\n", "a: 1\n  ", "a: 1 "] {
            _ = try parseTOON(toon)
            let error = #expect(throws: TOONError.self) { try ToonCodec.validate(toon: toon) }
            #expect(error?.category == .trailingWhitespace)
        }
        #expect(throws: TOONError.self) { try ToonCodec.validate(toon: "a[2]: 1", options: .init(isStrict: false)) }
    }

    @Test func decodesOversizedLengthsWithoutTrapping() throws {
        let toon = "a[99999999999999999999999999]: 1,2"
        #expect(throws: TOONError.self) { try parseTOON(toon) }
        #expect(try parseTOON(toon, options: .init(isStrict: false))["a"]?.array?.count == 2)
    }
}
