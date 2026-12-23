import Observation
import SwiftUI

/// The explorer's state: which layers are drawn, the part that is open, and what is lit.
@MainActor
@Observable
final class ExploreModel {
    struct Lit: Equatable {
        let title: String
        let names: [String]
    }

    @ObservationIgnored let controller = BodyController()
    @ObservationIgnored let atlas: Atlas
    /// Asked before a part opens; it answers no when a free reader has used the month's parts.
    @ObservationIgnored var mayOpen: (String) -> Bool = { _ in true }

    private(set) var systems: Set<String>
    private(set) var ready = false
    private(set) var part: Int?
    /// The rest of the body is faded so the open part stands out.
    private(set) var focused = false
    private(set) var hidden: Set<String> = []
    private(set) var lit: Lit?
    private(set) var moved = false
    var sheets = false { didSet { controller.body.showsSheets = sheets } }
    /// The external genitals are drawn whatever is open or lit.
    var genitals = false { didSet { if genitals != oldValue { style() } } }

    @ObservationIgnored private var litKeys: [String] = []
    /// The lit parts are organs someone asked about, not a whole system.
    @ObservationIgnored private var litLocal = false
    @ObservationIgnored private var started = false

    init(atlas: Atlas) {
        self.atlas = atlas
        systems = Set(atlas.systems.filter(\.on).map(\.id))
        controller.onMoved = { [weak self] in self?.moved = $0 }
        controller.onPick = { [weak self] key, _ in self?.picked(key) }
    }

    func start() {
        guard !started else { return }
        started = true
        draw()
    }

    private func draw(then done: (() -> Void)? = nil) {
        let want = systems
        controller.body.prepare(want) { [weak self] in
            guard let self, want == systems else { return }
            controller.body.show(systems: want)
            style()
            if !ready { opened() }
            done?()
        }
    }

    /// The first body is on screen, whichever layers were asked for while it loaded.
    private func opened() {
        ready = true
        #if DEBUG
        // The store pictures look at the upper body: "x,y,z,radius".
        let f = (UserDefaults.standard.string(forKey: "demo.frame") ?? "").split(separator: ",").compactMap { Float($0) }
        if f.count == 4 { controller.frame(center: [f[0], f[1], f[2]], radius: f[3]) }
        #endif
    }

    // MARK: Layers

    func set(_ system: String, on: Bool) {
        if on { systems.insert(system) } else if systems.count > 1 { systems.remove(system) }
        if let part, !systems.contains(atlas.parts[part].s) { self.part = nil; focused = false }
        draw()
    }

    func show(_ ids: Set<String>) {
        systems = ids
        draw()
    }

    func only(_ system: String) {
        systems = [system]
        if let part, atlas.parts[part].s != system { self.part = nil; focused = false }
        draw()
    }

    func resetLayers() {
        systems = Set(atlas.systems.filter(\.on).map(\.id))
        hidden = []
        sheets = false
        genitals = false
        clear()
        draw()
        controller.home()
    }

    // MARK: Parts

    private func picked(_ key: String?) {
        guard let key, let i = atlas.partIndex[key] else {
            if part != nil || lit != nil { clear() }
            return
        }
        open(i, bring: false)
    }

    /// Opens a part. `bring` moves the camera to it and fades the rest, for a part reached by name.
    func open(_ i: Int, bring: Bool) {
        let p = atlas.parts[i]
        guard mayOpen(p.k) else { return }
        lit = nil
        litKeys = []
        part = i
        if bring { focused = true }
        hidden.remove(p.k)
        systems.insert(p.s)
        draw { [weak self] in
            guard let self, bring, part == i else { return }
            controller.frame([p.k], room: 2.1, least: 0.09)
        }
    }

    func toggleFocus() {
        guard let part else { return }
        focused.toggle()
        style()
        if focused { controller.frame([atlas.parts[part].k], room: 2.1, least: 0.09) } else { controller.home() }
    }

    func hidePart() {
        guard let part else { return }
        hidden.insert(atlas.parts[part].k)
        self.part = nil
        focused = false
        style()
    }

    func unhide() {
        hidden = []
        style()
    }

    func clear() {
        part = nil
        focused = false
        lit = nil
        litKeys = []
        style()
    }

    func home() { controller.home() }

    // MARK: Organs an answer or a condition lights

    func light(affects ids: [String], title: String? = nil) {
        let known = ids.compactMap { atlas.affects[$0] }
        guard !known.isEmpty else { return }
        // A whole system beside a named organ would bury the organ.
        let local = known.filter(\.local)
        let use = local.isEmpty ? known : local
        let parts = use.flatMap(\.parts)
        part = nil
        focused = true
        litKeys = parts.map { atlas.parts[$0].k }
        litLocal = !local.isEmpty
        let names = use.map(\.label)
        lit = Lit(title: title ?? names.joined(separator: ", "), names: names)
        systems.formUnion(Set(parts.map { atlas.parts[$0].s }))
        let keys = litKeys
        draw { [weak self] in
            guard let self, litKeys == keys else { return }
            controller.frame(keys, room: 1.5, least: 0.2)
        }
    }

    private func style() {
        let out = genitals ? [] : atlas.leftOut(open: part, lit: litLocal ? litKeys.compactMap { atlas.partIndex[$0] } : [])
        controller.body.hide(hidden.union(out.map { atlas.parts[$0].k }))
        if let part {
            controller.body.light([atlas.parts[part].k: .target], surround: focused ? .ghost : .solid)
        } else {
            controller.body.light(Dictionary(litKeys.map { ($0, BodyScene.Tone.natural) }, uniquingKeysWith: { a, _ in a }), surround: .ghost)
        }
    }
}
