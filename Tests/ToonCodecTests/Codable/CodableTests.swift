import Foundation
import Testing

@testable import ToonCodec

private struct User: Codable, Equatable, Sendable {
    var id: Int
    var name: String
    var isActive: Bool
    var nickname: String?
}

private struct Order: Codable, Equatable {
    enum Status: String, Codable { case open, closed }
    enum Payment: Codable, Equatable {
        case cash
        case card(number: String, expires: Int)
    }
    enum CodingKeys: String, CodingKey {
        case id = "order_id"
        case customer, tags, status, payment, matrix, notes
    }
    var id: UUID
    var customer: User
    var tags: Set<String>
    var status: Status
    var payment: Payment
    var matrix: [[Double]]
    var notes: [String: [String: Int]]
}

private class Animal: Codable {
    var name: String
    init(name: String) { self.name = name }
}

private final class Dog: Animal {
    var tricks: [String]
    private enum CodingKeys: String, CodingKey { case tricks }
    init(name: String, tricks: [String]) {
        self.tricks = tricks
        super.init(name: name)
    }
    required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tricks = try container.decode([String].self, forKey: .tricks)
        try super.init(from: container.superDecoder())
    }
    override func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(tricks, forKey: .tricks)
        try super.encode(to: container.superEncoder())
    }
}

/// Uses the nested container APIs, and requests one container twice.
private struct Flattened: Codable, Equatable {
    var x: Int, y: Int, items: [Int?]
    enum Outer: String, CodingKey { case point, items }
    enum Inner: String, CodingKey { case x, y }
    init(x: Int, y: Int, items: [Int?]) { (self.x, self.y, self.items) = (x, y, items) }
    init(from decoder: any Decoder) throws {
        let outer = try decoder.container(keyedBy: Outer.self)
        let point = try outer.nestedContainer(keyedBy: Inner.self, forKey: .point)
        x = try point.decode(Int.self, forKey: .x)
        y = try point.decode(Int.self, forKey: .y)
        var list = try outer.nestedUnkeyedContainer(forKey: .items)
        items = []
        while !list.isAtEnd { items.append(try list.decodeNil() ? nil : list.decode(Int.self)) }
    }
    func encode(to encoder: any Encoder) throws {
        var outer = encoder.container(keyedBy: Outer.self)
        var first = outer.nestedContainer(keyedBy: Inner.self, forKey: .point)
        try first.encode(x, forKey: .x)
        var second = outer.nestedContainer(keyedBy: Inner.self, forKey: .point)
        try second.encode(y, forKey: .y)
        var list = outer.nestedUnkeyedContainer(forKey: .items)
        for item in items { if let item { try list.encode(item) } else { try list.encodeNil() } }
    }
}

private func roundTrip<Value: Codable & Equatable>(_ value: Value) throws {
    #expect(try TOONDecoder().decode(Value.self, from: TOONEncoder().encode(value)) == value)
}

@Suite struct CodableTests {
    @Test func encodesModels() throws {
        let user = User(id: 1, name: "Danish", isActive: true)
        let toon = try TOONEncoder().encode(user)
        #expect(toon == "id: 1\nname: Danish\nisActive: true")
        #expect(try TOONDecoder().decode(User.self, from: toon) == user)
        #expect(try TOONDecoder().decode(User.self, from: Data(toon.utf8)) == user)
    }

    @Test func encodesArraysAsTables() throws {
        let users = [User(id: 1, name: "Ada", isActive: true), User(id: 2, name: "Bob", isActive: false)]
        #expect(try TOONEncoder().encode(users) == "[2]{id,name,isActive}:\n  1,Ada,true\n  2,Bob,false")
        try roundTrip(users)
        try roundTrip(users + [User(id: 3, name: "Cy", isActive: true, nickname: "C")])
    }

    @Test func roundTripsComplexModels() throws {
        try roundTrip(
            Order(
                id: UUID(), customer: User(id: 7, name: "O'Neil, Jr.", isActive: false, nickname: ""),
                tags: ["a", "b"], status: .closed, payment: .card(number: "0042", expires: 2030),
                matrix: [[1, 2.5], [], [-0.1]], notes: ["x": [:], "y": ["n": 1]]))
        try roundTrip(Flattened(x: 1, y: 2, items: [1, nil, 3]))
    }

    @Test func roundTripsScalars() throws {
        try roundTrip(true)
        try roundTrip("")
        try roundTrip([Int8.min, .max])
        try roundTrip([Int16.min, .max])
        try roundTrip([Int32.min, .max])
        try roundTrip([Int64.min, .max])
        try roundTrip([Int.min, .max])
        try roundTrip([UInt8.max])
        try roundTrip([UInt16.max])
        try roundTrip([UInt32.max])
        try roundTrip([UInt64.max])
        try roundTrip([UInt.max])
        try roundTrip([Float.pi, .leastNonzeroMagnitude])
        try roundTrip([Double.pi, .greatestFiniteMagnitude])
        try roundTrip([Int?.none, 1])
        try roundTrip([Bool?.none, true])
        try roundTrip([URL(string: "https://example.com/?a=1,2")!])
        try roundTrip([Decimal(string: "12345678901234567890123456789012345.678")!, Decimal(string: "-0.1")!])
        try roundTrip([Data([0, 1, 254, 255]), Data()])
        try roundTrip([1: "a", 2: "b"])
        if #available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *) {
            try roundTrip([Int128.min, .max])
            try roundTrip(["a": UInt128.max])
        }
    }

    @Test func roundTripsEveryPrimitiveInAKeyedContainer() throws {
        struct Primitives: Codable, Equatable {
            var a: Int8 = -1, b: Int16 = -2, c: Int32 = -3, d: Int64 = -4, e: UInt = 5, f: UInt8 = 6, g: UInt16 = 7
            var h: UInt32 = 8, i: UInt64 = 9, j: Float = 1.5, k: Double = 2.5, l = true, m = "s", n: Int? = nil, o = 3
        }
        try roundTrip(Primitives())
        try roundTrip([Primitives(), Primitives()])
    }

    /// Calls each concrete overload of the unkeyed and single-value containers, which generic code bypasses.
    @Test func everyConcreteContainerOverloadRoundTrips() throws {
        struct Mixed: Codable, Equatable {
            var flag = true, text = "s", double = 1.5, float: Float = 2.5
            var i = -1, i8: Int8 = -8, i16: Int16 = -16, i32: Int32 = -32, i64: Int64 = -64
            var u: UInt = 1, u8: UInt8 = 8, u16: UInt16 = 16, u32: UInt32 = 32, u64: UInt64 = 64
            init() {}
            init(from decoder: any Decoder) throws {
                var list = try decoder.unkeyedContainer()
                #expect(list.count == 16)
                flag = try list.decode(Bool.self)
                text = try list.decode(String.self)
                double = try list.decode(Double.self)
                float = try list.decode(Float.self)
                i = try list.decode(Int.self)
                i8 = try list.decode(Int8.self)
                i16 = try list.decode(Int16.self)
                i32 = try list.decode(Int32.self)
                i64 = try list.decode(Int64.self)
                u = try list.decode(UInt.self)
                u8 = try list.decode(UInt8.self)
                u16 = try list.decode(UInt16.self)
                u32 = try list.decode(UInt32.self)
                u64 = try list.decode(UInt64.self)
                var nested = try list.nestedUnkeyedContainer()
                #expect(try nested.decode(Int.self) == 1)
                let keyed = try list.nestedContainer(keyedBy: AnyKey.self)
                #expect(try keyed.superDecoder(forKey: AnyKey(stringValue: "k")).singleValueContainer().decodeNil())
                #expect(list.isAtEnd)
            }
            func encode(to encoder: any Encoder) throws {
                var list = encoder.unkeyedContainer()
                try list.encode(flag)
                try list.encode(text)
                try list.encode(double)
                try list.encode(float)
                try list.encode(i)
                try list.encode(i8)
                try list.encode(i16)
                try list.encode(i32)
                try list.encode(i64)
                try list.encode(u)
                try list.encode(u8)
                try list.encode(u16)
                try list.encode(u32)
                try list.encode(u64)
                #expect(list.count == 14)
                var nested = list.nestedUnkeyedContainer()
                try nested.encode(1)
                var keyed = list.nestedContainer(keyedBy: AnyKey.self)
                var null = keyed.superEncoder(forKey: AnyKey(stringValue: "k")).singleValueContainer()
                try null.encodeNil()
            }
        }
        try roundTrip(Mixed())
        try roundTrip(Int8.min)
        try roundTrip(Int16.min)
        try roundTrip(Int32.min)
        try roundTrip(Int64.min)
        try roundTrip(Int.min)
        try roundTrip(UInt8.max)
        try roundTrip(UInt16.max)
        try roundTrip(UInt32.max)
        try roundTrip(UInt64.max)
        try roundTrip(UInt.max)
        try roundTrip(Float.pi)
        try roundTrip(Double.pi)
        try roundTrip(Int?.none)
        try roundTrip(["a": 1.5 as Float])
        try roundTrip(["a": [1: true]])
        if #available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *) {
            try roundTrip(Int128.min)
            try roundTrip(UInt128.max)
        }
    }

    @Test func decodesUnkeyedSuper() throws {
        struct Holder: Codable, Equatable {
            var value: Int
            init(value: Int) { self.value = value }
            init(from decoder: any Decoder) throws {
                var list = try decoder.unkeyedContainer()
                value = try list.superDecoder().singleValueContainer().decode(Int.self)
            }
            func encode(to encoder: any Encoder) throws {
                var list = encoder.unkeyedContainer()
                try value.encode(to: list.superEncoder())
            }
        }
        try roundTrip(Holder(value: 3))
    }

    @Test func supportsInheritance() throws {
        let toon = try TOONEncoder().encode(Dog(name: "Rex", tricks: ["sit"]))
        #expect(toon == "tricks[1]: sit\nsuper:\n  name: Rex")
        let dog = try TOONDecoder().decode(Dog.self, from: toon)
        #expect(dog.name == "Rex" && dog.tricks == ["sit"])
    }

    @Test func dictionariesAreDeterministic() throws {
        let dictionary = Dictionary(uniqueKeysWithValues: (0..<50).map { ("k\($0)", $0) })
        let expected = dictionary.keys.sorted().map { "\($0): \(dictionary[$0]!)" }.joined(separator: "\n")
        #expect(try TOONEncoder().encode(dictionary) == expected)
    }

    // MARK: Strategies

    @Test func dateStrategies() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let cases: [(TOONEncoder.DateEncodingStrategy, TOONDecoder.DateDecodingStrategy, String)] = [
            (.deferredToDate, .deferredToDate, "721692800"),
            (.secondsSince1970, .secondsSince1970, "1700000000"),
            (.millisecondsSince1970, .millisecondsSince1970, "1700000000000"),
            (.iso8601, .iso8601, "\"2023-11-14T22:13:20Z\""),
            (
                .custom { date, encoder in
                    var container = encoder.singleValueContainer()
                    try container.encode("@\(Int(date.timeIntervalSince1970))")
                },
                .custom { decoder in
                    let text = try decoder.singleValueContainer().decode(String.self)
                    return Date(timeIntervalSince1970: Double(text.dropFirst())!)
                }, "@1700000000"
            ),
        ]
        for (encoding, decoding, expected) in cases {
            var encoder = TOONEncoder()
            encoder.dateEncodingStrategy = encoding
            #expect(try encoder.encode(date) == expected)
            var decoder = TOONDecoder()
            decoder.dateDecodingStrategy = decoding
            #expect(try decoder.decode(Date.self, from: expected) == date)
        }
        var decoder = TOONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let fractional = try decoder.decode(Date.self, from: "\"2023-11-14T22:13:20.500Z\"")
        #expect(abs(fractional.timeIntervalSince(date) - 0.5) < 0.001)
        #expect(throws: DecodingError.self) { try decoder.decode(Date.self, from: "yesterday") }
    }

    @Test func dataStrategies() throws {
        let data = Data([1, 2, 3])
        var encoder = TOONEncoder()
        var decoder = TOONDecoder()
        #expect(try encoder.encode(data) == "AQID")
        #expect(throws: DecodingError.self) { try decoder.decode(Data.self, from: "!") }
        encoder.dataEncodingStrategy = .deferredToData
        decoder.dataDecodingStrategy = .deferredToData
        #expect(try encoder.encode(data) == "[3]: 1,2,3")
        #expect(try decoder.decode(Data.self, from: "[3]: 1,2,3") == data)
        encoder.dataEncodingStrategy = .custom { data, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(data.count)
        }
        decoder.dataDecodingStrategy = .custom { Data(count: try $0.singleValueContainer().decode(Int.self)) }
        #expect(try encoder.encode(data) == "3")
        #expect(try decoder.decode(Data.self, from: "3") == Data(count: 3))
    }

    @Test func nonConformingFloatStrategies() throws {
        let values: [Double] = [.nan, .infinity, -.infinity, 1]
        var encoder = TOONEncoder()
        #expect(try encoder.encode(values) == "[4]: null,null,null,1")
        #expect(try encoder.encode([Float.nan]) == "[1]: null")
        #expect(try encoder.encode([Decimal.nan]) == "[1]: null")
        encoder.nonConformingFloatEncodingStrategy = .throw
        #expect(throws: EncodingError.self) { try encoder.encode(values) }
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        let toon = try encoder.encode(values)
        #expect(toon == "[4]: nan,inf,\"-inf\",1")

        var decoder = TOONDecoder()
        #expect(throws: DecodingError.self) { try decoder.decode([Double].self, from: toon) }
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        let decoded = try decoder.decode([Double].self, from: toon)
        #expect(decoded[0].isNaN && decoded[1...] == [.infinity, -.infinity, 1])
        #expect(throws: DecodingError.self) { try decoder.decode(Double.self, from: "other") }
    }

    @Test func keyStrategies() throws {
        struct Model: Codable, Equatable {
            var firstName: String
            var nestedValues: [String: Int]
        }
        let model = Model(firstName: "Ada", nestedValues: ["camelKey": 1, "snake_key": 2])
        var encoder = TOONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let toon = try encoder.encode(model)
        #expect(toon == "first_name: Ada\nnested_values:\n  camelKey: 1\n  snake_key: 2")
        var decoder = TOONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        #expect(try decoder.decode(Model.self, from: toon) == model)
        #expect(throws: DecodingError.self) {
            try decoder.decode(Model.self, from: "first_name: a\nfirstName: b\nnestedValues:")
        }

        encoder.keyEncodingStrategy = .custom { AnyKey(stringValue: $0.last!.stringValue.uppercased()) }
        decoder.keyDecodingStrategy = .custom { path in
            AnyKey(stringValue: path.last!.stringValue == "FIRSTNAME" ? "firstName" : "nestedValues")
        }
        let custom = try encoder.encode(model)
        #expect(custom.hasPrefix("FIRSTNAME: Ada"))
        #expect(try decoder.decode(Model.self, from: custom) == model)
    }

    /// Foundation defines the behavior that the snake case strategies promise to match.
    @Test func snakeCaseMatchesFoundation() throws {
        let camel = [
            "oneTwo", "myURLProperty", "URL", "a", "aB", "_private", "one2Three", "HTMLPage", "x", "someID", "ABc",
            "aBC",
            "aBCd", "_URLx", "a_B", "A", "a1B", "AB1c", "éÀb", "myURL2Go", "URL_x",
        ]
        let snake = [
            "one_two", "_one_two_", "one", "__", "one__two", "ONE_TWO", "my_url", "a_b_c", "_a", "one_2_three",
        ]
        for key in camel {
            let encoder = JSONEncoder()
            encoder.keyEncodingStrategy = .convertToSnakeCase
            let output = String(decoding: try encoder.encode(OneKey(key: key)), as: UTF8.self)
            let expected = "{\"\(SnakeCase.fromCamelCase(key))\":1}"
            #expect(output == expected)
        }
        for key in snake {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let decoded = try decoder.decode(OneKey.self, from: Data("{\"\(key)\":1}".utf8))
            #expect(decoded.key == SnakeCase.toCamelCase(key))
        }
    }

    private struct OneKey: Codable {
        var key: String
        init(key: String) { self.key = key }
        init(from decoder: any Decoder) throws {
            key = try decoder.container(keyedBy: AnyKey.self).allKeys[0].stringValue
        }
        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: AnyKey.self)
            try container.encode(1, forKey: AnyKey(stringValue: key))
        }
    }

    @Test func passesUserInfoAndCodingPath() throws {
        struct Probe: Codable {
            static let key = CodingUserInfoKey(rawValue: "probe")!
            var text: String
            init() { text = "" }
            init(from decoder: any Decoder) throws {
                text = "\(decoder.userInfo[Self.key] ?? "") \(decoder.codingPath.map(\.stringValue))"
            }
            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode("\(encoder.userInfo[Self.key] ?? "") \(encoder.codingPath.map(\.stringValue))")
            }
        }
        var encoder = TOONEncoder()
        encoder.userInfo[Probe.key] = "info"
        #expect(try encoder.encode(["a": [Probe()]]) == #"a[1]: "info [\"a\", \"Index 0\"]""#)
        var decoder = TOONDecoder()
        decoder.userInfo[Probe.key] = "info"
        #expect(
            try decoder.decode([String: [Probe]].self, from: "a[1]: x")["a"]?.first?.text == #"info ["a", "Index 0"]"#)
    }

    // MARK: Errors

    @Test func reportsMismatches() {
        func failure(_ toon: String) -> DecodingError? {
            #expect(throws: DecodingError.self) { try TOONDecoder().decode([User].self, from: toon) }
        }
        guard case .typeMismatch(_, let context) = failure("[1]{id,name,isActive}:\n  x,Ada,true") else {
            Issue.record("Expected a type mismatch")
            return
        }
        #expect(context.codingPath.map(\.stringValue) == ["Index 0", "id"])
        #expect(context.debugDescription == "Expected a number, found a string")
        guard case .keyNotFound(let key, _) = failure("[1]{id,name}:\n  1,Ada") else {
            Issue.record("Expected a missing key")
            return
        }
        #expect(key.stringValue == "isActive")
        guard case .valueNotFound = failure("[1]{id,name,isActive}:\n  null,Ada,true") else {
            Issue.record("Expected a missing value")
            return
        }
        guard case .dataCorrupted = failure("[1]{id,name,isActive}:\n  1.5,Ada,true") else {
            Issue.record("Expected corrupted data")
            return
        }
    }

    @Test func refusesToLosePrecision() {
        #expect(throws: DecodingError.self) { try TOONDecoder().decode(UInt8.self, from: "256") }
        #expect(throws: DecodingError.self) { try TOONDecoder().decode(Double.self, from: "1e999") }
        let digits = String(repeating: "7", count: 39)
        #expect(throws: DecodingError.self) { try TOONDecoder().decode(Decimal.self, from: digits) }
        #expect(throws: DecodingError.self) { try TOONDecoder().decode(Bool.self, from: "1") }
        #expect(throws: DecodingError.self) { try TOONDecoder().decode(Int.self, from: "true") }
    }

    @Test func rejectsReadingPastTheEnd() {
        struct Pair: Decodable {
            init(from decoder: any Decoder) throws {
                var container = try decoder.unkeyedContainer()
                _ = try container.decode(Int.self)
                _ = try container.decode(Int.self)
            }
        }
        #expect(throws: DecodingError.self) { try TOONDecoder().decode(Pair.self, from: "[1]: 1") }
    }

    @Test func referenceCyclesFailInsteadOfOverflowing() {
        final class Node: Encodable { var next: Node? }
        let node = Node()
        node.next = node
        let error = #expect(throws: TOONError.self) { try TOONEncoder().encode(node) }
        #expect(error?.category == .resourceLimitExceeded)
        node.next = nil
    }

    @Test func reportsEncoderMisuse() {
        struct Twice: Encodable {
            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(1)
                try container.encode(2)
            }
        }
        struct Mixed: Encodable {
            func encode(to encoder: any Encoder) throws {
                _ = encoder.unkeyedContainer()
                _ = encoder.container(keyedBy: AnyKey.self)
            }
        }
        struct Reversed: Encodable {
            func encode(to encoder: any Encoder) throws {
                _ = encoder.container(keyedBy: AnyKey.self)
                _ = encoder.unkeyedContainer()
            }
        }
        #expect(throws: EncodingError.self) { try TOONEncoder().encode(Twice()) }
        #expect(throws: EncodingError.self) { try TOONEncoder().encode(Mixed()) }
        #expect(throws: EncodingError.self) { try TOONEncoder().encode([Reversed()]) }
    }

    @Test func valuesThatEncodeNothingBecomeEmptyObjects() throws {
        struct Nothing: Encodable { func encode(to encoder: any Encoder) {} }
        #expect(try TOONEncoder().encode(["a": Nothing()]) == "a:")
    }

    @Test func jsonAndCodablePathsAgree() throws {
        let users = (1...3).map { User(id: $0, name: "User \($0)", isActive: $0 % 2 == 0, nickname: "n") }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = try ToonCodec.decode(toon: TOONEncoder().encode(users))
        #expect(try JSONDecoder().decode([User].self, from: json) == users)
        #expect(try TOONDecoder().decode([User].self, from: ToonCodec.encode(json: encoder.encode(users))) == users)
    }
}
