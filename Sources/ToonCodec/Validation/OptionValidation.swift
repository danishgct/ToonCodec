private func requireIndent(_ size: Int, in range: ClosedRange<Int>) throws(TOONError) {
    guard range.contains(size) else {
        throw TOONError(
            .invalidConfiguration,
            "The indent size is out of range",
            expected: "\(range.lowerBound) through \(range.upperBound)",
            actual: "\(size)"
        )
    }
}

extension TOONEncodingOptions {
    func validate() throws(TOONError) { try requireIndent(indentSize, in: 1...16) }
}

extension TOONDecodingOptions {
    func validate() throws(TOONError) { try requireIndent(indentSize, in: 1...16) }
}

extension JSONOutputOptions {
    func validate() throws(TOONError) {
        if case .pretty(let indentSize) = layout { try requireIndent(indentSize, in: 0...16) }
    }
}
