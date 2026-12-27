/// Options that control how JSON is written.
public struct JSONOutputOptions: Sendable, Hashable {
    /// The layout of the JSON text.
    public enum Layout: Sendable, Hashable {
        /// No insignificant whitespace.
        case compact
        /// One member or element per line, indented by the given number of spaces, from 0 through 16.
        case pretty(indentSize: Int)
    }

    /// The layout of the JSON text. The default is ``Layout/compact``.
    public var layout: Layout

    public init(layout: Layout = .compact) {
        self.layout = layout
    }

    /// Compact output.
    public static let compact = JSONOutputOptions()
    /// Pretty-printed output with two-space indentation.
    public static let pretty = JSONOutputOptions(layout: .pretty(indentSize: 2))
}
