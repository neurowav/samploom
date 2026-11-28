import Foundation
import Testing

@testable import SamploomDomain

@Suite("SlicePlan")
struct SlicePlanTests {
    private let loop: SlicePlan = .init(sliceLength: 2, starts: [0, 2, 4, 6])

    @Test("A whole number of loops fills the pass")
    func wholeLoops() {
        let plan: SlicePlan = loop.repeated(to: 16)
        #expect(plan.starts.count == 16)
        #expect(Array(plan.starts[0..<4]) == [0, 2, 4, 6])
        #expect(Array(plan.starts[4..<8]) == [0, 2, 4, 6])
        #expect(Array(plan.starts[12..<16]) == [0, 2, 4, 6])
        #expect(plan.sliceLength == 2)
    }

    @Test("A partial last loop still fills the pass")
    func partialLoop() {
        let plan: SlicePlan = loop.repeated(to: 10)
        #expect(plan.starts.count == 10)
        #expect(Array(plan.starts[8..<10]) == [0, 2])
    }

    @Test("An empty pattern stays empty")
    func emptyPattern() {
        let empty: SlicePlan = .init(sliceLength: 2, starts: [])
        #expect(empty.repeated(to: 10).isEmpty)
        #expect(loop.repeated(to: 0).isEmpty)
    }

    @Test("An edit follows its slot through every repeat")
    func editsSurviveTiling() {
        let reversed: SlicePlan = loop.transformed { slot in
            .init(isReversed: slot == 1)
        }
        let plan: SlicePlan = reversed.repeated(to: 8)
        #expect(plan.slices.count == 8)
        #expect(plan.starts == [0, 2, 4, 6, 0, 2, 4, 6])
        #expect(plan.slices.map(\.transform.isReversed) == [false, true, false, false, false, true, false, false])
    }

    @Test("Applying an edit does not move a slice")
    func editsKeepStarts() {
        let edited: SlicePlan = loop.transformed { _ in .init(isReversed: true) }
        #expect(edited.starts == loop.starts)
        #expect(edited.sliceLength == loop.sliceLength)
        #expect(edited.slices.allSatisfy { $0.transform.isReversed })
    }
}
