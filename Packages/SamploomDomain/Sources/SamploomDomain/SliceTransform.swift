import Foundation

/// Edits applied to one slice when it is cut.
///
/// A struct rather than an enum of effects: edits combine. A slice can be
/// reversed and, later, quieter or muted at the same time, and adding a field
/// does not change the plan, the player or a saved recipe.
///
/// Every edit here keeps the slice as long as the division says. Length is a
/// property of the plan, so the crossfade between slices stays valid.
public struct SliceTransform: Hashable, Sendable {
    /// Plays the cut backwards. Fades are re-applied after the reversal.
    public var isReversed: Bool

    public init(isReversed: Bool = false) {
        self.isReversed = isReversed
    }

    /// The slice as cut, with no edits.
    public static let identity: SliceTransform = .init()
}
