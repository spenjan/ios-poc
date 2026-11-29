import SwiftUI

/// Scene 2: Metal shaders driven from SwiftUI. The rock wall is fully procedural
/// (bump-mapped fbm lit per pixel by the torch), the flat-drawn troll is relit by a
/// layer effect that derives edge normals from its alpha, the flame is a noise shader,
/// and a distortion shader adds heat haze above it.
struct CaveScene: View {
    let brain: TrollBrain
    let active: Bool

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            TimelineView(.animation(paused: !active)) { _ in
                let t = CACurrentMediaTime()
                let p = brain.pose(at: t)
                let torch = CGPoint(x: size.width * 0.13, y: size.height * 0.4)
                let flame = CGPoint(x: torch.x, y: torch.y - 30)
                let flicker = 0.78 + 0.22 * Noise.value(t * 9) + 0.08 * sin(t * 23) + p.stomp * 0.4
                let open = p.relent

                ZStack {
                    Rectangle()
                        .colorEffect(ShaderLibrary.caveWall(.float2(size.width, size.height), .float(t),
                                                            .float2(flame.x, flame.y), .float(flicker), .float(open)))

                    // The troll: drawn flat, relit by the torch.
                    Canvas { ctx, s in
                        let headR = s.width * 0.26
                        let step = springOut(max(0, p.relent * 1.4 - 0.2), damping: 4, freq: 8)
                        let center = CGPoint(x: s.width * 0.55 + step * s.width * 0.5,
                                             y: s.height * 0.47 + sin(t * 1.3) * 4 - p.lean * 12 - p.stomp * 18)
                        var c = ctx
                        c.translateBy(x: center.x, y: center.y)
                        c.scaleBy(x: headR, y: headR)
                        TrollArt.drawShoulders(c, pose: p, style: .cave)
                        TrollArt.drawHead(c, pose: p, style: .cave)
                    }
                    .layerEffect(ShaderLibrary.torchRelight(.float2(flame.x, flame.y), .float(flicker), .float(p.anger)),
                                 maxSampleOffset: CGSize(width: 16, height: 16))

                    // Emissive eyes are added after the lighting so they glow in the dark.
                    Canvas { ctx, s in
                        let headR = s.width * 0.26
                        let step = springOut(max(0, p.relent * 1.4 - 0.2), damping: 4, freq: 8)
                        let center = CGPoint(x: s.width * 0.55 + step * s.width * 0.5,
                                             y: s.height * 0.47 + sin(t * 1.3) * 4 - p.lean * 12 - p.stomp * 18)
                        let glow = (0.25 + p.anger * 0.75) * (1 - max(p.blink, p.lid * 0.5))
                        var c = ctx
                        c.blendMode = .plusLighter
                        c.addFilter(.blur(radius: 10))
                        for o in TrollArt.eyeOffsets {
                            let e = Self.eyePoint(o, center: center, headR: headR, pose: p)
                            c.fill(Path(ellipseIn: CGRect(x: e.x - 26, y: e.y - 18, width: 52, height: 36)),
                                   with: .color(Color(red: 1, green: 0.25, blue: 0.05).opacity(glow)))
                        }
                    }
                    .allowsHitTesting(false)

                    // Torch bracket and flame.
                    Canvas { ctx, _ in
                        var bracket = Path()
                        bracket.move(to: CGPoint(x: torch.x - 6, y: torch.y - 22))
                        bracket.addLine(to: CGPoint(x: torch.x + 6, y: torch.y - 22))
                        bracket.addLine(to: CGPoint(x: torch.x + 3, y: torch.y + 40))
                        bracket.addLine(to: CGPoint(x: torch.x - 3, y: torch.y + 40))
                        bracket.closeSubpath()
                        ctx.fill(bracket, with: .color(Color(red: 0.3, green: 0.18, blue: 0.1)))
                        ctx.fill(Path(roundedRect: CGRect(x: torch.x - 12, y: torch.y - 30, width: 24, height: 12), cornerRadius: 3),
                                 with: .color(Color(red: 0.2, green: 0.2, blue: 0.22)))
                    }
                    Rectangle()
                        .frame(width: 120, height: 180)
                        .colorEffect(ShaderLibrary.flame(.float2(120, 180), .float(t), .float(min(1.2, flicker))))
                        .blendMode(.plusLighter)
                        .position(x: flame.x, y: flame.y - 75)

                    CaveParticles(t: t, pose: p, size: size, light: flame, flicker: flicker)
                }
                .distortionEffect(ShaderLibrary.heatHaze(.float2(flame.x, flame.y - 40), .float(t), .float(5)),
                                  maxSampleOffset: CGSize(width: 8, height: 8))
                .offset(x: p.shake.x * 9, y: p.shake.y * 7)
            }
        }
        .ignoresSafeArea()
    }

    static func eyePoint(_ o: CGPoint, center: CGPoint, headR: Double, pose p: TrollPose) -> CGPoint {
        let sx = 1 + p.breathe * 0.015 - p.mouth * 0.035 + p.poke * 0.06
        let sy = 1 - p.breathe * 0.015 + p.mouth * 0.05 - p.poke * 0.06
        let x = o.x * sx, y = o.y * sy + p.nod * 0.06
        let ct = cos(p.tilt), st = sin(p.tilt)
        return CGPoint(x: center.x + (x * ct - y * st) * headR, y: center.y + (x * st + y * ct) * headR)
    }
}

/// Dust motes in the torchlight, water drips, and pebbles shaken loose by a stomp.
private struct CaveParticles: View {
    let t: Double
    let pose: TrollPose
    let size: CGSize
    let light: CGPoint
    let flicker: Double

    var body: some View {
        Canvas { ctx, s in
            var glow = ctx
            glow.blendMode = .plusLighter
            for i in 0..<45 {
                let x = Noise.value(t * 0.05 + Double(i) * 3.3, seed: 1) * s.width
                let y = Noise.value(t * 0.04 + Double(i) * 5.1, seed: 2) * s.height * 0.85
                let d = hypot(x - light.x, y - light.y)
                let lit = max(0, 1 - d / 380) * flicker
                let r = 1 + Noise.hash(Double(i)) * 1.6
                glow.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                          with: .color(Color(red: 1, green: 0.8, blue: 0.55).opacity(lit * 0.8)))
            }
            // Drips: fall from stalactite tips, splash on the floor.
            for i in 0..<5 {
                let period = 2.2 + Noise.hash(Double(i) * 4) * 2
                let phase = (t + Noise.hash(Double(i)) * period).truncatingRemainder(dividingBy: period) / period
                let x = s.width * (0.15 + Double(i) * 0.18 + Noise.hash(Double(i) * 9) * 0.05)
                let top = s.height * 0.1, floor = s.height * 0.86
                if phase < 0.7 {
                    let fall = phase / 0.7
                    let y = top + (floor - top) * fall * fall
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 4, width: 4, height: 8)), with: .color(Color(red: 0.7, green: 0.8, blue: 0.9).opacity(0.7)))
                } else {
                    let k = (phase - 0.7) / 0.3
                    let rw = 4 + k * 26
                    ctx.stroke(Path(ellipseIn: CGRect(x: x - rw, y: floor - rw * 0.2, width: rw * 2, height: rw * 0.4)),
                               with: .color(.white.opacity((1 - k) * 0.5)), lineWidth: 1.2)
                }
            }
            // Pebbles shaken from the ceiling.
            if pose.stomp > 0.03 {
                let age = -log(pose.stomp) / 3.2
                for i in 0..<14 {
                    let x = Noise.hash(Double(i) * 2.7) * s.width
                    let delay = Noise.hash(Double(i) * 5.3) * 0.3
                    let a = max(0, age - delay)
                    let y = s.height * 0.08 + 900 * a * a
                    let r = 2 + Noise.hash(Double(i)) * 4
                    var rock = ctx
                    rock.translateBy(x: x, y: y)
                    rock.rotate(by: .radians(a * 9 + Double(i)))
                    rock.fill(Path(roundedRect: CGRect(x: -r, y: -r * 0.8, width: r * 2, height: r * 1.6), cornerRadius: r * 0.4),
                              with: .color(Color(red: 0.35, green: 0.3, blue: 0.27)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
