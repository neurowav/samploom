import Foundation
import SamploomDomain
import Testing

@testable import Samploom

@Suite("PassFileWriter", .timeLimit(.minutes(1)))
struct PassFileWriterTests {
    @Test("The written file is a WAV of the whole pass")
    func writesThePass() throws {
        let decoded: DecodedSample = .init(
            sampleRate: 1_000,
            channels: [Array(repeating: 0.5, count: 2_000)],
            waveform: [1],
            isTruncated: false
        )
        let plan: SlicePlan = .init(sliceLength: 0.1, starts: [0, 0, 0, 0])
        let url: URL = try PassFileWriter.write(plan: plan, decoded: decoded, fileName: "test-pass.wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let data: Data = try Data(contentsOf: url)
        #expect(String(data: data[0..<4], encoding: .ascii) == "RIFF")
        #expect(String(data: data[8..<12], encoding: .ascii) == "WAVE")
        // Four 100-frame slices overlap by the baked 8 ms fade — 8 frames at
        // 1 kHz — at each of three joins: 100 + 3 × 92.
        let frames: Int = (data.count - 44) / 3
        #expect(frames == 376)
    }

    @Test("An empty plan writes nothing")
    func emptyPlan() {
        #expect(throws: PassFileWriter.Failure.self) {
            try PassFileWriter.write(
                plan: .init(sliceLength: 0.1, starts: []),
                decoded: SampleFixture.decoded(),
                fileName: "empty.wav"
            )
        }
    }

    @Test("Repeated exports overwrite the same file")
    func reusesTheFileName() throws {
        let decoded: DecodedSample = SampleFixture.decoded(duration: 1)
        let plan: SlicePlan = .init(sliceLength: 0.5, starts: [0])
        let first: URL = try PassFileWriter.write(plan: plan, decoded: decoded, fileName: "same-name.wav")
        let second: URL = try PassFileWriter.write(plan: plan, decoded: decoded, fileName: "same-name.wav")
        defer { try? FileManager.default.removeItem(at: first) }
        #expect(first == second)
        #expect(FileManager.default.fileExists(atPath: second.path(percentEncoded: false)))
    }

    @Test("A new export removes the previous one")
    func removesStaleExports() throws {
        let decoded: DecodedSample = SampleFixture.decoded(duration: 1)
        let plan: SlicePlan = .init(sliceLength: 0.5, starts: [0])
        let first: URL = try PassFileWriter.write(plan: plan, decoded: decoded, fileName: "first.wav")
        let second: URL = try PassFileWriter.write(plan: plan, decoded: decoded, fileName: "second.wav")
        defer { try? FileManager.default.removeItem(at: second) }
        #expect(FileManager.default.fileExists(atPath: first.path(percentEncoded: false)) == false)
        #expect(FileManager.default.fileExists(atPath: second.path(percentEncoded: false)))
    }

    @Test("A shared file can be removed after use")
    func removesSharedFile() throws {
        let decoded: DecodedSample = SampleFixture.decoded(duration: 1)
        let plan: SlicePlan = .init(sliceLength: 0.5, starts: [0])
        let url: URL = try PassFileWriter.write(plan: plan, decoded: decoded, fileName: "shared.wav")
        PassFileWriter.remove(url)
        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) == false)
    }
}
