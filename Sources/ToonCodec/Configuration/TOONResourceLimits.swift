/// Limits that bound the work and memory an untrusted document can cause.
///
/// Exceeding a limit throws a ``TOONError`` with the category
/// ``TOONError/Category/resourceLimitExceeded``. Data is never truncated to fit.
///
/// When encoding from JSON or decoding, all limits apply. When ``TOONEncoder`` encodes a Swift value
/// only ``maximumNestingDepth`` and ``maximumOutputBytes`` apply, because the value is already in memory.
public struct TOONResourceLimits: Sendable, Hashable {
    /// The highest nesting depth that can be configured.
    ///
    /// Processing is recursive, so depth is bounded even when a caller asks for more; larger values of
    /// ``maximumNestingDepth`` behave as this one.
    ///
    /// Optimized builds can process this depth on a thread with a 512 KiB stack, the smallest that Apple
    /// platforms and Swift concurrency use, with little to spare. Debug builds, and builds instrumented for code
    /// coverage, need about 2 MiB of stack to do so.
    public static let nestingDepthCeiling = 256

    /// The largest input, in UTF-8 bytes. The default is 64 MiB.
    public var maximumInputBytes: Int
    /// The largest output, in UTF-8 bytes. The default is 256 MiB.
    public var maximumOutputBytes: Int
    /// The deepest nesting of arrays and objects. The default is 64.
    ///
    /// The default is safe on a 512 KiB stack in both debug and optimized builds.
    public var maximumNestingDepth: Int
    /// The most elements in one array, or members in one object. The default is 1,000,000.
    public var maximumCollectionCount: Int
    /// The most values in the whole document, counting containers. The default is 10,000,000.
    ///
    /// This bounds documents that are small but expand when decoded, such as a table whose header nests
    /// field groups deeply.
    public var maximumValueCount: Int
    /// The longest string or key, in UTF-8 bytes. The default is 16 MiB.
    public var maximumStringBytes: Int
    /// The longest number literal, in bytes. The default is 1,024.
    public var maximumNumberBytes: Int
    /// The largest length a TOON header may declare, or `nil` for no limit. The default is `nil`.
    ///
    /// Declared lengths never cause allocation, so they are safe to leave unlimited. In strict mode a
    /// declared length must also match the actual count.
    public var maximumDeclaredLength: Int?

    public init(
        maximumInputBytes: Int = 64 << 20,
        maximumOutputBytes: Int = 256 << 20,
        maximumNestingDepth: Int = 64,
        maximumCollectionCount: Int = 1_000_000,
        maximumValueCount: Int = 10_000_000,
        maximumStringBytes: Int = 16 << 20,
        maximumNumberBytes: Int = 1_024,
        maximumDeclaredLength: Int? = nil
    ) {
        self.maximumInputBytes = maximumInputBytes
        self.maximumOutputBytes = maximumOutputBytes
        self.maximumNestingDepth = maximumNestingDepth
        self.maximumCollectionCount = maximumCollectionCount
        self.maximumValueCount = maximumValueCount
        self.maximumStringBytes = maximumStringBytes
        self.maximumNumberBytes = maximumNumberBytes
        self.maximumDeclaredLength = maximumDeclaredLength
    }

    /// The default limits.
    public static let `default` = TOONResourceLimits()

    var effectiveNestingDepth: Int { min(maximumNestingDepth, Self.nestingDepthCeiling) }
}
