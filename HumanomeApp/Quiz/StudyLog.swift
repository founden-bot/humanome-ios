import Foundation
import Observation

/// What a student has practised, kept on this device: best scores, the structures missed, and the days studied.
@MainActor
@Observable
final class StudyLog {
    struct Saved: Codable {
        struct Best: Codable {
            var right: Int
            var asked: Int
            var rounds: Int
            var last: Date
            var share: Double { asked == 0 ? 0 : Double(right) / Double(asked) }
        }
        /// "set|level" to its best round.
        var best: [String: Best] = [:]
        /// Structure id to the times it still has to be answered right (a miss adds it, two right answers clear it).
        var misses: [String: Int] = [:]
        var days: [String] = []
        var answered = 0
        var right = 0
    }

    private(set) var saved = Saved()
    @ObservationIgnored private let file: URL

    init(file: URL? = nil) {
        self.file = file ?? {
            let dir = URL.applicationSupportDirectory
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir.appending(path: "study-log.json")
        }()
        if let data = try? Data(contentsOf: self.file), let s = try? JSONDecoder().decode(Saved.self, from: data) { saved = s }
    }

    private func write() {
        if let data = try? JSONEncoder().encode(saved) { try? data.write(to: file, options: .atomic) }
    }

    static func day(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    func answered(_ structure: String, right: Bool, now: Date = .now) {
        saved.answered += 1
        if right {
            saved.right += 1
            if let n = saved.misses[structure] { saved.misses[structure] = n > 1 ? n - 1 : nil }
        } else {
            saved.misses[structure] = 2
        }
        let today = Self.day(now)
        if saved.days.last != today { saved.days.append(today) }
        write()
    }

    func finished(_ key: String, right: Int, asked: Int, now: Date = .now) {
        var b = saved.best[key] ?? .init(right: 0, asked: 0, rounds: 0, last: now)
        if asked > 0, b.asked == 0 || Double(right) / Double(asked) >= b.share { b.right = right; b.asked = asked }
        b.rounds += 1
        b.last = now
        saved.best[key] = b
        write()
    }

    func best(_ set: String, _ level: QuizLevel) -> Double? { saved.best["\(set)|\(level.rawValue)"]?.share }

    /// The best score of a set at any level.
    func best(_ set: String) -> Double? { QuizLevel.allCases.compactMap { best(set, $0) }.max() }

    /// Days in a row up to today, or up to yesterday while today is still open.
    func streak(now: Date = .now) -> Int {
        let days = Set(saved.days)
        let cal = Calendar.current
        var d = now
        if !days.contains(Self.day(d)) { d = cal.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while days.contains(Self.day(d)) {
            n += 1
            d = cal.date(byAdding: .day, value: -1, to: d)!
        }
        return n
    }

    func erase() {
        saved = Saved()
        write()
    }
}
