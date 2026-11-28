import Foundation

/// Writes decoded channels as a 24-bit PCM WAV file.
///
/// 24 bits keep headroom for a DAW without the size of float, and plain PCM
/// needs no encoder: the bytes are produced here, so export works offline and
/// can be tested without AVFoundation.
///
/// Crossfades can push a sample past full scale. Those are clipped, not wrapped:
/// a wrapped value sounds like a crackle at the join, a clipped one is inaudible
/// at 24 bits.
public enum WaveFile {
    public static let bitsPerSample: Int = 24
    private static let bytesPerSample: Int = bitsPerSample / 8
    private static let fullScale: Double = 8_388_607 // 2^23 - 1

    /// RIFF/WAVE bytes for the channels, interleaved. Returns empty data when
    /// there is nothing to write.
    public static func pcm24(channels: [[Float]], sampleRate: Double) -> Data {
        let channelCount: Int = channels.count
        let frameCount: Int = channels.map(\.count).min() ?? 0
        guard channelCount > 0, frameCount > 0, sampleRate > 0 else { return Data() }
        let blockAlign: Int = channelCount * bytesPerSample
        let dataBytes: Int = frameCount * blockAlign
        var bytes: [UInt8] = []
        bytes.reserveCapacity(44 + dataBytes)
        appendASCII("RIFF", to: &bytes)
        append(UInt32(36 + dataBytes), to: &bytes)
        appendASCII("WAVE", to: &bytes)
        appendASCII("fmt ", to: &bytes)
        append(UInt32(16), to: &bytes)
        append(UInt16(1), to: &bytes) // WAVE_FORMAT_PCM
        append(UInt16(channelCount), to: &bytes)
        append(UInt32(sampleRate), to: &bytes)
        append(UInt32(sampleRate * Double(blockAlign)), to: &bytes)
        append(UInt16(blockAlign), to: &bytes)
        append(UInt16(bitsPerSample), to: &bytes)
        appendASCII("data", to: &bytes)
        append(UInt32(dataBytes), to: &bytes)
        for frame in 0..<frameCount {
            for channel in 0..<channelCount {
                let value: Double = Double(channels[channel][frame])
                let scaled: Int32 = .init((min(max(value, -1), 1) * fullScale).rounded())
                bytes.append(UInt8(truncatingIfNeeded: scaled))
                bytes.append(UInt8(truncatingIfNeeded: scaled >> 8))
                bytes.append(UInt8(truncatingIfNeeded: scaled >> 16))
            }
        }
        return Data(bytes)
    }

    private static func appendASCII(_ text: String, to bytes: inout [UInt8]) {
        bytes.append(contentsOf: text.utf8)
    }

    /// RIFF is little-endian regardless of the host, so the bytes are laid out
    /// by hand instead of relying on memory layout.
    private static func append(_ value: UInt32, to bytes: inout [UInt8]) {
        bytes.append(UInt8(truncatingIfNeeded: value))
        bytes.append(UInt8(truncatingIfNeeded: value >> 8))
        bytes.append(UInt8(truncatingIfNeeded: value >> 16))
        bytes.append(UInt8(truncatingIfNeeded: value >> 24))
    }

    private static func append(_ value: UInt16, to bytes: inout [UInt8]) {
        bytes.append(UInt8(truncatingIfNeeded: value))
        bytes.append(UInt8(truncatingIfNeeded: value >> 8))
    }
}
