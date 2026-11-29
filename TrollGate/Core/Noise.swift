import CoreGraphics
import Foundation

/// Small deterministic noise helpers shared by every scene, so procedural motion
/// (saccades, twitches, flicker, particles) looks organic but costs nothing.
enum Noise {
    static func hash(_ n: Double) -> Double {
        let x = sin(n * 127.1 + 311.7) * 43758.5453123
        return x - floor(x)
    }

    static func hash2(_ a: Double, _ b: Double) -> Double {
        hash(a * 17.13 + b * 91.7)
    }

    /// Smooth 1D value noise in 0...1.
    static func value(_ x: Double, seed: Double = 0) -> Double {
        let i = floor(x)
        let f = x - i
        let u = f * f * (3 - 2 * f)
        let a = hash(i + seed * 57.0)
        let b = hash(i + 1 + seed * 57.0)
        return a + (b - a) * u
    }

    /// Signed smooth noise in -1...1 with two octaves.
    static func signed(_ x: Double, seed: Double = 0) -> Double {
        (value(x, seed: seed) * 0.66 + value(x * 2.3, seed: seed + 3) * 0.34) * 2 - 1
    }
}

extension Double {
    var clamped01: Double { Swift.min(1, Swift.max(0, self)) }
    func lerp(to b: Double, _ t: Double) -> Double { self + (b - self) * t }
}

func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    let t = ((x - e0) / (e1 - e0)).clamped01
    return t * t * (3 - 2 * t)
}

/// Damped spring "overshoot" curve, 0 -> 1 with a little wobble. Used for snappy reactions.
func springOut(_ x: Double, damping: Double = 5.5, freq: Double = 13) -> Double {
    guard x > 0 else { return 0 }
    return 1 - exp(-damping * x) * cos(freq * x)
}
