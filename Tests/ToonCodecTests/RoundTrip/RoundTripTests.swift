import Foundation
import Testing

@testable import ToonCodec

@Suite struct RoundTripTests {
    @Test(arguments: TOONDelimiter.allCases, [1, 2, 4])
    func jsonToTOONToJSON(delimiter: TOONDelimiter, indentSize: Int) throws {
        var generator = RandomValueGenerator(seed: UInt64(indentSize))
        for _ in 0..<400 {
            let value = generator.value()
            let toon = try TOONEmitter.emit(value, options: .init(indentSize: indentSize, delimiter: delimiter))
            for isStrict in [true, false] {
                let decoded = try parseTOON(toon, options: .init(indentSize: indentSize, isStrict: isStrict))
                // The generator keeps key order uniform within tables, so exact ordered equality holds.
                #expect(decoded == value, "TOON:\n\(toon)")
            }
        }
    }

    @Test func toonToJSONToTOON() throws {
        var generator = RandomValueGenerator(seed: 99)
        for _ in 0..<1_000 {
            let toon = try TOONEmitter.emit(generator.value(), options: .init())
            let json = try ToonCodec.decodeToJSONString(toon: toon)
            #expect(try ToonCodec.encode(json: json) == toon)
        }
    }

    @Test func nonCanonicalTOONBecomesCanonical() throws {
        let toon = "# note\r\nn:   1.50\r\nt[2|]{a|b}:\r\n  1 | x\r\n  2 | \"y\"\r\nl[0]:\r\n"
        let canonical = "n: 1.5\nt[2]{a,b}:\n  1,x\n  2,y\nl: []"
        #expect(try ToonCodec.encode(json: ToonCodec.decode(toon: toon)) == canonical)
    }

    /// TOON §2: rows adopt the header's order, so a differing key order is not preserved within a table.
    @Test func tablesAdoptTheFirstRowsKeyOrder() throws {
        let toon = try ToonCodec.encode(json: #"[{"a":1,"b":2},{"b":4,"a":3}]"#)
        #expect(toon == "[2]{a,b}:\n  1,2\n  3,4")
        #expect(try ToonCodec.decodeToJSONString(toon: toon) == #"[{"a":1,"b":2},{"a":3,"b":4}]"#)
    }

    @Test func mutatedDocumentsNeverTrap() throws {
        var generator = RandomValueGenerator(seed: 5)
        var random = SeededGenerator(seed: 5)
        let alphabet = Array(" \t\n\r:,|-[]{}\"\\#019a".utf8)
        for _ in 0..<3_000 {
            var bytes = Array(try TOONEmitter.emit(generator.value(depth: 3), options: .init()).utf8)
            for _ in 0..<Int.random(in: 1...4, using: &random) {
                let index = Int.random(in: 0...bytes.count, using: &random)
                if Bool.random(using: &random), index < bytes.count { bytes.remove(at: index) }
                bytes.insert(alphabet.randomElement(using: &random)!, at: min(index, bytes.count))
            }
            for isStrict in [true, false] {
                // Either outcome is fine. Accepted documents must have a canonical form that is stable.
                guard let json = try? ToonCodec.decode(toon: Data(bytes), options: .init(isStrict: isStrict))
                else { continue }
                let canonical = try ToonCodec.encode(json: json)
                #expect(try ToonCodec.encode(json: ToonCodec.decode(toon: canonical)) == canonical)
            }
        }
    }
}
