import RealityKit
import SwiftUI
import UIKit

/// Scene 4: RealityKit, real 3D. The troll is built from primitive meshes with PBR materials,
/// lit by a moon light and a glowing swamp-gas point light, posed every frame from a
/// SceneEvents.Update subscription. Fireflies and bubbles are RealityKit particle emitters.
struct SwampScene: View {
    let brain: TrollBrain
    let active: Bool
    @State private var rig = SwampRig()

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            rig.build(into: content)
            rig.subscription = content.subscribe(to: SceneEvents.Update.self) { [weak rig, weak brain] _ in
                guard let rig, let brain, rig.active else { return }
                rig.animate(pose: brain.pose(at: CACurrentMediaTime()), brain: brain)
            }
        }
        .onChange(of: active, initial: true) { _, now in rig.active = now }
        .allowsHitTesting(false)
        .background(Color(red: 0.03, green: 0.06, blue: 0.08))
        .ignoresSafeArea()
    }
}

@MainActor
final class SwampRig {
    var active = false
    var subscription: EventSubscription?

    private let root = Entity()
    private let camera = PerspectiveCamera()
    private let troll = Entity()
    private let body = Entity()
    private let head = Entity()
    private let jaw = Entity()
    private var eyes: [Entity] = []
    private var pupils: [Entity] = []
    private var brows: [Entity] = []
    private var ears: [Entity] = []
    private var pads: [Entity] = []
    private var reeds: [Entity] = []
    private let gasLight = PointLight()
    private let moonLight = DirectionalLight()
    private let bubbles = Entity()
    private let splash = Entity()
    private var lastOutburst: CFTimeInterval = -1

    func build(into content: some RealityViewContentProtocol) {
        content.add(root)

        camera.camera.fieldOfViewInDegrees = 48
        root.addChild(camera)

        // Sky dome: inverted sphere with a painted gradient + moon.
        if let sky = try? TextureResource(image: Self.skyImage(), options: .init(semantic: .color)) {
            var m = UnlitMaterial()
            m.color = .init(tint: .white, texture: .init(sky))
            let dome = ModelEntity(mesh: .generateSphere(radius: 40), materials: [m])
            dome.scale = [-1, 1, 1]
            root.addChild(dome)
        }

        // Lights.
        moonLight.light.color = UIColor(red: 0.6, green: 0.7, blue: 1, alpha: 1)
        moonLight.light.intensity = 2200
        moonLight.look(at: .zero, from: [3, 6, 4], relativeTo: nil)
        root.addChild(moonLight)
        gasLight.light.color = UIColor(red: 0.4, green: 1, blue: 0.5, alpha: 1)
        gasLight.light.intensity = 9000
        gasLight.light.attenuationRadius = 6
        gasLight.position = [0, 0.2, 1.2]
        root.addChild(gasLight)
        let rim = PointLight()
        rim.light.color = UIColor(red: 1, green: 0.7, blue: 0.4, alpha: 1)
        rim.light.intensity = 5000
        rim.light.attenuationRadius = 8
        rim.position = [-2.5, 2.2, -1.5]
        root.addChild(rim)

        // Bog water: dark, glossy, slightly metallic so it catches the lights.
        var water = PhysicallyBasedMaterial()
        water.baseColor = .init(tint: UIColor(red: 0.02, green: 0.07, blue: 0.05, alpha: 1))
        water.roughness = 0.08
        water.metallic = 0.35
        let pond = ModelEntity(mesh: .generatePlane(width: 30, depth: 30), materials: [water])
        root.addChild(pond)

        // Lily pads and reeds.
        var padMat = PhysicallyBasedMaterial()
        padMat.baseColor = .init(tint: UIColor(red: 0.2, green: 0.5, blue: 0.15, alpha: 1))
        padMat.roughness = 0.6
        for i in 0..<9 {
            let pad = ModelEntity(mesh: .generateCylinder(height: 0.02, radius: 0.18 + Float(Noise.hash(Double(i))) * 0.12), materials: [padMat])
            let x = Float(Noise.hash(Double(i) * 3.1) * 5 - 2.5)
            let z = Float(Noise.hash(Double(i) * 5.7) * 3 - 0.5)
            pad.position = [x, 0.01, z]
            root.addChild(pad)
            pads.append(pad)
        }
        var reedMat = PhysicallyBasedMaterial()
        reedMat.baseColor = .init(tint: UIColor(red: 0.3, green: 0.35, blue: 0.12, alpha: 1))
        reedMat.roughness = 0.8
        var cattail = PhysicallyBasedMaterial()
        cattail.baseColor = .init(tint: UIColor(red: 0.35, green: 0.2, blue: 0.1, alpha: 1))
        for i in 0..<14 {
            let reed = Entity()
            let side: Float = i % 2 == 0 ? -1 : 1
            reed.position = [side * (1.1 + Float(Noise.hash(Double(i))) * 0.9), 0, Float(Noise.hash(Double(i) * 2.3)) * 1.6 - 1.4]
            let h = 0.8 + Float(Noise.hash(Double(i) * 7)) * 0.9
            let stalk = ModelEntity(mesh: .generateBox(width: 0.025, height: h, depth: 0.025), materials: [reedMat])
            stalk.position = [0, h / 2, 0]
            reed.addChild(stalk)
            let tail = ModelEntity(mesh: .generateBox(width: 0.06, height: 0.18, depth: 0.06, cornerRadius: 0.03), materials: [cattail])
            tail.position = [0, h, 0]
            reed.addChild(tail)
            root.addChild(reed)
            reeds.append(reed)
        }

        buildTroll()

        // Fireflies.
        var ff = ParticleEmitterComponent()
        ff.emitterShape = .box
        ff.emitterShapeSize = [6, 1.5, 3]
        ff.mainEmitter.birthRate = 14
        ff.mainEmitter.lifeSpan = 5
        ff.mainEmitter.size = 0.025
        ff.mainEmitter.color = .constant(.single(UIColor(red: 0.8, green: 1, blue: 0.4, alpha: 1)))
        ff.mainEmitter.blendMode = .additive
        ff.mainEmitter.noiseStrength = 0.3
        ff.mainEmitter.noiseScale = 1
        ff.mainEmitter.noiseAnimationSpeed = 0.4
        ff.mainEmitter.opacityCurve = .easeFadeIn
        ff.speed = 0.02
        let fireflies = Entity()
        fireflies.position = [0, 1.0, 0]
        fireflies.components.set(ff)
        root.addChild(fireflies)

        // Bubbles rising around the troll (more while it talks).
        var bb = ParticleEmitterComponent()
        bb.emitterShape = .plane
        bb.emitterShapeSize = [1.6, 0, 0.8]
        bb.mainEmitter.birthRate = 6
        bb.mainEmitter.lifeSpan = 1.2
        bb.mainEmitter.size = 0.03
        bb.mainEmitter.color = .constant(.single(UIColor(red: 0.7, green: 1, blue: 0.7, alpha: 0.7)))
        bb.mainEmitter.acceleration = [0, 0.2, 0]
        bb.speed = 0.1
        bb.birthDirection = .normal
        bubbles.position = [0, 0.02, 0.2]
        bubbles.components.set(bb)
        root.addChild(bubbles)

        // Splash burst for outbursts.
        var sp = ParticleEmitterComponent()
        sp.emitterShape = .sphere
        sp.emitterShapeSize = [0.6, 0.05, 0.6]
        sp.mainEmitter.birthRate = 0
        sp.burstCount = 220
        sp.mainEmitter.lifeSpan = 1.1
        sp.mainEmitter.size = 0.035
        sp.mainEmitter.color = .constant(.single(UIColor(red: 0.5, green: 0.8, blue: 0.6, alpha: 0.9)))
        sp.mainEmitter.acceleration = [0, -5, 0]
        sp.speed = 2.2
        sp.speedVariation = 0.8
        sp.birthDirection = .normal
        sp.isEmitting = false
        splash.position = [0, 0.05, 0.3]
        splash.components.set(sp)
        root.addChild(splash)
    }

    private func pbr(_ color: UIColor, roughness: Float = 0.7, clearcoat: Float = 0) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: color)
        m.roughness = .init(floatLiteral: roughness)
        m.clearcoat = .init(floatLiteral: clearcoat)
        return m
    }

    private func buildTroll() {
        let skin = pbr(UIColor(red: 0.26, green: 0.36, blue: 0.17, alpha: 1), roughness: 0.75, clearcoat: 0.12)
        let skinDark = pbr(UIColor(red: 0.18, green: 0.28, blue: 0.12, alpha: 1), roughness: 0.7)
        let moss = pbr(UIColor(red: 0.25, green: 0.38, blue: 0.1, alpha: 1), roughness: 1)
        let eyeWhite = pbr(UIColor(red: 0.95, green: 0.92, blue: 0.7, alpha: 1), roughness: 0.15, clearcoat: 1)
        let pupilMat = pbr(UIColor(red: 0.05, green: 0.02, blue: 0.0, alpha: 1), roughness: 0.1, clearcoat: 1)
        var irisMat = UnlitMaterial()
        irisMat.color = .init(tint: UIColor(red: 1, green: 0.75, blue: 0.1, alpha: 1))
        let mouthMat = pbr(UIColor(red: 0.15, green: 0.02, blue: 0.04, alpha: 1), roughness: 0.4)
        let tuskMat = pbr(UIColor(red: 0.95, green: 0.9, blue: 0.75, alpha: 1), roughness: 0.3, clearcoat: 0.6)

        root.addChild(troll)
        troll.addChild(body)

        // Body sits half-sunk in the bog.
        let belly = ModelEntity(mesh: .generateSphere(radius: 0.9), materials: [skin])
        belly.scale = [1.15, 0.85, 0.8]
        belly.position = [0, 0.35, 0]
        body.addChild(belly)
        for i in 0..<7 {
            let clump = ModelEntity(mesh: .generateSphere(radius: 0.18 + Float(Noise.hash(Double(i))) * 0.1), materials: [moss])
            let a = Float(i) / 7 * .pi - .pi / 2 + 0.2
            clump.position = [sin(a) * 0.85, 0.95 + cos(a) * 0.1, -0.15 + cos(a) * 0.3]
            body.addChild(clump)
        }

        head.position = [0, 1.35, 0.15]
        body.addChild(head)
        let skull = ModelEntity(mesh: .generateSphere(radius: 0.55), materials: [skin])
        skull.scale = [1.15, 0.95, 1]
        head.addChild(skull)

        // Ears: long droopy flattened spheres pivoting at the head.
        for side: Float in [-1, 1] {
            let ear = Entity()
            ear.position = [side * 0.58, 0.05, -0.05]
            let lobe = ModelEntity(mesh: .generateSphere(radius: 0.32), materials: [skin])
            lobe.scale = [1.4, 0.45, 0.25]
            lobe.position = [side * 0.32, 0, 0]
            ear.addChild(lobe)
            head.addChild(ear)
            ears.append(ear)
        }

        // Eyes on stalk-like sockets, with irises and pupils that track the look target.
        for side: Float in [-1, 1] {
            let socket = Entity()
            socket.position = [side * 0.22, 0.2, 0.42]
            let ball = ModelEntity(mesh: .generateSphere(radius: 0.15), materials: [eyeWhite])
            socket.addChild(ball)
            let pupilPivot = Entity()
            let iris = ModelEntity(mesh: .generateSphere(radius: 0.075), materials: [irisMat])
            iris.scale = [1, 1, 0.4]
            iris.position = [0, 0, 0.12]
            pupilPivot.addChild(iris)
            let pupil = ModelEntity(mesh: .generateSphere(radius: 0.04), materials: [pupilMat])
            pupil.scale = [1, 1, 0.4]
            pupil.position = [0, 0, 0.145]
            pupilPivot.addChild(pupil)
            socket.addChild(pupilPivot)
            head.addChild(socket)
            eyes.append(socket)
            pupils.append(pupilPivot)

            let brow = ModelEntity(mesh: .generateBox(width: 0.3, height: 0.06, depth: 0.1, cornerRadius: 0.03), materials: [skinDark])
            brow.position = [side * 0.22, 0.4, 0.45]
            head.addChild(brow)
            brows.append(brow)
        }

        // Big warty nose.
        let nose = ModelEntity(mesh: .generateSphere(radius: 0.17), materials: [skinDark])
        nose.scale = [1.1, 0.9, 1.2]
        nose.position = [0, 0.0, 0.58]
        head.addChild(nose)

        // Mouth cavity, and a hinged jaw with tusks.
        let cavity = ModelEntity(mesh: .generateSphere(radius: 0.3), materials: [mouthMat])
        cavity.scale = [1.3, 0.5, 0.6]
        cavity.position = [0, -0.25, 0.35]
        head.addChild(cavity)
        jaw.position = [0, -0.2, 0.05]
        let chin = ModelEntity(mesh: .generateSphere(radius: 0.42), materials: [skin])
        chin.scale = [1.2, 0.5, 1]
        chin.position = [0, -0.18, 0.15]
        jaw.addChild(chin)
        for side: Float in [-1, 1] {
            let tusk = ModelEntity(mesh: .generateCone(height: 0.22, radius: 0.045), materials: [tuskMat])
            tusk.position = [side * 0.24, 0.02, 0.5]
            tusk.orientation = simd_quatf(angle: side * -0.2, axis: [0, 0, 1])
            jaw.addChild(tusk)
        }
        head.addChild(jaw)
    }

    func animate(pose p: TrollPose, brain: TrollBrain) {
        let t = p.t
        let f = { (x: Double) in Float(x) }

        // Camera drifts slowly; outbursts shake it.
        let camPos = SIMD3<Float>(f(sin(t * 0.15) * 0.35 + p.shake.x * 0.06), f(1.9 + p.shake.y * 0.05), 6.4)
        camera.look(at: [0, 0.95, 0], from: camPos, relativeTo: nil)

        // The troll bobs in the bog, rises when furious, sinks to its eyes when it relents.
        let rise = p.stomp * 0.5 + p.lean * 0.1
        let sink = p.relent * 1.25
        troll.position = [f(sin(t * 0.4) * 0.05), f(sin(t * 1.1) * 0.04 - 0.25 + rise - sink), 0]
        body.scale = [f(1 + p.breathe * 0.02), f(1 - p.breathe * 0.02), 1]
        head.orientation = simd_quatf(angle: f(-p.tilt), axis: [0, 0, 1])
            * simd_quatf(angle: f(p.look.x * 0.25), axis: [0, 1, 0])
            * simd_quatf(angle: f(p.look.y * 0.15 + p.nod * 0.12 - p.lean * 0.15), axis: [1, 0, 0])
        head.scale = SIMD3(repeating: f(1 + p.poke * 0.08))

        // Jaw hinge.
        jaw.orientation = simd_quatf(angle: f(p.mouth * 0.55), axis: [1, 0, 0])
        jaw.position = [0, f(-0.2 - p.mouth * 0.08), 0.05]

        // Eyes: squash to blink, half-lidded when grumpy (scale y).
        let open = 1 - max(p.blink, p.lid * 0.7)
        for (i, eye) in eyes.enumerated() {
            eye.scale = [1, f(max(0.08, open)), 1]
            let side: Float = i == 0 ? -1 : 1
            eye.position = [side * 0.22, f(0.2 + p.lean * 0.03), 0.42]
        }
        for pupil in pupils {
            pupil.orientation = simd_quatf(angle: f(p.look.x * 0.5), axis: [0, 1, 0]) * simd_quatf(angle: f(p.look.y * 0.4), axis: [1, 0, 0])
        }
        for (i, brow) in brows.enumerated() {
            let side: Float = i == 0 ? -1 : 1
            brow.orientation = simd_quatf(angle: side * f(-p.anger * 0.5 + 0.1 + (side > 0 ? p.think * 0.3 : 0)), axis: [0, 0, 1])
            brow.position = [side * 0.22, f(0.4 + p.lean * 0.05 + p.think * 0.04 - p.anger * 0.03), 0.45]
        }
        for (i, ear) in ears.enumerated() {
            let side: Float = i == 0 ? -1 : 1
            let droop = -0.35 + p.lean * 0.5 - p.anger * 0.15 + p.earTwitch * 0.25 + sin(t * 1.6 + Double(i)) * 0.05
            ear.orientation = simd_quatf(angle: side * f(droop), axis: [0, 0, 1])
        }

        // Swamp gas pulses; brighter and greener when angry.
        gasLight.light.intensity = f(3500 + Noise.value(t * 2) * 2000 + p.anger * 3000 + p.mouth * 2500)

        // Pads bob, reeds sway in the breeze.
        for (i, pad) in pads.enumerated() {
            pad.position.y = f(0.01 + sin(t * 1.3 + Double(i)) * 0.012 + p.stomp * sin(t * 12 + Double(i)) * 0.05)
        }
        for (i, reed) in reeds.enumerated() {
            reed.orientation = simd_quatf(angle: f(Noise.signed(t * 0.5 + Double(i) * 0.3, seed: 3) * 0.12 + p.stomp * 0.2), axis: [0, 0, 1])
        }

        if var bb = bubbles.components[ParticleEmitterComponent.self] {
            bb.mainEmitter.birthRate = f(6 + p.mouth * 60)
            bubbles.components.set(bb)
        }
        if brain.outburstAt != lastOutburst, t - brain.outburstAt < 0.3, var sp = splash.components[ParticleEmitterComponent.self] {
            lastOutburst = brain.outburstAt
            sp.burst()
            splash.components.set(sp)
        }
    }

    static func skyImage() -> CGImage {
        let size = CGSize(width: 1024, height: 512)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let colors = [UIColor(red: 0.02, green: 0.03, blue: 0.08, alpha: 1).cgColor,
                          UIColor(red: 0.06, green: 0.12, blue: 0.2, alpha: 1).cgColor,
                          UIColor(red: 0.15, green: 0.3, blue: 0.28, alpha: 1).cgColor,
                          UIColor(red: 0.05, green: 0.1, blue: 0.07, alpha: 1).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.35, 0.5, 0.6])!
            cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            // Stars.
            for i in 0..<300 {
                let x = Noise.hash(Double(i) * 1.3) * size.width
                let y = Noise.hash(Double(i) * 2.9) * size.height * 0.42
                let r = 0.4 + Noise.hash(Double(i) * 5) * 1.0
                UIColor.white.withAlphaComponent(0.4 + Noise.hash(Double(i)) * 0.6).setFill()
                cg.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r * 2))
            }
            // Moon (the sphere maps u around, so place it near the camera's forward direction).
            let moon = CGPoint(x: size.width * 0.78, y: size.height * 0.3)
            let halo = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [UIColor(red: 0.9, green: 1, blue: 0.9, alpha: 0.5).cgColor, UIColor.clear.cgColor] as CFArray, locations: [0, 1])!
            cg.drawRadialGradient(halo, startCenter: moon, startRadius: 0, endCenter: moon, endRadius: 60, options: [])
            UIColor(red: 0.95, green: 1, blue: 0.9, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: moon.x - 14, y: moon.y - 28, width: 28, height: 56))
            // Treeline silhouette at the horizon.
            UIColor(red: 0.02, green: 0.05, blue: 0.04, alpha: 1).setFill()
            let trees = CGMutablePath()
            trees.move(to: CGPoint(x: 0, y: size.height * 0.52))
            var x: CGFloat = 0
            while x <= size.width {
                let spikes = abs(sin(Double(x) * 0.9)) * 6
                let h = 6 + Noise.value(Double(x) / 30, seed: 4) * 16 + spikes
                trees.addLine(to: CGPoint(x: x, y: size.height * 0.5 - h))
                x += 1.5
            }
            trees.addLine(to: CGPoint(x: size.width, y: size.height * 0.52))
            trees.closeSubpath()
            cg.addPath(trees)
            cg.fillPath()
        }
        return image.cgImage!
    }
}
