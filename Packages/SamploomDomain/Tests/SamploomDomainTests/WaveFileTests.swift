import Foundation
import Testing

@testable import SamploomDomain

@Suite("WaveFile")
struct WaveFileTests {
    @Test("The header describes 24-bit PCM")
    func header() {
        let data: Data = WaveFile.pcm24(channels: [[0, 0.5]], sampleRate: 48_000)
        #expect(data.count == 44 + 2 * 3)
        #expect(String(data: data[0..<4], encoding: .ascii) == "RIFF")
        #expect(String(data: data[8..<12], encoding: .ascii) == "WAVE")
        #expect(String(data: data[12..<16], encoding: .ascii) == "fmt ")
        #expect(String(data: data[36..<40], encoding: .ascii) == "data")
        #expect(uint32(data, at: 4) == UInt32(data.count - 8))
        #expect(uint16(data, at: 20) == 1) // PCM
        #expect(uint16(data, at: 22) == 1) // mono
        #expect(uint32(data, at: 24) == 48_000)
        #expect(uint32(data, at: 28) == 48_000 * 3) // byte rate
        #expect(uint16(data, at: 32) == 3) // block align
        #expect(uint16(data, at: 34) == 24)
        #expect(uint32(data, at: 40) == 6)
    }

    @Test("Channels are interleaved")
    func interleaving() {
        let data: Data = WaveFile.pcm24(channels: [[-1, 1], [1, -1]], sampleRate: 48_000)
        #expect(uint16(data, at: 22) == 2)
        #expect(uint16(data, at: 32) == 6)
        // Frame 0: left at full negative, right at full positive.
        #expect(int24(data, at: 44) == -8_388_607)
        #expect(int24(data, at: 47) == 8_388_607)
        // Frame 1: the other way round.
        #expect(int24(data, at: 50) == 8_388_607)
        #expect(int24(data, at: 53) == -8_388_607)
    }

    @Test("A crossfade peak is clipped instead of wrapping")
    func clipping() {
        let data: Data = WaveFile.pcm24(channels: [[1.4, -1.4]], sampleRate: 48_000)
        #expect(int24(data, at: 44) == 8_388_607)
        #expect(int24(data, at: 47) == -8_388_607)
    }

    @Test("Nothing to write gives empty data")
    func emptyInput() {
        #expect(WaveFile.pcm24(channels: [], sampleRate: 48_000).isEmpty)
        #expect(WaveFile.pcm24(channels: [[]], sampleRate: 48_000).isEmpty)
        #expect(WaveFile.pcm24(channels: [[0]], sampleRate: 0).isEmpty)
    }

    private func uint16(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private func uint32(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }

    /// 24-bit samples are signed and little-endian.
    private func int24(_ data: Data, at offset: Int) -> Int32 {
        let raw: Int32 = Int32(data[offset])
            | (Int32(data[offset + 1]) << 8)
            | (Int32(data[offset + 2]) << 16)
        return raw & 0x800000 != 0 ? raw | ~0xFF_FFFF : raw
    }
}
