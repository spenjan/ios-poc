import SwiftUI

/// Scene 1: everything is immediate-mode drawing in one SwiftUI Canvas, redrawn every
/// frame by TimelineView. The troll is a procedural rig (TrollArt); the world is layered
/// parallax, deterministic particles (fireflies, leaves, dust) and blurred mist layers.
struct BridgeScene: View {
    let brain: TrollBrain
    let active: Bool

    var body: some View {
        TimelineView(.animation(paused: !active)) { _ in
            Canvas(rendersAsynchronously: false) { ctx, size in
                let t = CACurrentMediaTime()
                let pose = brain.pose(at: t)
                Self.draw(ctx, size: size, t: t, pose: pose)
            }
        }
        .ignoresSafeArea()
    }

    static func draw(_ ctx: GraphicsContext, size: CGSize, t: Double, pose p: TrollPose) {
        let w = size.width, h = size.height
        var world = ctx
        world.translateBy(x: p.shake.x * 7, y: p.shake.y * 6)
        let deckY = h * 0.58

        // Sky.
        world.fill(Path(CGRect(x: -20, y: -20, width: w + 40, height: h + 40)),
                   with: .linearGradient(Gradient(colors: [Color(red: 0.12, green: 0.08, blue: 0.3),
                                                           Color(red: 0.55, green: 0.25, blue: 0.45),
                                                           Color(red: 0.98, green: 0.6, blue: 0.35)]),
                                         startPoint: .zero, endPoint: CGPoint(x: 0, y: deckY)))
        // Stars twinkle.
        for i in 0..<60 {
            let x = Noise.hash(Double(i) * 3.1) * w
            let y = Noise.hash(Double(i) * 7.7) * h * 0.35
            let tw = 0.4 + 0.6 * Noise.value(t * 1.5 + Double(i), seed: 2)
            let r = 0.6 + Noise.hash(Double(i)) * 1.2
            world.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(tw * 0.8)))
        }
        // Moon with halo.
        let moon = CGPoint(x: w * 0.8, y: h * 0.2)
        world.fill(Path(ellipseIn: CGRect(x: moon.x - 90, y: moon.y - 90, width: 180, height: 180)),
                   with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.95, blue: 0.8).opacity(0.45), .clear]), center: moon, startRadius: 20, endRadius: 90))
        world.fill(Path(ellipseIn: CGRect(x: moon.x - 26, y: moon.y - 26, width: 52, height: 52)), with: .color(Color(red: 1, green: 0.96, blue: 0.85)))

        // Two hill layers drifting at different speeds (parallax).
        for layer in 0..<2 {
            let base = deckY - 60 + Double(layer) * 40
            let drift = t * (4 + Double(layer) * 6)
            var hills = Path()
            hills.move(to: CGPoint(x: -20, y: h))
            var x = -20.0
            while x <= w + 20 {
                let n = Noise.value((x + drift) / 140, seed: Double(layer) + 1)
                hills.addLine(to: CGPoint(x: x, y: base - n * 90))
                x += 8
            }
            hills.addLine(to: CGPoint(x: w + 20, y: h))
            hills.closeSubpath()
            let shade = layer == 0 ? Color(red: 0.3, green: 0.18, blue: 0.38) : Color(red: 0.18, green: 0.12, blue: 0.25)
            world.fill(hills, with: .color(shade))
        }

        // The troll rises over the parapet; relenting, it sinks back under its bridge.
        let headR = w * 0.25
        let rise = p.stomp * headR * 0.18 + p.lean * headR * 0.12
        let sink = p.relent * headR * 1.9
        let bob = sin(t * 1.4) * headR * 0.03
        let headCenter = CGPoint(x: w * 0.5 + sin(t * 0.5) * 6, y: deckY - headR * 0.62 - rise + sink + bob)
        var troll = world
        troll.translateBy(x: headCenter.x, y: headCenter.y)
        troll.scaleBy(x: headR, y: headR)
        TrollArt.drawShoulders(troll, pose: p, style: .bridge)
        TrollArt.drawHead(troll, pose: p, style: .bridge)

        // Bridge deck (in front of the troll's body).
        let deckShake = p.stomp * sin(t * 50) * 3
        let deckH = h * 0.075
        var deck = world
        deck.translateBy(x: 0, y: deckShake)
        let deckRect = CGRect(x: -20, y: deckY, width: w + 40, height: deckH)
        deck.fill(Path(deckRect), with: .linearGradient(Gradient(colors: [Color(red: 0.55, green: 0.5, blue: 0.48), Color(red: 0.3, green: 0.27, blue: 0.28)]),
                                                        startPoint: CGPoint(x: 0, y: deckY), endPoint: CGPoint(x: 0, y: deckY + deckH)))
        drawStones(deck, in: deckRect, rows: 2, seed: 1)
        deck.fill(Path(CGRect(x: -20, y: deckY - 4, width: w + 40, height: 8)), with: .color(Color(red: 0.62, green: 0.58, blue: 0.55)))

        // Hands gripping the parapet; knuckles whiten (squeeze) when angry.
        let handY = deckY - 4 + sink * 0.5
        if p.relent < 0.6 {
            let slam = p.stomp * 12
            for side in [-1.0, 1.0] {
                let x = w * 0.5 + side * headR * 1.25
                TrollArt.drawHand(deck, at: CGPoint(x: x, y: handY - slam * (side > 0 ? 1 : 0.6) + p.lean * -4),
                                  scale: headR * 0.42, flip: side < 0, squeeze: p.anger, style: .bridge)
            }
        }

        // Arch and wall below the deck.
        let wallTop = deckY + deckH
        let riverTop = h * 0.8
        let wall = Path(CGRect(x: -20, y: wallTop, width: w + 40, height: riverTop - wallTop))
        deck.fill(wall, with: .color(Color(red: 0.36, green: 0.32, blue: 0.33)))
        drawStones(deck, in: CGRect(x: -20, y: wallTop, width: w + 40, height: riverTop - wallTop), rows: 3, seed: 2)
        var arch = Path()
        arch.addArc(center: CGPoint(x: w * 0.5, y: riverTop), radius: w * 0.36, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        arch.closeSubpath()
        deck.fill(arch, with: .radialGradient(Gradient(colors: [Color(red: 0.02, green: 0.02, blue: 0.05), Color(red: 0.1, green: 0.08, blue: 0.12)]),
                                              center: CGPoint(x: w * 0.5, y: riverTop), startRadius: 0, endRadius: w * 0.36))
        // Glowing eyes under the bridge: a second troll? No, just its cousin.
        let cousinBlink = Noise.value(t * 0.7, seed: 9) > 0.8 ? 0.1 : 1.0
        for side in [-1.0, 1.0] {
            let e = CGPoint(x: w * 0.5 + side * 12 + sin(t * 0.3) * 20, y: riverTop - w * 0.12)
            deck.fill(Path(ellipseIn: CGRect(x: e.x - 4, y: e.y - 3 * cousinBlink, width: 8, height: 6 * cousinBlink)), with: .color(.yellow.opacity(0.8)))
        }

        // Lantern posts; they blaze when the troll lets you pass.
        for side in [0.08, 0.92] {
            let x = w * side
            deck.fill(Path(CGRect(x: x - 6, y: deckY - 70, width: 12, height: 70)), with: .color(Color(red: 0.25, green: 0.2, blue: 0.2)))
            let flicker = 0.8 + 0.2 * Noise.value(t * 8 + side * 10)
            let glow = (0.35 + p.relent * 0.9) * flicker
            let c = CGPoint(x: x, y: deckY - 80)
            deck.fill(Path(ellipseIn: CGRect(x: c.x - 70, y: c.y - 70, width: 140, height: 140)),
                      with: .radialGradient(Gradient(colors: [Color.orange.opacity(glow * 0.6), .clear]), center: c, startRadius: 4, endRadius: 70))
            deck.fill(Path(roundedRect: CGRect(x: c.x - 9, y: c.y - 13, width: 18, height: 24), cornerRadius: 5), with: .color(Color(red: 1, green: 0.8, blue: 0.4).opacity(0.5 + glow * 0.5)))
        }

        drawRiver(world, top: riverTop, w: w, h: h, t: t, moonX: moon.x)

        // Mist: blurred translucent blobs sliding across the water.
        world.drawLayer { mist in
            mist.addFilter(.blur(radius: 18))
            for i in 0..<7 {
                let speed = 10 + Noise.hash(Double(i)) * 14
                let x = (Noise.hash(Double(i) * 5) * (w + 300) + t * speed).truncatingRemainder(dividingBy: w + 300) - 150
                let y = riverTop - 20 + Noise.hash(Double(i) * 2) * 70
                mist.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 220, height: 50)), with: .color(.white.opacity(0.12)))
            }
        }

        // Dust bursts from the slammed parapet.
        if p.stomp > 0.02 {
            let age = -log(p.stomp) / 3.2
            for i in 0..<28 {
                let side = i % 2 == 0 ? -1.0 : 1.0
                let origin = CGPoint(x: w * 0.5 + side * headR * 1.25, y: handY)
                let vx = (Noise.hash(Double(i)) - 0.5) * 220
                let vy = -60 - Noise.hash(Double(i) * 3) * 160
                let pt = CGPoint(x: origin.x + vx * age, y: origin.y + vy * age + 260 * age * age)
                let r = 2 + Noise.hash(Double(i) * 7) * 4
                world.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                           with: .color(Color(red: 0.75, green: 0.7, blue: 0.65).opacity(p.stomp)))
            }
        }

        // Fireflies wander on noise paths and glow additively.
        world.drawLayer { glow in
            glow.blendMode = .plusLighter
            for i in 0..<16 {
                let fx = Noise.value(t * 0.15 + Double(i) * 13, seed: 3) * w
                let fy = h * 0.45 + Noise.value(t * 0.12 + Double(i) * 7, seed: 4) * h * 0.4
                let pulse = 0.5 + 0.5 * sin(t * (2 + Noise.hash(Double(i)) * 3) + Double(i))
                glow.fill(Path(ellipseIn: CGRect(x: fx - 10, y: fy - 10, width: 20, height: 20)),
                          with: .radialGradient(Gradient(colors: [Color(red: 0.9, green: 1, blue: 0.5).opacity(pulse), .clear]),
                                                center: CGPoint(x: fx, y: fy), startRadius: 0, endRadius: 10))
            }
        }

        // Falling leaves tumble (rotation + scale on x fakes a 3D flip).
        for i in 0..<9 {
            let speed = 30 + Noise.hash(Double(i) * 9) * 30
            let y = (Noise.hash(Double(i) * 4) * h + t * speed).truncatingRemainder(dividingBy: h + 40) - 20
            let x = Noise.hash(Double(i) * 6) * w + sin(t * 1.2 + Double(i)) * 30
            var leaf = world
            leaf.translateBy(x: x, y: y)
            leaf.rotate(by: .radians(t * 1.5 + Double(i)))
            leaf.scaleBy(x: cos(t * 2.3 + Double(i)), y: 1)
            var shape = Path()
            shape.move(to: CGPoint(x: 0, y: -7))
            shape.addQuadCurve(to: CGPoint(x: 0, y: 7), control: CGPoint(x: 7, y: 0))
            shape.addQuadCurve(to: CGPoint(x: 0, y: -7), control: CGPoint(x: -7, y: 0))
            leaf.fill(shape, with: .color(i % 2 == 0 ? Color(red: 0.85, green: 0.45, blue: 0.15) : Color(red: 0.7, green: 0.25, blue: 0.1)))
        }
    }

    private static func drawStones(_ ctx: GraphicsContext, in rect: CGRect, rows: Int, seed: Double) {
        let rowH = rect.height / Double(rows)
        for r in 0..<rows {
            var x = rect.minX - Noise.hash(Double(r) + seed) * 40
            var k = 0.0
            while x < rect.maxX {
                let wStone = 38 + Noise.hash(Double(r) * 31 + k + seed * 7) * 34
                let stone = CGRect(x: x + 2, y: rect.minY + Double(r) * rowH + 2, width: wStone - 4, height: rowH - 4)
                let shade = 0.85 + Noise.hash(k * 3 + Double(r) + seed) * 0.3
                ctx.fill(Path(roundedRect: stone, cornerRadius: 5), with: .color(Color(red: 0.48 * shade, green: 0.44 * shade, blue: 0.43 * shade)))
                ctx.stroke(Path(roundedRect: stone, cornerRadius: 5), with: .color(.black.opacity(0.25)), lineWidth: 1.5)
                x += wStone
                k += 1
            }
        }
    }

    private static func drawRiver(_ ctx: GraphicsContext, top: Double, w: Double, h: Double, t: Double, moonX: Double) {
        ctx.fill(Path(CGRect(x: -20, y: top, width: w + 40, height: h - top + 20)),
                 with: .linearGradient(Gradient(colors: [Color(red: 0.2, green: 0.15, blue: 0.35), Color(red: 0.05, green: 0.05, blue: 0.15)]),
                                       startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: h)))
        // Moon reflection: stacked shimmering dashes.
        for i in 0..<14 {
            let y = top + 8 + Double(i) * 9
            let wobble = sin(t * 3 + Double(i) * 1.3) * 10
            let len = 40 - Double(i) * 2 + sin(t * 4 + Double(i)) * 8
            ctx.fill(Path(roundedRect: CGRect(x: moonX - len / 2 + wobble, y: y, width: len, height: 3), cornerRadius: 1.5),
                     with: .color(Color(red: 1, green: 0.95, blue: 0.8).opacity(0.5 - Double(i) * 0.03)))
        }
        // Current: wavy highlight strokes flowing left.
        for i in 0..<26 {
            let y = top + 6 + Noise.hash(Double(i) * 2.2) * (h - top)
            let speed = 25 + (y - top) * 0.3
            let x = (Noise.hash(Double(i) * 8) * (w + 120) - t * speed).truncatingRemainder(dividingBy: w + 120)
            let xx = x < 0 ? x + w + 120 : x
            var wave = Path()
            wave.move(to: CGPoint(x: xx - 60, y: y))
            wave.addCurve(to: CGPoint(x: xx, y: y), control1: CGPoint(x: xx - 40, y: y - 4), control2: CGPoint(x: xx - 20, y: y + 4))
            ctx.stroke(wave, with: .color(.white.opacity(0.12 + 0.1 * sin(t + Double(i)))), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }
}
