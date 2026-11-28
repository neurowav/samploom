import Foundation
import Observation
import SamploomDomain

@Observable
@MainActor
final class ImportViewModel {
    enum Content: Equatable {
        case empty
        case importing
        case imported(ImportedSample)
    }

    private(set) var loaded: LoadedSample?
    private(set) var content: Content = .empty
    var isImporterPresented: Bool = false
    var errorMessage: String?
    var division: GridDivision = .bar {
        didSet {
            guard division != oldValue else { return }
            resetSliceTransforms()
        }
    }
    var mode: SliceMode = .single {
        didSet {
            guard mode != oldValue else { return }
            resetSliceTransforms()
        }
    }
    /// Moves the grid origin inside the bar, for samples that do not start on a downbeat.
    var gridOffset: TimeInterval = 0 {
        didSet {
            guard gridOffset != oldValue else { return }
            resetSliceTransforms()
        }
    }
    /// Slices in the generated loop. The pattern is built once and repeated to
    /// fill the pass, so a liked random pattern keeps coming back.
    static let loopSlices: Int = 4
    /// Total length of one pass, in bars. Half a square (8 bars) to one
    /// square (16 bars).
    static let supportedLengthBars: ClosedRange<Int> = 8...16
    private var lengthBarsValue: Int = 8
    /// Whole pass length in bars, clamped to the supported range.
    var lengthBars: Int {
        get { lengthBarsValue }
        set {
            let range: ClosedRange<Int> = Self.supportedLengthBars
            lengthBarsValue = min(max(newValue, range.lowerBound), range.upperBound)
        }
    }
    private(set) var seed: UInt64 = .random(in: UInt64.min...UInt64.max)
    /// Set when the user types a tempo; cleared on the next import.
    private(set) var manualTempo: Tempo?
    /// Edits per slot of the generated loop. Playback tiles the loop, so an
    /// edit follows its slot through every repeat of the pass.
    private(set) var sliceTransforms: [SliceTransform] = Array(
        repeating: .identity,
        count: ImportViewModel.loopSlices
    )
    private let storage: any SampleStoring
    private let inspector: any SampleInspecting
    private let decoder: any SampleDecoding
    private let planner: SlicePlanner = .init()
    private var importTask: Task<Void, Never>?

    init(
        storage: any SampleStoring = SampleStorage(),
        inspector: any SampleInspecting = SampleInspector(),
        decoder: any SampleDecoding = SampleDecoder()
    ) {
        self.storage = storage
        self.inspector = inspector
        self.decoder = decoder
    }

    var currentSample: ImportedSample? {
        loaded?.sample
    }

    var info: SampleInfo? {
        loaded?.info
    }

    var decoded: DecodedSample? {
        loaded?.decoded
    }

    /// Grid for the loaded sample. When the file carries no tempo the app keeps
    /// working with an assumed one instead of blocking the slice step.
    var grid: MusicalGrid? {
        guard let info else { return nil }
        return .init(tempo: manualTempo ?? info.tempo?.tempo ?? .assumed)
    }

    var isTempoManual: Bool {
        manualTempo != nil
    }

    /// Tempo shown and edited on screen; out-of-range input is clamped.
    var tempoBPM: Double {
        get { grid?.tempo.beatsPerMinute ?? Tempo.assumed.beatsPerMinute }
        set {
            let range: ClosedRange<Double> = Tempo.supportedRange
            let clamped: Double = min(max(newValue, range.lowerBound), range.upperBound)
            let previous: Double = tempoBPM
            manualTempo = try? .init(beatsPerMinute: clamped)
            if clamped != previous {
                resetSliceTransforms()
            }
        }
    }

    /// Slots the editor shows: in Single mode one slice repeats, so one cell.
    var patternSliceCount: Int {
        mode == .single ? 1 : Self.loopSlices
    }

    /// Flips one slot of the pattern; the pass repeats it, so every occurrence
    /// of that slot changes together.
    func toggleReverse(at slot: Int) {
        guard sliceTransforms.indices.contains(slot) else { return }
        sliceTransforms[slot].isReversed.toggle()
    }

    /// Offset actually used by the plan: the slider can keep a stale value when
    /// the tempo changes and the bar gets shorter.
    var effectiveGridOffset: TimeInterval {
        guard let grid else { return 0 }
        let limit: TimeInterval = max(0, grid.secondsPerBar - 0.001)
        return min(max(0, gridOffset), limit)
    }

    /// Slices in one pass: the chosen pass length divided by the slice length.
    var repeats: Int {
        guard let grid else { return 1 }
        let sliceLength: TimeInterval = grid.step(for: division)
        guard sliceLength > 0 else { return 1 }
        let passLength: TimeInterval = grid.seconds(forBars: lengthBars)
        return max(1, Int((passLength / sliceLength).rounded()))
    }

    /// Slice plan for the current settings, or `nil` while audio is still decoding.
    var plan: SlicePlan? {
        guard let grid, let decoded else { return nil }
        // The selected division is both the grid step and the slice length.
        let sliceLength: TimeInterval = grid.step(for: division)
        let totalSlices: Int = repeats
        let loop: SlicePlan = planner.plan(
            mode: mode,
            grid: grid,
            duration: decoded.duration,
            repeats: min(Self.loopSlices, totalSlices),
            division: division,
            seed: seed,
            offset: effectiveGridOffset,
            isSilent: { start in
                decoded.isSilent(startingAt: start, length: sliceLength, wraps: true)
            }
        )
        guard !loop.isEmpty else { return loop }
        let edited: SlicePlan = loop.transformed { slot in
            // Single mode repeats one slice, so its one slot edits all of them.
            let patternSlot: Int = mode == .single ? 0 : slot % Self.loopSlices
            return sliceTransforms[patternSlot]
        }
        return edited.repeated(to: totalSlices)
    }

    /// Name the shared file carries. The tempo in it is deliberate: the app
    /// reads BPM back from a file name, so an exported pass can be imported
    /// again without typing the tempo.
    var shareFileName: String {
        let beatsPerMinute: Int = Int((grid?.tempo.beatsPerMinute ?? Tempo.assumed.beatsPerMinute).rounded())
        return "samploom_\(beatsPerMinute)BPM_\(lengthBars)bars.wav"
    }

    var canShare: Bool {
        guard let plan else { return false }
        return plan.isEmpty == false && decoded != nil
    }

    /// Renders and writes the pass, off the main actor. Returns `nil` when there
    /// is nothing to export or the file could not be written.
    func prepareShareFile() async -> URL? {
        guard let plan, plan.isEmpty == false, let decoded else { return nil }
        let fileName: String = shareFileName
        do {
            return try await Task.detached(priority: .userInitiated) {
                try PassFileWriter.write(plan: plan, decoded: decoded, fileName: fileName)
            }.value
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func chooseSample() {
        guard content != .importing else { return }
        isImporterPresented = true
    }

    func reshuffle() {
        seed = .random(in: UInt64.min...UInt64.max)
        resetSliceTransforms()
    }

    private func resetSliceTransforms() {
        sliceTransforms = Array(repeating: .identity, count: Self.loopSlices)
    }

    func handlePickedFile(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            startImport(from: url)
        case .failure(let error):
            // Dismissing the picker is not an error worth alerting about.
            guard (error as NSError).code != NSUserCancelledError else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// Copies, inspects and decodes the file. Awaitable on purpose: callers and
    /// tests get the finished state instead of polling for it.
    func importSample(from url: URL) async {
        content = .importing
        var copied: ImportedSample?
        do {
            let sample: ImportedSample = try await storage.importFile(at: url)
            copied = sample
            try Task.checkCancellation()
            let inspected: SampleInfo? = try? await inspector.inspect(
                fileAt: sample.url,
                originalFileName: sample.displayName
            )
            try Task.checkCancellation()
            let decodedSample: DecodedSample? = try? await decoder.decode(fileAt: sample.url)
            try Task.checkCancellation()
            let previous: ImportedSample? = loaded?.sample
            loaded = .init(sample: sample, info: inspected, decoded: decodedSample)
            manualTempo = nil
            gridOffset = 0
            resetSliceTransforms()
            if let previous {
                try? await storage.remove(previous)
            }
            content = .imported(sample)
        } catch {
            if let copied, loaded?.sample != copied {
                try? await storage.remove(copied)
            }
            content = loaded.map { .imported($0.sample) } ?? .empty
            if !(error is CancellationError) {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Test seam: waits for the import that was started from the picker.
    func awaitPendingImport() async {
        await importTask?.value
    }

    private func startImport(from url: URL) {
        // A newer pick wins: the previous import stops where it is.
        importTask?.cancel()
        importTask = Task { await importSample(from: url) }
    }
}
