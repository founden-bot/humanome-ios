import Foundation
import simd

enum QuizLevel: String, CaseIterable, Identifiable, Codable {
    case name, find, describe
    var id: String { rawValue }
}

/// One round about to start.
struct QuizLaunch: Identifiable {
    let id = UUID()
    let set: Atlas.QuizSet?
    let level: QuizLevel
    let sample: Bool
    /// Structures to ask instead of the set's: a review of misses.
    var only: [Int]?
    var title: String { self.set?.title ?? tr("Review your misses") }
}

struct QuizQuestion {
    let structure: Int
    /// Four names, for the levels that offer them.
    let options: [String]
    let answer: Int
    /// The parts that light as the answer: one side of a pair, all of a group.
    let light: [Int]
    /// Every part that is this structure: a tap on any of them is right.
    let accept: Set<Int>
}

/// Builds rounds by the site's own rules (src/lib/atlas/quiz.ts): fair wrong answers that never overlap the right one.
struct QuizBuilder {
    let atlas: Atlas

    static let minimum = 4

    func levels(of set: Atlas.QuizSet) -> [QuizLevel] {
        QuizLevel.allCases.filter { eligible(set, $0).count >= Self.minimum }
    }

    /// The set's items a level can ask, as positions in the set.
    func eligible(_ set: Atlas.QuizSet, _ level: QuizLevel) -> [Int] {
        set.items.indices.filter { i in
            let s = atlas.structures[set.items[i]]
            switch level {
            case .name: return true
            case .find: return s.pin != nil || !s.allParts.isEmpty
            case .describe: return s.clue != nil && (set.near?[i].count ?? 0) >= 3
            }
        }
    }

    func size(_ set: Atlas.QuizSet, _ level: QuizLevel) -> Int { eligible(set, level).count }

    func round(_ launch: QuizLaunch, misses: Set<String> = [], using rng: inout some RandomNumberGenerator) -> [QuizQuestion] {
        guard let set = launch.set else { return review(launch.only ?? [], using: &rng) }
        var places = eligible(set, launch.level)
        let limit = set.isExam ? atlas.rules.exam : atlas.rules.round
        if launch.sample {
            // The sample is the same five every time: a taste of the set, not a way through it.
            places = Array(places.prefix(atlas.rules.sample))
        } else {
            places.shuffle(using: &rng)
            // What was missed before comes back first, up to a third of the round.
            let missed = places.filter { misses.contains(atlas.structures[set.items[$0]].id) }.prefix(limit / 3)
            places = Array((missed + places.filter { !missed.contains($0) }).prefix(limit))
            places.shuffle(using: &rng)
        }
        return places.compactMap { question(set.items[$0], in: set, at: $0, level: launch.level, using: &rng) }
    }

    /// Missed structures from any set, asked by name among their own system.
    private func review(_ ids: [Int], using rng: inout some RandomNumberGenerator) -> [QuizQuestion] {
        ids.shuffled(using: &rng).prefix(atlas.rules.round).compactMap { i in
            let s = atlas.structures[i]
            let home = atlas.sets.filter { !$0.isExam && $0.items.contains(i) }.min { $0.items.count < $1.items.count }
            let pool = home?.items ?? atlas.structures.indices.filter { atlas.structures[$0].s == s.s && atlas.structures[$0].pin == nil }
            return named(i, pool: pool, using: &rng)
        }
    }

    private func question(_ i: Int, in set: Atlas.QuizSet, at place: Int, level: QuizLevel, using rng: inout some RandomNumberGenerator) -> QuizQuestion? {
        switch level {
        case .name:
            let own = atlas.structures[i].s
            return named(i, pool: set.isExam ? set.items.filter { atlas.structures[$0].s == own } : set.items, using: &rng)
        case .find:
            return QuizQuestion(structure: i, options: [], answer: -1, light: lit(i, using: &rng), accept: Set(atlas.structures[i].allParts))
        case .describe:
            let name = atlas.structures[i].n
            let wrong = Array((set.near?[place] ?? []).filter { $0 != name }.shuffled(using: &rng).prefix(3))
            guard wrong.count == 3 else { return nil }
            return choice(i, wrong, using: &rng)
        }
    }

    private func named(_ i: Int, pool: [Int], using rng: inout some RandomNumberGenerator) -> QuizQuestion? {
        var wrong = distractors(i, pool: pool, using: &rng)
        if wrong.count < 3 {
            let s = atlas.structures[i]
            let wide = atlas.structures.indices.filter { atlas.structures[$0].s == s.s && (atlas.structures[$0].pin == nil) == (s.pin == nil) }
            for n in distractors(i, pool: wide, using: &rng) where wrong.count < 3 && !wrong.contains(n) { wrong.append(n) }
        }
        guard wrong.count == 3 else { return nil }
        return choice(i, wrong, using: &rng)
    }

    private func choice(_ i: Int, _ wrong: [String], using rng: inout some RandomNumberGenerator) -> QuizQuestion {
        let name = atlas.structures[i].n
        let options = ([name] + wrong).shuffled(using: &rng)
        return QuizQuestion(structure: i, options: options, answer: options.firstIndex(of: name)!, light: lit(i, using: &rng), accept: Set(atlas.structures[i].allParts))
    }

    private func lit(_ i: Int, using rng: inout some RandomNumberGenerator) -> [Int] {
        let s = atlas.structures[i]
        if let pin = s.pin { return [pin.part] }
        let sides = [s.left, s.right].compactMap { $0 }.filter { !$0.isEmpty }
        return sides.randomElement(using: &rng) ?? s.mid ?? []
    }

    private static let filler: Set<String> = ["of", "the", "and", "to", "for", "with", "muscle", "muscles", "bone", "bones", "artery", "arteries",
                                              "vein", "veins", "nerve", "nerves", "branch", "branches", "left", "right"]

    static func words(_ name: String) -> Set<String> {
        Set(name.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.map(String.init).filter { $0.count > 2 && !filler.contains($0) })
    }

    /// Three wrong names: up to two that share a telling word ("Vastus lateralis" for "Vastus medialis"), the rest at
    /// random. A whole and a piece of it are never offered against each other, since both would be right.
    func distractors(_ target: Int, pool: [Int], using rng: inout some RandomNumberGenerator) -> [String] {
        let t = atlas.structures[target]
        let own = Set(t.allParts)
        let want = atlas.telling[target]
        let candidates = pool.filter { i in
            let s = atlas.structures[i]
            guard i != target, s.n != t.n else { return false }
            if t.pin != nil, s.pin != nil { return true }
            return own.isDisjoint(with: s.allParts)
        }.shuffled(using: &rng)
        var picked: [String] = []
        let near = candidates.map { ($0, atlas.telling[$0].intersection(want).count) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
        for (i, _) in near where picked.count < 2 && !picked.contains(atlas.structures[i].n) { picked.append(atlas.structures[i].n) }
        for i in candidates where picked.count < 3 && !picked.contains(atlas.structures[i].n) { picked.append(atlas.structures[i].n) }
        return picked
    }

    // MARK: Judging a tap

    private static func nearest(_ points: [[Float]], _ at: SIMD3<Float>) -> Float {
        points.map { simd_distance(SIMD3<Float>($0[0], $0[1], $0[2]), at) }.min() ?? .infinity
    }

    /// A bone marking is found within its reach, when no other marking of the bone lies nearer.
    static func hits(_ pin: Atlas.Pin, _ at: SIMD3<Float>) -> Bool {
        let own = nearest([pin.at] + pin.also, at)
        return own <= pin.reach && pin.rivals.allSatisfy { nearest($0.points, at) >= own }
    }

    /// What a wrong tap on the bone landed on, if it is a marking.
    static func neighbour(_ pin: Atlas.Pin, _ at: SIMD3<Float>) -> String? {
        pin.rivals.map { ($0.name, nearest($0.points, at), $0.reach) }.filter { $0.1 <= $0.2 }.min { $0.1 < $1.1 }?.0
    }

    func isRight(_ q: QuizQuestion, part: Int, at point: SIMD3<Float>?) -> Bool {
        if let pin = atlas.structures[q.structure].pin {
            guard let point, part == pin.part else { return false }
            return Self.hits(pin, point)
        }
        return q.accept.contains(part)
    }
}
