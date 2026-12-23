// Draws the app's own 3D scene to pictures on this Mac (no Xcode, no simulator): the look is checked here before any
// build. Run: tools/render/run.sh <out dir>
import AppKit
import Metal
import SceneKit

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let out = URL(fileURLWithPath: CommandLine.arguments[2])
let library = BodyLibrary(folder: root.appendingPathComponent("Models"))
let atlas = try Atlas.load(from: root.appendingPathComponent("Data/atlas.json"))
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func shot(_ name: String, dark: Bool = false, size: CGSize = CGSize(width: 590, height: 1100), _ build: (BodyScene) -> Orbit) throws {
    let s = BodyScene(library: library)
    let t = Date()
    let orbit = build(s)
    let built = Date().timeIntervalSince(t)
    s.scene.background.contents = dark ? NSColor(hex: 0x12161D) : NSColor(hex: 0xECEFF4)
    let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
    r.scene = s.scene
    r.pointOfView = s.camera
    orbit.apply(to: s.camera, fov: 32, shift: 0)
    let t2 = Date()
    let img = r.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    let png = NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!
    try png.write(to: out.appendingPathComponent("\(name).png"))
    print(name, String(format: "build %.2fs draw %.2fs", built, Date().timeIntervalSince(t2)))
}

let aspect = Float(590.0 / 1100.0)
func keys(_ setId: String, _ name: String) -> [String] {
    let s = atlas.set(setId)!.items.map { atlas.structures[$0] }.first { $0.n == name }!
    return (s.right ?? s.mid ?? []).map { atlas.parts[$0].k }
}

try shot("1-home") { s in s.show(systems: ["skeleton", "organs"]); return .home }
try shot("2-muscles", dark: true) { s in s.show(systems: ["skeleton", "muscular"]); return .home }
try shot("3-vessels") { s in s.show(systems: ["skeleton", "cardiovascular"]); return .home }
try shot("4-nervous", dark: true) { s in s.show(systems: ["skeleton", "nervous"]); return .home }
try shot("9-heart", dark: true) { s in
    s.show(systems: ["skeleton", "cardiovascular"])
    let k = atlas.affects["heart"]!.parts.map { atlas.parts[$0].k }
    s.light(Dictionary(uniqueKeysWithValues: k.map { ($0, .natural) }), surround: .ghost)
    let b = s.bounds(of: k)!
    return .framing(center: b.center, radius: b.radius * 1.3, aspect: aspect, fov: 32, from: .home)
}
try shot("5-skin") { s in s.show(systems: ["skin", "skeleton", "organs"]); return .home }
try shot("6-liver") { s in
    s.show(systems: ["skeleton", "organs"])
    let k = ["Liver"].filter { atlas.part($0) != nil }
    s.light(Dictionary(uniqueKeysWithValues: k.map { ($0, .natural) }), surround: .ghost)
    let b = s.bounds(of: k)!
    return .framing(center: b.center, radius: b.radius * 1.9, aspect: aspect, fov: 32, from: .home)
}
try shot("7-quiz-femur", dark: true) { s in
    s.show(systems: ["skeleton"])
    let k = keys("major-bones", "Femur")
    s.light(Dictionary(uniqueKeysWithValues: k.map { ($0, .target) }), surround: .solid)
    let b = s.bounds(of: k)!
    return .framing(center: b.center, radius: b.radius * 1.3, aspect: aspect, fov: 32, from: .home)
}
try shot("8-pin") { s in
    s.show(systems: ["skeleton"])
    let st = atlas.structures.first { $0.pin != nil }!
    let p = st.pin!
    let ctx = Set(p.context.map { atlas.parts[$0].k })
    s.isolate(ctx)
    let b = s.bounds(of: ctx)!
    s.pin(at: [SIMD3(p.at[0], p.at[1], p.at[2])], size: b.radius * 0.022)
    print("pin", st.n, "on", atlas.parts[p.part].k)
    return .framing(center: b.center, radius: b.radius, aspect: aspect, fov: 32, from: .home, direction: SIMD3(p.dir[0], p.dir[1], p.dir[2]))
}

// Taps: rays from the camera through the picture, answered as the app answers a finger.
do {
    let s = BodyScene(library: library)
    s.show(systems: ["skeleton", "organs"])
    let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
    r.scene = s.scene
    r.pointOfView = s.camera
    Orbit.home.apply(to: s.camera, fov: 32, shift: 0)
    let size = CGSize(width: 590, height: 1100)
    _ = r.snapshot(atTime: 0, with: size, antialiasingMode: .none)
    r.sceneRenderer(size)
    let t = Date()
    var names: [String] = []
    for y in stride(from: 100.0, through: 1000.0, by: 100.0) {
        let hits = r.hitTest(CGPoint(x: 295, y: y), options: [.searchMode: SCNHitTestSearchMode.all.rawValue, .rootNode: s.pickRoot, .ignoreHiddenNodes: true, .backFaceCulling: true])
        names.append(s.part(in: hits)?.key ?? "-")
    }
    print("taps top to bottom", names, String(format: "%.0f ms each", Date().timeIntervalSince(t) * 100))
}

extension SCNRenderer {
    /// hitTest reads the size of the last render pass; one pass at this size sets it.
    func sceneRenderer(_ size: CGSize) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(size.width), height: Int(size.height), mipmapped: false)
        d.usage = [.renderTarget]
        d.storageMode = .private
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = device!.makeTexture(descriptor: d)
        p.colorAttachments[0].loadAction = .clear
        let q = device!.makeCommandQueue()!, b = q.makeCommandBuffer()!
        render(atTime: 0, viewport: CGRect(origin: .zero, size: size), commandBuffer: b, passDescriptor: p)
        b.commit()
        b.waitUntilCompleted()
    }
}
