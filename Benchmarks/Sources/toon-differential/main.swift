// Answers conversion requests for Scripts/differential.mjs. Reads and writes one JSON object per line.

import Foundation
import ToonCodec

struct Request: Decodable {
    let operation: String
    let input: String
    let delimiter: String?
    let indentSize: Int
    let isStrict: Bool?
}

struct Response: Encodable {
    var output: String?
    var error: String?
}

func respond(to request: Request) -> Response {
    do {
        if request.operation == "encode" {
            let delimiters: [String: TOONDelimiter] = [",": .comma, "\t": .tab, "|": .pipe]
            let options = TOONEncodingOptions(
                indentSize: request.indentSize, delimiter: delimiters[request.delimiter ?? ","] ?? .comma)
            return Response(output: try ToonCodec.encode(json: request.input, options: options))
        }
        let options = TOONDecodingOptions(
            indentSize: request.indentSize, isStrict: request.isStrict ?? true)
        return Response(output: try ToonCodec.decodeToJSONString(toon: request.input, options: options))
    } catch {
        return Response(error: error.localizedDescription)
    }
}

while let line = readLine() {
    let request = try JSONDecoder().decode(Request.self, from: Data(line.utf8))
    FileHandle.standardOutput.write(try JSONEncoder().encode(respond(to: request)) + Data("\n".utf8))
}
