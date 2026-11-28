import SwiftUI
import UIKit

/// Preserves the system share sheet with a file.
///
/// `ShareLink` owns its own tap, so the screen cannot stop playback before the
/// sheet appears. A plain button plus this adapter stops the pass first, then
/// presents exactly the same `UIActivityViewController` the system would.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    /// Called when the activity has finished, whether the user shared or
    /// cancelled. The file is not needed after this point.
    let onFinish: @MainActor () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller: UIActivityViewController = .init(
            activityItems: [url],
            applicationActivities: nil
        )
        controller.completionWithItemsHandler = { _, _, _, _ in
            Task { @MainActor in
                onFinish()
            }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A written file waiting for the share sheet to be presented.
nonisolated struct ShareFile: Identifiable, Sendable {
    let id: UUID = .init()
    let url: URL
}
