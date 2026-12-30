/// An exact decimal number: `±significand × 10^exponent`.
///
/// The representation is normalized: the significand has no trailing zeros, and zero is always
/// `+0 × 10^0`. Synthesized equality therefore compares mathematical values, so `1`, `1.0` and
/// `10e-1` are equal. No conversion to binary floating point happens on the JSON ↔ TOON path.
struct JSONNumber: Hashable, Sendable {
    enum Significand: Hashable, Sendable {
        /// At most 19 significant digits, which always fit in `UInt64`.
        case small(UInt64)
        /// 20 or more ASCII digits, without leading or trailing zeros.
        case large([UInt8])
    }

    enum ParseResult {
        case number(JSONNumber)
        case notANumber
        case exponentOutOfRange
    }

    /// The documented numeric domain is every decimal whose exponent is within ± this value.
    static let maximumExponentMagnitude = 1_000_000_000
    private static let maximumSmallDigits = 19
    private static let smallUpperBound: UInt64 = 10_000_000_000_000_000_000

    static let zero = JSONNumber(isNegative: false, significand: .small(0), exponent: 0)

    let isNegative: Bool
    let significand: Significand
    let exponent: Int

    private init(isNegative: Bool, significand: Significand, exponent: Int) {
        self.isNegative = isNegative
        self.significand = significand
        self.exponent = exponent
    }

    /// Normalizes `significand × 10^exponent`, where `significand` has at most 19 digits.
    private init(isNegative: Bool, normalizing significand: UInt64, exponent: Int) {
        guard significand != 0 else {
            self = .zero
            return
        }
        var significand = significand
        var exponent = exponent
        while true {
            let (quotient, remainder) = significand.quotientAndRemainder(dividingBy: 10)
            guard remainder == 0 else { break }
            significand = quotient
            exponent += 1
        }
        self.init(isNegative: isNegative, significand: .small(significand), exponent: exponent)
    }
}

// MARK: - Parsing

extension JSONNumber {
    /// Parses `range` if, and only if, all of it matches the JSON number grammar (RFC 8259 §6).
    static func parse(_ bytes: [UInt8], in range: Range<Int>) -> ParseResult {
        var index = range.lowerBound
        let end = range.upperBound

        func skipDigits() -> Range<Int> {
            let start = index
            while index < end, bytes[index].isASCIIDigit { index += 1 }
            return start..<index
        }

        let isNegative = index < end && bytes[index] == .minus
        if isNegative { index += 1 }

        let integerDigits = skipDigits()
        guard !integerDigits.isEmpty else { return .notANumber }
        if integerDigits.count > 1, bytes[integerDigits.lowerBound] == .zero { return .notANumber }

        var fractionDigits = index..<index
        if index < end, bytes[index] == .period {
            index += 1
            fractionDigits = skipDigits()
            guard !fractionDigits.isEmpty else { return .notANumber }
        }

        var exponent = 0
        if index < end, bytes[index].isExponentMarker {
            index += 1
            var isExponentNegative = false
            if index < end, bytes[index] == .plus || bytes[index] == .minus {
                isExponentNegative = bytes[index] == .minus
                index += 1
            }
            let exponentDigits = skipDigits()
            guard !exponentDigits.isEmpty else { return .notANumber }
            // Saturates above the accepted range. Int64 keeps this correct where Int has 32 bits, as on watchOS.
            var magnitude: Int64 = 0
            for position in exponentDigits {
                magnitude = min(magnitude * 10 + Int64(bytes[position] - .zero), 1_900_000_000)
            }
            exponent = isExponentNegative ? -Int(magnitude) : Int(magnitude)
        }
        guard index == end else { return .notANumber }

        let number = make(
            isNegative: isNegative,
            bytes: bytes,
            integerDigits: integerDigits,
            fractionDigits: fractionDigits,
            exponent: exponent - fractionDigits.count
        )
        guard number.exponent.magnitude <= maximumExponentMagnitude else { return .exponentOutOfRange }
        return .number(number)
    }

    static func parse(_ text: String) -> ParseResult {
        let bytes = Array(text.utf8)
        return parse(bytes, in: bytes.indices)
    }

    private static func make(
        isNegative: Bool,
        bytes: [UInt8],
        integerDigits: Range<Int>,
        fractionDigits: Range<Int>,
        exponent: Int
    ) -> JSONNumber {
        if integerDigits.count + fractionDigits.count <= maximumSmallDigits {
            var significand: UInt64 = 0
            for position in integerDigits { significand = significand * 10 + UInt64(bytes[position] - .zero) }
            for position in fractionDigits { significand = significand * 10 + UInt64(bytes[position] - .zero) }
            return JSONNumber(isNegative: isNegative, normalizing: significand, exponent: exponent)
        }

        let digits = bytes[integerDigits] + bytes[fractionDigits]
        guard let first = digits.firstIndex(where: { $0 != .zero }),
            let last = digits.lastIndex(where: { $0 != .zero })
        else { return .zero }

        let significant = digits[first...last]
        let adjustedExponent = exponent + (digits.endIndex - 1 - last)
        guard significant.count > maximumSmallDigits else {
            let value = significant.reduce(UInt64(0)) { $0 * 10 + UInt64($1 - .zero) }
            return JSONNumber(isNegative: isNegative, normalizing: value, exponent: adjustedExponent)
        }
        return JSONNumber(
            isNegative: isNegative,
            significand: .large(Array(significant)),
            exponent: adjustedExponent
        )
    }
}

// MARK: - Conversion from Swift numbers

extension JSONNumber {
    init(_ value: some FixedWidthInteger) {
        if let magnitude = UInt64(exactly: value.magnitude), magnitude < Self.smallUpperBound {
            self.init(isNegative: value < 0, normalizing: magnitude, exponent: 0)
        } else {
            self = Self.parseTrusted(String(value))
        }
    }

    /// Creates a number from the shortest decimal that reads back as the same floating-point value.
    ///
    /// Returns `nil` for NaN and the infinities.
    init?(_ value: some BinaryFloatingPoint & LosslessStringConvertible) {
        guard value.isFinite else { return nil }
        self = Self.parseTrusted(value.description)
    }

    /// Parses text produced by the standard library, which always matches the JSON number grammar.
    private static func parseTrusted(_ text: String) -> JSONNumber {
        guard case .number(let number) = parse(text) else {
            preconditionFailure("The standard library produced a non-JSON number: \(text)")
        }
        return number
    }
}

// MARK: - Conversion to Swift numbers

extension JSONNumber {
    /// The digits of the significand and the exponent, in a form Swift's number parsers accept.
    var scientificText: String {
        let digits =
            switch significand {
            case .small(let value): String(value)
            case .large(let digits): String(decoding: digits, as: UTF8.self)
            }
        return "\(isNegative ? "-" : "")\(digits)e\(exponent)"
    }

    var significantDigitCount: Int {
        switch significand {
        case .small(let value): Self.digitCount(value)
        case .large(let digits): digits.count
        }
    }

    /// The value as `Integer`, or `nil` if it is fractional or does not fit.
    func integer<Integer: FixedWidthInteger>(as type: Integer.Type = Integer.self) -> Integer? {
        if exponent == 0, !isNegative, case .small(let value) = significand { return Integer(exactly: value) }
        // A non-zero normalized number with more trailing zeros than this exceeds every integer type.
        guard exponent >= 0, exponent < Integer.bitWidth else { return nil }

        var digits: [UInt8] = []
        appendSignificand(to: &digits)
        digits.append(contentsOf: repeatElement(.zero, count: exponent))

        var result: Integer = 0
        for digit in digits {
            let (product, productOverflow) = result.multipliedReportingOverflow(by: 10)
            // Accumulating with the final sign keeps the minimum of signed types representable.
            let value = Integer(digit - .zero)
            let (sum, sumOverflow) =
                isNegative
                ? product.subtractingReportingOverflow(value)
                : product.addingReportingOverflow(value)
            if productOverflow || sumOverflow { return nil }
            result = sum
        }
        return result
    }

    /// The nearest `Value`, or `nil` if the number overflows, or underflows to zero.
    func floatingPoint<Value: BinaryFloatingPoint & LosslessStringConvertible>(
        as type: Value.Type = Value.self
    ) -> Value? {
        if exponent == 0, case .small(let magnitude) = significand, let value = Value(exactly: magnitude) {
            return isNegative ? -value : value
        }
        guard let value = Value(scientificText), value.isFinite, !value.isZero || self == .zero else { return nil }
        return value
    }
}

// MARK: - Canonical formatting

extension JSONNumber {
    /// The number of UTF-8 bytes in the canonical representation, without constructing it.
    var canonicalByteCount: Int {
        if self == .zero { return 1 }
        let sign = isNegative ? 1 : 0
        let digits = significantDigitCount
        let point = digits + exponent
        switch point {
        case -5...0:
            return sign + 2 - point + digits
        case 1...21:
            return sign + (exponent >= 0 ? point : digits + 1)
        default:
            let scientificExponent = point - 1
            return sign + digits + (digits > 1 ? 1 : 0) + 2 + Self.digitCount(UInt64(scientificExponent.magnitude))
        }
    }

    /// Appends the canonical form from TOON §2, which is also valid JSON.
    ///
    /// Zero and magnitudes in `1e-6..<1e21` are plain decimals; others use exponent notation with a
    /// lowercase `e` and an explicit sign.
    func appendCanonical(to output: inout [UInt8]) {
        if isNegative { output.append(.minus) }
        let digitCount = significantDigitCount
        // The value is `0.<digits> × 10^pointPosition`.
        let pointPosition = digitCount + exponent

        switch pointPosition {
        case _ where self == .zero:
            output.append(.zero)
        case -5...0:
            output.append(contentsOf: [.zero, .period])
            output.append(contentsOf: repeatElement(.zero, count: -pointPosition))
            appendSignificand(to: &output)
        case 1...21:
            let start = output.count
            appendSignificand(to: &output)
            if exponent >= 0 {
                output.append(contentsOf: repeatElement(.zero, count: exponent))
            } else {
                output.insert(.period, at: start + pointPosition)
            }
        default:
            let start = output.count
            appendSignificand(to: &output)
            if digitCount > 1 { output.insert(.period, at: start + 1) }
            let scientificExponent = pointPosition - 1
            output.append(0x65)
            output.append(scientificExponent < 0 ? .minus : .plus)
            Self.appendDigits(of: UInt64(scientificExponent.magnitude), to: &output)
        }
    }

    private func appendSignificand(to output: inout [UInt8]) {
        switch significand {
        case .small(let value): Self.appendDigits(of: value, to: &output)
        case .large(let digits): output.append(contentsOf: digits)
        }
    }

    static func digitCount(_ value: UInt64) -> Int {
        var count = 1
        var remaining = value / 10
        while remaining > 0 {
            count += 1
            remaining /= 10
        }
        return count
    }

    static func appendDigits(of value: UInt64, to output: inout [UInt8]) {
        let start = output.count
        var remaining = value
        repeat {
            let (quotient, digit) = remaining.quotientAndRemainder(dividingBy: 10)
            output.append(.zero + UInt8(digit))
            remaining = quotient
        } while remaining > 0
        output[start...].reverse()
    }
}
