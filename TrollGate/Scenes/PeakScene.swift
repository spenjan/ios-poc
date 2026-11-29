import SpriteKit
import SwiftUI

/// Scene 3: SpriteKit. A node-hierarchy rig (body → head → eyes/jaw), crop-node eyelids,
/// particle emitters for snow and frosty breath, a physics-jointed sign swinging on chains,
/// physics icicles shaken loose by stomps, SKActions for camera shake, and a live-updated
/// aurora path.
struct PeakSceneView: UIViewRepresentable {
    let brain: TrollBrain
    let active: Bool

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.preferredFramesPerSecond = 120
        view.ignoresSiblingOrder = true
        view.isUserInteractionEnabled = false
        let scene = PeakScene(size: CGSize(width: 400, height: 860))
        scene.brain = brain
        scene.scaleMode = .resizeFill
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ view: SKView, context: Context) {
        view.isPaused = !active
    }
}

final class PeakScene: SKScene {
    weak var brain: TrollBrain?

    private let cam = SKCameraNode()
    private let world = SKNode()
    private var built = false
    private var auroras: [SKShapeNode] = []

    // Troll rig.
    private let troll = SKNode()
    private let body = SKNode()
    private let head = SKNode()
    private let jaw = SKNode()
    private let mouthHole = SKShapeNode()
    private var pupils: [SKNode] = []
    private var lids: [SKNode] = []
    private var brows: [SKNode] = []
    private var arms: [SKNode] = []
    private let breath = SKEmitterNode()

    // Gate.
    private let pole = SKNode()
    private var sign: SKNode?

    private var lastOutburst: CFTimeInterval = -1
    private var lastPoke: CFTimeInterval = -1
    private var groundY: CGFloat = 0

    private lazy var dot = SKTexture(image: Self.softDot(size: 32))

    override func didChangeSize(_ oldSize: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        if built {
            removeAllChildren()
            world.removeAllChildren()
            troll.removeAllChildren(); body.removeAllChildren(); head.removeAllChildren(); jaw.removeAllChildren()
            pole.removeAllChildren()
            pupils.removeAll(); lids.removeAll(); brows.removeAll(); arms.removeAll(); auroras.removeAll()
            physicsWorld.removeAllJoints()
        }
        build()
    }

    override func didMove(to view: SKView) {
        if !built { build() }
    }

    // MARK: - Build

    private func build() {
        built = true
        let w = size.width, h = size.height
        backgroundColor = UIColor(red: 0.03, green: 0.05, blue: 0.14, alpha: 1)
        physicsWorld.gravity = CGVector(dx: 0, dy: -6)
        addChild(world)
        cam.position = CGPoint(x: w / 2, y: h / 2)
        addChild(cam)
        camera = cam
        groundY = h * 0.2

        // Sky gradient.
        let sky = SKSpriteNode(texture: SKTexture(image: Self.gradient(size: CGSize(width: 4, height: 256), colors: [
            UIColor(red: 0.02, green: 0.03, blue: 0.12, alpha: 1), UIColor(red: 0.08, green: 0.16, blue: 0.32, alpha: 1),
            UIColor(red: 0.3, green: 0.45, blue: 0.6, alpha: 1)])))
        sky.size = CGSize(width: w + 80, height: h + 80)
        sky.position = CGPoint(x: w / 2, y: h / 2)
        sky.zPosition = -100
        world.addChild(sky)

        // Stars.
        for i in 0..<70 {
            let s = SKSpriteNode(texture: dot)
            s.size = CGSize(width: 3, height: 3)
            s.position = CGPoint(x: Noise.hash(Double(i) * 3.3) * w, y: h * 0.45 + Noise.hash(Double(i) * 7.1) * h * 0.55)
            s.zPosition = -99
            s.alpha = 0.6
            s.run(.repeatForever(.sequence([.fadeAlpha(to: 0.15, duration: 0.6 + Noise.hash(Double(i)) * 1.5),
                                            .fadeAlpha(to: 0.9, duration: 0.6 + Noise.hash(Double(i) * 2) * 1.5)])))
            world.addChild(s)
        }

        // Aurora ribbons (paths rebuilt every frame in update).
        for i in 0..<3 {
            let a = SKShapeNode()
            a.strokeColor = [UIColor(red: 0.3, green: 1, blue: 0.6, alpha: 0.35), UIColor(red: 0.4, green: 0.8, blue: 1, alpha: 0.25),
                             UIColor(red: 0.8, green: 0.4, blue: 1, alpha: 0.2)][i]
            a.lineWidth = 26 - CGFloat(i) * 6
            a.glowWidth = 10
            a.blendMode = .add
            a.zPosition = -98
            a.lineCap = .round
            world.addChild(a)
            auroras.append(a)
        }

        // Mountains.
        for layer in 0..<2 {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -40, y: 0))
            var x: CGFloat = -40
            let base = h * (layer == 0 ? 0.42 : 0.3)
            while x <= w + 40 {
                let n = Noise.value(Double(x) / (layer == 0 ? 90 : 140), seed: Double(layer) * 4 + 1)
                let peak = pow(n, 1.6) * Double(h) * (layer == 0 ? 0.32 : 0.22)
                path.addLine(to: CGPoint(x: x, y: base + peak))
                x += 14
            }
            path.addLine(to: CGPoint(x: w + 40, y: 0))
            path.closeSubpath()
            let m = SKShapeNode(path: path)
            m.fillColor = layer == 0 ? UIColor(red: 0.42, green: 0.52, blue: 0.68, alpha: 1) : UIColor(red: 0.62, green: 0.72, blue: 0.86, alpha: 1)
            m.strokeColor = UIColor.white.withAlphaComponent(0.6)
            m.lineWidth = 2
            m.zPosition = -90 + CGFloat(layer)
            world.addChild(m)
        }

        // Far snow, behind the troll.
        world.addChild(snow(birthRate: 60, scale: 0.12, speed: 50, z: -80))

        // Ground ledge with a physics edge for falling icicles.
        let ground = SKShapeNode(rect: CGRect(x: -60, y: -60, width: w + 120, height: groundY + 60), cornerRadius: 0)
        ground.fillColor = UIColor(red: 0.9, green: 0.95, blue: 1, alpha: 1)
        ground.strokeColor = .clear
        ground.zPosition = 5
        world.addChild(ground)
        let drift = SKShapeNode(ellipseOf: CGSize(width: w * 1.4, height: 60))
        drift.position = CGPoint(x: w / 2, y: groundY)
        drift.fillColor = .white
        drift.strokeColor = .clear
        drift.zPosition = 5
        world.addChild(drift)
        let edge = SKNode()
        edge.physicsBody = SKPhysicsBody(edgeFrom: CGPoint(x: -100, y: groundY + 6), to: CGPoint(x: w + 100, y: groundY + 6))
        world.addChild(edge)

        buildTroll(w: w, h: h)
        buildGate(w: w, h: h)

        // Near snow, in front of everything.
        world.addChild(snow(birthRate: 35, scale: 0.3, speed: 90, z: 50))
    }

    private func snow(birthRate: CGFloat, scale: CGFloat, speed: CGFloat, z: CGFloat) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = dot
        e.particleBirthRate = birthRate
        e.particleLifetime = 14
        e.particlePositionRange = CGVector(dx: size.width * 1.6, dy: 0)
        e.position = CGPoint(x: size.width / 2, y: size.height + 20)
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = 0.4
        e.particleSpeed = speed
        e.particleSpeedRange = speed * 0.5
        e.particleScale = scale
        e.particleScaleRange = scale * 0.6
        e.particleAlpha = 0.85
        e.particleAlphaRange = 0.2
        e.particleColor = .white
        e.particleColorBlendFactor = 1
        e.zPosition = z
        e.advanceSimulationTime(14)
        e.name = "snow"
        return e
    }

    private func shape(_ path: CGPath, fill: UIColor, stroke: UIColor = .clear, line: CGFloat = 0, z: CGFloat = 0) -> SKShapeNode {
        let n = SKShapeNode(path: path)
        n.fillColor = fill
        n.strokeColor = stroke
        n.lineWidth = line
        n.zPosition = z
        n.isAntialiased = true
        return n
    }

    private func buildTroll(w: CGFloat, h: CGFloat) {
        let u = w * 0.17 // rig unit
        troll.position = CGPoint(x: w * 0.56, y: groundY + 10)
        troll.zPosition = 10
        world.addChild(troll)
        troll.addChild(body)

        let fur = UIColor(red: 0.88, green: 0.93, blue: 1, alpha: 1)
        let furShade = UIColor(red: 0.62, green: 0.72, blue: 0.88, alpha: 1)
        let skin = UIColor(red: 0.45, green: 0.6, blue: 0.78, alpha: 1)
        let skinDark = UIColor(red: 0.25, green: 0.36, blue: 0.55, alpha: 1)

        // Body: shaggy blob with a ring of fur tufts that sway out of phase.
        let torso = shape(CGPath(ellipseIn: CGRect(x: -2.2 * u, y: 0, width: 4.4 * u, height: 4.2 * u), transform: nil), fill: fur, stroke: furShade, line: 3)
        body.addChild(torso)
        for i in 0..<22 {
            let a = Double(i) / 22 * .pi * 2
            let tuft = SKShapeNode(path: Self.tuftPath(size: u * 0.55))
            tuft.fillColor = i % 2 == 0 ? fur : furShade
            tuft.strokeColor = .clear
            tuft.position = CGPoint(x: cos(a) * 2.1 * u, y: 2.1 * u + sin(a) * 2.05 * u)
            tuft.zRotation = CGFloat(a) - .pi / 2
            tuft.zPosition = -1
            tuft.run(.repeatForever(.sequence([.rotate(byAngle: 0.18, duration: 0.9 + Noise.hash(Double(i)) * 0.6),
                                               .rotate(byAngle: -0.18, duration: 0.9 + Noise.hash(Double(i) * 3) * 0.6)])))
            body.addChild(tuft)
        }
        let belly = shape(CGPath(ellipseIn: CGRect(x: -1.2 * u, y: 0.4 * u, width: 2.4 * u, height: 2.4 * u), transform: nil), fill: furShade.withAlphaComponent(0.5), z: 1)
        body.addChild(belly)

        // Arms with big fists.
        for side in [-1.0, 1.0] {
            let arm = SKNode()
            arm.position = CGPoint(x: side * 1.9 * u, y: 3.0 * u)
            arm.zPosition = 2
            let limb = shape(CGPath(roundedRect: CGRect(x: -0.45 * u, y: -2.6 * u, width: 0.9 * u, height: 2.8 * u), cornerWidth: 0.45 * u, cornerHeight: 0.45 * u, transform: nil),
                             fill: fur, stroke: furShade, line: 2)
            arm.addChild(limb)
            let fist = shape(CGPath(ellipseIn: CGRect(x: -0.6 * u, y: -3.2 * u, width: 1.2 * u, height: 1.0 * u), transform: nil), fill: skin, stroke: skinDark, line: 2, z: 1)
            arm.addChild(fist)
            body.addChild(arm)
            arms.append(arm)
        }

        // Head.
        head.position = CGPoint(x: 0, y: 4.0 * u)
        head.zPosition = 3
        body.addChild(head)
        for side in [-1.0, 1.0] {
            let horn = CGMutablePath()
            horn.move(to: CGPoint(x: side * 0.7 * u, y: 1.0 * u))
            horn.addQuadCurve(to: CGPoint(x: side * 1.9 * u, y: 2.4 * u), control: CGPoint(x: side * 1.9 * u, y: 1.0 * u))
            horn.addQuadCurve(to: CGPoint(x: side * 1.15 * u, y: 0.8 * u), control: CGPoint(x: side * 1.5 * u, y: 1.4 * u))
            horn.closeSubpath()
            head.addChild(shape(horn, fill: UIColor(red: 0.75, green: 0.9, blue: 1, alpha: 1), stroke: UIColor(red: 0.4, green: 0.6, blue: 0.85, alpha: 1), line: 2, z: -1))
        }
        let skull = shape(CGPath(ellipseIn: CGRect(x: -1.55 * u, y: -1.1 * u, width: 3.1 * u, height: 2.7 * u), transform: nil), fill: fur, stroke: furShade, line: 3)
        head.addChild(skull)
        let face = shape(CGPath(ellipseIn: CGRect(x: -1.1 * u, y: -0.9 * u, width: 2.2 * u, height: 1.9 * u), transform: nil), fill: skin, stroke: skinDark, line: 2, z: 1)
        head.addChild(face)

        // Eyes: crop nodes clip pupil and eyelid to the eye shape.
        for side in [-1.0, 1.0] {
            let eyeRect = CGRect(x: -0.32 * u, y: -0.24 * u, width: 0.64 * u, height: 0.48 * u)
            let crop = SKCropNode()
            let mask = SKShapeNode(path: CGPath(ellipseIn: eyeRect, transform: nil))
            mask.fillColor = .white
            mask.strokeColor = .clear
            crop.maskNode = mask
            crop.position = CGPoint(x: side * 0.45 * u, y: 0.35 * u)
            crop.zPosition = 2
            crop.addChild(shape(CGPath(ellipseIn: eyeRect, transform: nil), fill: UIColor(red: 1, green: 0.98, blue: 0.9, alpha: 1)))
            let pupil = SKNode()
            pupil.addChild(shape(CGPath(ellipseIn: CGRect(x: -0.16 * u, y: -0.16 * u, width: 0.32 * u, height: 0.32 * u), transform: nil),
                                 fill: UIColor(red: 0.2, green: 0.6, blue: 0.95, alpha: 1), z: 1))
            pupil.addChild(shape(CGPath(ellipseIn: CGRect(x: -0.08 * u, y: -0.08 * u, width: 0.16 * u, height: 0.16 * u), transform: nil), fill: .black, z: 2))
            pupil.addChild(shape(CGPath(ellipseIn: CGRect(x: -0.1 * u, y: 0.02 * u, width: 0.06 * u, height: 0.06 * u), transform: nil), fill: .white, z: 3))
            crop.addChild(pupil)
            let lid = shape(CGPath(rect: CGRect(x: -0.5 * u, y: 0, width: 1.0 * u, height: 0.6 * u), transform: nil), fill: skin, stroke: skinDark, line: 3, z: 4)
            crop.addChild(lid)
            head.addChild(crop)
            pupils.append(pupil)
            lids.append(lid)

            let brow = shape(CGPath(roundedRect: CGRect(x: -0.4 * u, y: -0.08 * u, width: 0.8 * u, height: 0.16 * u), cornerWidth: 0.08 * u, cornerHeight: 0.08 * u, transform: nil),
                             fill: UIColor(red: 0.95, green: 0.98, blue: 1, alpha: 1), stroke: furShade, line: 2, z: 5)
            brow.position = CGPoint(x: side * 0.45 * u, y: 0.72 * u)
            head.addChild(brow)
            brows.append(brow)
        }

        // Nose.
        head.addChild(shape(CGPath(ellipseIn: CGRect(x: -0.28 * u, y: -0.25 * u, width: 0.56 * u, height: 0.45 * u), transform: nil),
                            fill: UIColor(red: 0.35, green: 0.48, blue: 0.7, alpha: 1), stroke: skinDark, line: 2, z: 6))

        // Mouth: a dark hole that grows, and a jaw with fangs that drops.
        mouthHole.path = CGPath(ellipseIn: CGRect(x: -0.55 * u, y: -0.35 * u, width: 1.1 * u, height: 0.7 * u), transform: nil)
        mouthHole.fillColor = UIColor(red: 0.12, green: 0.05, blue: 0.15, alpha: 1)
        mouthHole.strokeColor = skinDark
        mouthHole.lineWidth = 2
        mouthHole.position = CGPoint(x: 0, y: -0.5 * u)
        mouthHole.zPosition = 3
        head.addChild(mouthHole)
        jaw.position = CGPoint(x: 0, y: -0.55 * u)
        jaw.zPosition = 4
        let jawPath = CGMutablePath()
        jawPath.move(to: CGPoint(x: -0.7 * u, y: 0))
        jawPath.addQuadCurve(to: CGPoint(x: 0.7 * u, y: 0), control: CGPoint(x: 0, y: -0.9 * u))
        jawPath.closeSubpath()
        jaw.addChild(shape(jawPath, fill: skin, stroke: skinDark, line: 2))
        for side in [-1.0, 1.0] {
            let fang = CGMutablePath()
            fang.move(to: CGPoint(x: side * 0.32 * u - 0.09 * u, y: -0.02 * u))
            fang.addLine(to: CGPoint(x: side * 0.34 * u, y: 0.35 * u))
            fang.addLine(to: CGPoint(x: side * 0.32 * u + 0.09 * u, y: -0.02 * u))
            fang.closeSubpath()
            jaw.addChild(shape(fang, fill: .white, stroke: UIColor(white: 0.7, alpha: 1), line: 1, z: 1))
        }
        head.addChild(jaw)

        // Frosty breath puffs from the mouth while it talks.
        breath.particleTexture = dot
        breath.particleBirthRate = 0
        breath.particleLifetime = 1.6
        breath.emissionAngle = -.pi / 2 - 0.3
        breath.emissionAngleRange = 0.6
        breath.particleSpeed = 60
        breath.particleSpeedRange = 30
        breath.particleScale = 0.6
        breath.particleScaleSpeed = 1.1
        breath.particleAlpha = 0.5
        breath.particleAlphaSpeed = -0.35
        breath.particleColor = UIColor(red: 0.9, green: 0.95, blue: 1, alpha: 1)
        breath.particleColorBlendFactor = 1
        breath.position = CGPoint(x: 0, y: -0.7 * u)
        breath.zPosition = 20
        breath.targetNode = world
        head.addChild(breath)
    }

    private func buildGate(w: CGFloat, h: CGFloat) {
        let postX = w * 0.1
        let poleY = groundY + h * 0.12
        let post = shape(CGPath(rect: CGRect(x: postX - 8, y: groundY - 10, width: 16, height: poleY - groundY + 22), transform: nil),
                         fill: UIColor(red: 0.35, green: 0.22, blue: 0.12, alpha: 1), z: 30)
        world.addChild(post)

        pole.position = CGPoint(x: postX, y: poleY)
        pole.zPosition = 31
        world.addChild(pole)
        let length = w * 0.82
        let bar = SKSpriteNode(texture: SKTexture(image: Self.stripes(size: CGSize(width: 256, height: 16))))
        bar.anchorPoint = CGPoint(x: 0, y: 0.5)
        bar.size = CGSize(width: length, height: 14)
        pole.addChild(bar)
        pole.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: length, height: 14), center: CGPoint(x: length / 2, y: 0))
        pole.physicsBody?.isDynamic = false

        // Sign on two chains, built from pinned physics links.
        let signNode = SKSpriteNode(texture: SKTexture(image: Self.signImage()))
        signNode.size = CGSize(width: 150, height: 56)
        let anchorX = postX + length * 0.55
        let linkCount = 4
        let linkH: CGFloat = 12
        signNode.position = CGPoint(x: anchorX, y: poleY - CGFloat(linkCount) * linkH - 30)
        signNode.zPosition = 32
        signNode.physicsBody = SKPhysicsBody(rectangleOf: signNode.size)
        signNode.physicsBody?.mass = 0.6
        signNode.physicsBody?.angularDamping = 0.6
        signNode.physicsBody?.linearDamping = 0.3
        signNode.physicsBody?.collisionBitMask = 0
        world.addChild(signNode)
        sign = signNode

        for dx in [-55.0, 55.0] {
            var previous: SKNode = pole
            var anchorPoint = CGPoint(x: anchorX + dx, y: poleY)
            for i in 0..<linkCount {
                let link = SKShapeNode(rectOf: CGSize(width: 5, height: linkH), cornerRadius: 2.5)
                link.fillColor = UIColor(white: 0.55, alpha: 1)
                link.strokeColor = UIColor(white: 0.3, alpha: 1)
                link.position = CGPoint(x: anchorX + dx, y: poleY - linkH / 2 - CGFloat(i) * linkH)
                link.zPosition = 31.5
                link.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: 5, height: linkH))
                link.physicsBody?.mass = 0.05
                link.physicsBody?.collisionBitMask = 0
                link.physicsBody?.linearDamping = 0.4
                world.addChild(link)
                physicsWorld.add(SKPhysicsJointPin.joint(withBodyA: previous.physicsBody!, bodyB: link.physicsBody!, anchor: anchorPoint))
                previous = link
                anchorPoint = CGPoint(x: anchorX + dx, y: poleY - CGFloat(i + 1) * linkH)
            }
            physicsWorld.add(SKPhysicsJointPin.joint(withBodyA: previous.physicsBody!, bodyB: signNode.physicsBody!,
                                                     anchor: CGPoint(x: anchorX + dx, y: signNode.position.y + 28)))
        }
    }

    // MARK: - Per frame

    override func update(_ currentTime: TimeInterval) {
        guard let brain, built else { return }
        let t = CACurrentMediaTime()
        let p = brain.pose(at: t)
        let u = size.width * 0.17

        // Aurora ribbons.
        for (i, a) in auroras.enumerated() {
            let path = CGMutablePath()
            let baseY = size.height * (0.78 - CGFloat(i) * 0.05)
            var x: CGFloat = -30
            path.move(to: CGPoint(x: x, y: baseY))
            while x <= size.width + 30 {
                let y = baseY + sin(Double(x) * 0.012 + t * (0.5 + Double(i) * 0.2)) * 40 + Noise.signed(Double(x) * 0.006 + t * 0.15, seed: Double(i)) * 50
                path.addLine(to: CGPoint(x: x, y: y))
                x += 12
            }
            a.path = path
            a.alpha = 0.7 + 0.3 * sin(t * 0.7 + Double(i))
        }

        // Wind gusts push the snow and the sign.
        let gust = Noise.signed(t * 0.3, seed: 11)
        world.enumerateChildNodes(withName: "snow") { node, _ in
            (node as? SKEmitterNode)?.xAcceleration = CGFloat(gust * 40)
        }
        sign?.physicsBody?.applyForce(CGVector(dx: gust * 6, dy: 0))

        // Rig.
        body.yScale = 1 + CGFloat(p.breathe) * 0.025
        body.xScale = 1 - CGFloat(p.breathe) * 0.012
        troll.position.x = size.width * 0.56 + CGFloat(sin(t * 0.6)) * 8 + CGFloat(p.relent) * size.width * 0.3
        troll.position.y = groundY + 10 - CGFloat(p.stomp) * 0 + CGFloat(p.lean) * 6
        head.zRotation = CGFloat(-p.tilt)
        head.position = CGPoint(x: 0, y: 4.0 * u + CGFloat(p.nod) * -8 + CGFloat(p.lean) * 10)
        head.setScale(1 + CGFloat(p.poke) * 0.06)
        for (i, pupil) in pupils.enumerated() {
            pupil.position = CGPoint(x: p.look.x * 0.14 * u + (i == 0 ? 0.02 : -0.02) * u, y: -p.look.y * 0.1 * u)
        }
        let lidDown = max(p.blink, p.lid)
        for lid in lids { lid.position.y = 0.24 * u - CGFloat(lidDown) * 0.5 * u }
        for (i, brow) in brows.enumerated() {
            let side: CGFloat = i == 0 ? -1 : 1
            brow.zRotation = side * CGFloat(p.anger * 0.45 - 0.1 - p.think * (side > 0 ? 0.3 : 0))
            brow.position.y = 0.72 * u + CGFloat(p.lean * 0.12 + p.think * 0.1 - p.anger * 0.05) * u
        }
        mouthHole.yScale = 0.25 + CGFloat(p.mouth) * 1.3
        mouthHole.xScale = 1 + CGFloat(p.smirk) * 0.1
        jaw.position.y = -0.55 * u - CGFloat(p.mouth) * 0.45 * u
        jaw.zRotation = CGFloat(p.smirk) * 0.06
        breath.particleBirthRate = CGFloat(p.mouth) * 60

        // Arms swing; fists rise during an outburst.
        for (i, arm) in arms.enumerated() {
            let side: CGFloat = i == 0 ? -1 : 1
            let swing = sin(t * 1.2 + Double(i) * .pi) * 0.06
            arm.zRotation = side * CGFloat(-0.15 - p.stomp * 1.6 - p.think * (side > 0 ? 1.4 : 0) - p.speak * p.mouth * 0.25) + CGFloat(swing)
        }

        // Gate pole lifts when the troll relents.
        pole.zRotation = CGFloat(p.relent) * 1.35

        // Outburst: camera shake, snow burst, icicles.
        if brain.outburstAt != lastOutburst, t - brain.outburstAt < 0.2 {
            lastOutburst = brain.outburstAt
            stomp()
        }
        if brain.pokeAt != lastPoke, t - brain.pokeAt < 0.2 {
            lastPoke = brain.pokeAt
            cam.run(shake(amplitude: 6, count: 6))
            sign?.physicsBody?.applyAngularImpulse(0.4)
        }
    }

    private func stomp() {
        cam.run(shake(amplitude: 16, count: 14))
        sign?.physicsBody?.applyImpulse(CGVector(dx: 40, dy: 30))

        let burst = SKEmitterNode()
        burst.particleTexture = dot
        burst.particleBirthRate = 900
        burst.numParticlesToEmit = 140
        burst.particleLifetime = 1.3
        burst.particlePositionRange = CGVector(dx: size.width * 0.5, dy: 4)
        burst.emissionAngle = .pi / 2
        burst.emissionAngleRange = 1.2
        burst.particleSpeed = 260
        burst.particleSpeedRange = 120
        burst.yAcceleration = -500
        burst.particleScale = 0.35
        burst.particleScaleRange = 0.2
        burst.particleAlphaSpeed = -0.7
        burst.particleColor = .white
        burst.particleColorBlendFactor = 1
        burst.position = CGPoint(x: troll.position.x, y: groundY + 12)
        burst.zPosition = 40
        world.addChild(burst)
        burst.run(.sequence([.wait(forDuration: 2), .removeFromParent()]))

        for i in 0..<7 {
            let len = CGFloat(22 + Noise.hash(Double(i) + CACurrentMediaTime()) * 30)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -6, y: len / 2))
            path.addLine(to: CGPoint(x: 6, y: len / 2))
            path.addLine(to: CGPoint(x: 0, y: -len / 2))
            path.closeSubpath()
            let ice = SKShapeNode(path: path)
            ice.fillColor = UIColor(red: 0.8, green: 0.93, blue: 1, alpha: 0.95)
            ice.strokeColor = UIColor(red: 0.5, green: 0.75, blue: 1, alpha: 1)
            ice.position = CGPoint(x: CGFloat.random(in: 30...(size.width - 30)), y: size.height + CGFloat(i) * 40)
            ice.zPosition = 45
            ice.physicsBody = SKPhysicsBody(polygonFrom: path)
            ice.physicsBody?.restitution = 0.35
            ice.physicsBody?.angularVelocity = CGFloat.random(in: -3...3)
            world.addChild(ice)
            ice.run(.sequence([.wait(forDuration: 2.5), .fadeOut(withDuration: 0.6), .removeFromParent()]))
        }
    }

    private func shake(amplitude: CGFloat, count: Int) -> SKAction {
        var actions: [SKAction] = []
        let home = CGPoint(x: size.width / 2, y: size.height / 2)
        for i in 0..<count {
            let k = amplitude * CGFloat(count - i) / CGFloat(count)
            actions.append(.move(to: CGPoint(x: home.x + .random(in: -k...k), y: home.y + .random(in: -k...k)), duration: 0.03))
        }
        actions.append(.move(to: home, duration: 0.05))
        return .sequence(actions)
    }

    // MARK: - Textures

    static func softDot(size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: size / 2, y: size / 2), startRadius: 0,
                                             endCenter: CGPoint(x: size / 2, y: size / 2), endRadius: size / 2, options: [])
        }
    }

    static func gradient(size: CGSize, colors: [UIColor]) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { ctx in
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: nil)!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }

    static func stripes(size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { ctx in
            for i in 0..<8 {
                (i % 2 == 0 ? UIColor(red: 0.85, green: 0.15, blue: 0.12, alpha: 1) : UIColor.white).setFill()
                ctx.fill(CGRect(x: CGFloat(i) * size.width / 8, y: 0, width: size.width / 8, height: size.height))
            }
        }
    }

    static func signImage() -> UIImage {
        let size = CGSize(width: 300, height: 112)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)
            UIColor(red: 0.45, green: 0.28, blue: 0.15, alpha: 1).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: 14).fill()
            UIColor(red: 0.3, green: 0.18, blue: 0.08, alpha: 1).setStroke()
            let border = UIBezierPath(roundedRect: rect, cornerRadius: 14)
            border.lineWidth = 6
            border.stroke()
            let text = "NO PASSAGE" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 44, weight: .black),
                .foregroundColor: UIColor(red: 1, green: 0.95, blue: 0.85, alpha: 1)]
            let ts = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: (size.width - ts.width) / 2, y: (size.height - ts.height) / 2), withAttributes: attrs)
        }
    }

    static func tuftPath(size: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -size * 0.5, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0, y: size), control: CGPoint(x: -size * 0.4, y: size * 0.6))
        p.addQuadCurve(to: CGPoint(x: size * 0.5, y: 0), control: CGPoint(x: size * 0.4, y: size * 0.6))
        p.closeSubpath()
        return p
    }
}
