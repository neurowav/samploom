import Foundation

/// The slices of one pass and how long each of them is.
///
/// A plan is two levels in one value: the generated loop is a short list of
/// slices, and the pass is that list repeated with `repeated(to:)`. Edits are
/// applied to the loop before it is tiled, so they follow their slot through
/// every repeat.
public struct SlicePlan: Hashable, Sendable {
    /// Length of one slice in seconds, the same for the whole plan.
    public let sliceLength: TimeInterval
    /// Slices in the order they are played.
    public let slices: [Slice]

    public init(sliceLength: TimeInterval, slices: [Slice]) {
        self.sliceLength = sliceLength
        self.slices = slices
    }

    /// Convenience for plans whose slices carry no edits.
    public init(sliceLength: TimeInterval, starts: [TimeInterval]) {
        self.init(sliceLength: sliceLength, slices: starts.map { Slice(start: $0) })
    }

    /// Start of every slice, in playing order.
    public var starts: [TimeInterval] {
        slices.map(\.start)
    }

    public var isEmpty: Bool {
        slices.isEmpty
    }

    /// Repeats the slices cyclically until the plan has `count` slices.
    ///
    /// This is how a short generated loop fills a longer pass: four slices
    /// repeated four times make sixteen. When `count` is not a multiple of the
    /// pattern, the last loop is simply cut short. Edits survive, because whole
    /// slices are repeated and not just their starts.
    public func repeated(to count: Int) -> SlicePlan {
        guard !slices.isEmpty, count > 0 else {
            return .init(sliceLength: sliceLength, slices: [])
        }
        let tiled: [Slice] = (0..<count).map { slices[$0 % slices.count] }
        return .init(sliceLength: sliceLength, slices: tiled)
    }

    /// Rebuilds the plan with the edit each slot of the loop should get.
    ///
    /// Starts are left alone: they are chosen by the planner and an edit never
    /// moves a slice.
    public func transformed(_ transformAt: (Int) -> SliceTransform) -> SlicePlan {
        let edited: [Slice] = slices.enumerated().map { index, slice in
            Slice(start: slice.start, transform: transformAt(index))
        }
        return .init(sliceLength: sliceLength, slices: edited)
    }
}
