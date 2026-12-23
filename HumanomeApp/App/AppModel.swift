import Observation
import SwiftUI

/// Why the Pro page opened: it says what the person was reaching for.
enum ProReason: Identifiable, Equatable {
    case quizzes
    case level(String)
    case parts
    case questions
    case plain

    var id: String {
        switch self {
        case .quizzes: "quizzes"
        case .level(let l): "level-\(l)"
        case .parts: "parts"
        case .questions: "questions"
        case .plain: "plain"
        }
    }
}

/// What the whole app shares, and the moves that cross its tabs.
@MainActor
@Observable
final class AppModel {
    enum Tab: Hashable { case body, practice, library, you }

    var tab: Tab = .body
    var proPage: ProReason?
    var quiz: QuizLaunch?
    var signIn = false

    let atlas = Atlas.shared
    let pro = Pro()
    let log = StudyLog()
    let explore: ExploreModel
    let tutor: Tutor

    init() {
        explore = ExploreModel(atlas: atlas)
        tutor = Tutor()
        explore.mayOpen = { [unowned self] key in
            if pro.isOn || PartAllowance.shared.open(key, limit: atlas.rules.freeParts, days: atlas.rules.windowDays) { return true }
            proPage = .parts
            return false
        }
        tutor.onAnswer = { [unowned self] answer in
            explore.light(affects: answer.highlight)
        }
        pro.onClaimed = { [unowned self] in await tutor.refresh() }
        tutor.onAllowance = { [unowned self] webPro in pro.web = webPro }
    }

    func start() async {
        #if DEBUG
        // The screen tests open the app in a known state.
        let demo = UserDefaults.standard
        if let layers = demo.string(forKey: "demo.layers") { explore.show(Set(layers.split(separator: ",").map(String.init))) }
        if demo.bool(forKey: "demo.pro") {
            pro.web = true
            return
        }
        #endif
        // Side by side: a slow App Store holds up nothing else.
        async let store: Void = pro.start()
        await tutor.refresh()
        await store
    }

    /// Opens a part on the 3D body from anywhere in the app.
    func show(part: Int) {
        tab = .body
        tutor.isOpen = false
        explore.open(part, bring: true)
    }

    func show(condition: Atlas.Condition) {
        tab = .body
        tutor.isOpen = false
        explore.light(affects: condition.a, title: condition.n)
    }

    func ask(_ question: String, about part: Int? = nil) {
        tab = .body
        Task { await tutor.send(question, part: part.map { atlas.parts[$0] }) }
    }

    /// Starts a quiz: whole where it is open to this person, its five-question sample where it is Pro.
    func practise(_ set: Atlas.QuizSet, level: QuizLevel) {
        let open = pro.isOn || (set.isFree && level == .name)
        quiz = QuizLaunch(set: set, level: level, sample: !open)
    }
}

/// The parts a free reader has opened in the last weeks, counted once each. Pro has no count.
final class PartAllowance {
    static let shared = PartAllowance()
    private let key = "parts.opened"
    private var opened: [String: Date]

    private init() {
        opened = (UserDefaults.standard.dictionary(forKey: key) as? [String: Date]) ?? [:]
    }

    /// Both sides of a pair are one part.
    private func same(_ k: String) -> String { k.hasSuffix(".l") || k.hasSuffix(".r") ? String(k.dropLast(2)) : k }

    private func current(days: Int) -> [String: Date] {
        let from = Date().addingTimeInterval(-Double(days) * 86400)
        return opened.filter { $0.value > from }
    }

    func used(days: Int) -> Int { current(days: days).count }

    func open(_ part: String, limit: Int, days: Int) -> Bool {
        opened = current(days: days)
        let k = same(part)
        if opened[k] == nil {
            guard opened.count < limit else { return false }
            opened[k] = Date()
            UserDefaults.standard.set(opened, forKey: key)
        }
        return true
    }
}
