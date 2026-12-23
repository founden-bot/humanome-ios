import SceneKit
import StoreKitTest
import XCTest
@testable import Humanome

/// Fixed randomness, so a failure can be run again.
struct Seeded: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@MainActor
final class HumanomeTests: XCTestCase {
    let atlas = Atlas.shared

    func testEveryPartIsDrawnAndEveryDrawnPartIsNamed() {
        var drawn = Set<String>()
        for s in atlas.systems {
            let meshes = BodyLibrary.shared.meshes(of: s.id)
            XCTAssertFalse(meshes.isEmpty, s.id)
            for m in meshes { drawn.insert(m.key) }
        }
        XCTAssertEqual(drawn, Set(atlas.parts.map(\.k)))
        XCTAssertGreaterThan(atlas.parts.count, 2500)
    }

    /// Every quiz at every level: four different names, one right, and no wrong answer that is also right.
    func testEveryQuizAsksFairQuestions() {
        let builder = QuizBuilder(atlas: atlas)
        var rng = Seeded(s: 7)
        let byName = Dictionary(grouping: atlas.structures, by: \.n)
        var asked = 0
        for set in atlas.sets {
            let levels = builder.levels(of: set)
            XCTAssertTrue(levels.contains(.name), set.id)
            for level in levels {
                for _ in 0 ..< 3 {
                    let qs = builder.round(QuizLaunch(set: set, level: level, sample: false), using: &rng)
                    let most = set.isExam ? atlas.rules.exam : atlas.rules.round
                    XCTAssertEqual(qs.count, min(most, builder.size(set, level)), "\(set.id) \(level)")
                    XCTAssertEqual(Set(qs.map(\.structure)).count, qs.count, "\(set.id) asks one thing twice")
                    for q in qs {
                        asked += 1
                        let s = atlas.structures[q.structure]
                        XCTAssertFalse(q.light.isEmpty, "\(s.n) lights nothing")
                        if level == .find { XCTAssertFalse(q.accept.isEmpty); continue }
                        XCTAssertEqual(Set(q.options).count, 4, "\(set.id) \(s.n)")
                        XCTAssertEqual(q.options[q.answer], s.n)
                        guard level == .name, s.pin == nil else { continue }
                        for wrong in q.options where wrong != s.n {
                            let same = (byName[wrong] ?? []).filter { $0.s == s.s && $0.pin == nil }
                            XCTAssertTrue(same.isEmpty || same.contains { Set($0.allParts).isDisjoint(with: s.allParts) }, "\(s.n) against \(wrong)")
                        }
                    }
                }
                let a = builder.round(QuizLaunch(set: set, level: level, sample: true), using: &rng)
                let b = builder.round(QuizLaunch(set: set, level: level, sample: true), using: &rng)
                XCTAssertLessThanOrEqual(a.count, atlas.rules.sample)
                XCTAssertEqual(a.map(\.structure), b.map(\.structure), "the sample of \(set.id) changes")
            }
        }
        XCTAssertGreaterThan(asked, 5000)
    }

    func testAMarkingIsFoundAtItsPinAndNotAtItsNeighbours() {
        var pins = 0
        for s in atlas.structures {
            guard let pin = s.pin else { continue }
            pins += 1
            XCTAssertTrue(QuizBuilder.hits(pin, SIMD3(pin.at[0], pin.at[1], pin.at[2])), s.n)
            for r in pin.rivals {
                for p in r.points { XCTAssertFalse(QuizBuilder.hits(pin, SIMD3(p[0], p[1], p[2])) && r.name != s.n && p != pin.at, "\(s.n) at \(r.name)") }
            }
        }
        XCTAssertGreaterThan(pins, 100)
    }

    func testSearchFindsPartsByFormalAndEverydayNames() {
        func first(_ q: String) -> String { atlas.search(q).first.map { atlas.parts[$0].l } ?? "" }
        XCTAssertTrue(first("femur").lowercased().contains("femur"), first("femur"))
        XCTAssertTrue(first("vagus").lowercased().contains("vagus"), first("vagus"))
        XCTAssertFalse(atlas.search("collarbone").isEmpty)
        XCTAssertTrue(first("deltoid").contains("muscle"), first("deltoid"))
        XCTAssertTrue(atlas.search("zzzz").isEmpty)
    }

    /// Every language the app declares holds every text, and asks fair quizzes in it.
    func testEveryLanguageIsWhole() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "atlas", withExtension: "json", subdirectory: "Data"))
        let english = try Atlas.load(from: url, words: nil)
        let languages = Bundle.main.localizations.map { String($0.prefix(2)) }.filter { $0 != "en" && $0 != "Ba" }
        XCTAssertEqual(Set(languages), ["es", "pt", "de", "fr", "it", "nl"])
        for language in languages {
            let words = try XCTUnwrap(Words.load(language), language)
            let texts = english.parts.map(\.t) + english.parts.map(\.l) + english.structures.map(\.n) + english.structures.compactMap(\.f) + english.conditions.map(\.t) + english.sets.flatMap { [$0.title, $0.blurb] }
            let lost = Set(texts).filter { words.words[$0] == nil }
            XCTAssertTrue(lost.isEmpty, "\(language) lacks \(lost.count): \(lost.prefix(3))")
            let said = try Atlas.load(from: url, words: words)
            let builder = QuizBuilder(atlas: said), plain = QuizBuilder(atlas: english)
            var rng = Seeded(s: 5)
            for (set, same) in zip(said.sets, english.sets) {
                XCTAssertEqual(builder.levels(of: set), plain.levels(of: same), "\(language) \(set.id)")
                for level in builder.levels(of: set) where level != .find {
                    for q in builder.round(QuizLaunch(set: set, level: level, sample: false), using: &rng) {
                        let s = said.structures[q.structure]
                        XCTAssertEqual(Set(q.options).count, 4, "\(language) \(set.id) \(s.n)")
                        XCTAssertEqual(q.options[q.answer], s.n)
                        if level == .describe { XCTAssertFalse((s.clue ?? []).contains { $0.a == nil && $0.t.range(of: "(?<!\\p{L})" + NSRegularExpression.escapedPattern(for: s.n) + "(?!\\p{L})", options: [.regularExpression, .caseInsensitive]) != nil }, "\(language) tells \(s.n)") }
                    }
                }
            }
            for query in ["femur", "vagus"] { XCTAssertFalse(said.search(query).isEmpty, "\(language) \(query)") }
            if language == "fr" { XCTAssertFalse(said.search("coeur").isEmpty, "coeur") }
            if language == "de" { XCTAssertFalse(said.search("fussknochen").isEmpty, "fussknochen") }
        }
    }

    /// The stores' age ratings rest on this: the external genitals are drawn when someone asks for them, never before.
    func testTheExternalGenitalsAreDrawnOnlyWhenAskedFor() throws {
        func part(_ key: String) throws -> Int { try XCTUnwrap(atlas.partIndex[key], key) }
        let testis = try part("Testis.l"), prostate = try part("Prostate"), usual = atlas.leftOut()
        for key in ["Glans penis", "Testis.l", "Testis.r", "Urogenital region.l"] { XCTAssertTrue(usual.contains(try part(key)), key) }
        XCTAssertFalse(usual.contains(prostate))
        XCTAssertEqual(atlas.leftOut(open: prostate), usual)
        XCTAssertTrue(atlas.leftOut(open: testis).isEmpty)
        // An organ someone asks about is lit whole, and brings nothing else with it.
        let organs = try XCTUnwrap(atlas.affects["reproductive"]).parts
        XCTAssertTrue(atlas.leftOut(lit: organs).isDisjoint(with: organs))
        XCTAssertTrue(atlas.leftOut(lit: try XCTUnwrap(atlas.affects["bladder"]).parts).contains(testis))
        XCTAssertEqual(atlas.leftOut(asking: try XCTUnwrap(atlas.set("major-bones")).items), usual)
        XCTAssertTrue(atlas.leftOut(asking: try XCTUnwrap(atlas.set("male-reproductive")).items).isEmpty)

        let keys = Set(usual.map { atlas.parts[$0].k }), explore = ExploreModel(atlas: atlas)
        explore.clear()
        XCTAssertEqual(explore.controller.body.hidden, keys)
        explore.genitals = true
        XCTAssertTrue(explore.controller.body.hidden.isEmpty)
        explore.resetLayers()
        XCTAssertEqual(explore.controller.body.hidden, keys)
    }

    func testEveryConditionLightsSomething() {
        for c in atlas.conditions { XCTAssertFalse(c.a.flatMap { atlas.affects[$0]?.parts ?? [] }.isEmpty, c.id) }
    }

    func testTheStudyLogCountsDaysAndMisses() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let log = StudyLog(file: file)
        let day = { (n: Double) in Date(timeIntervalSince1970: 1_798_000_000 + n * 86400) }
        log.answered("femur", right: false, now: day(0))
        log.answered("femur", right: true, now: day(1))
        XCTAssertEqual(log.saved.misses["femur"], 1)
        log.answered("femur", right: true, now: day(2))
        XCTAssertNil(log.saved.misses["femur"])
        XCTAssertEqual(log.streak(now: day(2)), 3)
        XCTAssertEqual(log.streak(now: day(3)), 3)
        XCTAssertEqual(log.streak(now: day(4)), 0)
        log.finished("a|name", right: 8, asked: 10)
        log.finished("a|name", right: 5, asked: 10)
        XCTAssertEqual(StudyLog(file: file).best("a", .name), 0.8)
    }

    /// Does one step, and fails with its name when it never ends.
    private func within(_ seconds: Double, _ step: String, _ work: @escaping @MainActor () async -> Void) async {
        let done = expectation(description: step)
        Task { await work(); done.fulfill() }
        await fulfillment(of: [done], timeout: seconds)
    }

    func testARatingIsAskedOnlyAfterDoingWellAndSeldom() {
        let now = Date(timeIntervalSince1970: 1_800_000_000), day: TimeInterval = 86_400
        XCTAssertTrue(Rating.isTime(rounds: 3, share: 0.8, last: nil, now: now))
        XCTAssertFalse(Rating.isTime(rounds: 2, share: 1, last: nil, now: now))
        XCTAssertFalse(Rating.isTime(rounds: 9, share: 0.7, last: nil, now: now))
        XCTAssertFalse(Rating.isTime(rounds: 9, share: 1, last: now - 119 * day, now: now))
        XCTAssertTrue(Rating.isTime(rounds: 9, share: 1, last: now - 121 * day, now: now))
    }

    /// The path to Pro: both plans load, a purchase opens Pro, and its end closes it.
    func testBuyingProOpensIt() async throws {
        let session = try SKTestSession(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "Humanome", withExtension: "storekit")))
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        let pro = Pro()
        await within(40, "the plans load") { await pro.load() }
        XCTAssertEqual(pro.products.count, 2)
        await within(40, "what is held is read") { await pro.start() }
        XCTAssertFalse(pro.isOn)
        let year = try XCTUnwrap(pro.year)
        var bought: Pro.Outcome?
        await within(60, "a purchase ends") { bought = await pro.buy(year) }
        XCTAssertEqual(bought, .done)
        XCTAssertTrue(pro.isOn)
        XCTAssertTrue(pro.status.hasPrefix("Yearly. Renews on"), pro.status)
        try session.expireSubscription(productIdentifier: Pro.yearly)
        // The test store takes a moment to end a plan.
        await within(40, "an ended plan is read") {
            repeat {
                try? await Task.sleep(for: .seconds(1))
                await pro.refresh()
            } while pro.isOn
        }
        XCTAssertFalse(pro.isOn)
        session.clearTransactions()
    }
}
