import AVFoundation
import Foundation
import QuartzCore

/// The troll's voice: AVSpeechSynthesizer renders to PCM buffers, which play through
/// an AVAudioEngine chain (pitch down, per-scene reverb). While buffers arrive we build
/// a 100 Hz loudness envelope, and the scenes read it against the player's clock,
/// so the jaw moves with the actual sound instead of a guess.
final class TrollVoice: NSObject, AVSpeechSynthesizerDelegate {
    var onFinish: (() -> Void)?

    private let synth = AVSpeechSynthesizer()
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let pitch = AVAudioUnitTimePitch()
    private let reverb = AVAudioUnitReverb()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    private let window: AVAudioFrameCount = 441 // 10 ms envelope bins

    private let lock = NSLock()
    private var envelope: [Float] = []
    private var binAccum: Float = 0
    private var binCount: AVAudioFrameCount = 0
    private var generation = 0
    private var scheduled = 0
    private var played = 0
    private var synthDone = false
    private var converter: AVAudioConverter?
    private var gotAudio = false
    private var playStart: CFTimeInterval?

    // Fallback when the synthesizer can't render to buffers (e.g. some simulators):
    // speak directly and animate from a fake syllable envelope.
    private var fallbackStart: CFTimeInterval = 0
    private var fallbackDuration: Double = 0
    private var usingFallback = false

    private lazy var voice: AVSpeechSynthesisVoice? = Self.pickVoice()

    override init() {
        super.init()
        synth.delegate = self
        engine.attach(player)
        engine.attach(pitch)
        engine.attach(reverb)
        engine.connect(player, to: pitch, format: format)
        engine.connect(pitch, to: reverb, format: format)
        engine.connect(reverb, to: engine.mainMixerNode, format: format)
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.startEngineIfNeeded()
        }
    }

    func speak(_ text: String, preset: VoicePreset) {
        stop()
        pitch.pitch = preset.pitchCents
        pitch.rate = 1
        reverb.loadFactoryPreset(preset.reverb)
        reverb.wetDryMix = preset.wet
        startEngineIfNeeded()

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = preset.rate
        utterance.pitchMultiplier = preset.pitchMultiplier
        utterance.volume = 1

        lock.lock()
        generation += 1
        let gen = generation
        envelope.removeAll(keepingCapacity: true)
        binAccum = 0
        binCount = 0
        scheduled = 0
        played = 0
        synthDone = false
        gotAudio = false
        converter = nil
        usingFallback = false
        playStart = nil
        lock.unlock()

        synth.write(utterance) { [weak self] buffer in
            self?.receive(buffer, generation: gen)
        }

        // If no audio arrives promptly, fall back to plain speech.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let stalled = self.generation == gen && !self.gotAudio
            if stalled { self.generation += 1 }
            self.lock.unlock()
            if stalled { self.fallback(text, utterance: utterance) }
        }
    }

    func stop() {
        lock.lock()
        generation += 1
        envelope.removeAll()
        usingFallback = false
        lock.unlock()
        synth.stopSpeaking(at: .immediate)
        player.stop()
    }

    /// Jaw-open amount 0...1 for host time `t`.
    func level(at t: CFTimeInterval) -> Double {
        lock.lock()
        defer { lock.unlock() }
        if usingFallback {
            let elapsed = t - fallbackStart
            guard elapsed >= 0, elapsed < fallbackDuration else { return 0 }
            let syl = abs(sin(elapsed * 11.0)) * (0.55 + 0.45 * Noise.value(elapsed * 3))
            return syl
        }
        guard !envelope.isEmpty, let playStart else { return 0 }
        var seconds = t - playStart
        if engine.isRunning, let nodeTime = player.lastRenderTime, nodeTime.isSampleTimeValid,
           let playerTime = player.playerTime(forNodeTime: nodeTime) {
            // Use the player's own clock, compensating for output latency so the mouth hits the sound you hear.
            let latency = AVAudioSession.sharedInstance().outputLatency
            seconds = Double(playerTime.sampleTime) / playerTime.sampleRate - latency + 0.03
        }
        let idx = Int(seconds * 100)
        guard idx >= 0, idx < envelope.count else { return 0 }
        // Peak over a 30 ms neighborhood for a punchier, less jittery jaw.
        var peak: Float = 0
        for j in max(0, idx - 1)...min(envelope.count - 1, idx + 1) { peak = max(peak, envelope[j]) }
        return Double(peak)
    }

    // MARK: - Buffers

    private func receive(_ audio: AVAudioBuffer, generation gen: Int) {
        guard let pcm = audio as? AVAudioPCMBuffer else { return }
        lock.lock()
        guard gen == generation else { lock.unlock(); return }
        if pcm.frameLength == 0 {
            synthDone = true
            let finished = played == scheduled
            // Watchdog: if the audio device never renders (no output route), still end on time.
            let remaining = Double(envelope.count) / 100 - (CACurrentMediaTime() - (playStart ?? CACurrentMediaTime())) + 0.5
            lock.unlock()
            if finished { finish(generation: gen) }
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.2, remaining)) { [weak self] in self?.finish(generation: gen) }
            return
        }
        gotAudio = true
        if converter == nil || converter?.inputFormat != pcm.format {
            converter = AVAudioConverter(from: pcm.format, to: format)
        }
        let converter = self.converter
        lock.unlock()

        guard let converter, let out = convert(pcm, with: converter) else { return }
        analyze(out)

        lock.lock()
        guard gen == generation else { lock.unlock(); return }
        scheduled += 1
        lock.unlock()

        player.scheduleBuffer(out, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            guard gen == self.generation else { self.lock.unlock(); return }
            self.played += 1
            let finished = self.synthDone && self.played == self.scheduled
            self.lock.unlock()
            if finished { self.finish(generation: gen) }
        }
        lock.lock()
        if playStart == nil { playStart = CACurrentMediaTime() }
        lock.unlock()
        if !player.isPlaying {
            startEngineIfNeeded()
            if engine.isRunning { player.play() }
        }
    }

    private func convert(_ input: AVAudioPCMBuffer, with converter: AVAudioConverter) -> AVAudioPCMBuffer? {
        let ratio = format.sampleRate / input.format.sampleRate
        let capacity = AVAudioFrameCount(Double(input.frameLength) * ratio) + 1024
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var consumed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return input
        }
        return error == nil && out.frameLength > 0 ? out : nil
    }

    private func analyze(_ buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData?[0] else { return }
        let n = Int(buffer.frameLength)
        lock.lock()
        defer { lock.unlock() }
        for i in 0..<n {
            binAccum += data[i] * data[i]
            binCount += 1
            if binCount == window {
                let rms = sqrt(binAccum / Float(window))
                // Speech RMS sits around 0.02...0.25; shape it into a jaw curve.
                let db = 20 * log10(max(rms, 1e-5))
                let open = max(0, min(1, (db + 42) / 30))
                envelope.append(pow(open, 1.3))
                binAccum = 0
                binCount = 0
            }
        }
    }

    private func finish(generation gen: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let current = gen == self.generation
            self.lock.unlock()
            if current { self.onFinish?() }
        }
    }

    private func fallback(_ text: String, utterance: AVSpeechUtterance) {
        synth.stopSpeaking(at: .immediate)
        lock.lock()
        usingFallback = true
        fallbackStart = CACurrentMediaTime()
        fallbackDuration = Double(text.count) * 0.075 + 0.4
        let gen = generation
        lock.unlock()
        let plain = AVSpeechUtterance(string: text)
        plain.voice = utterance.voice
        plain.rate = utterance.rate
        plain.pitchMultiplier = max(0.5, utterance.pitchMultiplier - 0.1)
        synth.speak(plain)
        DispatchQueue.main.asyncAfter(deadline: .now() + fallbackDuration) { [weak self] in
            self?.finish(generation: gen)
        }
    }

    private func startEngineIfNeeded() {
        guard !engine.isRunning else { return }
        engine.prepare()
        try? engine.start()
    }

    private static func pickVoice() -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        func score(_ v: AVSpeechSynthesisVoice) -> Int {
            var s = 0
            if v.gender == .male { s += 10 }
            switch v.quality {
            case .premium: s += 6
            case .enhanced: s += 4
            default: break
            }
            if v.language == "en-GB" { s += 3 }
            return s
        }
        return voices.max { score($0) < score($1) } ?? AVSpeechSynthesisVoice(language: "en-GB")
    }
}
