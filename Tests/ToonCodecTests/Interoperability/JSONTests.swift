import Foundation
import Testing

@testable import ToonCodec

@Suite struct JSONTests {
    @Test(arguments: [
        "null", "true", "false", "0", "-1.5", "\"\"", "[]", "{}", "[[],{}]", "{\"a\":[1,{\"b\":null}]}",
        #"{"":1,"é":"世界 👋"}"#, #"["\"\\\n\r\t\u0001\u001f/"]"#,
    ])
    func compactFormIsStable(json: String) throws {
        #expect(try ToonCodec.decodeToJSONString(toon: ToonCodec.encode(json: json)) == json)
    }

    @Test func decodesEveryEscape() throws {
        #expect(
            try parseJSON(#""\"\\\/\b\f\n\r\t\u0041\u00e9\u20AC\ud83d\udc4b""#)
                == .string("\"\\/\u{08}\u{0C}\n\r\tA\u{E9}€👋"))
    }

    @Test(arguments: [
        "", " ", "nul", "truex", "[1,]", "[1 2]", "{\"a\":1,}", "{a:1}", "{\"a\" 1}", "[1", "{\"a\":1", "'a'", "01",
        "1.", ".5", "+1", "-", "1e", "NaN", "[] []", "\"\t\"", "\"\n\"", "// c\n1", "{\"a\"", "{", "[,1]", "\u{A0}1",
    ])
    func rejectsMalformedJSON(json: String) {
        let error = #expect(throws: TOONError.self) { try parseJSON(json) }
        #expect(error?.category == .invalidJSON)
        #expect(error?.line != nil)
    }

    @Test(arguments: [
        #""abc"#, #""\x""#, #""\u12""#, #""\u12G4""#, #""\ud83d""#, #""\udc4b""#, #""\ud83dx""#, #""\ud83d\n""#,
        #""\ud83d\ud83d""#, #""\"#,
    ])
    func rejectsInvalidStrings(json: String) {
        #expect(throws: TOONError.self) { try parseJSON(json) }
    }

    @Test func duplicateKeyPolicies() throws {
        let json = #"{"a":1,"b":2,"a":3}"#
        let error = #expect(throws: TOONError.self) { try ToonCodec.encode(json: json) }
        #expect(error?.category == .duplicateKey)
        #expect(error?.column == 14)
        #expect(
            try ToonCodec.encode(json: json, options: .init(duplicateJSONKeys: .keepLast)) == "a: 3\nb: 2")
    }

    @Test func ignoresByteOrderMark() throws {
        #expect(try parseJSON("\u{FEFF}1").int == 1)
    }

    @Test func prettyPrints() throws {
        let toon = "a: 1\nb[2]: x,y\nc:\nd: []"
        #expect(
            try ToonCodec.decodeToJSONString(toon: toon, output: .pretty) == """
                {
                  "a": 1,
                  "b": [
                    "x",
                    "y"
                  ],
                  "c": {},
                  "d": []
                }
                """)
    }

    /// Foundation reads the output, so the writer is not only checked by its own parser.
    @Test func foundationAgrees() throws {
        let json = #"{"a":[1,-2.5,1e-7,1e+25,true,null],"b":{"c\u0000\"":"\u0007\\"}}"#
        for output in [JSONOutputOptions.compact, .pretty] {
            let data = try ToonCodec.decode(toon: ToonCodec.encode(json: json), output: output)
            let actual = try #require(JSONSerialization.jsonObject(with: data) as? NSDictionary)
            let expected = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary)
            #expect(actual == expected)
        }
    }
}
