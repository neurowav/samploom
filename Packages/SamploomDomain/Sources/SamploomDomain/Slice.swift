import Foundation

/// One slice of the pass: where it starts and how it is played.
///
/// The start alone is not enough once slices can be edited. Keeping the edit
/// next to its start means the generated loop can be tiled as a whole — a
/// reversed slot stays reversed in every repeat of the pass.
public struct Slice: Hashable, Sendable {
    /// Position in seconds from the beginning of the sample.
    public let start: TimeInterval
    public let transform: SliceTransform

    public init(start: TimeInterval, transform: SliceTransform = .identity) {
        self.start = start
        self.transform = transform
    }
}
