import Foundation
import SamploomDomain

/// Renders the current pass into a WAV file on disk.
///
/// Export goes through the same renderer and the same pass builder as playback,
/// so the shared file is exactly what was heard: baked fades, crossfaded joins
/// and per-slice edits included.
nonisolated enum PassFileWriter {
    enum Failure: LocalizedError {
        case nothingToExport
        case writeFailed(underlying: Error)

        var errorDescription: String? {
            switch self {
            case .nothingToExport:
                return "There is no pass to export yet."
            case .writeFailed:
                return "Could not write the WAV file."
            }
        }
    }

    /// File name is reused, so repeated shares overwrite instead of piling up
    /// copies. Other exports are removed too: after a new file is written the
    /// previous one has nobody to serve.
    static func write(plan: SlicePlan, decoded: DecodedSample, fileName: String) throws -> URL {
        let slices: [SliceAudio] = SliceRenderer().render(
            plan: plan,
            channels: decoded.channels,
            sampleRate: decoded.sampleRate
        )
        guard let pass: SlicePass = SlicePassBuilder.build(from: slices) else {
            throw Failure.nothingToExport
        }
        let data: Data = WaveFile.pcm24(channels: pass.channels, sampleRate: pass.sampleRate)
        guard !data.isEmpty else { throw Failure.nothingToExport }
        let directory: URL = FileManager.default.temporaryDirectory
            .appending(path: "SamploomExport", directoryHint: .isDirectory)
        let url: URL = directory.appending(path: fileName)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            removeStaleFiles(in: directory, keeping: fileName)
            try data.write(to: url, options: .atomic)
        } catch {
            throw Failure.writeFailed(underlying: error)
        }
        return url
    }

    /// Deletes a file that has been handed to the share sheet.
    static func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    private static func removeStaleFiles(in directory: URL, keeping fileName: String) {
        let contents: [URL] = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        for item in contents where item.lastPathComponent != fileName {
            try? FileManager.default.removeItem(at: item)
        }
    }
}
