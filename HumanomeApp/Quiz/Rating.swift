import Foundation

/// When the App Store's own rating sheet may be asked for: when someone has just done well, from the third round on, after
/// a round with four in five right, and at most once in four months. Apple decides whether its sheet shows.
enum Rating {
    private static let key = "rating-asked"
    private static let apart: TimeInterval = 120 * 86_400

    static func isTime(rounds: Int, share: Double, last: Date?, now: Date = .now) -> Bool {
        rounds >= 3 && share >= 0.8 && (last.map { now.timeIntervalSince($0) > apart } ?? true)
    }

    /// True once when it is time, which it then keeps.
    static func take(rounds: Int, share: Double, now: Date = .now) -> Bool {
        let kept = UserDefaults.standard
        guard isTime(rounds: rounds, share: share, last: kept.object(forKey: key) as? Date, now: now) else { return false }
        kept.set(now, forKey: key)
        return true
    }
}
