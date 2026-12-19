#if DOUGHY_MARKETING
import XCTest

/// ReelCapture — fährt die Szenen der Reel-Serie A (docs/DOUGHY-LAUNCH.md §2, A1–A5) im
/// Simulator ab. Existiert NUR in der Marketing-Konfiguration (Schema „DoughyReels");
/// die normale CI (Schema „Doughy", Debug) kompiliert diese Datei gar nicht.
///
/// Aufnahme: Der Codemagic-Workflow `doughy-reels` startet `tools/reels/sim_record_watch.sh`
/// auf dem Mac. Handshake über Dateien im Sync-Ordner (Simulator-Prozesse sehen das
/// Host-Dateisystem, wie bei fastlane snapshot):
///   Test schreibt `<Szene>.start`  → Host startet `simctl io recordVideo`, meldet `<Szene>.recording`
///   Test spielt die Szene ab
///   Test schreibt `<Szene>.stop`   → Host beendet die Aufnahme (SIGINT), meldet `<Szene>.stopped`
/// Ohne Sync-Ordner laufen die Szenen trotzdem durch (z. B. lokal mit manueller Aufnahme).
///
/// Umgebung (per `TEST_RUNNER_<NAME>` an xcodebuild übergeben):
///   REEL_LANG      en | de (Default en) — die Simulator-Sprache setzt der Workflow passend,
///                  damit auch Widget + Homescreen in derselben Sprache erscheinen.
///   REEL_SYNC_DIR  Sync-Ordner (Default: $SIMULATOR_HOST_HOME/reel-sync)
final class ReelCaptureTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true   // eine kaputte Szene soll die übrigen nicht verhindern
        // Zeitbudget je Szene (greift mit -test-timeouts-enabled): ein Hänger kostet nicht den ganzen Lauf.
        executionTimeAllowance = 600
    }

    // MARK: - A1 Fehlannahme-Kontrast: verhungernd → Füttern → blubbernd, Countdown 24 h

    @MainActor
    func testA1_starvingToFed() throws {
        let app = launch(["-reelMood", "starving"])
        record("A1", minimum: 10) {
            hold(2.5)                           // „Feed me!" pulsiert
            feed(app)                           // echtes Füttern-Formular
            hold(5)                             // blubbernd, Countdown „in 1 Tag"
        }
        app.terminate()
    }

    // MARK: - A2 Erwartungsbruch: Kühlschrank-Modus → Nachtmütze

    @MainActor
    func testA2_fridgeNap() throws {
        let app = launch(["-reelMood", "bubbly"])
        record("A2", minimum: 9) {
            hold(2)
            tapFridge(app)                      // echter Ortswechsel → .sleeping
            hold(5.5)
        }
        app.terminate()
    }

    // MARK: - A3 Zahl-Transformation: Widget-Countdown auf dem Homescreen → Füttern

    @MainActor
    func testA3_widgetCountdown() throws {
        // 23:41:07 bis zur nächsten Fütterung = 85 267 s.
        let app = launch(["-reelMood", "bubbly", "-reelNextFeedSeconds", "85267"])
        hold(2)                                  // WidgetBridge schreibt die Daten
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        hold(1.5)
        let hasWidget = addWidgetIfNeeded(springboard)
        if !hasWidget {
            print("[ReelCapture] A3: Widget konnte nicht hinzugefügt werden — Szene startet ohne Widget.")
        }
        hold(1.5)
        record("A3", minimum: 10) {
            hold(3)                              // Widget mit laufendem Countdown zwischen Apps
            if hasWidget, let widget = widgetElement(springboard) {
                widget.tap()
            } else {
                app.activate()
            }
            _ = app.buttons["starter.feed.button"].waitForExistence(timeout: 10)
            hold(1.5)
            feed(app)                            // Countdown resettet auf 24 h
            hold(3)
        }
        app.terminate()
    }

    // MARK: - A4 Fehler-Warnung: 9 Tage vergessen → hungrig → verhungernd → Rettung

    @MainActor
    func testA4_forgottenRescue() throws {
        let launchedAt = Date()
        let app = launch(["-reelMoodSequence", "hungry,starving",
                          "-reelSequenceDelay", "7", "-reelStep", "3",
                          "-reelForgottenDays", "9", "-reelAgeDays", "247"])
        record("A4", minimum: 10) {
            // Kippen auf „verhungernd" passiert 7 s nach App-Start; 2,5 s Drama zeigen.
            let flip = launchedAt.addingTimeInterval(7 + 2.5).timeIntervalSinceNow
            hold(max(2.5, flip))
            feed(app)
            hold(3.5)                            // glücklich + Alterszeile (Tag-Zähler)
        }
        app.terminate()
    }

    // MARK: - A5 Textstapel: alle 7 Stimmungen als Karussell (Partyhut zuletzt)

    @MainActor
    func testA5_moodCarousel() throws {
        let app = launch(["-reelMoodSequence", "all", "-reelStep", "1.2",
                          "-reelSequenceDelay", "5", "-reelLoop"])
        record("A5", minimum: 14) {              // ≥ 1 voller Durchlauf (7 × 1,2 s) + Puffer
            hold(14)
        }
        app.terminate()
    }

    // MARK: - App-Steuerung

    private var environment: [String: String] { ProcessInfo.processInfo.environment }
    private var language: String { environment["REEL_LANG"] ?? "en" }
    private var locale: String { language == "de" ? "de_DE" : "en_US" }

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", locale,
            "-uiScreenshots",                    // Demo-Seed „Herbert" + in-memory Store
            "-studio.onboarding.completed", "YES",
            "-reelMode",
        ] + extra
        app.launch()
        XCTAssertTrue(app.buttons["starter.feed.button"].waitForExistence(timeout: 20),
                      "Demo-Starter lädt nicht (\(language)).")
        return app
    }

    @MainActor
    private func feed(_ app: XCUIApplication) {
        let button = app.buttons["starter.feed.button"]
        guard button.waitForExistence(timeout: 5) else {
            XCTFail("Füttern-Button fehlt"); return
        }
        button.tap()
        let save = app.buttons["feed.form.save"]
        guard save.waitForExistence(timeout: 5) else {
            XCTFail("Füttern-Formular öffnet nicht"); return
        }
        hold(0.8)
        save.tap()
    }

    @MainActor
    private func tapFridge(_ app: XCUIApplication) {
        let fridgeLabel = language == "de" ? "Kühlschrank" : "Fridge"
        let picker = app.segmentedControls["starter.location.picker"]
        if picker.exists, picker.buttons.count > 1 {
            picker.buttons.element(boundBy: 1).tap()
        } else if app.buttons[fridgeLabel].exists {
            app.buttons[fridgeLabel].tap()
        } else {
            XCTFail("Kühlschrank-Segment nicht gefunden")
        }
    }

    // MARK: - Widget (Springboard, best effort)

    private var labels: (editHome: [String], edit: [String], addWidget: [String], done: [String]) {
        (["Edit Home Screen", "Home-Bildschirm bearbeiten"],
         ["Edit", "Bearbeiten"],
         ["Add Widget", "Widget hinzufügen"],
         ["Done", "Fertig"])
    }

    @MainActor
    private func widgetElement(_ springboard: XCUIApplication) -> XCUIElement? {
        // Widget-Inhalt zeigt den Starter-Namen; das App-Icon heißt „Doughy" (ohne „Herbert").
        let match = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Herbert'")).firstMatch
        return match.exists ? match : nil
    }

    @MainActor
    private func firstExisting(_ springboard: XCUIApplication, _ names: [String],
                               timeout: TimeInterval = 3) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            for name in names {
                let element = springboard.buttons[name]
                if element.exists { return element }
            }
            hold(0.3)
        } while Date() < deadline
        return nil
    }

    /// Doughy-Widget (klein) auf den Homescreen legen. Gibt false zurück, wenn ein
    /// Schritt der Springboard-UI nicht gefunden wird — die Szene läuft dann ohne Widget.
    @MainActor
    private func addWidgetIfNeeded(_ springboard: XCUIApplication) -> Bool {
        if widgetElement(springboard) != nil { return true }

        // Zur Seite mit dem Doughy-Icon blättern (neue Apps landen auf der letzten Seite).
        let icon = springboard.icons["Doughy"]
        var swipes = 0
        while !(icon.exists && icon.isHittable), swipes < 4 {
            springboard.swipeLeft(); swipes += 1; hold(0.6)
        }
        guard icon.exists else { return false }

        icon.press(forDuration: 1.2)
        if let editHome = firstExisting(springboard, labels.editHome) {
            editHome.tap()
        }
        hold(1)
        // iOS 18+: „Bearbeiten" → „Widget hinzufügen"; iOS 17: direkt „+"/„Widget hinzufügen".
        if firstExisting(springboard, labels.addWidget, timeout: 1) == nil,
           let edit = firstExisting(springboard, labels.edit) {
            edit.tap()
        }
        guard let add = firstExisting(springboard, labels.addWidget) else { return false }
        add.tap()
        hold(1.5)

        let search = springboard.searchFields.firstMatch
        if search.waitForExistence(timeout: 5) {
            search.tap()
            search.typeText("Doughy")
            hold(1.5)
        }
        let candidates = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Doughy'"))
        var tapped = false
        for index in 0..<min(candidates.count, 6) {
            let candidate = candidates.element(boundBy: index)
            guard candidate.exists, candidate.elementType != .searchField,
                  candidate.isHittable else { continue }
            candidate.tap(); tapped = true; break
        }
        guard tapped else { return false }
        hold(1.5)
        guard let confirm = firstExisting(springboard, labels.addWidget, timeout: 5) else { return false }
        confirm.tap()
        hold(1.5)
        if let done = firstExisting(springboard, labels.done) {
            done.tap()
        } else {
            XCUIDevice.shared.press(.home)
        }
        hold(1.5)
        return widgetElement(springboard) != nil
    }

    // MARK: - Aufnahme-Handshake mit dem Host

    private var syncDirectory: String? {
        if let dir = environment["REEL_SYNC_DIR"], !dir.isEmpty { return dir }
        if let home = environment["SIMULATOR_HOST_HOME"] { return home + "/reel-sync" }
        return nil
    }

    private func sceneName(_ scene: String) -> String { "\(scene)_\(language)" }

    @MainActor
    private func record(_ scene: String, minimum: TimeInterval, _ actions: () -> Void) {
        let name = sceneName(scene)
        let started = Date()
        let synced = signal(name, "start") && waitForHost(name, "recording", timeout: 30)
        if !synced { print("[ReelCapture] \(name): ohne Host-Aufnahme (kein Sync-Ordner/Watcher)") }
        let begin = Date()
        actions()
        let rest = minimum - Date().timeIntervalSince(begin)
        if rest > 0 { hold(rest) }
        if synced {
            _ = signal(name, "stop")
            XCTAssertTrue(waitForHost(name, "stopped", timeout: 30),
                          "\(name): Host hat die Aufnahme nicht bestätigt beendet")
        }
        print("[ReelCapture] \(name): fertig nach \(Int(Date().timeIntervalSince(started))) s")
    }

    private func signal(_ name: String, _ event: String) -> Bool {
        guard let dir = syncDirectory else { return false }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        return FileManager.default.createFile(atPath: "\(dir)/\(name).\(event)", contents: Data())
    }

    @MainActor
    private func waitForHost(_ name: String, _ event: String, timeout: TimeInterval) -> Bool {
        guard let dir = syncDirectory else { return false }
        let path = "\(dir)/\(name).\(event)"
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if FileManager.default.fileExists(atPath: path) {
                try? FileManager.default.removeItem(atPath: path)
                return true
            }
            hold(0.2)
        }
        return false
    }

    @MainActor
    private func hold(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }
}
#endif
