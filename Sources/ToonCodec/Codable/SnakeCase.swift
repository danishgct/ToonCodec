/// Key conversions that match Foundation's JSON coders.
enum SnakeCase {
    /// `oneTwoThree` becomes `one_two_three`, and `myURLProperty` becomes `my_url_property`.
    ///
    /// The first character never starts a run of capitals, so `URL` becomes `u_rl`. This is surprising, but
    /// models must get the same keys here as from `JSONEncoder`.
    static func fromCamelCase(_ key: String) -> String {
        guard !key.isEmpty else { return key }
        var words: [Substring] = []
        var wordStart = key.startIndex
        var searchStart = key.index(after: wordStart)

        while let capital = key[searchStart...].firstIndex(where: \.isUppercase) {
            words.append(key[wordStart..<capital])
            wordStart = capital
            guard let lowercase = key[capital...].firstIndex(where: \.isLowercase) else { break }
            // The last character before the lowercase one starts the next word: "URLProperty" is "url_property".
            let nextWordStart = key.index(before: lowercase)
            if nextWordStart != capital {
                words.append(key[capital..<nextWordStart])
                wordStart = nextWordStart
            }
            searchStart = key.index(after: lowercase)
        }
        words.append(key[wordStart...])
        return words.map { $0.lowercased() }.joined(separator: "_")
    }

    /// `one_two_three` becomes `oneTwoThree`. Leading and trailing underscores are kept.
    static func toCamelCase(_ key: String) -> String {
        guard let first = key.firstIndex(where: { $0 != "_" }),
            let last = key.lastIndex(where: { $0 != "_" })
        else { return key }

        let words = key[first...last].split(separator: "_")
        guard words.count > 1 else { return key }
        let camelCase = words[0].lowercased() + words.dropFirst().map(\.capitalized).joined()
        return key[..<first] + camelCase + key[key.index(after: last)...]
    }
}

extension Substring {
    fileprivate var capitalized: String { prefix(1).uppercased() + dropFirst().lowercased() }
}
