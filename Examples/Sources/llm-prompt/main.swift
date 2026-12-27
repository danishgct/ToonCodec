// Puts data in a prompt as TOON, and decodes replies in TOON. The replies are fixed, so no model is called.
//
//   swift run --package-path Examples llm-prompt

import Foundation
import ToonCodec

struct Ticket: Codable {
    let id: Int
    let subject: String
    let priority: String
    let opened: Date
}

struct Triage: Codable {
    let id: Int
    let team: String
    let isUrgent: Bool
}

let tickets = [
    Ticket(id: 101, subject: "Cannot log in, error 403", priority: "high", opened: Date(timeIntervalSince1970: 1.7e9)),
    Ticket(id: 102, subject: "Typo on pricing page", priority: "low", opened: Date(timeIntervalSince1970: 1.7001e9)),
]

var encoder = TOONEncoder()
encoder.dateEncodingStrategy = .iso8601
print(
    """
    --- Prompt ---
    Assign each ticket to a team. The data is in TOON format: a header declares the length and field names, and each
    indented line is one row. Reply only with TOON in the form `triage[N]{id,team,isUrgent}:` and one row per ticket.

    \(try encoder.encode(["tickets": tickets]))

    """)

let replies = [
    "complete": "triage[2]{id,team,isUrgent}:\n  101,identity,true\n  102,web,false\n",
    "truncated": "triage[2]{id,team,isUrgent}:\n  101,identity,true",
]
for (name, reply) in replies.sorted(by: { $0.key < $1.key }) {
    print("--- Reply (\(name)) ---")
    do {
        let result = try TOONDecoder().decode([String: [Triage]].self, from: reply)
        for item in result["triage"] ?? [] {
            print("Ticket \(item.id) → \(item.team)\(item.isUrgent ? " (urgent)" : "")")
        }
    } catch let error as TOONError {
        print("Rejected. \(error)")
    }
}
