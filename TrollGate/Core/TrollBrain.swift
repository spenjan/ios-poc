import AVFoundation
import Foundation
import Observation
import QuartzCore
import UIKit

enum TrollState: Equatable {
    case idle, listening, thinking, speaking
}

enum Mood: Equatable {
    case grumpy      // the default scowl
    case furious     // pokes, silence, insults: stomps and shakes
    case smug        // a cutting remark, half smile
    case relenting   // lets you pass: the gate opens
}

/// Everything a scene needs to pose its troll for one frame. Every scene
/// renders the same performance with a different animation technique.
struct TrollPose {
    var t: Double = 0
    var breathe: Double = 0        // -1...1 slow chest cycle
    var blink: Double = 0          // 0 open ... 1 shut
    var lid: Double = 0.25         // resting eyelid droop (grumpy squint)
    var look = CGPoint.zero        // -1...1 gaze direction
    var mouth: Double = 0          // 0...1 jaw open (lip sync)
    var anger: Double = 0.5        // 0...1 brow furrow
    var smirk: Double = 0          // -1 frown ... 1 smug smile
    var tilt: Double = 0           // head roll in radians
    var nod: Double = 0            // head pitch-ish offset, -1...1
    var lean: Double = 0           // 0...1 leaning in to listen
    var think: Double = 0          // 0...1 pondering
    var speak: Double = 0          // 0...1 how much "talking" posture
    var mic: Double = 0            // 0...1 your voice level while listening
    var stomp: Double = 0          // decaying impulse after a furious outburst
    var shake = CGPoint.zero       // camera / body shake offset in points (unit scale)
    var relent: Double = 0         // 0...1 gate open amount
    var poke: Double = 0           // decaying flinch after a poke
    var earTwitch: Double = 0      // -1...1 occasional ear flick
}

struct VoicePreset {
    var pitchCents: Float
    var rate: Float
    var pitchMultiplier: Float
    var reverb: AVAudioUnitReverbPreset
    var wet: Float
}

struct TrollScene: Identifiable {
    let id: Int
    let name: String
    let place: String
    let technique: String
    let voice: VoicePreset

    static let all: [TrollScene] = [
        TrollScene(id: 0, name: "Grimbold", place: "Under the Old Stone Bridge",
                   technique: "SwiftUI Canvas + TimelineView · procedural rig",
                   voice: VoicePreset(pitchCents: -350, rate: 0.46, pitchMultiplier: 0.75, reverb: .mediumRoom, wet: 8)),
        TrollScene(id: 1, name: "Ugrak", place: "The Torchlit Cave",
                   technique: "Metal shaders · relighting, flame, heat haze",
                   voice: VoicePreset(pitchCents: -550, rate: 0.41, pitchMultiplier: 0.7, reverb: .cathedral, wet: 38)),
        TrollScene(id: 2, name: "Frostjaw", place: "The Frozen Mountain Pass",
                   technique: "SpriteKit · emitters, physics joints, crop masks",
                   voice: VoicePreset(pitchCents: -300, rate: 0.47, pitchMultiplier: 0.8, reverb: .plate, wet: 14)),
        TrollScene(id: 3, name: "Mudgutt", place: "The Moonlit Bog",
                   technique: "RealityKit 3D · PBR, lights, particles",
                   voice: VoicePreset(pitchCents: -650, rate: 0.38, pitchMultiplier: 0.7, reverb: .mediumHall, wet: 20)),
        TrollScene(id: 4, name: "Cinderhulk", place: "The Forge Gate",
                   technique: "Core Animation · emitters, replicators, path morphs",
                   voice: VoicePreset(pitchCents: -750, rate: 0.42, pitchMultiplier: 0.65, reverb: .largeRoom, wet: 22)),
    ]
}

@Observable
final class TrollBrain {
    private(set) var state: TrollState = .idle
    private(set) var stateSince: CFTimeInterval = CACurrentMediaTime()
    private(set) var mood: Mood = .grumpy
    private(set) var moodSince: CFTimeInterval = CACurrentMediaTime()
    private(set) var line: String = ""
    private(set) var lineID = 0
    private(set) var heard: String = ""
    private(set) var relentAt: CFTimeInterval = -100
    private(set) var pokeAt: CFTimeInterval = -100
    private(set) var outburstAt: CFTimeInterval = -100
    var notice: String?
    private(set) var sceneIndex = 0

    let listener = Listener()
    let voice = TrollVoice()

    @ObservationIgnored private var pendingReply: DispatchWorkItem?
    @ObservationIgnored private var smooth = Smoothed()
    @ObservationIgnored private var askedPermission = false
    @ObservationIgnored private var replies = Replies()

    var scene: TrollScene { TrollScene.all[sceneIndex] }

    init() {
        configureAudioSession()
        listener.onAutoStop = { [weak self] in self?.finishListening() }
        voice.onFinish = { [weak self] in self?.speechEnded() }
    }

    // MARK: - Input

    func micTapped() {
        switch state {
        case .listening: finishListening()
        case .idle, .speaking: startListening()
        case .thinking: break
        }
    }

    func poke() {
        guard state != .listening, state != .thinking else { return }
        pokeAt = CACurrentMediaTime()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if state == .speaking { return } // flinch only; don't interrupt the rant
        respond(to: "", poked: true)
    }

    func debugRelent() {
        heard = "please"
        speak(Reply(text: "Fine. You may pass. This once.", mood: .relenting))
    }

    func select(scene index: Int) {
        guard index != sceneIndex, TrollScene.all.indices.contains(index) else { return }
        sceneIndex = index
        cancelAll()
        line = ""
        heard = ""
        mood = .grumpy
        relentAt = -100
    }

    private func startListening() {
        cancelAll()
        Task { @MainActor in
            if !askedPermission {
                askedPermission = true
                let ok = await listener.requestPermissions()
                if !ok {
                    notice = "Mic or speech access is off. Tap the troll to poke it instead."
                    respond(to: "", poked: false)
                    return
                }
            }
            do {
                try listener.start()
                set(state: .listening)
                notice = nil
            } catch {
                notice = error.localizedDescription
                respond(to: "", poked: false)
            }
        }
    }

    private func finishListening() {
        guard state == .listening else { return }
        let text = listener.stop()
        respond(to: text, poked: false)
    }

    private func respond(to text: String, poked: Bool) {
        pendingReply?.cancel()
        heard = text
        set(state: .thinking)
        let reply = replies.pick(scene: sceneIndex, heard: text, poked: poked)
        let delay = poked ? 0.25 : Double.random(in: 0.7...1.2)
        let work = DispatchWorkItem { [weak self] in self?.speak(reply) }
        pendingReply = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func speak(_ reply: Reply) {
        line = reply.text
        lineID += 1
        mood = reply.mood
        moodSince = CACurrentMediaTime()
        if reply.mood == .furious {
            outburstAt = CACurrentMediaTime()
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        }
        if reply.mood == .relenting {
            relentAt = CACurrentMediaTime()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        set(state: .speaking)
        voice.speak(reply.text, preset: scene.voice)
    }

    private func speechEnded() {
        guard state == .speaking else { return }
        set(state: .idle)
    }

    private func cancelAll() {
        pendingReply?.cancel()
        pendingReply = nil
        if state == .listening { _ = listener.stop() }
        voice.stop()
        set(state: .idle)
    }

    private func set(state: TrollState) {
        guard state != self.state else { return }
        self.state = state
        stateSince = CACurrentMediaTime()
    }

    private func configureAudioSession() {
        // Activation can block for a while (notably in the Simulator), so keep it off the main thread.
        DispatchQueue.global(qos: .userInitiated).async {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            try? session.setActive(true)
        }
    }

    // MARK: - Pose

    /// The troll's pose at host time `t`. Called every frame by the visible scene.
    func pose(at t: CFTimeInterval) -> TrollPose {
        var p = TrollPose()
        p.t = t
        let dt = smooth.step(to: t)
        let since = t - stateSince

        // Breathing: slower and deeper when angry.
        let breathRate = 1.4 + mood.angerBias * 0.9
        p.breathe = sin(t * breathRate)

        // Blinks: one per ~3.4s cycle, sometimes a double blink.
        p.blink = Self.blink(at: t)

        // Targets per state.
        var lookTarget = CGPoint(x: Noise.signed(floor(t / 1.6) * 0.37, seed: 1) * 0.7,
                                 y: Noise.signed(floor(t / 1.6) * 0.37, seed: 2) * 0.35)
        var leanTarget = 0.0, thinkTarget = 0.0, speakTarget = 0.0
        var angerTarget = mood.angerBias
        var smirkTarget = mood.smirk
        var tiltTarget = Noise.signed(t * 0.25, seed: 4) * 0.06
        switch state {
        case .idle:
            break
        case .listening:
            lookTarget = CGPoint(x: Noise.signed(t * 0.8, seed: 5) * 0.12, y: 0.05)
            leanTarget = 1
            tiltTarget = 0.16 + sin(t * 0.9) * 0.03   // cocks an ear
            angerTarget = 0.35
            smirkTarget = -0.2
        case .thinking:
            lookTarget = CGPoint(x: -0.65, y: -0.75)
            thinkTarget = 1
            tiltTarget = -0.12
            angerTarget = 0.6
            smirkTarget = -0.5
        case .speaking:
            lookTarget = CGPoint(x: Noise.signed(t * 1.4, seed: 6) * 0.15, y: Noise.signed(t * 1.1, seed: 7) * 0.08)
            speakTarget = 1
            tiltTarget = Noise.signed(t * 1.2, seed: 8) * 0.1
        }
        let poke = exp(-max(0, t - pokeAt) * 3.5) * (t >= pokeAt ? 1 : 0)
        angerTarget = min(1, angerTarget + poke * 0.6)

        // Saccades are fast, posture changes slow.
        p.look = smooth.look.approach(lookTarget, rate: 14, dt: dt)
        p.lean = smooth.lean.approach(leanTarget, rate: 4, dt: dt)
        p.think = smooth.think.approach(thinkTarget, rate: 5, dt: dt)
        p.speak = smooth.speak.approach(speakTarget, rate: 5, dt: dt)
        p.anger = smooth.anger.approach(angerTarget, rate: 6, dt: dt)
        p.smirk = smooth.smirk.approach(smirkTarget, rate: 5, dt: dt)
        p.tilt = smooth.tilt.approach(tiltTarget, rate: 3, dt: dt)
        p.lid = 0.22 + p.anger * 0.2 - p.lean * 0.15 - poke * 0.2

        // Lip sync from the synthesized voice envelope, with fast attack and slower release.
        var mouthTarget = 0.0
        if state == .speaking { mouthTarget = voice.level(at: t) }
        if state == .thinking { mouthTarget = 0.06 + 0.05 * sin(since * 9) }
        let rate = mouthTarget > smooth.mouth.value ? 40.0 : 16.0
        p.mouth = smooth.mouth.approach(mouthTarget, rate: rate, dt: dt)
        p.nod = p.speak * (p.mouth - 0.3) * 0.6 + p.think * -0.3

        // Mic level while you talk (the troll's ear twitches along).
        p.mic = smooth.mic.approach(state == .listening ? listener.level : 0, rate: 18, dt: dt)

        // Furious outbursts: a stomp impulse with decaying shake.
        let sinceOutburst = t - outburstAt
        if sinceOutburst >= 0 && sinceOutburst < 2.5 {
            let env = exp(-sinceOutburst * 3.2)
            p.stomp = env
            p.shake = CGPoint(x: sin(sinceOutburst * 61) * env, y: cos(sinceOutburst * 47) * env)
        }
        p.poke = poke
        p.shake.x += sin((t - pokeAt) * 70) * poke * 0.5

        // Relenting: the gate opens for a while, then the troll changes its mind.
        let sinceRelent = t - relentAt
        if sinceRelent >= 0 {
            let open = smoothstep(0.4, 2.2, sinceRelent)
            let close = smoothstep(9, 11, sinceRelent)
            p.relent = open * (1 - close)
        }

        // Occasional ear flick, more often while listening.
        let cycle = floor(t / 2.2)
        let local = t - cycle * 2.2 - Noise.hash(cycle * 3.1) * 1.4
        if local > 0 && local < 0.35 && (Noise.hash(cycle) > 0.55 || state == .listening) {
            p.earTwitch = sin(local / 0.35 * .pi * 3) * (1 - local / 0.35)
        }
        p.earTwitch += p.mic * 0.6 * sin(t * 30)
        return p
    }

    private static func blink(at t: Double) -> Double {
        let period = 3.4
        let cycle = floor(t / period)
        let start = Noise.hash(cycle * 1.7) * 2.2
        let local = t - cycle * period - start
        let dur = 0.16
        var b = 0.0
        if local > 0 && local < dur { b = sin(local / dur * .pi) }
        if Noise.hash(cycle * 9.1) > 0.75 {
            let l2 = local - 0.24
            if l2 > 0 && l2 < dur { b = max(b, sin(l2 / dur * .pi)) }
        }
        return b
    }
}

private extension Mood {
    var angerBias: Double {
        switch self {
        case .grumpy: 0.55
        case .furious: 1
        case .smug: 0.3
        case .relenting: 0.05
        }
    }

    var smirk: Double {
        switch self {
        case .grumpy: -0.4
        case .furious: -1
        case .smug: 0.8
        case .relenting: 0.5
        }
    }
}

/// Frame-rate independent exponential smoothing for each pose channel.
private struct Smoothed {
    var lastT: Double = 0
    var look = SmoothPoint()
    var lean = SmoothValue()
    var think = SmoothValue()
    var speak = SmoothValue()
    var anger = SmoothValue(value: 0.55)
    var smirk = SmoothValue(value: -0.4)
    var tilt = SmoothValue()
    var mouth = SmoothValue()
    var mic = SmoothValue()

    mutating func step(to t: Double) -> Double {
        let dt = lastT == 0 ? 0 : min(0.1, max(0, t - lastT))
        lastT = max(lastT, t)
        return dt
    }
}

struct SmoothValue {
    var value: Double = 0
    mutating func approach(_ target: Double, rate: Double, dt: Double) -> Double {
        value += (target - value) * (1 - exp(-rate * dt))
        return value
    }
}

struct SmoothPoint {
    var x = SmoothValue(), y = SmoothValue()
    mutating func approach(_ target: CGPoint, rate: Double, dt: Double) -> CGPoint {
        CGPoint(x: x.approach(target.x, rate: rate, dt: dt), y: y.approach(target.y, rate: rate, dt: dt))
    }
}
