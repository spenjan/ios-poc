import SwiftUI

/// Vector troll drawn into a SwiftUI GraphicsContext in head-radius units (head ≈ 2 units wide).
/// The head outline is a deformable blob: the jaw drags the lower half down, breath and
/// talking squash and stretch it, and ears, hair and brows add secondary motion.
struct TrollStyle {
    var skinLight: Color
    var skin: Color
    var skinDark: Color
    var hair: Color
    var nose: Color
    var eyeWhite: Color = Color(red: 0.96, green: 0.92, blue: 0.75)
    var iris: Color
    var mouthInside: Color = Color(red: 0.22, green: 0.04, blue: 0.05)
    var tongue: Color = Color(red: 0.75, green: 0.3, blue: 0.32)
    var tusk: Color = Color(red: 0.97, green: 0.93, blue: 0.8)
    var earSize: Double = 1
    var horns = false
    var hairStrands = 5

    static let bridge = TrollStyle(
        skinLight: Color(red: 0.62, green: 0.74, blue: 0.38),
        skin: Color(red: 0.42, green: 0.56, blue: 0.24),
        skinDark: Color(red: 0.2, green: 0.3, blue: 0.12),
        hair: Color(red: 0.36, green: 0.2, blue: 0.1),
        nose: Color(red: 0.55, green: 0.55, blue: 0.28),
        iris: Color(red: 0.85, green: 0.55, blue: 0.1))

    static let cave = TrollStyle(
        skinLight: Color(red: 0.72, green: 0.7, blue: 0.68),
        skin: Color(red: 0.5, green: 0.48, blue: 0.47),
        skinDark: Color(red: 0.25, green: 0.23, blue: 0.24),
        hair: Color(red: 0.12, green: 0.11, blue: 0.11),
        nose: Color(red: 0.58, green: 0.52, blue: 0.5),
        iris: Color(red: 0.9, green: 0.25, blue: 0.1),
        earSize: 0.8, horns: true, hairStrands: 3)
}

enum TrollArt {
    /// Eye centers in head units, for emissive overlays drawn by the scenes.
    static let eyeOffsets = [CGPoint(x: -0.36, y: -0.22), CGPoint(x: 0.36, y: -0.22)]

    static func drawShoulders(_ c: GraphicsContext, pose: TrollPose, style: TrollStyle) {
        var c = c
        let breath = 1 + pose.breathe * 0.03
        c.scaleBy(x: breath, y: 1 / breath)
        // Hunched torso: thick neck sloping into massive shoulders.
        var body = Path()
        body.move(to: CGPoint(x: -0.55, y: 0.55))
        body.addCurve(to: CGPoint(x: -2.0, y: 1.35), control1: CGPoint(x: -0.8, y: 0.95), control2: CGPoint(x: -1.6, y: 0.95))
        body.addCurve(to: CGPoint(x: -2.5, y: 4.0), control1: CGPoint(x: -2.45, y: 1.7), control2: CGPoint(x: -2.6, y: 2.8))
        body.addLine(to: CGPoint(x: 2.5, y: 4.0))
        body.addCurve(to: CGPoint(x: 2.0, y: 1.35), control1: CGPoint(x: 2.6, y: 2.8), control2: CGPoint(x: 2.45, y: 1.7))
        body.addCurve(to: CGPoint(x: 0.55, y: 0.55), control1: CGPoint(x: 1.6, y: 0.95), control2: CGPoint(x: 0.8, y: 0.95))
        body.closeSubpath()
        c.fill(body, with: .radialGradient(Gradient(colors: [style.skin, style.skinDark]),
                                           center: CGPoint(x: -0.5, y: 1.3), startRadius: 0.1, endRadius: 2.6))
        c.stroke(body, with: .color(style.skinDark.opacity(0.9)), lineWidth: 0.035)
        // Collarbone and chest creases.
        for side in [-1.0, 1.0] {
            var crease = Path()
            crease.move(to: CGPoint(x: side * 0.25, y: 1.3))
            crease.addQuadCurve(to: CGPoint(x: side * 1.3, y: 1.45), control: CGPoint(x: side * 0.8, y: 1.15))
            c.stroke(crease, with: .color(style.skinDark.opacity(0.6)), style: StrokeStyle(lineWidth: 0.05, lineCap: .round))
            var pec = Path()
            pec.move(to: CGPoint(x: side * 0.15, y: 1.9))
            pec.addQuadCurve(to: CGPoint(x: side * 1.2, y: 2.0), control: CGPoint(x: side * 0.7, y: 2.35))
            c.stroke(pec, with: .color(style.skinDark.opacity(0.5)), style: StrokeStyle(lineWidth: 0.05, lineCap: .round))
        }
    }

    static func drawHead(_ c: GraphicsContext, pose p: TrollPose, style s: TrollStyle) {
        var c = c
        // Squash & stretch: breathing, and the jaw stretching the head when the mouth opens.
        let sx = 1 + p.breathe * 0.015 - p.mouth * 0.035 + p.poke * 0.06
        let sy = 1 - p.breathe * 0.015 + p.mouth * 0.05 - p.poke * 0.06
        c.rotate(by: .radians(p.tilt))
        c.translateBy(x: 0, y: p.nod * 0.06)
        c.scaleBy(x: sx, y: sy)

        if s.horns { drawHorns(c, pose: p, style: s) }
        drawEars(c, pose: p, style: s)
        drawHair(c, pose: p, style: s)

        let jaw = p.mouth
        let head = blob(jaw: jaw)
        c.fill(head, with: .radialGradient(Gradient(colors: [s.skinLight, s.skin, s.skinDark]),
                                           center: CGPoint(x: -0.35, y: -0.45), startRadius: 0.05, endRadius: 1.75))
        c.stroke(head, with: .color(s.skinDark.opacity(0.9)), lineWidth: 0.035)

        // Warts and cheek shading.
        for (x, y, r) in [(-0.62, 0.18, 0.05), (0.7, -0.35, 0.04), (0.55, 0.3, 0.035), (-0.2, -0.7, 0.03)] {
            c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(s.skinDark.opacity(0.8)))
            c.fill(Path(ellipseIn: CGRect(x: x - r * 0.4, y: y - r * 0.6, width: r * 0.7, height: r * 0.6)), with: .color(s.skinLight.opacity(0.7)))
        }
        for side in [-1.0, 1.0] {
            c.fill(Path(ellipseIn: CGRect(x: side * 0.58 - 0.2, y: 0.1, width: 0.4, height: 0.28)),
                   with: .color(Color(red: 0.7, green: 0.25, blue: 0.2).opacity(0.18 + p.anger * 0.15)))
        }

        drawMouth(c, pose: p, style: s)
        drawEyes(c, pose: p, style: s)
        drawBrows(c, pose: p, style: s)
        drawNose(c, pose: p, style: s)
    }

    static func drawHand(_ c: GraphicsContext, at point: CGPoint, scale: Double, flip: Bool, squeeze: Double, style s: TrollStyle) {
        var c = c
        c.translateBy(x: point.x, y: point.y)
        c.scaleBy(x: flip ? -scale : scale, y: scale)
        // Knuckles over an edge: four fat fingers, slightly fanned.
        for i in 0..<4 {
            let x = -0.42 + Double(i) * 0.28
            let len = 0.42 - abs(Double(i) - 1.5) * 0.05 + squeeze * 0.08
            let finger = Path(roundedRect: CGRect(x: x - 0.13, y: -0.12, width: 0.27, height: len), cornerRadius: 0.13)
            c.fill(finger, with: .linearGradient(Gradient(colors: [s.skinLight, s.skin]), startPoint: CGPoint(x: x, y: -0.1), endPoint: CGPoint(x: x, y: len)))
            c.stroke(finger, with: .color(s.skinDark), lineWidth: 0.03)
            let nail = Path(roundedRect: CGRect(x: x - 0.07, y: len - 0.2, width: 0.14, height: 0.12), cornerRadius: 0.05)
            c.fill(nail, with: .color(Color(red: 0.85, green: 0.8, blue: 0.6).opacity(0.8)))
        }
        let thumb = Path(roundedRect: CGRect(x: -0.7, y: -0.28, width: 0.3, height: 0.22), cornerRadius: 0.11)
        c.fill(thumb, with: .color(s.skin))
        c.stroke(thumb, with: .color(s.skinDark), lineWidth: 0.03)
    }

    // MARK: - Parts

    private static func blob(jaw: Double) -> Path {
        var pts: [CGPoint] = []
        let n = 56
        for i in 0..<n {
            let a = Double(i) / Double(n) * 2 * .pi
            let down = max(0, sin(a))
            var x = cos(a) * 1.0
            var y = sin(a) * 0.9 - 0.05
            x *= 1 + 0.14 * pow(down, 1.2)                     // heavy jowls
            y += jaw * 0.42 * pow(down, 1.6)                    // jaw drop
            y -= 0.06 * pow(max(0, -sin(a)), 3)                 // dome
            pts.append(CGPoint(x: x, y: y))
        }
        return smoothClosed(pts)
    }

    static func smoothClosed(_ pts: [CGPoint]) -> Path {
        var path = Path()
        guard pts.count > 2 else { return path }
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        path.move(to: mid(pts[pts.count - 1], pts[0]))
        for i in 0..<pts.count {
            let next = pts[(i + 1) % pts.count]
            path.addQuadCurve(to: mid(pts[i], next), control: pts[i])
        }
        path.closeSubpath()
        return path
    }

    private static func drawEars(_ c: GraphicsContext, pose p: TrollPose, style s: TrollStyle) {
        for side in [-1.0, 1.0] {
            var e = c
            e.translateBy(x: side * 0.9, y: -0.12)
            // Ears perk up when listening, pin back when angry, flick now and then.
            let angle = 0.25 + p.lean * 0.35 - p.anger * 0.3 + p.earTwitch * 0.3 * (side > 0 ? 1 : 0.4)
                + sin(p.t * 1.3 + side) * 0.04 - p.tilt * 0.6
            e.scaleBy(x: side, y: 1)
            e.rotate(by: .radians(-angle))
            let len = 0.85 * s.earSize
            var ear = Path()
            ear.move(to: CGPoint(x: 0, y: -0.24))
            ear.addQuadCurve(to: CGPoint(x: len, y: -0.18), control: CGPoint(x: len * 0.5, y: -0.42))
            ear.addQuadCurve(to: CGPoint(x: 0, y: 0.26), control: CGPoint(x: len * 0.55, y: 0.18))
            ear.closeSubpath()
            e.fill(ear, with: .linearGradient(Gradient(colors: [s.skin, s.skinDark]), startPoint: .zero, endPoint: CGPoint(x: len, y: 0)))
            e.stroke(ear, with: .color(s.skinDark), lineWidth: 0.03)
            var inner = Path()
            inner.move(to: CGPoint(x: 0.08, y: -0.1))
            inner.addQuadCurve(to: CGPoint(x: len * 0.8, y: -0.16), control: CGPoint(x: len * 0.45, y: -0.25))
            inner.addQuadCurve(to: CGPoint(x: 0.08, y: 0.12), control: CGPoint(x: len * 0.45, y: 0.06))
            e.fill(inner, with: .color(Color(red: 0.6, green: 0.3, blue: 0.3).opacity(0.45)))
        }
    }

    private static func drawHair(_ c: GraphicsContext, pose p: TrollPose, style s: TrollStyle) {
        for i in 0..<s.hairStrands {
            let f = Double(i) / Double(max(1, s.hairStrands - 1)) - 0.5
            let base = CGPoint(x: f * 0.7, y: -0.9)
            // Follow-through: each strand lags the head a little more than the last.
            let sway = sin(p.t * 2.2 - Double(i) * 0.5) * 0.12 - p.tilt * 1.4 + p.shake.x * 0.08
            let tip = CGPoint(x: base.x + f * 0.5 + sway, y: base.y - 0.55 - abs(f) * -0.15 + p.stomp * 0.15)
            var strand = Path()
            strand.move(to: base)
            strand.addQuadCurve(to: tip, control: CGPoint(x: base.x + f * 0.1 - sway * 0.3, y: base.y - 0.45))
            c.stroke(strand, with: .color(s.hair), style: StrokeStyle(lineWidth: 0.09, lineCap: .round))
        }
    }

    private static func drawHorns(_ c: GraphicsContext, pose p: TrollPose, style s: TrollStyle) {
        for side in [-1.0, 1.0] {
            var h = Path()
            h.move(to: CGPoint(x: side * 0.45, y: -0.72))
            h.addQuadCurve(to: CGPoint(x: side * 1.15, y: -1.35), control: CGPoint(x: side * 1.1, y: -0.75))
            h.addQuadCurve(to: CGPoint(x: side * 0.72, y: -0.6), control: CGPoint(x: side * 0.85, y: -1.0))
            h.closeSubpath()
            c.fill(h, with: .linearGradient(Gradient(colors: [Color(white: 0.85), Color(white: 0.45)]),
                                            startPoint: CGPoint(x: side * 1.1, y: -1.3), endPoint: CGPoint(x: side * 0.5, y: -0.7)))
            c.stroke(h, with: .color(.black.opacity(0.5)), lineWidth: 0.03)
        }
    }

    private static func drawEyes(_ c: GraphicsContext, pose p: TrollPose, style s: TrollStyle) {
        let lidAmount = max(p.blink, p.lid)
        for (i, o) in eyeOffsets.enumerated() {
            let rx = 0.17, ry = 0.15
            let rect = CGRect(x: o.x - rx, y: o.y - ry, width: rx * 2, height: ry * 2)
            let sclera = Path(ellipseIn: rect)
            var e = c
            e.clip(to: sclera)
            e.fill(sclera, with: .color(s.eyeWhite))
            if p.anger > 0.7 {
                e.fill(sclera, with: .radialGradient(Gradient(colors: [.clear, .red.opacity((p.anger - 0.7) * 1.2)]),
                                                     center: o, startRadius: 0.05, endRadius: 0.2))
            }
            let ix = o.x + p.look.x * 0.075 + (i == 0 ? 0.01 : -0.01)
            let iy = o.y + p.look.y * 0.06
            let ir = 0.095
            e.fill(Path(ellipseIn: CGRect(x: ix - ir, y: iy - ir, width: ir * 2, height: ir * 2)), with: .color(s.iris))
            let pr = 0.045 + p.lean * 0.012 - p.anger * 0.01
            e.fill(Path(ellipseIn: CGRect(x: ix - pr, y: iy - pr, width: pr * 2, height: pr * 2)), with: .color(.black))
            e.fill(Path(ellipseIn: CGRect(x: ix - 0.05, y: iy - 0.06, width: 0.035, height: 0.035)), with: .color(.white.opacity(0.9)))
            // Upper lid comes down from the top; grumpy trolls never fully open their eyes.
            let lidY = rect.minY - 0.02 + (ry * 2 + 0.04) * lidAmount
            let lid = Path(CGRect(x: rect.minX - 0.05, y: rect.minY - 0.1, width: rect.width + 0.1, height: lidY - rect.minY + 0.1))
            e.fill(lid, with: .color(s.skin))
            var edge = Path()
            edge.move(to: CGPoint(x: rect.minX, y: lidY))
            edge.addLine(to: CGPoint(x: rect.maxX, y: lidY))
            e.stroke(edge, with: .color(s.skinDark), lineWidth: 0.035)
            c.stroke(sclera, with: .color(s.skinDark), lineWidth: 0.03)
        }
    }

    private static func drawBrows(_ c: GraphicsContext, pose p: TrollPose, style s: TrollStyle) {
        let raise = p.think * 0.08 + p.lean * 0.07 + p.mouth * 0.04 - p.anger * 0.03
        for side in [-1.0, 1.0] {
            let quizzical = side > 0 ? p.think * 0.08 : 0
            let outer = CGPoint(x: side * 0.6, y: -0.47 - raise - quizzical + p.anger * 0.02)
            let inner = CGPoint(x: side * 0.13, y: -0.43 - raise + p.anger * 0.15 - p.smirk * 0.02)
            var brow = Path()
            brow.move(to: outer)
            brow.addQuadCurve(to: inner, control: CGPoint(x: side * 0.38, y: (outer.y + inner.y) / 2 - 0.08))
            c.stroke(brow, with: .color(s.hair), style: StrokeStyle(lineWidth: 0.11, lineCap: .round))
        }
    }

    private static func drawNose(_ c: GraphicsContext, pose p: TrollPose, style s: TrollStyle) {
        let sniff = sin(p.t * 1.7) * 0.01 + p.breathe * 0.01
        let rect = CGRect(x: -0.24, y: -0.08 + sniff, width: 0.48, height: 0.4)
        var nose = Path()
        nose.move(to: CGPoint(x: -0.06, y: rect.minY - 0.05))
        nose.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - 0.08), control: CGPoint(x: rect.maxX + 0.02, y: rect.minY + 0.05))
        nose.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - 0.08), control: CGPoint(x: 0, y: rect.maxY + 0.1))
        nose.addQuadCurve(to: CGPoint(x: -0.06, y: rect.minY - 0.05), control: CGPoint(x: rect.minX - 0.02, y: rect.minY + 0.05))
        c.fill(nose, with: .radialGradient(Gradient(colors: [s.skinLight, s.nose, s.skinDark]),
                                           center: CGPoint(x: -0.05, y: rect.midY - 0.06), startRadius: 0.01, endRadius: 0.32))
        c.stroke(nose, with: .color(s.skinDark.opacity(0.8)), lineWidth: 0.03)
        let flare = 1 + p.anger * 0.3 + p.stomp * 0.4
        for side in [-1.0, 1.0] {
            let w = 0.08 * flare, h = 0.05 * flare
            c.fill(Path(ellipseIn: CGRect(x: side * 0.11 - w / 2, y: rect.maxY - 0.13, width: w, height: h)), with: .color(.black.opacity(0.55)))
        }
        c.fill(Path(ellipseIn: CGRect(x: -0.1, y: rect.minY + 0.05, width: 0.1, height: 0.07)), with: .color(.white.opacity(0.35)))
    }

    private static func drawMouth(_ c: GraphicsContext, pose p: TrollPose, style s: TrollStyle) {
        let y0 = 0.42
        let open = p.mouth * 0.42
        let w = 0.58 + p.mouth * 0.04
        // Corners: frown when grumpy, one-sided smirk when smug.
        let leftCorner = CGPoint(x: -w, y: y0 - p.smirk * 0.06 + 0.03)
        let rightCorner = CGPoint(x: w, y: y0 - p.smirk * 0.11 + 0.03)
        var mouth = Path()
        mouth.move(to: leftCorner)
        mouth.addQuadCurve(to: rightCorner, control: CGPoint(x: 0, y: y0 - 0.06 - p.smirk * 0.04))
        mouth.addQuadCurve(to: leftCorner, control: CGPoint(x: 0, y: y0 + open * 2.0 + 0.02 - p.smirk * 0.04))
        mouth.closeSubpath()
        var m = c
        m.fill(mouth, with: .color(s.mouthInside))
        m.clip(to: mouth)
        if open > 0.02 {
            m.fill(Path(ellipseIn: CGRect(x: -0.3, y: y0 + open * 1.0, width: 0.6, height: 0.35)), with: .color(s.tongue))
            // A few crooked upper teeth.
            for (i, x) in [-0.3, -0.1, 0.12, 0.32].enumerated() {
                let h = 0.07 + Double(i % 2) * 0.03
                m.fill(Path(roundedRect: CGRect(x: x - 0.05, y: y0 - 0.08, width: 0.1, height: h + 0.06), cornerRadius: 0.02),
                       with: .color(s.tusk.opacity(0.95)))
            }
        }
        c.stroke(mouth, with: .color(s.skinDark), style: StrokeStyle(lineWidth: 0.045, lineCap: .round, lineJoin: .round))

        // Lower tusks ride on the jaw and poke up over the upper lip.
        let lowerLipY = y0 + open * 1.05 + 0.04
        for side in [-1.0, 1.0] {
            let x = side * 0.33
            let h = 0.24 + (side > 0 ? 0.03 : 0)
            var tusk = Path()
            tusk.move(to: CGPoint(x: x - 0.065, y: lowerLipY))
            tusk.addQuadCurve(to: CGPoint(x: x + side * 0.02, y: lowerLipY - h), control: CGPoint(x: x - 0.06, y: lowerLipY - h * 0.6))
            tusk.addQuadCurve(to: CGPoint(x: x + 0.065, y: lowerLipY), control: CGPoint(x: x + 0.07, y: lowerLipY - h * 0.5))
            tusk.closeSubpath()
            c.fill(tusk, with: .linearGradient(Gradient(colors: [s.tusk, Color(red: 0.8, green: 0.74, blue: 0.55)]),
                                               startPoint: CGPoint(x: x, y: lowerLipY - h), endPoint: CGPoint(x: x, y: lowerLipY)))
            c.stroke(tusk, with: .color(.black.opacity(0.35)), lineWidth: 0.02)
        }
    }
}
