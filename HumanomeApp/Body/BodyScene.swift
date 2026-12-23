import SceneKit
import simd

#if canImport(UIKit)
import UIKit
typealias PlatformColor = UIColor
typealias PlatformImage = UIImage
#else
import AppKit
typealias PlatformColor = NSColor
typealias PlatformImage = NSImage
#endif

extension PlatformColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}

/// The 3D body: which systems are drawn, which parts are lit, what is hidden, and where the camera looks from.
/// One scene per place that shows a body (the explorer, a quiz round); the meshes themselves are shared.
final class BodyScene: NSObject {
    enum Tone { case natural, target, right, wrong }

    /// How the parts that are not lit are drawn while something is.
    enum Surround { case ghost, solid, hidden }

    let scene = SCNScene()
    let camera = SCNNode()
    private let library: BodyLibrary
    private let body = SCNNode()
    private let pins = SCNNode()

    private struct Drawn {
        let mesh: PartMesh
        let node: SCNNode
    }

    private var layers: [String: SCNNode] = [:]
    private var drawn: [String: Drawn] = [:]
    private(set) var visible: Set<String> = []
    private(set) var hidden: Set<String> = []
    private(set) var only: Set<String>?
    private(set) var lit: [String: Tone] = [:]
    private var surround: Surround = .solid
    /// The fascia, pleura and omentum wrap what a student came to see, so they are drawn only when asked for.
    var showsSheets = false { didSet { if showsSheets != oldValue { restyle() } } }
    private var materials: [String: SCNMaterial] = [:]

    init(library: BodyLibrary) {
        self.library = library
        super.init()
        scene.rootNode.addChildNode(body)
        scene.rootNode.addChildNode(pins)
        buildLight()
        buildCamera()
    }

    // MARK: Layers

    /// Adds a system's nodes (its meshes must be loaded: `prepare` does it off the main thread).
    private func attach(_ system: String) {
        guard layers[system] == nil else { return }
        let layer = SCNNode()
        for mesh in library.meshes(of: system) {
            // A copy shares the vertex data and has materials of its own, so two scenes can light different parts.
            let node = SCNNode(geometry: mesh.geometry.copy() as? SCNGeometry)
            node.name = mesh.key
            node.renderingOrder = system == "skin" ? 30 : 0
            drawn[mesh.key] = Drawn(mesh: mesh, node: node)
            layer.addChildNode(node)
        }
        layers[system] = layer
        body.addChildNode(layer)
    }

    /// Reads what a set of systems needs on a background queue, then calls back on the main one.
    func prepare(_ systems: Set<String>, then done: @escaping () -> Void) {
        let missing = systems.filter { !library.isLoaded($0) }
        if missing.isEmpty { return done() }
        let shelf = self.library
        DispatchQueue.global(qos: .userInitiated).async {
            for system in missing { _ = shelf.meshes(of: system) }
            DispatchQueue.main.async(execute: done)
        }
    }

    func show(systems: Set<String>) {
        visible = systems
        for system in systems { attach(system) }
        for (id, layer) in layers { layer.isHidden = !systems.contains(id) }
        restyle()
    }

    // MARK: Looks

    func light(_ parts: [String: Tone], surround: Surround) {
        lit = parts
        self.surround = parts.isEmpty ? .solid : surround
        restyle()
    }

    func hide(_ keys: Set<String>) {
        hidden = keys
        restyle()
    }

    /// Draws these parts and nothing else (nil: everything).
    func isolate(_ keys: Set<String>?) {
        only = keys
        restyle()
    }

    private func restyle() {
        for (key, d) in drawn where visible.contains(d.mesh.system) {
            let tone = lit[key]
            let out = hidden.contains(key) || (only.map { !$0.contains(key) } ?? false) || (tone == nil && surround == .hidden)
                || (d.mesh.isSheet && !showsSheets && tone == nil && only == nil)
            d.node.isHidden = out
            if out { continue }
            let ghosted = tone == nil && surround == .ghost
            d.node.geometry?.firstMaterial = material(for: d.mesh, tone: tone, ghosted: ghosted)
            d.node.renderingOrder = ghosted ? 20 : d.mesh.system == "skin" ? 30 : 0
        }
    }

    private func material(for mesh: PartMesh, tone: Tone?, ghosted: Bool) -> SCNMaterial {
        let skin = mesh.system == "skin"
        let id = ghosted ? "ghost-\(skin)" : "\(mesh.color)-\(skin)-\(tone.map { "\($0)" } ?? "plain")"
        if let have = materials[id] { return have }
        let m = SCNMaterial()
        if ghosted || (skin && tone == nil) {
            // Seen through: only the outline a surface turns away from the eye stays, like a scan.
            let color = ghosted ? PlatformColor(hex: 0x8FA3BF) : PlatformColor(hex: mesh.color)
            m.lightingModel = ghosted ? .constant : .lambert
            m.diffuse.contents = color
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.isDoubleSided = false
            let floor = ghosted ? "0.012" : "0.14"
            let rim = ghosted ? "0.15" : "0.42"
            m.shaderModifiers = [.fragment: """
            #pragma transparent
            #pragma body
            float facing = abs(dot(normalize(_surface.view), normalize(_surface.normal)));
            float edge = pow(1.0 - facing, 2.2);
            float a = \(floor) + \(rim) * edge;
            _output.color = float4(_output.color.rgb * a, a);
            """]
        } else {
            let vessel = mesh.system == "cardiovascular"
            let bone = mesh.system == "skeleton"
            let nerve = mesh.system == "nervous"
            m.lightingModel = .physicallyBased
            m.metalness.contents = 0.0
            m.roughness.contents = vessel ? 0.34 : bone ? 0.62 : 0.5
            let base: UInt32
            switch tone {
            case .target?: base = 0x12B5D9
            case .right?: base = 0x1FA971
            case .wrong?: base = 0xE23B4E
            default: base = mesh.color
            }
            m.diffuse.contents = PlatformColor(hex: base)
            m.emission.contents = PlatformColor(hex: base)
            m.emission.intensity = tone == nil ? (nerve ? 0.2 : 0.05) : tone == .natural ? 0.24 : 0.34
        }
        materials[id] = m
        return m
    }

    // MARK: Pins (bone markings)

    func pin(at points: [SIMD3<Float>], tone: Tone = .target, size: Float) {
        pins.childNodes.forEach { $0.removeFromParentNode() }
        for p in points {
            let color = tone == .right ? PlatformColor(hex: 0x1FA971) : tone == .wrong ? PlatformColor(hex: 0xE23B4E) : PlatformColor(hex: 0x12B5D9)
            for (scale, alpha, order) in [(Float(2.3), CGFloat(0.28), 90), (1, 1, 91)] {
                let ball = SCNSphere(radius: CGFloat(size * scale))
                ball.segmentCount = 24
                let m = SCNMaterial()
                m.lightingModel = .constant
                m.diffuse.contents = color.withAlphaComponent(alpha)
                m.blendMode = .alpha
                m.readsFromDepthBuffer = false
                m.writesToDepthBuffer = false
                ball.firstMaterial = m
                let node = SCNNode(geometry: ball)
                node.simdPosition = p
                node.renderingOrder = order
                node.name = nil
                pins.addChildNode(node)
            }
        }
    }

    func clearPins() { pins.childNodes.forEach { $0.removeFromParentNode() } }

    // MARK: Where things are

    func bounds(of keys: some Sequence<String>) -> (center: SIMD3<Float>, radius: Float)? {
        var lo = SIMD3<Float>(repeating: .infinity), hi = SIMD3<Float>(repeating: -.infinity)
        for key in keys {
            guard let d = drawn[key] else { continue }
            lo = simd_min(lo, d.mesh.min)
            hi = simd_max(hi, d.mesh.max)
        }
        guard lo.x.isFinite else { return nil }
        return ((lo + hi) / 2, simd_length(hi - lo) / 2)
    }

    /// The part a ray meets first, passing through what is see-through (a ghosted part, a covering sheet when something
    /// lies behind it), as the site's explorer does.
    func part(in hits: [SCNHitTestResult]) -> (key: String, point: SIMD3<Float>)? {
        var fallback: (String, SIMD3<Float>)?
        for hit in hits {
            guard let key = hit.node.name, let d = drawn[key], !d.node.isHidden, visible.contains(d.mesh.system) else { continue }
            let at = SIMD3<Float>(Float(hit.worldCoordinates.x), Float(hit.worldCoordinates.y), Float(hit.worldCoordinates.z))
            if d.mesh.isSheet || (surround == .ghost && lit[key] == nil) {
                if fallback == nil { fallback = (key, at) }
                continue
            }
            return (key, at)
        }
        return fallback
    }

    var pickRoot: SCNNode { body }

    // MARK: Light and camera

    private func buildLight() {
        scene.lightingEnvironment.contents = Self.studio()
        scene.lightingEnvironment.intensity = 1.05
        let lamps: [(SIMD3<Float>, CGFloat, UInt32)] = [
            ([6, 9, 8], 760, 0xFFF6EF), ([-8, 4, -2], 220, 0xE3ECFF), ([-3, -7, 5], 150, 0xFFE6D6), ([-4, 5, -9], 520, 0xEEF4FF), ([4, 5, -9], 380, 0xFFF3EA),
        ]
        for (at, power, color) in lamps {
            let light = SCNLight()
            light.type = .directional
            light.intensity = power
            light.color = PlatformColor(hex: color)
            let node = SCNNode()
            node.light = light
            node.simdPosition = at
            node.simdLook(at: .zero)
            scene.rootNode.addChildNode(node)
        }
    }

    /// A soft studio to reflect: bright above and in front, dim below. Drawn, so nothing is downloaded for it.
    private static func studio() -> CGImage? {
        let w = 64, h = 32
        var px = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0 ..< h {
            for x in 0 ..< w {
                let up = 1 - Double(y) / Double(h - 1)
                let front = 0.5 + 0.5 * cos((Double(x) / Double(w) - 0.5) * 2 * .pi)
                let v = 0.30 + 0.50 * up * up + 0.14 * front * up
                px[(y * w + x) * 4] = UInt8(min(1, v * 1.00) * 255)
                px[(y * w + x) * 4 + 1] = UInt8(min(1, v * 0.995) * 255)
                px[(y * w + x) * 4 + 2] = UInt8(min(1, v * 1.02) * 255)
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private func buildCamera() {
        let lens = SCNCamera()
        lens.fieldOfView = 32
        lens.projectionDirection = .vertical
        lens.zNear = 0.01
        lens.zFar = 30
        lens.wantsHDR = false
        camera.camera = lens
        scene.rootNode.addChildNode(camera)
    }
}

/// Where the camera is: a turntable around a point, eased toward its goal so every move, a drag or a jump to a part,
/// is the same smooth motion.
struct Orbit: Equatable {
    var target: SIMD3<Float>
    var yaw: Float
    var pitch: Float
    var distance: Float

    static let home = Orbit(target: [0, 0.865, 0.012], yaw: 0.32, pitch: 0.06, distance: 3.55)

    static func framing(center: SIMD3<Float>, radius: Float, aspect: Float, fov: Float, from current: Orbit, direction: SIMD3<Float>? = nil) -> Orbit {
        let half = fov * .pi / 360
        let narrow = min(half, atan(tan(half) * max(aspect, 0.2)))
        var o = current
        o.target = center
        o.distance = min(6.5, max(0.16, radius / sin(narrow) * 1.22))
        if let d = direction {
            let n = simd_normalize(d)
            o.yaw = atan2(n.x, n.z)
            o.pitch = max(-1.35, min(1.35, asin(n.y)))
        } else if center.z < -0.045, radius < 0.3 {
            // A part on the back of the body is looked at from behind.
            o.yaw = center.x >= 0 ? .pi - 0.35 : -.pi + 0.35
            o.pitch = 0.05
        } else if radius < 0.3 {
            o.yaw = max(-0.75, min(0.75, center.x * 5)) + 0.12
            o.pitch = 0.05
        }
        // Turn the short way round.
        while o.yaw - current.yaw > .pi { o.yaw -= 2 * .pi }
        while o.yaw - current.yaw < -.pi { o.yaw += 2 * .pi }
        return o
    }

    var direction: SIMD3<Float> { [sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)] }

    /// Places a camera node. `shift` moves the subject up the screen (a fraction of its height) to clear a card below it.
    func apply(to node: SCNNode, fov: Float, shift: Float) {
        let forward = -direction
        let right = simd_normalize(simd_cross(forward, [0, 1, 0]))
        let up = simd_cross(right, forward)
        let drop = up * (2 * distance * tan(fov * .pi / 360) * shift)
        node.simdPosition = target + direction * distance - drop
        node.simdLook(at: target - drop, up: [0, 1, 0], localFront: [0, 0, -1])
    }

    func eased(toward goal: Orbit, by k: Float) -> Orbit {
        Orbit(target: target + (goal.target - target) * k, yaw: yaw + (goal.yaw - yaw) * k, pitch: pitch + (goal.pitch - pitch) * k,
              distance: distance * pow(goal.distance / distance, k))
    }

    func isNear(_ o: Orbit) -> Bool {
        simd_length(target - o.target) < 0.0004 && abs(yaw - o.yaw) < 0.0008 && abs(pitch - o.pitch) < 0.0008 && abs(distance / o.distance - 1) < 0.0008
    }
}
