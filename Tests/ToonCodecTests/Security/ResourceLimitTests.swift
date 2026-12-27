import Foundation
import Testing

@testable import ToonCodec

@Suite struct ResourceLimitTests {
    struct Limit: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let limits: TOONResourceLimits
        let atLimit: String
        let overLimit: String
        init(_ name: String, _ limits: TOONResourceLimits, at: String, over: String) {
            (testDescription, self.limits, atLimit, overLimit) = (name, limits, at, over)
        }
    }

    @Test(arguments: [
        Limit("input", .init(maximumInputBytes: 5), at: "a: 12", over: "a: 123"),
        Limit("output", .init(maximumOutputBytes: 8), at: "a: 12", over: "a: 1234"),
        Limit("depth", .init(maximumNestingDepth: 2), at: "a:\n  b: 1", over: "a:\n  b:"),
        Limit("depth of arrays", .init(maximumNestingDepth: 2), at: "a[1]: 1", over: "a[1]:\n  - []"),
        Limit("depth of rows", .init(maximumNestingDepth: 2), at: "[1]{a}:\n  1", over: "[1]{a{b}}:\n  1"),
        Limit("depth of entries", .init(maximumNestingDepth: 2), at: "[1:]{a}:\n  x: 1", over: "[1:]{a{b}}:\n  x: 1"),
        Limit("values", .init(maximumCollectionCount: 2), at: "[2]: 1,2", over: "[3]: 1,2,3"),
        Limit("rows", .init(maximumCollectionCount: 2), at: "[2]{a}:\n  1\n  2", over: "[3]{a}:\n  1\n  2\n  3"),
        Limit("items", .init(maximumCollectionCount: 2), at: "[2]:\n  - 1\n  - 2", over: "[3]:\n  - 1\n  - 2\n  - 3"),
        Limit("fields", .init(maximumCollectionCount: 2), at: "a: 1\nb: 2", over: "a: 1\nb: 2\nc: 3"),
        Limit("columns", .init(maximumCollectionCount: 2), at: "[1]{a,b}:\n  1,2", over: "[1]{a,b,c}:\n  1,2,3"),
        Limit("total", .init(maximumValueCount: 3), at: "[2]: 1,2", over: "[3]: 1,2,3"),
        Limit("string", .init(maximumStringBytes: 3), at: "abc: x", over: "abcd: x"),
        Limit("quoted string", .init(maximumStringBytes: 5), at: "a: \"xyz\"", over: "a: \"wxyz\""),
        Limit("number", .init(maximumNumberBytes: 3), at: "a: 123", over: "a: 1234"),
        Limit("declared length", .init(maximumDeclaredLength: 2), at: "a[2]: 1,2", over: "a[3]: 1,2,3"),
    ])
    func enforcesDecodingLimit(limit: Limit) throws {
        let options = TOONDecodingOptions(limits: limit.limits)
        #expect(throws: Never.self) { try ToonCodec.decode(toon: limit.atLimit, options: options) }
        let error = #expect(throws: TOONError.self) { try ToonCodec.decode(toon: limit.overLimit, options: options) }
        #expect(error?.category == .resourceLimitExceeded)
    }

    @Test(arguments: [
        Limit("input", .init(maximumInputBytes: 3), at: "[1]", over: "[12]"),
        Limit("output", .init(maximumOutputBytes: 4), at: "{\"a\":1}", over: "{\"a\":12}"),
        Limit("depth", .init(maximumNestingDepth: 2), at: "[[1]]", over: "[[[]]]"),
        Limit("elements", .init(maximumCollectionCount: 2), at: "[1,2]", over: "[1,2,3]"),
        Limit("members", .init(maximumCollectionCount: 1), at: "{\"a\":1}", over: "{\"a\":1,\"b\":2}"),
        Limit("total", .init(maximumValueCount: 3), at: "[1,2]", over: "[1,[2]]"),
        Limit("string", .init(maximumStringBytes: 2), at: "\"ab\"", over: "\"abc\""),
        Limit("number", .init(maximumNumberBytes: 2), at: "12", over: "123"),
    ])
    func enforcesEncodingLimit(limit: Limit) throws {
        let options = TOONEncodingOptions(limits: limit.limits)
        #expect(throws: Never.self) { try ToonCodec.encode(json: limit.atLimit, options: options) }
        let error = #expect(throws: TOONError.self) { try ToonCodec.encode(json: limit.overLimit, options: options) }
        #expect(error?.category == .resourceLimitExceeded)
    }

    /// The stack that the documentation of the nesting ceiling calls for.
    private static var ceilingStackSize: Int {
        #if DEBUG
            2 << 20
        #else
            512 << 10
        #endif
    }

    /// Asking for unlimited depth must still end in an error, because the ceiling applies.
    @Test func deepNestingFailsInsteadOfOverflowing() async throws {
        let depth = 200_000
        let limits = TOONResourceLimits(maximumNestingDepth: .max)
        for json in [String(repeating: "[", count: depth), String(repeating: "{\"a\":", count: depth)] {
            let result = await onThread(stackSize: Self.ceilingStackSize) {
                try ToonCodec.encode(json: json, options: .init(limits: limits))
            }
            let error = #expect(throws: TOONError.self) { try result.get() }
            #expect(error?.category == .resourceLimitExceeded)
        }

        let fields = String(repeating: "{a", count: depth) + String(repeating: "}", count: depth)
        let nestedFields = "a[1]\(fields):"
        let nestedObjects = (0..<1_000).map { String(repeating: " ", count: $0) + "a:" }.joined(separator: "\n")
        for toon in [nestedFields, nestedObjects] {
            let result = await onThread(stackSize: Self.ceilingStackSize) {
                try ToonCodec.decode(toon: toon, options: .init(indentSize: 1, limits: limits))
            }
            let error = #expect(throws: TOONError.self) { try result.get() }
            #expect(error?.category == .resourceLimitExceeded)
        }
        // Further hyphens are text, not nesting.
        let hyphens = "a[1]:\n  " + String(repeating: "- ", count: depth)
        #expect(throws: Never.self) { try ToonCodec.decode(toon: hyphens) }
    }

    /// Secondary threads have the smallest stacks, 512 KiB on Apple platforms.
    @Test func defaultDepthFitsASmallStack() async throws {
        try await convertNestedDocuments(depth: TOONResourceLimits.default.maximumNestingDepth, stackSize: 512 << 10)
    }

    @Test func ceilingDepthFitsTheDocumentedStack() async throws {
        try await convertNestedDocuments(
            depth: TOONResourceLimits.nestingDepthCeiling, stackSize: Self.ceilingStackSize)
    }

    private func convertNestedDocuments(depth: Int, stackSize: Int) async throws {
        let limits = TOONResourceLimits(maximumNestingDepth: depth)
        let documents = [
            String(repeating: "[", count: depth) + String(repeating: "]", count: depth),
            String(repeating: "{\"a\":", count: depth) + "1" + String(repeating: "}", count: depth),
            String(repeating: "[{\"a\":", count: depth / 2) + "1" + String(repeating: "}]", count: depth / 2),
            String(repeating: "[1,{\"a\":", count: depth / 2) + "1" + String(repeating: "}]", count: depth / 2),
        ]
        for json in documents {
            let result = await onThread(stackSize: stackSize) {
                let toon = try ToonCodec.encode(json: json, options: .init(limits: limits))
                return try ToonCodec.decodeToJSONString(toon: toon, options: .init(limits: limits))
            }
            #expect(try result.get() == json)
        }
    }

    private func onThread<Success: Sendable>(
        stackSize: Int, _ body: @escaping @Sendable () throws -> Success
    ) async -> Result<Success, any Error> {
        await withCheckedContinuation { continuation in
            let thread = Thread { continuation.resume(returning: Result { try body() }) }
            thread.stackSize = stackSize
            thread.start()
        }
    }

    /// Each row costs two bytes of input but builds sixty objects.
    @Test func expandingTablesAreBounded() {
        let depth = 60
        let header = "[1]" + String(repeating: "{a", count: depth) + String(repeating: "}", count: depth) + ":"
        let toon = header + String(repeating: "\n  1", count: 50_000)
        let error = #expect(throws: TOONError.self) {
            try ToonCodec.decode(toon: toon, options: .init(isStrict: false, limits: .init(maximumValueCount: 100_000)))
        }
        #expect(error?.category == .resourceLimitExceeded)
    }

    @Test func hugeDeclaredLengthIsHarmless() {
        let error = #expect(throws: TOONError.self) { try parseTOON("a[9223372036854775807]: 1") }
        #expect(error?.category == .countMismatch)
    }
}
