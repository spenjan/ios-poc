import QuartzCore
import SwiftUI
import UIKit

/// Scene 5: pure Core Animation. Layer trees for the rig, CAEmitterLayers for embers,
/// smoke and mouth sparks, CAReplicatorLayers for the portcullis, a path-morphing lava
/// surface, flowing lava cracks (animated lineDashPhase + shadow glow), CASpringAnimation
/// for the gate, and a 120 Hz CADisplayLink that poses the troll.
struct ForgeSceneView: UIViewRepresentable {
    let brain: TrollBrain
    let active: Bool

    func makeUIView(context: Context) -> ForgeView {
        let v = ForgeView()
        v.brain = brain
        v.isUserInteractionEnabled = false
        return v
    }

    func updateUIView(_ view: ForgeView, context: Context) {
        view.setActive(active)
    }
}

final class ForgeView: UIView {
    weak var brain: TrollBrain?

    private var link: CADisplayLink?
    private var builtSize: CGSize = .zero

    private let background = CAGradientLayer()
    private let exitGlow = CAGradientLayer()
    private let portcullis = CALayer()
    private let embers = CAEmitterLayer()
    private let mouthSparks = CAEmitterLayer()
    private let root = CALayer()
    private let torso = CALayer()
    private let head = CALayer()
    private let jaw = CALayer()
    private let mouthGlow = CAGradientLayer()
    private var eyes: [CALayer] = []
    private var pupils: [CALayer] = []
    private var brows: [CALayer] = []
    private var cracks: [CAShapeLayer] = []
    private var gateOpen = false
    private var lastOutburst: CFTimeInterval = -1
    private var u: CGFloat = 60
    private var portcullisHome: CGFloat = 0

    func setActive(_ active: Bool) {
        if active, link == nil {
            let l = CADisplayLink(target: self, selector: #selector(tick))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            l.add(to: .main, forMode: .common)
            link = l
        } else if !active {
            link?.invalidate()
            link = nil
        }
        layer.speed = active ? 1 : 0   // freezes every CA animation and emitter offscreen
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != builtSize, bounds.width > 0 else { return }
        builtSize = bounds.size
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        eyes.removeAll(); pupils.removeAll(); brows.removeAll(); cracks.removeAll()
        root.sublayers = nil; torso.sublayers = nil; head.sublayers = nil; jaw.sublayers = nil
        build()
    }

    deinit { link?.invalidate() }

    // MARK: - Build

    private func build() {
        let w = bounds.width, h = bounds.height
        u = w * 0.16

        // Pulsing forge-light background.
        background.frame = bounds
        background.colors = [UIColor(red: 0.08, green: 0.02, blue: 0.02, alpha: 1).cgColor,
                             UIColor(red: 0.35, green: 0.07, blue: 0.02, alpha: 1).cgColor,
                             UIColor(red: 0.7, green: 0.2, blue: 0.03, alpha: 1).cgColor]
        background.locations = [0, 0.6, 1]
        layer.addSublayer(background)
        let pulse = CABasicAnimation(keyPath: "colors")
        pulse.toValue = [UIColor(red: 0.12, green: 0.03, blue: 0.02, alpha: 1).cgColor,
                         UIColor(red: 0.45, green: 0.1, blue: 0.02, alpha: 1).cgColor,
                         UIColor(red: 0.9, green: 0.3, blue: 0.05, alpha: 1).cgColor]
        pulse.duration = 1.7
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        background.add(pulse, forKey: "pulse")

        // Stone archway with a portcullis; daylight behind it when it opens.
        let archRect = CGRect(x: w * 0.1, y: h * 0.14, width: w * 0.8, height: h * 0.5)
        let archPath = UIBezierPath()
        archPath.move(to: CGPoint(x: archRect.minX, y: archRect.maxY))
        archPath.addLine(to: CGPoint(x: archRect.minX, y: archRect.minY + archRect.width / 2))
        archPath.addArc(withCenter: CGPoint(x: archRect.midX, y: archRect.minY + archRect.width / 2), radius: archRect.width / 2,
                        startAngle: .pi, endAngle: 0, clockwise: true)
        archPath.addLine(to: CGPoint(x: archRect.maxX, y: archRect.maxY))
        archPath.close()
        let opening = CAShapeLayer()
        opening.path = archPath.cgPath
        opening.fillColor = UIColor(red: 0.03, green: 0.01, blue: 0.01, alpha: 1).cgColor
        layer.addSublayer(opening)

        exitGlow.type = .radial
        exitGlow.frame = archRect
        exitGlow.colors = [UIColor(red: 1, green: 0.97, blue: 0.85, alpha: 1).cgColor, UIColor(red: 1, green: 0.7, blue: 0.3, alpha: 0).cgColor]
        exitGlow.startPoint = CGPoint(x: 0.5, y: 0.6)
        exitGlow.endPoint = CGPoint(x: 1.1, y: 1.2)
        exitGlow.opacity = 0
        let glowMask = CAShapeLayer()
        glowMask.path = archPath.cgPath
        glowMask.frame = CGRect(x: -archRect.minX, y: -archRect.minY, width: w, height: h)
        exitGlow.mask = glowMask
        layer.addSublayer(exitGlow)

        // Portcullis: one bar replicated across, one replicated down.
        portcullis.frame = archRect
        let clip = CAShapeLayer()
        clip.path = archPath.cgPath
        let clipHost = CALayer()
        clipHost.frame = bounds
        clipHost.mask = clip
        layer.addSublayer(clipHost)
        clipHost.addSublayer(portcullis)
        portcullisHome = portcullis.position.y
        let iron = UIColor(red: 0.2, green: 0.18, blue: 0.18, alpha: 1).cgColor
        let vertical = CAReplicatorLayer()
        vertical.frame = portcullis.bounds
        let bar = CALayer()
        bar.frame = CGRect(x: 6, y: 0, width: 9, height: archRect.height)
        bar.backgroundColor = iron
        bar.cornerRadius = 3
        vertical.addSublayer(bar)
        vertical.instanceCount = 9
        vertical.instanceTransform = CATransform3DMakeTranslation(archRect.width / 8.7, 0, 0)
        portcullis.addSublayer(vertical)
        let horizontal = CAReplicatorLayer()
        horizontal.frame = portcullis.bounds
        let rail = CALayer()
        rail.frame = CGRect(x: 0, y: 30, width: archRect.width, height: 7)
        rail.backgroundColor = iron
        horizontal.addSublayer(rail)
        horizontal.instanceCount = 6
        horizontal.instanceTransform = CATransform3DMakeTranslation(0, archRect.height / 6, 0)
        portcullis.addSublayer(horizontal)
        // Spikes along the bottom, also replicated.
        let spikes = CAReplicatorLayer()
        spikes.frame = CGRect(x: 0, y: archRect.height - 4, width: archRect.width, height: 20)
        let spike = CAShapeLayer()
        let sp = UIBezierPath()
        sp.move(to: CGPoint(x: 4, y: 0)); sp.addLine(to: CGPoint(x: 17, y: 0)); sp.addLine(to: CGPoint(x: 10.5, y: 18)); sp.close()
        spike.path = sp.cgPath
        spike.fillColor = iron
        spikes.addSublayer(spike)
        spikes.instanceCount = 9
        spikes.instanceTransform = CATransform3DMakeTranslation(archRect.width / 8.7, 0, 0)
        portcullis.addSublayer(spikes)

        // Arch stones on top.
        let stones = CAShapeLayer()
        stones.path = archPath.cgPath
        stones.fillColor = nil
        stones.strokeColor = UIColor(red: 0.3, green: 0.24, blue: 0.22, alpha: 1).cgColor
        stones.lineWidth = 26
        stones.lineDashPattern = [38, 4]
        layer.addSublayer(stones)

        buildTroll(center: CGPoint(x: w * 0.5, y: h * 0.63))

        // Lava pool with a path-morphing surface.
        let lava = CAShapeLayer()
        let lavaTop = h * 0.84
        lava.path = wavePath(width: w, top: lavaTop, bottom: h + 10, phase: 0)
        lava.fillColor = UIColor(red: 1, green: 0.42, blue: 0.05, alpha: 1).cgColor
        lava.shadowColor = UIColor.orange.cgColor
        lava.shadowRadius = 22
        lava.shadowOpacity = 1
        lava.shadowOffset = .zero
        layer.addSublayer(lava)
        let morph = CABasicAnimation(keyPath: "path")
        morph.toValue = wavePath(width: w, top: lavaTop, bottom: h + 10, phase: .pi)
        morph.duration = 2.2
        morph.autoreverses = true
        morph.repeatCount = .infinity
        morph.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        lava.add(morph, forKey: "morph")
        let crust = CAShapeLayer()
        crust.path = wavePath(width: w, top: lavaTop + 14, bottom: h + 10, phase: 1.3)
        crust.fillColor = UIColor(red: 0.95, green: 0.75, blue: 0.2, alpha: 0.5).cgColor
        layer.addSublayer(crust)
        let morph2 = CABasicAnimation(keyPath: "path")
        morph2.toValue = wavePath(width: w, top: lavaTop + 14, bottom: h + 10, phase: 1.3 + .pi)
        morph2.duration = 1.6
        morph2.autoreverses = true
        morph2.repeatCount = .infinity
        crust.add(morph2, forKey: "morph")

        // Embers and smoke rising from the lava.
        embers.emitterPosition = CGPoint(x: w / 2, y: lavaTop + 10)
        embers.emitterSize = CGSize(width: w, height: 1)
        embers.emitterShape = .line
        embers.renderMode = .additive
        embers.emitterCells = [ember(), spark(), smoke()]
        layer.addSublayer(embers)
    }

    private func buildTroll(center: CGPoint) {
        let u = self.u
        root.bounds = CGRect(x: -4 * u, y: -4 * u, width: 8 * u, height: 8 * u)
        root.position = center
        layer.addSublayer(root)

        // Torso: basalt gradient masked by a hulking silhouette, with glowing lava cracks.
        let torsoPath = UIBezierPath()
        torsoPath.move(to: CGPoint(x: -0.6 * u, y: -0.4 * u))
        torsoPath.addCurve(to: CGPoint(x: -2.6 * u, y: 0.6 * u), controlPoint1: CGPoint(x: -1.2 * u, y: 0.0), controlPoint2: CGPoint(x: -2.2 * u, y: 0.0))
        torsoPath.addCurve(to: CGPoint(x: -3.0 * u, y: 3.6 * u), controlPoint1: CGPoint(x: -3.1 * u, y: 1.3 * u), controlPoint2: CGPoint(x: -3.2 * u, y: 2.6 * u))
        torsoPath.addLine(to: CGPoint(x: 3.0 * u, y: 3.6 * u))
        torsoPath.addCurve(to: CGPoint(x: 2.6 * u, y: 0.6 * u), controlPoint1: CGPoint(x: 3.2 * u, y: 2.6 * u), controlPoint2: CGPoint(x: 3.1 * u, y: 1.3 * u))
        torsoPath.addCurve(to: CGPoint(x: 0.6 * u, y: -0.4 * u), controlPoint1: CGPoint(x: 2.2 * u, y: 0.0), controlPoint2: CGPoint(x: 1.2 * u, y: 0.0))
        torsoPath.close()
        torso.bounds = root.bounds
        torso.position = .zero
        torso.anchorPoint = CGPoint(x: 0.5, y: 0.95)
        torso.position = CGPoint(x: 0, y: 3.6 * u)
        torso.bounds.origin = CGPoint(x: -4 * u, y: -4 * u + 0 * u)
        torso.frame = CGRect(x: -4 * u, y: -4 * u, width: 8 * u, height: 8 * u)
        torso.addSublayer(gradientShape(torsoPath.cgPath, colors: [UIColor(red: 0.3, green: 0.24, blue: 0.22, alpha: 1), UIColor(red: 0.1, green: 0.07, blue: 0.07, alpha: 1)], in: torso.bounds))
        addCrack(to: torso, points: [(-1.8, 0.8), (-1.4, 1.5), (-1.7, 2.2), (-1.2, 3.0)], offset: torso.bounds.origin)
        addCrack(to: torso, points: [(1.5, 0.7), (1.9, 1.4), (1.4, 2.0), (1.8, 2.9)], offset: torso.bounds.origin)
        addCrack(to: torso, points: [(-0.3, 1.2), (0.2, 1.8), (-0.1, 2.6)], offset: torso.bounds.origin)
        root.addSublayer(torso)
        // Idle breathing purely in Core Animation (no display link).
        let breathe = CAKeyframeAnimation(keyPath: "transform.scale.y")
        breathe.values = [1, 1.03, 1]
        breathe.keyTimes = [0, 0.45, 1]
        breathe.duration = 3.2
        breathe.repeatCount = .infinity
        breathe.timingFunctions = [CAMediaTimingFunction(name: .easeInEaseOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        torso.add(breathe, forKey: "breathe")

        // Head.
        head.bounds = CGRect(x: -2 * u, y: -2 * u, width: 4 * u, height: 4 * u)
        head.position = CGPoint(x: 0, y: -1.3 * u)
        root.addSublayer(head)
        let hb = head.bounds
        // Horns.
        for side: CGFloat in [-1, 1] {
            let horn = UIBezierPath()
            horn.move(to: CGPoint(x: side * 0.6 * u, y: -0.8 * u))
            horn.addQuadCurve(to: CGPoint(x: side * 1.7 * u, y: -1.9 * u), controlPoint: CGPoint(x: side * 1.7 * u, y: -0.8 * u))
            horn.addQuadCurve(to: CGPoint(x: side * 1.05 * u, y: -0.5 * u), controlPoint: CGPoint(x: side * 1.4 * u, y: -1.1 * u))
            horn.close()
            head.addSublayer(gradientShape(horn.cgPath, colors: [UIColor(red: 0.95, green: 0.6, blue: 0.2, alpha: 1), UIColor(red: 0.15, green: 0.1, blue: 0.08, alpha: 1)], in: hb, vertical: true))
        }
        // Mouth interior: a radial fire glow that the jaw reveals.
        mouthGlow.type = .radial
        mouthGlow.colors = [UIColor(red: 1, green: 0.95, blue: 0.5, alpha: 1).cgColor, UIColor(red: 1, green: 0.35, blue: 0.0, alpha: 1).cgColor, UIColor(red: 0.3, green: 0.02, blue: 0, alpha: 1).cgColor]
        mouthGlow.startPoint = CGPoint(x: 0.5, y: 0.5)
        mouthGlow.endPoint = CGPoint(x: 1, y: 1)
        mouthGlow.bounds = CGRect(x: 0, y: 0, width: 1.4 * u, height: 0.8 * u)
        mouthGlow.position = CGPoint(x: 0, y: 0.55 * u)
        mouthGlow.cornerRadius = 0.4 * u
        head.addSublayer(mouthGlow)

        // Skull with cracks.
        let skull = UIBezierPath()
        skull.move(to: CGPoint(x: 0, y: -1.15 * u))
        skull.addCurve(to: CGPoint(x: 1.3 * u, y: 0.1 * u), controlPoint1: CGPoint(x: 0.9 * u, y: -1.15 * u), controlPoint2: CGPoint(x: 1.35 * u, y: -0.6 * u))
        skull.addCurve(to: CGPoint(x: 0.75 * u, y: 0.5 * u), controlPoint1: CGPoint(x: 1.25 * u, y: 0.4 * u), controlPoint2: CGPoint(x: 1.0 * u, y: 0.5 * u))
        skull.addLine(to: CGPoint(x: -0.75 * u, y: 0.5 * u))
        skull.addCurve(to: CGPoint(x: -1.3 * u, y: 0.1 * u), controlPoint1: CGPoint(x: -1.0 * u, y: 0.5 * u), controlPoint2: CGPoint(x: -1.25 * u, y: 0.4 * u))
        skull.addCurve(to: CGPoint(x: 0, y: -1.15 * u), controlPoint1: CGPoint(x: -1.35 * u, y: -0.6 * u), controlPoint2: CGPoint(x: -0.9 * u, y: -1.15 * u))
        head.addSublayer(gradientShape(skull.cgPath, colors: [UIColor(red: 0.38, green: 0.3, blue: 0.27, alpha: 1), UIColor(red: 0.12, green: 0.08, blue: 0.08, alpha: 1)], in: hb, vertical: true))
        addCrack(to: head, points: [(-0.2, -1.1), (0.0, -0.8), (-0.15, -0.55)], offset: hb.origin)
        addCrack(to: head, points: [(0.9, -0.5), (1.1, -0.1), (0.95, 0.2)], offset: hb.origin)

        // Glowing slit eyes and pupils.
        for side: CGFloat in [-1, 1] {
            let eye = CAShapeLayer()
            eye.bounds = CGRect(x: -0.3 * u, y: -0.13 * u, width: 0.6 * u, height: 0.26 * u)
            eye.position = CGPoint(x: side * 0.48 * u, y: -0.3 * u)
            let slit = UIBezierPath()
            slit.move(to: CGPoint(x: -0.3 * u, y: side > 0 ? -0.05 * u : 0.05 * u))
            slit.addQuadCurve(to: CGPoint(x: 0.3 * u, y: side > 0 ? 0.05 * u : -0.05 * u), controlPoint: CGPoint(x: 0, y: -0.28 * u))
            slit.addQuadCurve(to: CGPoint(x: -0.3 * u, y: side > 0 ? -0.05 * u : 0.05 * u), controlPoint: CGPoint(x: 0, y: 0.2 * u))
            eye.path = slit.cgPath
            eye.fillColor = UIColor(red: 1, green: 0.85, blue: 0.3, alpha: 1).cgColor
            eye.shadowColor = UIColor.orange.cgColor
            eye.shadowRadius = 10
            eye.shadowOpacity = 1
            eye.shadowOffset = .zero
            let pupil = CALayer()
            pupil.bounds = CGRect(x: 0, y: 0, width: 0.08 * u, height: 0.22 * u)
            pupil.cornerRadius = 0.04 * u
            pupil.backgroundColor = UIColor(red: 0.2, green: 0.02, blue: 0, alpha: 1).cgColor
            eye.addSublayer(pupil)
            head.addSublayer(eye)
            eyes.append(eye)
            pupils.append(pupil)

            let brow = CALayer()
            brow.bounds = CGRect(x: 0, y: 0, width: 0.75 * u, height: 0.2 * u)
            brow.position = CGPoint(x: side * 0.48 * u, y: -0.58 * u)
            brow.backgroundColor = UIColor(red: 0.1, green: 0.06, blue: 0.05, alpha: 1).cgColor
            brow.cornerRadius = 0.08 * u
            head.addSublayer(brow)
            brows.append(brow)
        }
        // Nose ridge.
        let nose = UIBezierPath()
        nose.move(to: CGPoint(x: 0, y: -0.3 * u))
        nose.addLine(to: CGPoint(x: 0.22 * u, y: 0.2 * u))
        nose.addLine(to: CGPoint(x: -0.22 * u, y: 0.2 * u))
        nose.close()
        head.addSublayer(gradientShape(nose.cgPath, colors: [UIColor(red: 0.45, green: 0.36, blue: 0.32, alpha: 1), UIColor(red: 0.2, green: 0.14, blue: 0.12, alpha: 1)], in: hb, vertical: true))

        // Jaw: slab with teeth; drops to reveal the fire.
        jaw.bounds = CGRect(x: -1 * u, y: 0, width: 2 * u, height: 1 * u)
        jaw.anchorPoint = CGPoint(x: 0.5, y: 0)
        jaw.position = CGPoint(x: 0, y: 0.42 * u)
        let slab = UIBezierPath()
        slab.move(to: CGPoint(x: -0.85 * u, y: 0))
        slab.addLine(to: CGPoint(x: 0.85 * u, y: 0))
        slab.addCurve(to: CGPoint(x: 0, y: 0.75 * u), controlPoint1: CGPoint(x: 0.9 * u, y: 0.5 * u), controlPoint2: CGPoint(x: 0.5 * u, y: 0.75 * u))
        slab.addCurve(to: CGPoint(x: -0.85 * u, y: 0), controlPoint1: CGPoint(x: -0.5 * u, y: 0.75 * u), controlPoint2: CGPoint(x: -0.9 * u, y: 0.5 * u))
        slab.close()
        jaw.addSublayer(gradientShape(slab.cgPath, colors: [UIColor(red: 0.32, green: 0.25, blue: 0.22, alpha: 1), UIColor(red: 0.1, green: 0.07, blue: 0.06, alpha: 1)], in: jaw.bounds, vertical: true))
        let teeth = CAReplicatorLayer()
        teeth.frame = jaw.bounds
        let tooth = CAShapeLayer()
        let tp = UIBezierPath()
        tp.move(to: CGPoint(x: -0.62 * u, y: 0.02 * u)); tp.addLine(to: CGPoint(x: -0.52 * u, y: -0.2 * u)); tp.addLine(to: CGPoint(x: -0.42 * u, y: 0.02 * u)); tp.close()
        tooth.path = tp.cgPath
        tooth.fillColor = UIColor(red: 0.95, green: 0.88, blue: 0.7, alpha: 1).cgColor
        teeth.addSublayer(tooth)
        teeth.instanceCount = 4
        teeth.instanceTransform = CATransform3DMakeTranslation(0.34 * u, 0, 0)
        teeth.bounds.origin = jaw.bounds.origin
        jaw.addSublayer(teeth)
        head.addSublayer(jaw)

        // Sparks spit from the mouth while it talks.
        mouthSparks.emitterPosition = CGPoint(x: 0, y: 0.6 * u)
        mouthSparks.emitterShape = .point
        mouthSparks.renderMode = .additive
        let s = spark()
        s.emissionLongitude = .pi / 2
        s.emissionRange = 0.9
        s.velocity = 160
        s.yAcceleration = 220
        s.birthRate = 60
        mouthSparks.emitterCells = [s]
        mouthSparks.birthRate = 0
        head.addSublayer(mouthSparks)
    }

    private func gradientShape(_ path: CGPath, colors: [UIColor], in rect: CGRect, vertical: Bool = false) -> CALayer {
        let g = CAGradientLayer()
        g.frame = rect
        g.colors = colors.map(\.cgColor)
        g.startPoint = vertical ? CGPoint(x: 0.4, y: 0.2) : CGPoint(x: 0.3, y: 0.2)
        g.endPoint = vertical ? CGPoint(x: 0.6, y: 0.9) : CGPoint(x: 0.8, y: 1)
        let mask = CAShapeLayer()
        mask.frame = CGRect(origin: .zero, size: rect.size)
        var t = CGAffineTransform(translationX: -rect.minX, y: -rect.minY)
        mask.path = path.copy(using: &t)
        g.mask = mask
        let outline = CAShapeLayer()
        outline.path = mask.path
        outline.fillColor = nil
        outline.strokeColor = UIColor.black.withAlphaComponent(0.5).cgColor
        outline.lineWidth = 2
        let host = CALayer()
        host.frame = rect
        g.frame = CGRect(origin: .zero, size: rect.size)
        host.addSublayer(g)
        host.addSublayer(outline)
        return host
    }

    private func addCrack(to parent: CALayer, points: [(CGFloat, CGFloat)], offset: CGPoint) {
        let path = UIBezierPath()
        for (i, p) in points.enumerated() {
            let pt = CGPoint(x: p.0 * u, y: p.1 * u)
            i == 0 ? path.move(to: pt) : path.addLine(to: pt)
        }
        let crack = CAShapeLayer()
        crack.path = path.cgPath
        crack.fillColor = nil
        crack.strokeColor = UIColor(red: 1, green: 0.55, blue: 0.1, alpha: 1).cgColor
        crack.lineWidth = 4
        crack.lineCap = .round
        crack.lineJoin = .round
        crack.lineDashPattern = [14, 5]
        crack.shadowColor = UIColor.orange.cgColor
        crack.shadowRadius = 7
        crack.shadowOpacity = 1
        crack.shadowOffset = .zero
        // Lava flowing along the crack.
        let flow = CABasicAnimation(keyPath: "lineDashPhase")
        flow.fromValue = 0
        flow.toValue = -38
        flow.duration = 0.9
        flow.repeatCount = .infinity
        crack.add(flow, forKey: "flow")
        parent.addSublayer(crack)
        cracks.append(crack)
    }

    private func wavePath(width: CGFloat, top: CGFloat, bottom: CGFloat, phase: CGFloat) -> CGPath {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: -10, y: bottom))
        var x: CGFloat = -10
        p.addLine(to: CGPoint(x: x, y: top))
        while x <= width + 10 {
            p.addLine(to: CGPoint(x: x, y: top + sin(x / 38 + phase) * 7 + sin(x / 17 + phase * 1.7) * 3))
            x += 10
        }
        p.addLine(to: CGPoint(x: width + 10, y: bottom))
        p.close()
        return p.cgPath
    }

    private static let dot: CGImage = {
        let size: CGFloat = 24
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
            ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: size / 2, y: size / 2), startRadius: 0,
                                             endCenter: CGPoint(x: size / 2, y: size / 2), endRadius: size / 2, options: [])
        }.cgImage!
    }()

    private func ember() -> CAEmitterCell {
        let c = CAEmitterCell()
        c.contents = Self.dot
        c.birthRate = 28
        c.lifetime = 4.5
        c.lifetimeRange = 1.5
        c.velocity = 70
        c.velocityRange = 40
        c.emissionLongitude = -.pi / 2
        c.emissionRange = 0.5
        c.yAcceleration = -15
        c.xAcceleration = 6
        c.scale = 0.35
        c.scaleRange = 0.25
        c.scaleSpeed = -0.06
        c.alphaSpeed = -0.2
        c.color = UIColor(red: 1, green: 0.55, blue: 0.15, alpha: 1).cgColor
        c.greenRange = 0.2
        return c
    }

    private func spark() -> CAEmitterCell {
        let c = CAEmitterCell()
        c.contents = Self.dot
        c.birthRate = 8
        c.lifetime = 1.4
        c.velocity = 220
        c.velocityRange = 80
        c.emissionLongitude = -.pi / 2
        c.emissionRange = 0.35
        c.yAcceleration = 160
        c.scale = 0.18
        c.alphaSpeed = -0.6
        c.color = UIColor(red: 1, green: 0.9, blue: 0.5, alpha: 1).cgColor
        return c
    }

    private func smoke() -> CAEmitterCell {
        let c = CAEmitterCell()
        c.contents = Self.dot
        c.birthRate = 3
        c.lifetime = 7
        c.velocity = 30
        c.emissionLongitude = -.pi / 2
        c.emissionRange = 0.4
        c.scale = 3
        c.scaleSpeed = 0.6
        c.alphaSpeed = -0.03
        c.color = UIColor(white: 0.1, alpha: 0.18).cgColor
        c.spin = 0.2
        c.spinRange = 0.4
        return c
    }

    // MARK: - Per frame

    @objc private func tick() {
        guard let brain else { return }
        let t = CACurrentMediaTime()
        let p = brain.pose(at: t)
        let u = self.u

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        root.setAffineTransform(CGAffineTransform(translationX: p.shake.x * 10 + CGFloat(p.relent) * bounds.width * 0.42,
                                                  y: p.shake.y * 8 - p.stomp * 30 - p.lean * 10))
        head.setAffineTransform(CGAffineTransform(translationX: 0, y: p.nod * 10 + sin(t * 1.4) * 3)
            .rotated(by: p.tilt)
            .scaledBy(x: 1 + p.poke * 0.08 - p.mouth * 0.02, y: 1 - p.poke * 0.08 + p.mouth * 0.04))
        jaw.setAffineTransform(CGAffineTransform(translationX: p.smirk * 4, y: p.mouth * 0.5 * u).rotated(by: p.smirk * 0.06))
        mouthGlow.setAffineTransform(CGAffineTransform(translationX: 0, y: p.mouth * 0.2 * u).scaledBy(x: 1, y: 0.4 + p.mouth * 1.2))
        mouthSparks.birthRate = Float(max(0, p.mouth - 0.25) * 2.5)
        mouthSparks.emitterPosition = CGPoint(x: 0, y: 0.6 * u + p.mouth * 0.4 * u)

        let open = 1 - max(p.blink, p.lid * 0.6)
        for (i, eye) in eyes.enumerated() {
            eye.setAffineTransform(CGAffineTransform(scaleX: 1, y: max(0.05, open)))
            eye.shadowRadius = 8 + p.anger * 14
            pupils[i].position = CGPoint(x: p.look.x * 0.16 * u, y: p.look.y * 0.05 * u)
        }
        for (i, brow) in brows.enumerated() {
            let side: CGFloat = i == 0 ? -1 : 1
            brow.setAffineTransform(CGAffineTransform(translationX: 0, y: -(p.lean * 0.12 + p.think * 0.1 - p.anger * 0.05) * u)
                .rotated(by: side * (p.anger * 0.5 - 0.05) - (side > 0 ? p.think * 0.3 : 0)))
        }
        let heat = Float(0.5 + p.anger * 0.5 + p.stomp * 0.5)
        for crack in cracks {
            crack.shadowRadius = 4 + CGFloat(heat) * 8
            crack.opacity = 0.6 + heat * 0.4
        }
        embers.birthRate = 1 + Float(p.stomp) * 8 + Float(p.relent) * 0.5

        CATransaction.commit()

        // Outburst: additive shake keyframes on the whole rig.
        if brain.outburstAt != lastOutburst, t - brain.outburstAt < 0.3 {
            lastOutburst = brain.outburstAt
            let shake = CAKeyframeAnimation(keyPath: "position")
            shake.isAdditive = true
            shake.values = (0..<12).map { i -> NSValue in
                let k = CGFloat(12 - i) * 1.6
                return NSValue(cgPoint: CGPoint(x: CGFloat.random(in: -k...k), y: CGFloat.random(in: -k...k)))
            } + [NSValue(cgPoint: .zero)]
            shake.duration = 0.6
            layer.add(shake, forKey: "shake")
        }

        // Portcullis: a spring animation each time it changes state.
        let shouldOpen = p.relent > 0.05
        if shouldOpen != gateOpen {
            gateOpen = shouldOpen
            let spring = CASpringAnimation(keyPath: "position.y")
            spring.fromValue = portcullis.presentation()?.position.y ?? portcullis.position.y
            let target = shouldOpen ? portcullisHome - portcullis.bounds.height * 0.88 : portcullisHome
            spring.toValue = target
            spring.damping = shouldOpen ? 9 : 14
            spring.stiffness = shouldOpen ? 40 : 160
            spring.mass = 1.2
            spring.duration = spring.settlingDuration
            portcullis.position.y = target
            portcullis.add(spring, forKey: "gate")
            let glow = CABasicAnimation(keyPath: "opacity")
            glow.toValue = shouldOpen ? 1 : 0
            glow.duration = shouldOpen ? 1.2 : 0.3
            glow.fillMode = .forwards
            exitGlow.opacity = shouldOpen ? 1 : 0
            exitGlow.add(glow, forKey: "glow")
        }
    }
}
