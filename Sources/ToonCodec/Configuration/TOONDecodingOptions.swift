/// Options that control how TOON is read.
public struct TOONDecodingOptions: Sendable, Hashable {
    /// The number of spaces per indentation level, from 1 through 16. The default is 2.
    ///
    /// TOON does not record its indentation, so this must match the encoder's setting.
    public var indentSize: Int
    /// Whether to reject every error condition of the specification. The default is `true`.
    ///
    /// When `false`, exactly the five recoveries of TOON §14.4 apply: wrong declared counts, duplicate
    /// keys (the last wins), irregular indentation, blank lines inside arrays, and indentation jumps.
    /// Every other error is still thrown. Some recoveries discard data, so prefer strict decoding.
    public var isStrict: Bool
    /// The resource limits to enforce.
    public var limits: TOONResourceLimits

    public init(indentSize: Int = 2, isStrict: Bool = true, limits: TOONResourceLimits = .default) {
        self.indentSize = indentSize
        self.isStrict = isStrict
        self.limits = limits
    }
}
