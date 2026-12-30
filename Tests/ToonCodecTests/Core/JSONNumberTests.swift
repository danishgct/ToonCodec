import Foundation
import Testing

@testable import ToonCodec

@Suite struct JSONNumberTests {
    private func canonical(_ text: String) throws -> String {
        guard case .number(let number) = JSONNumber.parse(text) else {
            throw TOONError(.invalidJSON, "\(text) is not a number")
        }
        var output: [UInt8] = []
        number.appendCanonical(to: &output)
        #expect(number.canonicalByteCount == output.count)
        return String(decoding: output, as: UTF8.self)
    }

    @Test(arguments: [
        ("0", "0"), ("-0", "0"), ("0.000", "0"), ("0e999999999999999999999", "0"),
        ("1.0", "1"), ("1.5000", "1.5"), ("-1E+03", "-1000"), ("10e-1", "1"), ("120", "120"),
        ("1e-6", "0.000001"), ("1.25e-6", "0.00000125"), ("9.99e-7", "9.99e-7"), ("1e-7", "1e-7"),
        ("1e20", "100000000000000000000"), ("999999999999999999999", "999999999999999999999"),
        ("1e21", "1e+21"), ("-12.5e30", "-1.25e+31"),
        ("18446744073709551616", "18446744073709551616"),
        ("0.1234567890123456789012345", "0.1234567890123456789012345"),
        ("12345678901234567890.12345", "12345678901234567890.12345"),
        ("100000000000000000000000000", "1e+26"),
        ("0.00000000000000000000000000012", "1.2e-28"),
        ("1234567890123456789012345", "1.234567890123456789012345e+24"),
    ])
    func canonicalForm(input: String, expected: String) throws {
        #expect(try canonical(input) == expected)
    }

    @Test(arguments: [
        "", "-", "+1", "01", "-05", ".5", "1.", "1e", "1e+", "0x10", "1_000", "NaN", "Infinity", "1 ", " 1", "1e5.0",
        "１",
    ])
    func rejectsOtherGrammars(text: String) {
        guard case .notANumber = JSONNumber.parse(text) else {
            Issue.record("\(text) was accepted")
            return
        }
    }

    @Test func rejectsHugeExponents() {
        for text in ["1e1000000001", "1e-1000000001", "1e99999999999999999999999999"] {
            guard case .exponentOutOfRange = JSONNumber.parse(text) else {
                Issue.record("\(text) was accepted")
                continue
            }
        }
    }

    @Test func comparesByValue() throws {
        #expect(try parseJSON("[1, 1.0, 10e-1, 0.1e1]") == parseJSON("[1, 1, 1, 1]"))
        #expect(try parseJSON("9007199254740993") != parseJSON("9007199254740992"))
    }

    @Test func convertsIntegersAtTheirBounds() {
        func check<Integer: FixedWidthInteger>(_ type: Integer.Type) {
            for value in [Integer.min, .min + 1, 0, 1, 10, 100, .max - 1, .max] {
                #expect(JSONNumber(value).integer(as: type) == value)
            }
        }
        check(Int8.self)
        check(Int16.self)
        check(Int32.self)
        check(Int64.self)
        check(UInt8.self)
        check(UInt16.self)
        check(UInt32.self)
        check(UInt64.self)
        if #available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *) {
            check(Int128.self)
            check(UInt128.self)
        }
        #expect(JSONNumber(256).integer(as: UInt8.self) == nil)
        #expect(JSONNumber(-1).integer(as: UInt8.self) == nil)
        #expect(JSONNumber(-129).integer(as: Int8.self) == nil)
        #expect(JSONNumber(1.5)?.integer(as: Int.self) == nil)
        #expect(JSONNumber(1e300)?.integer(as: Int.self) == nil)
    }

    @Test func floatingPointRoundTrips() {
        var generator = SeededGenerator(seed: 7)
        var doubles: [Double] = [.greatestFiniteMagnitude, .leastNonzeroMagnitude, .leastNormalMagnitude, .pi, 0.1]
        doubles += (0..<20_000).map { _ in Double(bitPattern: generator.next()) }.filter(\.isFinite)
        for value in doubles where JSONNumber(value)?.floatingPoint(as: Double.self) != value {
            Issue.record("\(value) did not round-trip")
        }
        for _ in 0..<20_000 {
            let value = Float(bitPattern: UInt32(truncatingIfNeeded: generator.next()))
            if value.isFinite, JSONNumber(value)?.floatingPoint(as: Float.self) != value {
                Issue.record("\(value) did not round-trip")
            }
        }
        #expect(JSONNumber(Double.nan) == nil)
        #expect(JSONNumber(-Double.infinity) == nil)
    }

    @Test func floatingPointReportsOverflowAndUnderflow() throws {
        #expect(try parseJSON("1e400").number?.floatingPoint(as: Double.self) == nil)
        #expect(try parseJSON("1e-400").number?.floatingPoint(as: Double.self) == nil)
        #expect(try parseJSON("1e39").number?.floatingPoint(as: Float.self) == nil)
    }
}
