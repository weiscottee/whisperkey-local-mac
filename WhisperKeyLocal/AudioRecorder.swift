import Foundation
import AVFoundation

class AudioRecorder: NSObject, ObservableObject {
    @Published var isRecording = false
    private var audioRecorder: AVAudioRecorder?
    private(set) var recordedFileURL: URL?

    enum AutoStopReason { case maxDuration, silence }

    /// Fires when the recorder auto-stops (max duration or silence).
    var onAutoStop: ((AutoStopReason) -> Void)?

    /// Fires every 0.25 s with the latest peak power in dB (roughly -160…0).
    var onMeteringUpdate: ((Float) -> Void)?

    /// Fires every 0.25 s with elapsed recording time in seconds.
    var onElapsedUpdate: ((TimeInterval) -> Void)?

    private let log = ErrorLogger.shared

    /// Maximum recording duration in seconds. Set before calling `start()`.
    var maxDuration: TimeInterval = 120

    /// When `false`, silence will not trigger auto-stop. Set before calling `start()`.
    var silenceAutoStopEnabled: Bool = true

    private var timeoutTimer: Timer?
    private var meteringTimer: Timer?
    private var peakSamples: [Float] = []
    private var consecutiveSilenceSamples = 0
    private var hasHadVoice = false
    private var recordingStartTime: Date?
    private let silenceThreshold: Float = -40.0     // dB
    private let silenceAutoStopCount = 12           // 12 × 0.25s = 3s of silence

    private let recordingsDir: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let dir = home.appendingPathComponent("Library/Caches/WhisperKey/recordings")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private let maxRetainedFiles = 10

    // MARK: - Recording

    func start() {
        let url = makeTimestampedURL()
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        do {
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.isMeteringEnabled = true
            recorder.record()
            audioRecorder = recorder
            isRecording = true
            recordedFileURL = url
            peakSamples = []
            consecutiveSilenceSamples = 0
            hasHadVoice = false

            recordingStartTime = Date()
            log.info("Recording started: \(url.lastPathComponent) (maxDuration=\(Int(maxDuration))s, silenceAutoStop=\(silenceAutoStopEnabled))", module: "AudioRecorder")

            // Start metering timer (sample every 0.25 s)
            meteringTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                self?.sampleMetering()
            }

            // Start timeout timer
            timeoutTimer = Timer.scheduledTimer(withTimeInterval: maxDuration, repeats: false) { [weak self] _ in
                guard let self, self.isRecording else { return }
                self.log.warn("Recording hit \(Int(self.maxDuration))s timeout, auto-stopping", module: "AudioRecorder")
                self.stop()
                self.onAutoStop?(.maxDuration)
            }
        } catch {
            log.error("Recording start failed: \(error.localizedDescription)", module: "AudioRecorder")
        }
    }

    func stop() {
        timeoutTimer?.invalidate()
        timeoutTimer = nil
        meteringTimer?.invalidate()
        meteringTimer = nil
        recordingStartTime = nil

        guard let recorder = audioRecorder, isRecording else { return }
        let duration = recorder.currentTime
        recorder.stop()
        isRecording = false

        if let url = recordedFileURL,
           let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? Int {
            log.info("Recording stopped: duration=\(String(format: "%.1f", duration))s, size=\(size) bytes, file=\(url.lastPathComponent)", module: "AudioRecorder")
        }

        cleanupOldRecordings()
    }

    // MARK: - Silence Detection

    /// Returns `true` if the entire recording was effectively silent.
    /// A more accurate replacement for the old file-size heuristic.
    var wasSilent: Bool {
        guard !peakSamples.isEmpty else { return true }
        let avg = peakSamples.reduce(0, +) / Float(peakSamples.count)
        let silent = avg < -50 // dB
        if silent {
            log.info("Recording detected as silent (avg peak: \(String(format: "%.1f", avg)) dB)", module: "AudioRecorder")
        }
        return silent
    }

    // MARK: - Private helpers

    private func sampleMetering() {
        guard let recorder = audioRecorder else { return }
        recorder.updateMeters()
        let peak = recorder.peakPower(forChannel: 0)
        peakSamples.append(peak)
        onMeteringUpdate?(peak)

        if let startTime = recordingStartTime {
            onElapsedUpdate?(Date().timeIntervalSince(startTime))
        }

        if peak > silenceThreshold {
            hasHadVoice = true
            consecutiveSilenceSamples = 0
        } else {
            consecutiveSilenceSamples += 1
            if silenceAutoStopEnabled && hasHadVoice && consecutiveSilenceSamples >= silenceAutoStopCount {
                let silenceSec = Int(Double(consecutiveSilenceSamples) * 0.25)
                log.info("Auto-stop: \(silenceSec)s silence after voice, stopping early", module: "AudioRecorder")
                stop()
                onAutoStop?(.silence)
            }
        }
    }

    private func makeTimestampedURL() -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let name = "whisperkey_\(formatter.string(from: Date())).m4a"
        return recordingsDir.appendingPathComponent(name)
    }

    private func cleanupOldRecordings() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: recordingsDir, includingPropertiesForKeys: [.creationDateKey])
            .filter({ $0.pathExtension == "m4a" })
            .sorted(by: { (a, b) in
                let da = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return da > db // newest first
            }) else { return }

        if files.count > maxRetainedFiles {
            for file in files.dropFirst(maxRetainedFiles) {
                try? fm.removeItem(at: file)
                log.debug("Removed old recording: \(file.lastPathComponent)", module: "AudioRecorder")
            }
        }
    }
}
