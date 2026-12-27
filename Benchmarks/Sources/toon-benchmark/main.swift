// Measures ToonCodec against Foundation's JSON coders.
//
//   swift run --package-path Benchmarks -c release toon-benchmark [--write-inputs <directory>]

import Foundation
import ToonCodec

struct Record: Codable {
    var id: Int
    var name: String
    var email: String
    var score: Double
    var isActive: Bool
}

struct Workload {
    let name: String
    let json: String
}

func records(_ count: Int) -> [Record] {
    (0..<count).map {
        Record(
            id: $0, name: "User \($0)", email: "user\($0)@example.com", score: Double($0 % 1000) / 8,
            isActive: $0 % 3 == 0)
    }
}

func nested(_ depth: Int) -> String {
    depth == 0 ? "1" : #"{"level":\#(depth),"tags":["a","b"],"child":\#(nested(depth - 1))}"#
}

func json(_ value: some Encodable) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return String(decoding: try encoder.encode(value), as: UTF8.self)
}

func list(_ count: Int, _ element: (Int) -> String) -> String {
    "[" + (0..<count).map(element).joined(separator: ",") + "]"
}

let workloads = [
    Workload(
        name: "small object", json: #"{"id":1,"name":"Ada","tags":["a","b"],"address":{"city":"Paris","zip":"75001"}}"#),
    Workload(name: "medium table (100 rows)", json: try json(records(100))),
    Workload(name: "large table (20,000 rows)", json: try json(records(20_000))),
    Workload(name: "deep nesting (60 levels)", json: nested(59)),
    Workload(
        name: "mixed array (5,000)",
        json: list(5_000) { index in
            switch index % 4 {
            case 0: "\(index)"
            case 1: #"{"k\#(index % 7)":"value, \#(index)","n":[1,2,3]}"#
            case 2: "[true,null,\(index).5]"
            default: #""text \#(index)""#
            }
        }),
    Workload(name: "Unicode text (5,000)", json: list(5_000) { #"{"id":\#($0),"text":"こんにちは世界 👩‍👩‍👧 naïve \#($0)"}"# }),
]

/// Returns the fastest of repeated runs, which is the least disturbed by other activity.
func measure(_ body: () throws -> Void) rethrows -> Duration {
    let clock = ContinuousClock()
    var best = Duration.seconds(3600)
    let deadline = clock.now + .milliseconds(400)
    var iterations = 1
    while clock.now < deadline || best == .seconds(3600) {
        let elapsed = try clock.measure { for _ in 0..<iterations { try autoreleasepool { try body() } } }
        best = min(best, elapsed / iterations)
        if elapsed < .milliseconds(2) { iterations *= 4 }
    }
    return best
}

func column(_ text: String, _ width: Int) -> String {
    String(repeating: " ", count: max(0, width - text.count)) + text
}

func speed(_ bytes: Int, _ time: Duration) -> String {
    let seconds = Double(time.components.seconds) + Double(time.components.attoseconds) / 1e18
    let microseconds = seconds * 1e6
    return column(String(format: "%.1f", microseconds), 11)
        + column(String(format: "%.0f", Double(bytes) / seconds / 1e6), 7)
}

if let flag = CommandLine.arguments.firstIndex(of: "--write-inputs") {
    let directory = URL(filePath: CommandLine.arguments[flag + 1], directoryHint: .isDirectory)
    for (index, workload) in workloads.enumerated() {
        try workload.json.write(to: directory.appending(path: "\(index).json"), atomically: true, encoding: .utf8)
    }
    exit(0)
}

print("Conversion. Times are µs per document; MB/s is relative to the JSON size.")
print("workload                      JSON B    TOON B   JSON→TOON   MB/s   TOON→JSON   MB/s  Foundation*   MB/s")
for workload in workloads {
    let data = Data(workload.json.utf8)
    let toon = try ToonCodec.encode(json: data)
    let encode = try measure { _ = try ToonCodec.encode(json: data) }
    let decode = try measure { _ = try ToonCodec.decode(toon: toon) }
    // The comparable Foundation work: parse JSON into a dynamic value, and serialize it again.
    let foundation = try measure {
        let value = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
        _ = try JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed)
    }
    print(
        workload.name.padding(toLength: 27, withPad: " ", startingAt: 0) + column("\(data.count)", 9)
            + column("\(toon.utf8.count)", 10) + " " + speed(data.count, encode) + " " + speed(data.count, decode)
            + "  " + speed(data.count, foundation))
}
print("* JSONSerialization parsing plus serialization\n")

print("Codable, [Record] with 20,000 elements")
let values = records(20_000)
let recordJSON = try JSONEncoder().encode(values)
let recordTOON = try TOONEncoder().encode(values)
let rows: [(String, Int, () throws -> Void)] = [
    ("TOONEncoder", recordTOON.utf8.count, { _ = try TOONEncoder().encode(values) }),
    ("JSONEncoder", recordJSON.count, { _ = try JSONEncoder().encode(values) }),
    ("TOONDecoder", recordTOON.utf8.count, { _ = try TOONDecoder().decode([Record].self, from: recordTOON) }),
    ("JSONDecoder", recordJSON.count, { _ = try JSONDecoder().decode([Record].self, from: recordJSON) }),
]
print("coder            bytes          µs   MB/s")
for (name, bytes, body) in rows {
    print(
        name.padding(toLength: 12, withPad: " ", startingAt: 0) + column("\(bytes)", 10) + " "
            + speed(bytes, try measure(body)))
}

var usage = rusage()
getrusage(RUSAGE_SELF, &usage)
print("\nPeak memory of the whole run: \(usage.ru_maxrss >> 20) MiB")
