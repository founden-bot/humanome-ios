import SceneKit
import UIKit

/// Turns touches into camera moves and picks, and eases every move. It draws only while something moves, so a still body
/// costs no battery.
@MainActor
final class BodyController: NSObject, UIGestureRecognizerDelegate {
    let body: BodyScene
    /// A touch on the body: the part under it and the point on its surface, or nil beside the body.
    var onPick: ((_ key: String?, _ point: SIMD3<Float>?) -> Void)?
    /// Whether the camera has been moved away from where the app last put it.
    var onMoved: ((Bool) -> Void)?

    /// What covers the view above and below the body, so a framed part sits in the clear between them.
    var insets = UIEdgeInsets.zero {
        didSet {
            guard insets != oldValue else { return }
            if let framed { goal = framed() }
            wake()
        }
    }

    private(set) weak var view: SCNView?
    private var gestures: [UIGestureRecognizer] = []
    /// Every view made for this body that still exists; one of them, on screen, has it.
    private let stages = NSHashTable<BodyView.Stage>.weakObjects()
    private var link: CADisplayLink?
    private var current = Orbit.home
    private var goal = Orbit.home
    private var shift: Float = 0
    private var framed: (() -> Orbit)?
    private var touching = false
    private let fov: Float = 32

    init(library: BodyLibrary = .shared) {
        body = BodyScene(library: library)
        super.init()
        framed = { [unowned self] in homeOrbit() }
    }

    func attach(to view: BodyView.Stage) {
        stages.add(view)
        self.view = view
        view.scene = body.scene
        view.pointOfView = body.camera
        view.antialiasingMode = .multisampling4X
        view.rendersContinuously = false
        view.isJitteringEnabled = false
        view.autoenablesDefaultLighting = false
        let turn = UIPanGestureRecognizer(target: self, action: #selector(turned))
        turn.maximumNumberOfTouches = 1
        let move = UIPanGestureRecognizer(target: self, action: #selector(moved))
        move.minimumNumberOfTouches = 2
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        gestures.forEach { $0.view?.removeGestureRecognizer($0) }
        gestures = [turn, move, pinch, tap]
        for g in gestures {
            g.delegate = self
            view.addGestureRecognizer(g)
        }
        if let framed { goal = framed(); current = goal }
        place()
        wake()
    }

    /// The view goes off screen: the body passes to another one that is on it, or waits for the next.
    func leave(_ old: SCNView) {
        guard view === old else { return }
        gestures.forEach { old.removeGestureRecognizer($0) }
        gestures = []
        view = nil
        detach()
        stages.allObjects.first { $0 !== old && $0.window != nil }?.take()
    }

    func detach() {
        link?.invalidate()
        link = nil
    }

    func sized() {
        if let framed { goal = framed(); current = goal }
        wake()
    }

    // MARK: Framing

    private var size: CGSize { view.map { $0.bounds.width > 1 && $0.bounds.height > 1 ? $0.bounds.size : CGSize(width: 390, height: 800) } ?? CGSize(width: 390, height: 800) }
    private var clear: Float { max(0.25, Float((size.height - insets.top - insets.bottom) / size.height)) }
    /// The lens and shape of the part of the view nothing covers.
    private var window: (aspect: Float, fov: Float) {
        let half = tan(fov * .pi / 360) * clear
        return (Float(size.width) / (Float(size.height) * clear), 2 * atan(half) * 180 / .pi)
    }

    private func homeOrbit() -> Orbit {
        var o = Orbit.home
        let half = window.fov * .pi / 360
        // The whole figure, 1.72 tall and about 0.62 wide with its arms, with a little air around it.
        o.distance = max(0.93 / tan(half), 0.36 / (tan(half) * window.aspect))
        return o
    }

    func home() { go { [unowned self] in homeOrbit() } }

    func frame(center: SIMD3<Float>, radius: Float, direction: SIMD3<Float>? = nil) {
        let from = goal
        go { [unowned self] in
            Orbit.framing(center: center, radius: radius, aspect: window.aspect, fov: window.fov, from: from, direction: direction)
        }
    }

    /// Frames parts with room around them, so a student sees where on the body they are.
    func frame(_ keys: some Sequence<String>, room: Float = 1.9, least: Float = 0.1, direction: SIMD3<Float>? = nil) {
        guard let b = body.bounds(of: keys) else { return home() }
        frame(center: b.center, radius: b.radius > 0.6 ? b.radius : max(least, b.radius * room), direction: direction)
    }

    private func go(_ to: @escaping () -> Orbit) {
        framed = to
        goal = to()
        // Turn the short way round.
        while current.yaw - goal.yaw > .pi { current.yaw -= 2 * .pi }
        while current.yaw - goal.yaw < -.pi { current.yaw += 2 * .pi }
        if UIAccessibility.isReduceMotionEnabled { current = goal }
        onMoved?(false)
        wake()
    }

    // MARK: Motion

    private func wake() {
        guard link == nil, view != nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
    }

    @objc private func tick(_ l: CADisplayLink) {
        let dt = Float(min(0.05, max(0.001, l.targetTimestamp - l.timestamp)))
        let k = 1 - exp(-dt * (touching ? 26 : 7.5))
        current = current.eased(toward: goal, by: k)
        let want = Float((insets.bottom - insets.top) / 2 / max(1, size.height))
        shift += (want - shift) * (1 - exp(-dt * 9))
        if !touching, current.isNear(goal), abs(want - shift) < 0.0005 {
            current = goal
            shift = want
            detach()
        }
        place()
    }

    private func place() { current.apply(to: body.camera, fov: fov, shift: shift) }

    // MARK: Touches

    private func began(_ g: UIGestureRecognizer) {
        if g.state == .began {
            touching = true
            framed = nil
            onMoved?(true)
        }
        if g.state == .ended || g.state == .cancelled || g.state == .failed { touching = false }
        wake()
    }

    @objc private func turned(_ g: UIPanGestureRecognizer) {
        began(g)
        guard let view else { return }
        let d = g.translation(in: view)
        g.setTranslation(.zero, in: view)
        let per = Float(3.4 / min(size.width, size.height))
        turn(Float(d.x) * per, Float(d.y) * per)
        if g.state == .ended {
            // It coasts to a stop after a flick.
            let v = g.velocity(in: view)
            turn(Float(v.x) * per * 0.10, Float(v.y) * per * 0.05)
        }
    }

    private func turn(_ x: Float, _ y: Float) {
        goal.yaw -= x
        goal.pitch = max(-1.45, min(1.45, goal.pitch + y))
    }

    @objc private func moved(_ g: UIPanGestureRecognizer) {
        began(g)
        guard let view else { return }
        let d = g.translation(in: view)
        g.setTranslation(.zero, in: view)
        let per = 2 * goal.distance * tan(fov * .pi / 360) / Float(size.height)
        let forward = -goal.direction
        let right = simd_normalize(simd_cross(forward, [0, 1, 0]))
        let up = simd_cross(right, forward)
        let to = goal.target - right * Float(d.x) * per + up * Float(d.y) * per
        goal.target = simd_clamp(to, [-0.7, -0.05, -0.4], [0.7, 1.8, 0.4])
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        began(g)
        goal.distance = max(0.12, min(7, goal.distance / Float(max(0.2, g.scale))))
        g.scale = 1
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        guard let view else { return }
        let p = g.location(in: view)
        // A finger is wider than a nerve: the point itself first, then a small ring around it.
        let ring: [CGPoint] = [.zero] + (0 ..< 8).map { CGPoint(x: 11 * cos(Double($0) * .pi / 4), y: 11 * sin(Double($0) * .pi / 4)) }
        for o in ring {
            let hits = view.hitTest(CGPoint(x: p.x + o.x, y: p.y + o.y), options: [
                .searchMode: SCNHitTestSearchMode.all.rawValue, .rootNode: body.pickRoot, .ignoreHiddenNodes: true, .backFaceCulling: true,
            ])
            if let hit = body.part(in: hits) { return onPick?(hit.key, hit.point) ?? () }
        }
        onPick?(nil, nil)
    }

    func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool {
        !(a is UITapGestureRecognizer) && !(b is UITapGestureRecognizer) && a.view === b.view
    }
}
