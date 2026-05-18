import Cocoa
import SwiftUI

// MARK: - Model

final class RecordingIndicatorModel: ObservableObject {
    @Published var level: Float = -60        // dB from AVAudioRecorder peakPower
    @Published var elapsedSeconds: TimeInterval = 0

    var formattedElapsed: String {
        let total = Int(elapsedSeconds)
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

// MARK: - View

struct RecordingIndicatorView: View {
    @ObservedObject var model: RecordingIndicatorModel

    private var normalized: CGFloat {
        let clamped = max(-50.0, min(-5.0, Double(model.level)))
        return CGFloat((clamped + 50.0) / 45.0)
    }

    private var barHeight: CGFloat { max(3, normalized * 20) }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "mic.fill")
                .foregroundColor(.red)
                .font(.system(size: 14))

            Text(model.formattedElapsed)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundColor(.white)

            RoundedRectangle(cornerRadius: 1.5)
                .fill(.white.opacity(0.7))
                .frame(width: 3, height: barHeight)
                .animation(.easeOut(duration: 0.08), value: barHeight)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(.black.opacity(0.70))
        )
    }
}

// MARK: - Window

final class RecordingIndicatorWindow: NSPanel {

    private let indicatorModel = RecordingIndicatorModel()

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 140, height: 40),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        level = .floating
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .stationary]

        let hosting = NSHostingView(rootView: RecordingIndicatorView(model: indicatorModel))
        hosting.frame = contentView!.bounds
        hosting.autoresizingMask = [.width, .height]
        contentView = hosting
    }

    func showAtBottomCenter() {
        guard let screen = NSScreen.main else {
            orderFrontRegardless()
            return
        }
        let screenFrame = screen.visibleFrame
        let x = screenFrame.midX - frame.width / 2
        let y = screenFrame.minY + 60
        setFrameOrigin(NSPoint(x: x, y: y))
        orderFrontRegardless()
    }

    func hide() {
        orderOut(nil)
        indicatorModel.level = -60
        indicatorModel.elapsedSeconds = 0
    }

    func updateVolume(_ dB: Float) {
        indicatorModel.level = dB
    }

    func updateElapsed(_ seconds: TimeInterval) {
        indicatorModel.elapsedSeconds = seconds
    }
}
