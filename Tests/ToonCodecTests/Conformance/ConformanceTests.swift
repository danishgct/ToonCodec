import Foundation
import Testing

@testable import ToonCodec

/// Runs the official fixtures. Cases are identified by file and index because their names may change.
@Suite("TOON v4.4 conformance")
struct ConformanceTests {
    struct Case: CustomTestStringConvertible, Sendable {
        let file: String
        let index: Int
        let name: String
        let input: JSONValue
        let expected: JSONValue
        let shouldError: Bool
        let options: OrderedObject

        var testDescription: String { "\(file)#\(index): \(name)" }
    }

    static let encodeCases = load("encode")
    static let decodeCases = load("decode")

    static func load(_ category: String) -> [Case] {
        do {
            let root = try #require(Bundle.module.resourceURL)
                .appending(path: "Fixtures/toon-spec-v4.4.0/\(category)")
            let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            return try files.sorted { $0.path < $1.path }.flatMap { file in
                let document = try JSONParser.parse(
                    [UInt8](Data(contentsOf: file)), duplicateKeys: .reject, limits: .default)
                let tests = try #require(document["tests"]?.array)
                return try tests.enumerated().map { index, test in
                    Case(
                        file: "\(category)/\(file.lastPathComponent)",
                        index: index,
                        name: try #require(test["name"]?.string),
                        input: try #require(test["input"]),
                        expected: try #require(test["expected"]),
                        shouldError: test["shouldError"] == .bool(true),
                        options: test["options"]?.object ?? OrderedObject()
                    )
                }
            }
        } catch {
            fatalError("Cannot load the \(category) fixtures: \(error)")
        }
    }

    /// Guards against silently running fewer cases than the pinned suite has.
    @Test func suiteIsComplete() {
        #expect(Self.encodeCases.count == 160)
        #expect(Self.decodeCases.count == 404)
    }

    @Test(arguments: encodeCases)
    func encodes(_ test: Case) throws {
        var options = TOONEncodingOptions()
        for (key, value) in zip(test.options.keys, test.options.values) {
            switch key {
            case "indentSize": options.indentSize = try #require(value.int)
            case "delimiter":
                options.delimiter = try #require(
                    TOONDelimiter.allCases.first { value.string?.utf8.elementsEqual([$0.byte]) == true })
            default: Issue.record("Unknown option \(key)")
            }
        }
        if test.shouldError {
            #expect(throws: TOONError.self) { try TOONEmitter.emit(test.input, options: options) }
        } else {
            let output = try TOONEmitter.emit(test.input, options: options)
            #expect(try #require(test.expected.string).hasSameScalars(as: output), "Output:\n\(output)")
        }
    }

    @Test(arguments: decodeCases)
    func decodes(_ test: Case) throws {
        var options = TOONDecodingOptions()
        for (key, value) in zip(test.options.keys, test.options.values) {
            switch key {
            case "indentSize": options.indentSize = try #require(value.int)
            case "strict": options.isStrict = value == .bool(true)
            default: Issue.record("Unknown option \(key)")
            }
        }
        let bytes = Array(try #require(test.input.string).utf8)
        if test.shouldError {
            let error = #expect(throws: TOONError.self) { try TOONParser.parse(bytes, options: options) }
            #expect(error?.line != nil && error?.column != nil, "Every syntax error has a position")
        } else {
            #expect(try TOONParser.parse(bytes, options: options) == test.expected)
        }
    }
}
