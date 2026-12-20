import XCTest

@MainActor
final class Lexicon_LengthenUITests: XCTestCase {
    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 6), "Missing \(element)", file: file, line: line)
        element.tap()
    }

    private func snapshot(_ app: XCUIApplication, name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-inMemoryLibrary"]
        app.launch()
        XCTAssertTrue(app.buttons["Try Starter Words"].waitForExistence(timeout: 10))
        return app
    }

    func testStarterWordsPracticeAndReview() {
        let app = launch()
        snapshot(app, name: "Welcome")
        tap(app.buttons["Try Starter Words"])
        XCTAssertTrue(app.buttons["word-butterfly"].waitForExistence(timeout: 4))
        snapshot(app, name: "Dictionary")
        tap(app.buttons["word-butterfly"])
        let syllable = app.buttons["Syllable 1, but"]
        XCTAssertTrue(syllable.waitForExistence(timeout: 5))
        tap(app.buttons["word-voice"])
        tap(app.buttons["Michael (AI)"])
        snapshot(app, name: "Sounds")
        tap(app.buttons["Speak example sentence"])
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 2))
        tap(app.buttons["Stop"])
        tap(app.buttons["Speak word"])
        tap(app.buttons["Slow"])
        tap(app.buttons["By syllable"])
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 2))
        snapshot(app, name: "Syllables")
        XCTAssertTrue(app.buttons["Stop"].waitForNonExistence(timeout: 12))
        tap(app.buttons["By syllable"])
        tap(app.buttons["Stop"])
        XCTAssertFalse(app.buttons["Stop"].exists)
        tap(syllable)
        let firstSound = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sound 1,'")).firstMatch
        let lastSound = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sound 7,'")).firstMatch
        tap(firstSound)
        XCTAssertTrue(firstSound.isSelected)
        tap(lastSound)
        XCTAssertTrue(lastSound.isSelected)
        XCTAssertFalse(firstSound.isSelected)
        snapshot(app, name: "Phoneme")
        tap(app.buttons["Practice Spelling"])
        tap(app.buttons["Play Word"])
        let practice = app.scrollViews.containing(.button, identifier: "Play Word")
        tap(practice.buttons["Slow"])
        XCTAssertFalse(practice.staticTexts["butterfly"].exists)
        snapshot(app, name: "Spelling")
        let spelling = app.textFields["Type the spelling"]
        tap(spelling)
        spelling.typeText("butterfly")
        tap(app.buttons["Check"])
        XCTAssertTrue(app.staticTexts["Nice work!"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Check"].exists)
        tap(app.buttons["Done"])
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.buttons["word-bird"])
        let firstSuccess = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1 correct'"))
        XCTAssertTrue(app.buttons["Practice Spelling"].waitForExistence(timeout: 4))
        XCTAssertEqual(firstSuccess.count, 0)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '0 correct'")).count >= 2)

        tap(app.tabBars.buttons["Learn"])
        snapshot(app, name: "Learn")
        tap(app.buttons["Browse"])
        tap(app.buttons["Listen"])
        tap(app.buttons["Slow"])
        tap(app.buttons["Next"])
        tap(app.buttons["Done"])
        tap(app.buttons["Start Review Session"])
        tap(app.buttons["Slow"])
        for index in 0..<5 {
            tap(app.buttons["Show Definition"])
            if index == 0 { snapshot(app, name: "Review") }
            tap(app.buttons[index == 0 ? "Missed" : "Got It"])
        }
        XCTAssertTrue(app.staticTexts["4 of 5 correct"].waitForExistence(timeout: 3))
        tap(app.buttons["Done"])
        XCTAssertTrue(app.staticTexts["7 cards ready"].waitForExistence(timeout: 5))
    }

    func testVoicePreviews() {
        let app = launch()
        tap(app.buttons["Try Starter Words"])
        tap(app.tabBars.buttons["Profile"])
        let preview = app.buttons["Preview Voice"]
        // Keep the accent picker and the preview together between the bars in landscape.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.43))
        for _ in 0..<8 {
            if preview.exists, preview.isHittable, preview.frame.midY < app.frame.height * 0.8 { break }
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0.2)
        }
        snapshot(app, name: "Voices")
        tap(preview)
        tap(app.buttons["Slow"])
        tap(app.buttons["word-voice"])
        tap(app.buttons["Heart (AI)"])
        tap(preview)
        tap(app.buttons["speech-accent"])
        tap(app.buttons["United Kingdom"])
        tap(preview)
        tap(app.buttons["speech-voice"])
        XCTAssertTrue(app.buttons["Automatic"].waitForExistence(timeout: 3))
        snapshot(app, name: "VoiceChoices")
        tap(app.buttons["Automatic"])
    }

    func testPersonalWordAndRemovingOneEntry() {
        let app = launch()
        tap(app.buttons["Add My Own Word"])
        let field = app.textFields["Spelling"]
        tap(field)
        field.typeText("pebble")
        snapshot(app, name: "Adding")
        tap(app.buttons["Add"])
        tap(app.buttons["Add Definition"])
        let meaning = app.textFields["Meaning"]
        tap(meaning)
        meaning.typeText("A small smooth stone.")
        tap(app.buttons["Save"])
        XCTAssertTrue(app.staticTexts["A small smooth stone."].waitForExistence(timeout: 5))
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.buttons["Library"])
        tap(app.buttons["Try Starter Words"])
        tap(app.buttons["Done"])
        tap(app.buttons["Preferences"])
        tap(app.buttons["Remove bird from lexicon"])
        tap(app.buttons["Done"])
        XCTAssertTrue(app.buttons["word-butterfly"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["word-bird"].exists)
        tap(app.tabBars.buttons["Learn"])
        XCTAssertTrue(app.staticTexts["12 cards ready"].waitForExistence(timeout: 5))
    }

    func testComposeAndSave() {
        let app = launch()
        tap(app.buttons["Try Starter Words"])
        tap(app.tabBars.buttons["Sentences"])
        tap(app.buttons["buildSentence"])
        tap(app.buttons["bird"])
        tap(app.buttons["sing"])
        XCTAssertTrue(app.staticTexts["The bird sings."].waitForExistence(timeout: 4))
        tap(app.buttons["word-voice"])
        tap(app.buttons["Heart (AI)"])
        tap(app.buttons["Narrate"])
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Narrate"].waitForExistence(timeout: 12))
        tap(app.buttons["Slow"])
        tap(app.buttons["Stop"])
        tap(app.buttons["saveSentence"])
        XCTAssertTrue(app.buttons["New Sentence"].waitForExistence(timeout: 5))
        snapshot(app, name: "Sentence")
        tap(app.navigationBars.buttons.element(boundBy: 0))
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'The bird sings.'")).firstMatch)
        tap(app.buttons["word-voice"])
        tap(app.buttons["Michael (AI)"])
        snapshot(app, name: "SavedSentence")
        tap(app.buttons["Slow"])
        XCTAssertTrue(app.buttons["Stop Narration"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Narrate Words"].waitForExistence(timeout: 12))
        tap(app.buttons["Narrate Words"])
        XCTAssertTrue(app.buttons["Stop Narration"].waitForNonExistence(timeout: 6))
        tap(app.tabBars.buttons["Profile"])
        XCTAssertTrue(app.staticTexts["40 points"].waitForExistence(timeout: 5))
        snapshot(app, name: "Profile")
    }
}
