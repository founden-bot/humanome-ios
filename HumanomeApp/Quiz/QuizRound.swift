import Observation
import SwiftUI

/// One round being played: the question on the body, the answer given, and what came of it.
@MainActor
@Observable
final class QuizRound {
    enum Phase: Equatable {
        case asking
        /// Find it: a part (or a point on a bone) is aimed at, not yet chosen.
        case aimed(part: Int)
        case answered(right: Bool, said: String?)
        case done
    }

    struct Result { let structure: Int; let right: Bool }

    let launch: QuizLaunch
    let questions: [QuizQuestion]
    private(set) var index = 0
    private(set) var phase: Phase = .asking
    private(set) var results: [Result] = []
    private(set) var ready = false
    private(set) var picked: Int?

    @ObservationIgnored let controller = BodyController()
    @ObservationIgnored private let atlas: Atlas
    @ObservationIgnored private let log: StudyLog
    @ObservationIgnored private let builder: QuizBuilder
    @ObservationIgnored private var aim: (part: Int, point: SIMD3<Float>?)?
    @ObservationIgnored private var away: Set<String> = []
    @ObservationIgnored private let out: Set<String>

    init(launch: QuizLaunch, atlas: Atlas, log: StudyLog) {
        self.launch = launch
        self.atlas = atlas
        self.log = log
        builder = QuizBuilder(atlas: atlas)
        var rng = SystemRandomNumberGenerator()
        questions = builder.round(launch, misses: Set(log.saved.misses.keys), using: &rng)
        out = Set(atlas.leftOut(asking: questions.map(\.structure)).map { atlas.parts[$0].k })
        if questions.isEmpty { phase = .done }
        controller.onPick = { [weak self] key, point in self?.tapped(key, point) }
    }

    var question: QuizQuestion { questions[min(index, questions.count - 1)] }
    var structure: Atlas.Structure { atlas.structures[question.structure] }
    var rightCount: Int { results.filter(\.right).count }
    var missed: [Int] { results.filter { !$0.right }.map(\.structure) }

    func start() { if !questions.isEmpty { show() } }

    // MARK: The body

    private var layers: Set<String> {
        let s = structure.s
        // Vessels, nerves, muscles and organs are read against the bones.
        return s == "skin" ? ["skin"] : [s, "skeleton"]
    }

    private func names(_ parts: some Sequence<Int>) -> [String] { parts.map { atlas.parts[$0].k } }

    private func show() {
        away = []
        aim = nil
        let at = index
        let want = layers
        controller.body.prepare(want) { [weak self] in
            guard let self, index == at else { return }
            controller.body.show(systems: want)
            controller.body.hide(out)
            controller.body.clearPins()
            ready = true
            pose()
        }
    }

    /// Shows the question as its level asks it.
    private func pose() {
        let body = controller.body
        if let pin = structure.pin {
            let context = names(pin.context)
            body.isolate(Set(context))
            body.light([:], surround: .solid)
            let b = body.bounds(of: context)
            let dir = SIMD3(pin.dir[0], pin.dir[1], pin.dir[2])
            if let b { controller.frame(center: b.center, radius: b.radius, direction: launch.level == .name ? dir : [0.25, 0.12, 1]) }
            if launch.level == .name { drawPin(pin, .target) }
            return
        }
        body.isolate(nil)
        switch launch.level {
        case .name:
            let keys = names(question.light)
            body.light(Dictionary(keys.map { ($0, BodyScene.Tone.target) }, uniquingKeysWith: { a, _ in a }), surround: .ghost)
            controller.frame(keys, room: 2.4, least: 0.13)
        case .find:
            body.light([:], surround: .solid)
            if let region = launch.set?.region, region.count > 1 {
                let keys = names(region)
                body.isolate(Set(keys))
                controller.frame(keys, room: 1.1, least: 0.1)
            } else {
                controller.home()
            }
        case .describe:
            body.light([:], surround: .solid)
            controller.home()
        }
    }

    private func drawPin(_ pin: Atlas.Pin, _ tone: BodyScene.Tone, at point: SIMD3<Float>? = nil) {
        let r = controller.body.bounds(of: names(pin.context))?.radius ?? 0.2
        let points = point.map { [$0] } ?? ([pin.at] + pin.also).map { SIMD3($0[0], $0[1], $0[2]) }
        controller.body.pin(at: launch.level == .name && point == nil && tone == .target ? [points[0]] : points, tone: tone, size: max(0.0018, r * 0.02))
    }

    // MARK: Answers

    private func tapped(_ key: String?, _ point: SIMD3<Float>?) {
        guard launch.level == .find, ready else { return }
        switch phase { case .asking, .aimed: break; default: return }
        guard let key, let part = atlas.partIndex[key] else {
            aim = nil
            phase = .asking
            controller.body.clearPins()
            controller.body.light([:], surround: .solid)
            return
        }
        aim = (part, point)
        phase = .aimed(part: part)
        if let pin = structure.pin, let point {
            drawPin(pin, .target, at: point)
        } else {
            controller.body.light([key: .target], surround: .solid)
        }
    }

    /// Takes what is aimed at off the body, to reach what lies under it.
    func hideAimed() {
        guard let aim else { return }
        away.insert(atlas.parts[aim.part].k)
        self.aim = nil
        phase = .asking
        controller.body.light([:], surround: .solid)
        controller.body.hide(away.union(out))
    }

    func chooseAimed() {
        guard let aim else { return }
        let right = builder.isRight(question, part: aim.part, at: aim.point)
        var said = atlas.parts[aim.part].l
        if let pin = structure.pin, let p = aim.point, let n = QuizBuilder.neighbour(pin, p) { said = n }
        judge(right, said: right ? nil : said, wrong: right || structure.pin != nil ? nil : aim.part)
    }

    func choose(_ option: Int) {
        guard phase == .asking else { return }
        picked = option
        judge(option == question.answer, said: nil, wrong: nil)
    }

    func giveUp() { judge(false, said: nil, wrong: nil) }

    private func judge(_ right: Bool, said: String?, wrong: Int?) {
        results.append(Result(structure: question.structure, right: right))
        log.answered(structure.id, right: right)
        phase = .answered(right: right, said: said)
        let body = controller.body
        body.hide(out)
        if let pin = structure.pin {
            drawPin(pin, .right)
            if let b = body.bounds(of: names(pin.context)) { controller.frame(center: b.center, radius: b.radius, direction: SIMD3(pin.dir[0], pin.dir[1], pin.dir[2])) }
            return
        }
        let keys = names(question.light)
        var tones = Dictionary(keys.map { ($0, BodyScene.Tone.right) }, uniquingKeysWith: { a, _ in a })
        if let wrong { tones[atlas.parts[wrong].k] = .wrong }
        body.isolate(nil)
        body.light(tones, surround: .ghost)
        controller.frame(Array(tones.keys), room: 2.2, least: 0.13)
    }

    func next() {
        picked = nil
        if index + 1 >= questions.count {
            if let set = launch.set, !launch.sample { log.finished("\(set.id)|\(launch.level.rawValue)", right: rightCount, asked: questions.count) }
            phase = .done
            return
        }
        index += 1
        phase = .asking
        show()
    }
}
