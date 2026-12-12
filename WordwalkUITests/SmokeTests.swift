import XCTest

/// Smoke tests from SPEC §17: first launch → skip placement → a full session → export → import.
/// Every screen is attached as a screenshot, so the layout can be checked from the test results.
final class SmokeTests: XCTestCase {
    private var dataDirectory: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        dataDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("wordwalk-uitest-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dataDirectory)
    }

    @MainActor
    func testLaunchAndNavigate() throws {
        let app = launch()

        // The first launch offers the placement test; leaving it opens Today.
        XCTAssertTrue(screen("placement", in: app).waitForExistence(timeout: 10))
        app.buttons["ui.placement.skip"].firstMatch.click()
        XCTAssertTrue(screen("today", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: dataDirectory.appendingPathComponent("wordwalk.sqlite").path))

        app.typeKey("6", modifierFlags: .command)
        XCTAssertTrue(screen("stats", in: app).waitForExistence(timeout: 5))

        // ⌘, depends on the keyboard layout in synthesized events, so click the sidebar button.
        app.buttons["sidebar.settings"].firstMatch.click()
        XCTAssertTrue(screen("settings", in: app).waitForExistence(timeout: 5))

        // Switching the interface language updates the window and the menu bar.
        app.radioButtons["English"].firstMatch.click()
        XCTAssertTrue(app.menuBars.menuBarItems["Go"].waitForExistence(timeout: 5))
        app.radioButtons["Русский"].firstMatch.click()
        XCTAssertTrue(app.menuBars.menuBarItems["Разделы"].waitForExistence(timeout: 5))

        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(screen("today", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testSessionExportImport() throws {
        let exportFile = dataDirectory.appendingPathComponent("export.json")
        let app = launch([
            "WORDWALK_DEBUG_EXPOSE_ANSWERS": "1",
            "WORDWALK_DEBUG_PANEL_FILE": exportFile.path,
            "WORDWALK_DEBUG_TAB": "backup",
        ])

        XCTAssertTrue(screen("placement", in: app).waitForExistence(timeout: 10))
        snapshot("01-placement", app)
        app.buttons["ui.placement.skip"].firstMatch.click()
        XCTAssertTrue(screen("today", in: app).waitForExistence(timeout: 5))
        snapshot("02-today", app)

        app.buttons["ui.today.startWalk"].firstMatch.click()
        XCTAssertTrue(screen("session", in: app).waitForExistence(timeout: 5))
        finishSession(in: app)
        snapshot("90-summary", app)
        app.buttons["ui.session.finish"].firstMatch.click()
        XCTAssertTrue(screen("today", in: app).waitForExistence(timeout: 5))
        snapshot("91-today-after", app)

        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(screen("words", in: app).waitForExistence(timeout: 5))
        snapshot("92-words", app)
        app.typeKey("6", modifierFlags: .command)
        XCTAssertTrue(screen("stats", in: app).waitForExistence(timeout: 5))
        snapshot("93-stats", app)

        // Export, then import the same file: every event is already present.
        app.buttons["sidebar.settings"].firstMatch.click()
        XCTAssertTrue(screen("settings", in: app).waitForExistence(timeout: 5))
        app.buttons["ui.backup.export"].firstMatch.click()
        let success = app.staticTexts["ui.notice.success"].firstMatch
        XCTAssertTrue(success.waitForExistence(timeout: 10))
        let size = (try? FileManager.default.attributesOfItem(atPath: exportFile.path)[.size] as? Int) ?? 0
        XCTAssertGreaterThan(size, 100)
        app.buttons["ui.notice.close"].firstMatch.click()
        XCTAssertTrue(success.waitForNonExistence(timeout: 5))

        app.buttons["ui.backup.import"].firstMatch.click()
        XCTAssertTrue(success.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["ui.notice.error"].exists)
        snapshot("94-import", app)
    }

    /// The placement test in English: "I know it" on every word, the first option when asked to prove it.
    @MainActor
    func testPlacementInEnglish() throws {
        let app = launch(["WORDWALK_DEBUG_LANGUAGE": "en"])
        XCTAssertTrue(screen("placement", in: app).waitForExistence(timeout: 10))
        app.buttons["ui.placement.begin"].firstMatch.click()
        let know = app.buttons["ui.placement.know"].firstMatch
        let option = app.buttons["ui.option1"].firstMatch
        let finish = app.buttons["ui.placement.finish"].firstMatch
        XCTAssertTrue(know.waitForExistence(timeout: 5))
        snapshot("p1-ask", app)
        var verified = false
        for _ in 0..<120 {
            if finish.exists { break }
            if option.exists {
                if !verified {
                    verified = true
                    snapshot("p2-verify", app)
                }
                option.click()
                // The right answer is shown for a moment before the next word.
                _ = option.waitForNonExistence(timeout: 3)
            } else if know.exists {
                know.click()
            }
        }
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        snapshot("p3-result", app)
        finish.click()
        XCTAssertTrue(screen("today", in: app).waitForExistence(timeout: 5))
        snapshot("p4-today", app)
    }

    /// Answers every exercise correctly, except one typed answer that is wrong on purpose
    /// (to see the difference view and the retry later in the session).
    /// Phase 3: the Contractions list, a "Learn new" session of contractions, phrase lists and cards.
    @MainActor
    func testPhrasesAndContractions() throws {
        let app = launch([
            "WORDWALK_DEBUG_SKIP_PLACEMENT": "1", "WORDWALK_DEBUG_SECTION": "words",
            "WORDWALK_DEBUG_WORDS_LIST": "standard", "WORDWALK_DEBUG_EXPOSE_ANSWERS": "1",
            "WORDWALK_DEBUG_LANGUAGE": "ru",
        ])
        XCTAssertTrue(screen("words", in: app).waitForExistence(timeout: 10))
        snapshot("c01-contractions", app)
        app.buttons["ui.words.learnNew"].firstMatch.click()
        XCTAssertTrue(screen("session", in: app).waitForExistence(timeout: 5))
        finishSession(in: app, prefix: "c")
        snapshot("c90-summary", app)
        app.terminate()

        for list in ["phrasal", "chunk", "idiom", "reduction", "spoken"] {
            let next = launch([
                "WORDWALK_DEBUG_SKIP_PLACEMENT": "1", "WORDWALK_DEBUG_SECTION": "words",
                "WORDWALK_DEBUG_WORDS_LIST": list, "WORDWALK_DEBUG_LANGUAGE": "ru",
            ])
            XCTAssertTrue(screen("words", in: next).waitForExistence(timeout: 10))
            snapshot("l-\(list)", next)
            next.terminate()
        }
    }

    /// Phase 4: a grammar topic page and a whole practice, with one wrong choice and one wrong fix.
    @MainActor
    func testGrammarPractice() throws {
        let app = launch([
            "WORDWALK_DEBUG_SKIP_PLACEMENT": "1", "WORDWALK_DEBUG_SECTION": "grammar",
            "WORDWALK_DEBUG_GRAMMAR_TOPIC": "g.a2.will", "WORDWALK_DEBUG_EXPOSE_ANSWERS": "1",
            "WORDWALK_DEBUG_LANGUAGE": "ru",
        ])
        XCTAssertTrue(screen("grammar", in: app).waitForExistence(timeout: 10))
        let practice = app.buttons["ui.grammar.practice"].firstMatch
        XCTAssertTrue(practice.waitForExistence(timeout: 5))
        snapshot("g01-topic", app)
        app.scrollViews.element(boundBy: 1).scroll(byDeltaX: 0, deltaY: -2000)
        snapshot("g02-topic-bottom", app)
        practice.click()
        XCTAssertTrue(screen("grammarPractice", in: app).waitForExistence(timeout: 5))

        let step = app.staticTexts["ui.debug.answer"].firstMatch
        var wrongChoice = false
        var wrongFix = false
        var shots = 10
        for _ in 0..<60 {
            XCTAssertTrue(step.waitForExistence(timeout: 5))
            let label = step.value as? String ?? ""
            let parts = label.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            let kind = String(parts.first ?? "")
            let answer = parts.count > 1 ? String(parts[1]) : ""
            switch kind {
            case "summary":
                snapshot("g90-summary", app)
                app.buttons["ui.session.finish"].firstMatch.click()
                XCTAssertTrue(practice.waitForExistence(timeout: 5))
                snapshot("g91-topic-progress", app)
                return
            case "feedback":
                app.buttons["ui.session.continue"].firstMatch.click()
            case "choose":
                var option = answer
                if !wrongChoice {
                    wrongChoice = true
                    shots += 1
                    snapshot("g\(shots)-choose", app)
                    option = answer == "option1" ? "option2" : "option1"
                }
                app.buttons["ui.\(option)"].firstMatch.click()
                if option != answer {
                    waitForChange(of: step, from: label)
                    shots += 1
                    snapshot("g\(shots)-choose-wrong", app)
                    continue
                }
            default:
                let field = app.descendants(matching: .any)["ui.session.answer"].firstMatch
                XCTAssertTrue(field.waitForExistence(timeout: 5))
                let wrong = !wrongFix
                if wrong {
                    shots += 1
                    snapshot("g\(shots)-fix", app)
                }
                app.typeKey("9", modifierFlags: wrong ? [.command, .option, .control] : [.command, .option])
                // Return checks the answer, as on the keyboard.
                field.typeText("\r")
                if wrong {
                    wrongFix = true
                    waitForChange(of: step, from: label)
                    shots += 1
                    snapshot("g\(shots)-fix-wrong", app)
                    continue
                }
            }
            waitForChange(of: step, from: label)
        }
        XCTFail("The practice did not finish.")
    }

    /// The whole flow with the keyboard only (bug of 2026-12-08: the screen under a session still took
    /// shortcuts, so Return on "Continue" could restart the session and the same exercise came back).
    @MainActor
    func testKeyboardOnly() throws {
        let app = launch(["WORDWALK_DEBUG_EXPOSE_ANSWERS": "1", "WORDWALK_DEBUG_SKIP_PLACEMENT": "1"])
        XCTAssertTrue(screen("today", in: app).waitForExistence(timeout: 10))
        let step = app.staticTexts["ui.debug.answer"].firstMatch

        // Path: ⌘Return continues the path. Inside the session the same keys must not reach the
        // Path screen underneath and start it again.
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(screen("path", in: app).waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(screen("session", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(step.waitForExistence(timeout: 5))
        let intro = step.value as? String ?? ""
        XCTAssertTrue(intro.hasPrefix("intro|"), intro)
        app.typeKey(.return, modifierFlags: [])
        waitForChange(of: step, from: intro)
        let question = step.value as? String ?? ""
        XCTAssertTrue(question.hasPrefix("chooseMeaning|"), question)
        app.typeKey(.return, modifierFlags: .command)
        waitForChange(of: step, from: question)
        XCTAssertEqual(step.value as? String, question, "⌘Return restarted the session")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(screen("path", in: app).waitForExistence(timeout: 5))

        // Today: Return starts the walk, then every step is answered from the keyboard.
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(screen("today", in: app).waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(screen("session", in: app).waitForExistence(timeout: 5))
        var intros: Set<String> = []
        for _ in 0..<300 {
            XCTAssertTrue(step.waitForExistence(timeout: 5))
            let label = step.value as? String ?? ""
            let parts = label.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            let kind = String(parts.first ?? "")
            let answer = parts.count > 1 ? String(parts[1]) : ""
            switch kind {
            case "summary":
                snapshot("keyboard-summary", app)
                app.typeKey(.return, modifierFlags: [])
                XCTAssertTrue(screen("today", in: app).waitForExistence(timeout: 5))
                return
            case "intro":
                // A new item is introduced once; a second intro means the session started over.
                XCTAssertTrue(intros.insert(answer).inserted, "The session started over at \(answer)")
                app.typeKey(.return, modifierFlags: [])
            case "feedback":
                app.typeKey(.return, modifierFlags: [])
            case "chooseMeaning":
                app.typeKey(String(answer.dropFirst("option".count)), modifierFlags: [])
            default:
                let field = app.textFields["ui.session.answer"].firstMatch
                XCTAssertTrue(field.waitForExistence(timeout: 5))
                app.typeKey("9", modifierFlags: [.command, .option])
                XCTAssertEqual(field.value as? String, answer)
                app.typeKey(.return, modifierFlags: [])
            }
            waitForChange(of: step, from: label)
        }
        XCTFail("The session did not finish.")
    }

    @MainActor
    private func finishSession(in app: XCUIApplication, prefix: String = "") {
        let step = app.staticTexts["ui.debug.answer"].firstMatch
        var seen: Set<String> = []
        var madeMistake = false
        var lastKind = ""
        for _ in 0..<300 {
            XCTAssertTrue(step.waitForExistence(timeout: 5))
            let label = step.value as? String ?? ""
            let parts = label.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            let kind = String(parts.first ?? "")
            let answer = parts.count > 1 ? String(parts[1]) : ""
            if kind == "summary" { return }
            let shotName = kind == "feedback" ? "feedback-\(lastKind)" : kind
            if seen.insert(shotName).inserted {
                snapshot("\(prefix)\(10 + seen.count)-\(shotName)", app)
            }
            switch kind {
            case "intro":
                app.buttons["ui.session.gotIt"].firstMatch.click()
            case "feedback":
                app.buttons["ui.session.continue"].firstMatch.click()
            case "chooseMeaning":
                app.buttons["ui.\(answer)"].firstMatch.click()
            default:
                // The answer is filled in by a test hook: synthesized typing follows the current
                // keyboard layout, and a Russian layout would type Cyrillic letters.
                let field = app.textFields["ui.session.answer"].firstMatch
                XCTAssertTrue(field.waitForExistence(timeout: 5))
                let wrong = !madeMistake && kind == "typeEnglish" && answer.count > 3
                app.typeKey("9", modifierFlags: wrong ? [.command, .option, .control] : [.command, .option])
                XCTAssertEqual(field.value as? String, wrong ? String(answer.dropLast()) + "q" : answer)
                if wrong {
                    madeMistake = true
                    snapshot("\(prefix)\(10 + seen.count)-typed-wrong", app)
                }
                // Return checks the answer, as on the keyboard.
                field.typeText("\r")
                if wrong {
                    waitForChange(of: step, from: label)
                    snapshot("\(prefix)\(10 + seen.count)-feedback-wrong", app)
                    continue
                }
            }
            lastKind = kind
            waitForChange(of: step, from: label)
        }
        XCTFail("The session did not finish.")
    }

    private func waitForChange(of element: XCUIElement, from label: String) {
        let predicate = NSPredicate(format: "value != %@", label)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        _ = XCTWaiter().wait(for: [expectation], timeout: 3)
    }

    @MainActor
    private func launch(_ environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["WORDWALK_DATA_DIR"] = dataDirectory.path
        app.launchEnvironment["WORDWALK_DEBUG_MUTE"] = "1"
        // Every test starts with the default window size, whatever size the app had last time.
        app.launchEnvironment["WORDWALK_DEBUG_FRESH_WINDOW"] = "1"
        // Other debug options for screenshots come from outside, for example
        // TEST_RUNNER_WORDWALK_DEBUG_WINDOW_SIZE=1280x800 xcodebuild test …
        for (key, value) in ProcessInfo.processInfo.environment where key.hasPrefix("WORDWALK_DEBUG_") {
            app.launchEnvironment[key] = value
        }
        app.launchArguments += ["-ApplePersistenceIgnoreState", "YES"]
        for (key, value) in environment {
            app.launchEnvironment[key] = value
        }
        app.launch()
        return app
    }

    @MainActor
    private func snapshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func screen(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["screen.\(name)"].firstMatch
    }
}
