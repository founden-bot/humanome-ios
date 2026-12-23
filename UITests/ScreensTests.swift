import StoreKitTest
import XCTest

/// Opens the app and keeps pictures of it.
class Walk: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ask.agreed", "YES"]
    }

    func keep(_ name: String, after seconds: TimeInterval = 1.2) {
        Thread.sleep(forTimeInterval: seconds)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func start(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
        XCTAssertTrue(app.otherElements["body"].waitForExistence(timeout: 60) || app.descendants(matching: .any)["body"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 5)
    }

    func tab(_ name: String) {
        let b = app.tabBars.buttons[name].exists ? app.tabBars.buttons[name] : app.buttons[name].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 20), name)
        b.tap()
    }

    var body: XCUIElement { app.descendants(matching: .any)["body"].firstMatch }
    var partTitle: XCUIElement { app.descendants(matching: .any)["part-title"].firstMatch }

    func open(set: String, level: String) {
        tab("Practice")
        let row = app.buttons[set]
        for _ in 0 ..< 12 where !row.isHittable { app.swipeUp(velocity: .slow) }
        row.tap()
        XCTAssertTrue(app.buttons[level].waitForExistence(timeout: 10))
        app.buttons[level].tap()
    }

    func ask(_ question: String) {
        let field = app.textFields["ask"].exists ? app.textFields["ask"] : app.textViews["ask"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(question)
        app.buttons["send-question"].tap()
        XCTAssertTrue(app.buttons["Report"].waitForExistence(timeout: 90), "the tutor answers")
    }

    func find(_ words: String) {
        app.buttons["search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(words)
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch.waitForExistence(timeout: 10))
    }
}

/// The App Store's pictures: the app itself, framed on the upper body so they suit every age.
final class StoreTests: Walk {
    private let upper = ["-demo.frame", "0,1.33,0,0.2"]

    func test1Body() {
        start(["-demo.layers", "skeleton,cardiovascular,organs"] + upper)
        keep("01-body", after: 3)
    }

    func test2Tutor() {
        start()
        ask("How does blood flow through the heart?")
        keep("06-tutor", after: 5)
    }

    func test3Muscles() {
        start(["-demo.layers", "skeleton,muscular"])
        keep("14-muscles", after: 3)
    }

    func test4NameIt() {
        start(["-demo.pro", "YES"])
        open(set: "set-heart", level: "level-name")
        XCTAssertTrue(app.buttons["option-0"].waitForExistence(timeout: 30))
        keep("08-name-it", after: 6)
    }

    func test5FindIt() {
        start(["-demo.pro", "YES"])
        open(set: "set-heart", level: "level-find")
        XCTAssertTrue(app.buttons["Show me"].waitForExistence(timeout: 30))
        // A tap counts once the body is there, and so does this button.
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: app.buttons["Show me"])
        wait(for: [ready], timeout: 60)
        keep("11-asked", after: 3)
        // The heart stands between its vessels: a tap can fall in a gap, and then nothing is aimed at.
        for y in [0.46, 0.5, 0.42, 0.54, 0.38] where !app.buttons["Choose this"].exists {
            body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).tap()
            _ = app.buttons["Choose this"].waitForExistence(timeout: 4)
        }
        keep("12-find-it", after: 2)
        XCTAssertTrue(app.buttons["Choose this"].exists, "a tap on the heart aims at a part")
    }

    func test6Nerves() {
        start(["-demo.layers", "skeleton,nervous", "-demo.dark", "YES"] + upper)
        keep("15-nerves", after: 3)
    }

    func test7Part() {
        start()
        find("latissimus")
        app.buttons.containing(NSPredicate(format: "label CONTAINS[c] 'latissimus dorsi muscle'")).firstMatch.tap()
        XCTAssertTrue(partTitle.waitForExistence(timeout: 15))
        keep("04-part", after: 5)
    }
}

/// Walks the app as a student would and keeps a picture of each screen.
final class ScreensTests: Walk {
    func test1BodySearchAndPart() {
        start()
        keep("01-body")
        app.descendants(matching: .any)["body"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)).tap()
        XCTAssertTrue(app.descendants(matching: .any)["part-title"].firstMatch.waitForExistence(timeout: 10), "a tap on the body opens a part")
        keep("02-tapped")
        app.buttons["search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("deltoid")
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] 'deltoid muscle'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        keep("03-search")
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["part-title"].firstMatch.waitForExistence(timeout: 15))
        keep("04-part", after: 4)
        app.buttons["layers"].tap()
        keep("05-layers")
    }

    func test2Tutor() {
        start()
        ask("How does blood flow through the heart?")
        keep("06-tutor", after: 4)
    }

    func test3Quiz() {
        start()
        tab("Practice")
        keep("07-practice")
        app.buttons["start-first"].tap()
        XCTAssertTrue(app.buttons["option-0"].waitForExistence(timeout: 30))
        keep("08-name-it", after: 5)
        for i in 0 ..< 10 {
            app.buttons["option-0"].tap()
            XCTAssertTrue(app.buttons["next"].waitForExistence(timeout: 10))
            if i == 0 { keep("09-answered", after: 3) }
            app.buttons["next"].tap()
            if i < 9 { XCTAssertTrue(app.buttons["option-0"].waitForExistence(timeout: 15)) }
        }
        XCTAssertTrue(app.buttons["Another round"].waitForExistence(timeout: 10), "a round ends in its score")
        keep("10-score")
    }

    func test4FindIt() {
        start(["-demo.pro", "YES"])
        tab("Practice")
        let row = app.buttons["set-heart"]
        for _ in 0 ..< 12 where !row.isHittable { app.swipeUp(velocity: .slow) }
        row.tap()
        XCTAssertTrue(app.buttons["level-find"].waitForExistence(timeout: 10))
        keep("11-set")
        app.buttons["level-find"].tap()
        XCTAssertTrue(app.buttons["Show me"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 4)
        app.descendants(matching: .any)["body"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)).tap()
        XCTAssertTrue(app.buttons["Choose this"].waitForExistence(timeout: 10), "a tap aims at a part")
        keep("12-find-it", after: 2)
        app.buttons["Choose this"].tap()
        XCTAssertTrue(app.buttons["next"].waitForExistence(timeout: 10))
        keep("13-found", after: 3)
    }

    /// The external genitals: a switch under the layers, and a part opened by its name brings them.
    func testOnAsk() {
        start()
        func flip() {
            app.buttons["layers"].tap()
            let row = app.switches["layer-genitals"]
            for _ in 0 ..< 4 where !row.isHittable { app.swipeUp() }
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        flip()
        XCTAssertEqual(app.switches["layer-genitals"].value as? String, "1")
        keep("22-ask-switch")
        app.buttons["Done"].tap()
        keep("23-ask-on", after: 2)
        flip()
        app.buttons["Done"].tap()
        keep("24-ask-off", after: 2)
        find("testis")
        app.buttons.containing(NSPredicate(format: "label BEGINSWITH[c] 'testis'")).firstMatch.tap()
        XCTAssertTrue(partTitle.waitForExistence(timeout: 15))
        keep("25-ask-part", after: 4)
    }

    func test5Muscles() {
        start(["-demo.layers", "skeleton,muscular"])
        keep("14-muscles", after: 4)
    }

    func test6NervesDark() {
        start(["-demo.layers", "skeleton,nervous", "-demo.dark", "YES"])
        keep("15-nerves", after: 4)
    }

    /// Buys Pro as a student does. With Apple's dialogs off, the purchase goes through by itself; with them on, the
    /// payment sheet itself is confirmed.
    func test7ProAndYou() throws { try buyPro(sheet: false) }
    func test9ProOnTheSheet() throws { try buyPro(sheet: true) }

    private func buyPro(sheet: Bool) throws {
        let session = try SKTestSession(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "Humanome", withExtension: "storekit")))
        session.resetToDefaultState()
        session.disableDialogs = !sheet
        session.clearTransactions()
        start()
        tab("You")
        keep("16-you")
        app.buttons["see-pro"].tap()
        XCTAssertTrue(app.buttons["subscribe"].waitForExistence(timeout: 20), "both plans load")
        keep("17-pro")
        app.buttons["subscribe"].tap()
        if sheet {
            // Apple's own sheet: drawn over the app by the system, so it is looked for in both.
            keep("17-sheet", after: 6)
            let places = [XCUIApplication(bundleIdentifier: "com.apple.springboard"), app!, XCUIApplication(bundleIdentifier: "com.apple.PassbookUIService"), XCUIApplication(bundleIdentifier: "com.apple.ios.StoreKitUIService")]
            for place in places {
                let confirm = place.buttons.matching(NSPredicate(format: "label ==[c] 'Subscribe' OR label ==[c] 'Confirm' OR label ==[c] 'Purchase'")).firstMatch
                if confirm.waitForExistence(timeout: 4) { confirm.tap(); break }
            }
            keep("17-confirmed", after: 4)
            for place in places.prefix(2) where place.buttons["OK"].exists { place.buttons["OK"].tap() }
        } else {
            keep("17-paying", after: 4)
        }
        let on = app.staticTexts["You have Pro"].firstMatch.waitForExistence(timeout: 30)
        keep(on ? "18-bought" : "18-not-bought")
        XCTAssertTrue(on, "buying opens Pro")
        XCTAssertFalse(session.allTransactions().isEmpty, "Apple holds the purchase")
        session.clearTransactions()
    }

    func test8Library() {
        start()
        tab("Library")
        keep("19-library")
        let c = app.staticTexts["Heart attack"].firstMatch
        for _ in 0 ..< 8 where !c.isHittable { app.swipeUp(velocity: .slow) }
        c.tap()
        XCTAssertTrue(app.buttons["See it on the body"].waitForExistence(timeout: 10))
        keep("20-condition")
        app.buttons["See it on the body"].tap()
        keep("21-on-the-body", after: 5)
    }
}

/// The app in each of its languages, with a picture of every screen: words that do not fit show here first.
final class LanguageTests: Walk {
    func testDe() { walk("de", "de_DE") }
    func testEs() { walk("es", "es_ES") }
    func testPt() { walk("pt-BR", "pt_BR") }
    func testFr() { walk("fr", "fr_FR") }
    func testIt() { walk("it", "it_IT") }
    func testNl() { walk("nl", "nl_NL") }

    private func walk(_ language: String, _ locale: String) {
        func shot(_ name: String, after seconds: TimeInterval = 1.5) { keep("\(language)-\(name)", after: seconds) }
        func tab(_ i: Int) { app.tabBars.buttons.element(boundBy: i).tap() }
        start(["-AppleLanguages", "(\(language))", "-AppleLocale", locale])
        shot("body")
        app.buttons["search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("latissimus")
        shot("search")
        app.buttons.containing(NSPredicate(format: "label CONTAINS[c] 'latissimus' OR label CONTAINS[c] 'dors' OR label CONTAINS[c] 'grand'")).firstMatch.tap()
        XCTAssertTrue(partTitle.waitForExistence(timeout: 15))
        XCTAssertFalse(partTitle.label.contains("muscle ("), "a name in English: \(partTitle.label)")
        shot("part", after: 4)
        app.buttons["layers"].tap()
        shot("layers")
        app.terminate()
        start(["-demo.pro", "YES"])
        tab(1)
        shot("practice")
        let row = app.buttons["set-heart"]
        for _ in 0 ..< 12 where !row.isHittable { app.swipeUp(velocity: .slow) }
        row.tap()
        XCTAssertTrue(app.buttons["level-describe"].waitForExistence(timeout: 10))
        shot("levels")
        app.buttons["level-describe"].tap()
        XCTAssertTrue(app.buttons["option-0"].waitForExistence(timeout: 30))
        shot("describe", after: 4)
        app.buttons["option-0"].tap()
        shot("verdict")
        app.terminate()
        app.launchArguments.removeLast(2)
        start()
        tab(2)
        shot("library")
        tab(3)
        shot("you")
        app.buttons["see-pro"].tap()
        shot("pro", after: 4)
    }
}

/// The App Store's pictures in each language: the same six as StoreTests, in the app's own words.
final class StoreInLanguagesTests: Walk {
    func testDe() { pictures("de", "de_DE", "Wie fließt das Blut durch das Herz?", "Melden", "Üben") }
    func testEs() { pictures("es", "es_ES", "¿Cómo circula la sangre por el corazón?", "Reportar", "Practicar") }
    func testPt() { pictures("pt-BR", "pt_BR", "Como o sangue flui pelo coração?", "Reportar", "Praticar") }
    func testFr() { pictures("fr", "fr_FR", "Comment le sang circule-t-il dans le cœur ?", "Signaler", "S'exercer") }
    func testIt() { pictures("it", "it_IT", "Come scorre il sangue nel cuore?", "Segnala", "Esercitati") }
    func testNl() { pictures("nl", "nl_NL", "Hoe stroomt het bloed door het hart?", "Melden", "Oefenen") }

    private func pictures(_ language: String, _ locale: String, _ question: String, _ report: String, _ practice: String) {
        let plain = app.launchArguments + ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        let upper = ["-demo.frame", "0,1.33,0,0.2"]
        func open(_ extra: [String]) { app.terminate(); app.launchArguments = plain; start(extra) }
        func shot(_ name: String, after seconds: TimeInterval = 3) { keep("\(language)-\(name)", after: seconds) }
        open(["-demo.layers", "skeleton,cardiovascular,organs"] + upper)
        shot("01-body")
        open(["-demo.layers", "skeleton,muscular"])
        shot("14-muscles")
        open(["-demo.layers", "skeleton,nervous", "-demo.dark", "YES"] + upper)
        shot("15-nerves")
        open([])
        app.buttons["search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("latissimus")
        let muscle = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] 'latissimus' OR label CONTAINS[c] 'dors' OR label CONTAINS[c] 'grand'")).firstMatch
        XCTAssertTrue(muscle.waitForExistence(timeout: 15))
        muscle.tap()
        XCTAssertTrue(partTitle.waitForExistence(timeout: 15))
        shot("04-part", after: 5)
        open(["-demo.pro", "YES"])
        tab(practice)
        let row = app.buttons["set-heart"]
        for _ in 0 ..< 12 where !row.isHittable { app.swipeUp(velocity: .slow) }
        row.tap()
        XCTAssertTrue(app.buttons["level-name"].waitForExistence(timeout: 10))
        app.buttons["level-name"].tap()
        XCTAssertTrue(app.buttons["option-0"].waitForExistence(timeout: 30))
        shot("08-name-it", after: 6)
        open([])
        let words = app.textFields["ask"].exists ? app.textFields["ask"] : app.textViews["ask"]
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        words.tap()
        words.typeText(question)
        app.buttons["send-question"].tap()
        // The button that reports an answer stands under every one.
        XCTAssertTrue(app.buttons[report].waitForExistence(timeout: 90), "the tutor answers")
        shot("06-tutor", after: 5)
    }
}
