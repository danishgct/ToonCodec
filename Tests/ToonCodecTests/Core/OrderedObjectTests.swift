import Testing

@testable import ToonCodec

@Suite struct OrderedObjectTests {
    /// Sizes on both sides of the threshold at which lookup switches from scanning to hashing.
    @Test(arguments: [0, 1, 11, 12, 13, 14, 200])
    func findsEveryKey(count: Int) {
        var object = OrderedObject()
        for index in 0..<count {
            let isNew1 = object.set(.number(JSONNumber(index)), for: "key\(index)")
            #expect(isNew1)
        }
        #expect(object.count == count)
        #expect(object.keys == (0..<count).map { "key\($0)" })
        for index in 0..<count { #expect(object["key\(index)"]?.int == index) }
        #expect(object["missing"] == nil)
    }

    @Test(arguments: [0, 20])
    func canonicallyEquivalentKeysAreDistinct(padding: Int) {
        var object = OrderedObject()
        for index in 0..<padding { object.set(.null, for: "\(index)") }
        let isNew2 = object.set(.bool(true), for: "\u{E9}")
        #expect(isNew2)
        let isNew3 = object.set(.bool(false), for: "e\u{301}")
        #expect(isNew3)
        #expect(object["\u{E9}"] == .bool(true))
        #expect(object["e\u{301}"] == .bool(false))
    }

    @Test func replacingKeepsThePosition() {
        var object = OrderedObject()
        object.set(.null, for: "a")
        object.set(.null, for: "b")
        let isNew4 = object.set(.bool(true), for: "a")
        #expect(!isNew4)
        #expect(object.keys == ["a", "b"])
        #expect(object["a"] == .bool(true))
    }
}
