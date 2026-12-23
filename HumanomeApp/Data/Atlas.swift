import Foundation

/// The body's reference, exactly as the site has it: exported from the site's own modules by
/// tools/export-data.mjs into atlas.json. Nothing about anatomy is written in this app.
struct Atlas: Decodable {
    struct BodySystem: Decodable, Identifiable, Hashable {
        let id: String
        var label: String
        var blurb: String
        let swatch: String
        let on: Bool
    }

    /// One named part of the 3D body. `k` is the model's own name, the part's identity everywhere.
    struct Part: Decodable {
        let k: String
        var l: String
        let s: String
        var c: String?
        var t: String
        let u: String?
        var w: String?
        let o: Int?
        var pl: String?
        let pi: Int?
        var cl: String?
        let ci: [Int]?
        let h: String?
        var n: [String]?
        /// The Latin name, where the app's language has another one for it.
        var latin: String?
    }

    struct ClueRun: Decodable, Hashable {
        let t: String
        let a: String?
    }

    struct Pin: Decodable {
        struct Rival: Decodable {
            var name: String
            let points: [[Float]]
            let reach: Float
        }
        let part: Int
        let context: [Int]
        let at: [Float]
        let also: [[Float]]
        let dir: [Float]
        let reach: Float
        var rivals: [Rival]
    }

    /// One thing a student names: a part, a pair, or several parts asked as one.
    struct Structure: Decodable {
        let id: String
        var n: String
        let s: String
        let left: [Int]?
        let right: [Int]?
        let mid: [Int]?
        let r: Int?
        var e: String?
        var f: String?
        let u: String?
        var clue: [ClueRun]?
        var pin: Pin?

        var allParts: [Int] { (left ?? []) + (right ?? []) + (mid ?? []) }
    }

    struct Section: Decodable, Identifiable {
        let id: String
        var title: String
    }

    struct Level: Decodable, Identifiable, Hashable {
        let id: String
        var label: String
        var blurb: String
        let tier: String
    }

    struct QuizSet: Decodable, Identifiable {
        let id: String
        var title: String
        var blurb: String
        let section: String
        let tier: String
        let exam: Bool?
        let items: [Int]
        let region: [Int]?
        var near: [[String]]?
        let next: [String]?

        var isFree: Bool { tier == "free" }
        var isExam: Bool { exam == true }
    }

    struct Affect: Decodable {
        var label: String
        let local: Bool
        let parts: [Int]
    }

    struct Condition: Decodable, Identifiable {
        let id: String
        var n: String
        var m: String?
        var c: String
        var t: String
        let a: [String]
        var g: [String]?
    }

    struct Rules: Decodable {
        let round: Int
        let exam: Int
        let sample: Int
        let freeParts: Int
        let freePartsNotice: Int
        let windowDays: Int
        let freeQuestions: Int
        let proQuestionsPerDay: Int
        let quizStructures: Int
    }

    private(set) var systems: [BodySystem]
    private(set) var parts: [Part]
    /// The external genitals: drawn only when asked for, see `leftOut`.
    let onAsk: Set<Int>
    private(set) var structures: [Structure]
    private(set) var sections: [Section]
    private(set) var levels: [Level]
    private(set) var sets: [QuizSet]
    private(set) var affects: [String: Affect]
    private(set) var conditions: [Condition]
    let rules: Rules

    // Built once after decoding.
    private(set) var partIndex: [String: Int] = [:]
    private(set) var setIndex: [String: Int] = [:]
    private(set) var folded: [String] = []
    /// The telling words of each structure's name, which a quiz's wrong answers are chosen by.
    private(set) var telling: [Set<String>] = []

    private enum CodingKeys: String, CodingKey {
        case systems, parts, onAsk, structures, sections, levels, sets, affects, conditions, rules
    }

    /// What a view of the body leaves out: the external genitals, unless one of them is open. One that is lit is drawn.
    func leftOut(open part: Int? = nil, lit: [Int] = []) -> Set<Int> {
        if let part, onAsk.contains(part) { return [] }
        return onAsk.subtracting(lit)
    }

    /// The same for a quiz round. A round that asks for one of them shows them all from its first question, so the body
    /// never gives an answer away.
    func leftOut(asking structures: [Int]) -> Set<Int> {
        structures.contains { !onAsk.isDisjoint(with: self.structures[$0].allParts) } ? [] : onAsk
    }

    static func load(from url: URL, words: Words? = Words.current) throws -> Atlas {
        var atlas = try JSONDecoder().decode(Atlas.self, from: Data(contentsOf: url, options: .mappedIfSafe))
        atlas.partIndex = Dictionary(atlas.parts.enumerated().map { ($1.k, $0) }, uniquingKeysWith: { a, _ in a })
        atlas.setIndex = Dictionary(atlas.sets.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        // Wrong answers are chosen by the English names, so a quiz is equally hard in every language.
        atlas.telling = atlas.structures.map { QuizBuilder.words($0.n) }
        let wholes = atlas.wholes
        atlas.folded = atlas.parts.enumerated().map { Atlas.names($1) + (wholes[$0] ?? "") }
        if let words {
            atlas.speak(words)
            // A search finds a part by its name in the app's language, in English and in Latin.
            let wholes = atlas.wholes
            atlas.folded = atlas.folded.enumerated().map { Atlas.names(atlas.parts[$0]) + (wholes[$0] ?? "") + " | " + $1 }
        }
        return atlas
    }

    /// The whole a part belongs to, by its number: the heart is drawn as its chambers and valves, and a search for "heart"
    /// has to find them. Only for wholes of three parts and more.
    private var wholes: [Int: String] {
        var of: [Int: String] = [:]
        for s in structures where s.pin == nil && s.allParts.count > 2 {
            let name = " | " + Atlas.fold([s.n, s.e].compactMap { $0 }.joined(separator: " | "))
            for i in s.allParts { of[i, default: ""] += name }
        }
        return of
    }

    private static func names(_ p: Part) -> String {
        fold(([p.l] + (p.n ?? []) + [p.c, p.w, p.latin].compactMap { $0 }).joined(separator: " | "))
    }

    /// Puts everything it says into the words' language. What the words lack stays English.
    private mutating func speak(_ words: Words) {
        func put(_ s: inout String) { if let t = words.words[s] { s = t } }
        func put(_ s: inout String?) { if let old = s, let t = words.words[old] { s = t } }
        for i in systems.indices { put(&systems[i].label); put(&systems[i].blurb) }
        for i in parts.indices {
            parts[i].latin = words.latin[Atlas.unsided(parts[i].l)]
            put(&parts[i].l); put(&parts[i].c); put(&parts[i].t); put(&parts[i].w); put(&parts[i].pl); put(&parts[i].cl)
            // Where a language has one word for both, the everyday name says nothing more.
            if let c = parts[i].c, c.lowercased() == Atlas.unsided(parts[i].l).lowercased() { parts[i].c = nil }
            parts[i].n = parts[i].n?.map { words.words[$0] ?? $0 }
        }
        for i in structures.indices {
            put(&structures[i].n); put(&structures[i].e); put(&structures[i].f)
            if let e = structures[i].e, e.lowercased() == structures[i].n.lowercased() { structures[i].e = nil }
            if let clue = words.clues[structures[i].id] {
                structures[i].clue = clue.enumerated().filter { !$1.isEmpty }.map { $0 % 2 == 0 ? ClueRun(t: $1, a: nil) : ClueRun(t: "", a: $1) }
            }
            for r in (structures[i].pin?.rivals ?? []).indices { put(&structures[i].pin!.rivals[r].name) }
        }
        for i in sections.indices { put(&sections[i].title) }
        for i in levels.indices { put(&levels[i].label); put(&levels[i].blurb) }
        for i in sets.indices {
            put(&sets[i].title); put(&sets[i].blurb)
            sets[i].near = sets[i].near?.map { $0.map { words.words[$0] ?? $0 } }
        }
        for id in affects.keys { put(&affects[id]!.label) }
        for i in conditions.indices {
            put(&conditions[i].n); put(&conditions[i].m); put(&conditions[i].c); put(&conditions[i].t)
            conditions[i].g = conditions[i].g?.map { words.words[$0] ?? $0 }
        }
    }

    /// A name without the side it carries in brackets, "(left)" or "(links)".
    static func unsided(_ name: String) -> String {
        name.replacingOccurrences(of: #"\s*\((left|right|izq\.|der\.|esq\.|dir\.|gauche|droite|sx|dx|links|rechts)\)$"#, with: "", options: .regularExpression)
    }

    /// The bundled reference. A build without it cannot ship (the release check opens it), so a missing file is a
    /// broken build and nothing else.
    static let shared: Atlas = {
        guard let url = Bundle.main.url(forResource: "atlas", withExtension: "json", subdirectory: "Data"),
              let atlas = try? Atlas.load(from: url)
        else { fatalError("atlas.json is missing from the app") }
        return atlas
    }()

    /// As people type it: without accents, and "coeur" for "cœur".
    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "œ", with: "oe").replacingOccurrences(of: "æ", with: "ae").replacingOccurrences(of: "ß", with: "ss")
    }

    func part(_ key: String) -> Part? { partIndex[key].map { parts[$0] } }
    func set(_ id: String) -> QuizSet? { setIndex[id].map { sets[$0] } }
    func system(_ id: String) -> BodySystem? { systems.first { $0.id == id } }

    /// Parts whose names hold every word of the query, whole-name and word-start matches first.
    func search(_ query: String, limit: Int = 60) -> [Int] {
        let q = Atlas.fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        let words = q.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !words.isEmpty else { return [] }
        var hits: [(score: Int, index: Int)] = []
        for (i, text) in folded.enumerated() {
            guard words.allSatisfy({ text.contains($0) }) else { continue }
            var score = text.count / 8
            if text.hasPrefix(q) { score -= 60 }
            if text.contains(" | \(q)") { score -= 40 }
            if words.allSatisfy({ text.hasPrefix($0) || text.contains(" \($0)") }) { score -= 25 }
            // A student who types a muscle's name wants the muscle, not the sheet or the patch of skin over it.
            if parts[i].s == "skin" || (text.contains("fascia") && !q.contains("fascia")) { score += 80 }
            hits.append((score, i))
        }
        return hits.sorted { $0.score == $1.score ? parts[$0.index].l < parts[$1.index].l : $0.score < $1.score }
            .prefix(limit).map(\.index)
    }

    /// The quizzes a part is asked in, the shortest first, free ones ahead.
    func quizzes(for part: Int, limit: Int = 3) -> [QuizSet] {
        sets.filter { !$0.isExam && $0.items.contains { structures[$0].allParts.contains(part) } }
            .sorted { ($0.isFree ? 0 : 1, $0.items.count) < ($1.isFree ? 0 : 1, $1.items.count) }
            .prefix(limit).map { $0 }
    }
}
