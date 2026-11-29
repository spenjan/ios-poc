import AVFoundation
import Foundation
import Observation
import Speech

/// On-device speech-to-text plus a live mic level. Stops by itself after you
/// finish a sentence (about 1.4 s of quiet) or after 10 s.
@Observable
final class Listener {
    private(set) var transcript = ""
    private(set) var level: Double = 0

    @ObservationIgnored var onAutoStop: (() -> Void)?

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var lastVoiceAt = Date()
    @ObservationIgnored private var heardVoice = false
    @ObservationIgnored private var watchdog: Timer?
    @ObservationIgnored private var running = false

    struct ListenError: LocalizedError {
        let errorDescription: String?
    }

    func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        let mic = await AVAudioApplication.requestRecordPermission()
        return speech && mic
    }

    func start() throws {
        guard !running else { return }
        guard let recognizer, recognizer.isAvailable else {
            throw ListenError(errorDescription: "Speech recognition isn't available right now. The troll heard nothing.")
        }
        transcript = ""
        heardVoice = false
        startedAt = Date()
        lastVoiceAt = Date()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // Stay on device when the model is installed; otherwise the system default applies.
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request.addsPunctuation = true

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0 else {
            throw ListenError(errorDescription: "No microphone input available.")
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(request: request, listener: self))
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw ListenError(errorDescription: "Couldn't start the microphone: \(error.localizedDescription)")
        }
        self.request = request
        task = recognizer.recognitionTask(with: request, resultHandler: Self.results(listener: self))
        running = true

        watchdog = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.checkSilence() }
    }

    /// Stops listening and returns what was heard so far.
    func stop() -> String {
        guard running else { return transcript }
        running = false
        watchdog?.invalidate()
        watchdog = nil
        request?.endAudio()
        task?.finish()
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request = nil
        task = nil
        level = 0
        return transcript
    }

    private func checkSilence() {
        guard running else { return }
        let now = Date()
        let quietFor = now.timeIntervalSince(lastVoiceAt)
        if (heardVoice && quietFor > 1.4) || now.timeIntervalSince(startedAt) > 10 {
            onAutoStop?()
        }
    }

    private func update(level newLevel: Double) {
        guard running else { return }
        level = newLevel
        if newLevel > 0.18 {
            lastVoiceAt = Date()
            heardVoice = true
        }
    }

    private func update(text: String) {
        guard running else { return }
        if text != transcript {
            transcript = text
            lastVoiceAt = Date()
            heardVoice = true
        }
    }

    // Built as static functions so the closures don't capture main-thread state;
    // audio taps and recognition results arrive on background queues.
    private static func tap(request: SFSpeechAudioBufferRecognitionRequest, listener: Listener) -> AVAudioNodeTapBlock {
        { [weak listener] buffer, _ in
            request.append(buffer)
            guard let data = buffer.floatChannelData?[0] else { return }
            let n = Int(buffer.frameLength)
            var sum: Float = 0
            for i in 0..<n { sum += data[i] * data[i] }
            let rms = sqrt(sum / Float(max(n, 1)))
            // Map roughly -50 dB...-10 dB to 0...1.
            let db = 20 * log10(max(rms, 1e-6))
            let normalized = Double(max(0, min(1, (db + 50) / 40)))
            DispatchQueue.main.async { listener?.update(level: normalized) }
        }
    }

    private static func results(listener: Listener) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { [weak listener] result, _ in
            guard let text = result?.bestTranscription.formattedString else { return }
            DispatchQueue.main.async { listener?.update(text: text) }
        }
    }
}
