import XCTest

/// Runs `steps` against the app named in PLAYBACK_APP and writes what happened to PLAYBACK_OUT.
@MainActor
final class Player: XCTestCase {
    func testSteps() throws {
        continueAfterFailure = false
        let given = ProcessInfo.processInfo.environment
        let id = try XCTUnwrap(given["PLAYBACK_APP"], "PLAYBACK_APP is missing")
        let out = URL(fileURLWithPath: try XCTUnwrap(given["PLAYBACK_OUT"], "PLAYBACK_OUT is missing"))

        let app = XCUIApplication(bundleIdentifier: id)
        let tester = Tester(app: app, out: out)
        // Notification, location and similar questions from iOS would sit on top of the app.
        addUIInterruptionMonitor(withDescription: "Questions from iOS") { alert in
            for answer in ["Allow", "Allow While Using App", "OK", "Don’t Allow"] where alert.buttons[answer].exists {
                alert.buttons[answer].tap()
                return true
            }
            return false
        }
        app.launch()
        // Where the video starts and ends: either side of this there's only the Home Screen.
        let time = { (name: String) in
            try? "\(Date().timeIntervalSince1970)".write(to: out.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        time("started")
        defer { app.terminate() }
        do {
            try steps(tester)
            tester.finish()
            time("ended")
        } catch let stop as Tester.Stop {
            tester.finish(stop)
            time("ended")
            XCTFail(stop.line)
        }
    }
}

/// What a step can do. Names are what VoiceOver would read, or an accessibility identifier.
@MainActor
final class Tester {
    enum Stop: Error {
        /// A step couldn't be done, so nothing is known about the bug.
        case step(String)
        /// Every step was done, and what should be true isn't: the bug is there.
        case check(String)

        var line: String {
            switch self {
            case .step(let what): "STEP FAILED: \(what)"
            case .check(let what): "CHECK FAILED: \(what)"
            }
        }
    }

    let app: XCUIApplication
    private let out: URL
    private var done: [String] = []
    private var checks = 0

    init(app: XCUIApplication, out: URL) {
        self.app = app
        self.out = out
    }

    // MARK: Steps

    func tap(_ name: String, nth: Int = 0) throws {
        let element = try find(name, nth: nth)
        if element.isHittable { element.tap() } else { element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        note("Tapped “\(name)”")
    }

    func hold(_ name: String, seconds: Double = 1) throws {
        try find(name).press(forDuration: seconds)
        note("Held “\(name)”")
    }

    func type(_ text: String, into name: String) throws {
        try find(name, among: Self.fields).tap()
        try enter(text, into: name)
        note("Typed into “\(name)”")
    }

    private static let fields: Set<XCUIElement.ElementType> = [.textField, .secureTextField, .textView, .searchField]

    /// The Simulator can lose letters, which would look like a bug in the app. So what arrived is
    /// read back, and typed again more slowly if it's wrong.
    private func enter(_ text: String, into name: String) throws {
        let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == true"))
        guard wait(for: 5, { focused.firstMatch.exists }) else { throw Stop.step("“\(name)” didn't take the keyboard") }
        let field = focused.firstMatch
        let now = { () -> String in
            let value = field.value as? String ?? ""
            return value == field.placeholderValue ? "" : value
        }
        // A password reads as dots, so only how many there are can be checked.
        let same = { (a: String, b: String) in field.elementType == .secureTextField ? a.count == b.count : a == b }
        let before = now()
        for attempt in 0..<4 {
            if attempt == 0 { field.typeText(text) } else {
                // Emptied first, and seen to be empty: deletes can be lost too.
                for _ in 0..<5 where !now().isEmpty {
                    field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: now().count + 2))
                    _ = wait(for: 1) { now().isEmpty }
                }
                for letter in before + text { field.typeText(String(letter)); wait(0.15) }
            }
            if wait(for: 2, { same(now(), before + text) }) { return }
        }
        throw Stop.step("Typed “\(text)” into “\(name)”, and it says “\(now())”")
    }

    func swipe(_ way: Way, on name: String? = nil) throws {
        let element = try name.map { try find($0) } ?? app
        switch way {
        case .up: element.swipeUp()
        case .down: element.swipeDown()
        case .left: element.swipeLeft()
        case .right: element.swipeRight()
        }
        note("Swiped \(way)")
    }
    enum Way { case up, down, left, right }

    /// Scrolls down until it can be tapped.
    func scroll(to name: String, swipes: Int = 12) throws {
        for _ in 0..<swipes {
            if let element = match(name), element.isHittable { return note("Scrolled to “\(name)”") }
            app.swipeUp(velocity: .slow)
        }
        throw Stop.step("“\(name)” never came into view")
    }

    func back() throws {
        let button = app.navigationBars.buttons.firstMatch
        guard button.waitForExistence(timeout: 5) else { throw Stop.step("There's no back button") }
        button.tap()
        note("Went back")
    }

    func leaveAndReturn(seconds: UInt32 = 2) {
        XCUIDevice.shared.press(.home)
        sleep(seconds)
        app.activate()
        note("Left the app and came back")
    }

    func relaunch() {
        app.terminate()
        app.launch()
        note("Closed the app and opened it again")
    }

    func wait(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// Something that has to be on the screen before the next step makes sense.
    func see(_ name: String) throws {
        _ = try find(name)
        note("Saw “\(name)”")
    }

    /// Sends a report the way a tester would, to see that Playback is set up. Only for an app that has it.
    /// `with` turns on what's off the first time: "Recording", "Diagnostics", "Steps".
    func report(_ text: String, with chips: [String] = []) throws {
        // A key pressed just after a tap isn't always heard, so it's pressed again if nothing opened.
        let opened = (0..<4).contains { _ in
            app.typeKey("f", modifierFlags: [.control, .option])
            return wait(for: 3) { self.match("What happened?") != nil }
        }
        guard opened else { throw Stop.step("Playback didn't open") }
        try find("What happened?").tap()
        try enter(text, into: "What happened?")
        for chip in chips { try find(chip, among: [.button]).tap() }
        try find("Save", among: [.button]).tap()
        guard wait(for: 10, { self.match("Saved") != nil }) else { throw Stop.step("Playback didn't save the report") }
        checks += 1
        wait(chips.contains("Recording") ? 12 : 3)   // time to send it
        note("Sent the report “\(text)”")
    }

    // MARK: Checks: what should be true once the bug is fixed

    func check(sees name: String, within seconds: Double = 3) throws {
        checks += 1
        guard wait(for: seconds, { self.match(name) != nil }) else { throw Stop.check("“\(name)” should be on the screen, and isn't") }
        note("Checked: “\(name)” is on the screen")
    }

    func check(doesNotSee name: String, within seconds: Double = 3) throws {
        checks += 1
        guard wait(for: seconds, { self.match(name) == nil }) else { throw Stop.check("“\(name)” is on the screen, and shouldn't be") }
        note("Checked: “\(name)” isn't on the screen")
    }

    func checkStillRunning() throws {
        checks += 1
        guard app.state == .runningForeground else { throw Stop.check("The app closed") }
        note("Checked: the app is still open")
    }

    func check(_ what: String, _ isTrue: @autoclosure () -> Bool) throws {
        checks += 1
        guard isTrue() else { throw Stop.check(what) }
        note("Checked: \(what)")
    }

    // MARK: Finding things

    func find(_ name: String, nth: Int = 0, among kinds: Set<XCUIElement.ElementType> = [], within seconds: Double = 8) throws -> XCUIElement {
        var found: XCUIElement?
        _ = wait(for: seconds) {
            found = self.match(name, nth: nth, among: kinds)
            return found != nil
        }
        if let found { return found }
        if app.state != .runningForeground { throw Stop.check("The app closed before “\(name)” could be found") }
        throw Stop.step("Couldn't find “\(name)” on the screen")
    }

    /// The exact name first, then a name that contains it, the ones that can be tapped before the rest.
    func match(_ name: String, nth: Int = 0, among kinds: Set<XCUIElement.ElementType> = []) -> XCUIElement? {
        let exact = NSPredicate(format: "label ==[c] %@ OR identifier == %@ OR title ==[c] %@ OR placeholderValue ==[c] %@ OR value ==[c] %@", name, name, name, name, name)
        let part = NSPredicate(format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@", name, name)
        for predicate in [exact, part] {
            let all = app.descendants(matching: .any).matching(predicate).allElementsBoundByIndex
                .filter { $0.exists && (kinds.isEmpty || kinds.contains($0.elementType)) }
            guard !all.isEmpty else { continue }
            let ready = all.filter(\.isHittable)
            let from = ready.isEmpty ? all : ready
            // A row and the text in it can share a name: the control is the one to tap.
            let controls = from.filter { [.button, .switch, .cell, .link, .tab, .textField, .secureTextField, .slider, .stepper].contains($0.elementType) }
            let pick = controls.isEmpty ? from : controls
            return nth < pick.count ? pick[nth] : nil
        }
        return nil
    }

    private func wait(for seconds: Double, _ isTrue: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        repeat {
            if isTrue() { return true }
            Thread.sleep(forTimeInterval: 0.25)
        } while Date() < end
        return false
    }

    // MARK: Writing it down

    private func note(_ line: String) {
        done.append(line)
        Thread.sleep(forTimeInterval: 0.5)   // so each step can be seen in the video
    }

    func finish(_ stop: Stop? = nil) {
        // Long enough for the last screen to be read in the video.
        if stop == nil { Thread.sleep(forTimeInterval: 1.5) }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: out.appendingPathComponent("screen.png"))
        if stop != nil { Thread.sleep(forTimeInterval: 1.5) }
        var lines = done.enumerated().map { "\($0 + 1). \($1)" }
        if let stop { lines.append(stop.line) } else { lines.append(checks > 0 ? "PASSED" : "PASSED, BUT NOTHING WAS CHECKED") }
        try? lines.joined(separator: "\n").write(to: out.appendingPathComponent("result.txt"), atomically: true, encoding: .utf8)
        if app.state == .runningForeground {
            try? onScreen().write(to: out.appendingPathComponent("on-screen.txt"), atomically: true, encoding: .utf8)
        }
    }

    /// Everything with a name, so the next try can use the right ones.
    private func onScreen() -> String {
        let keyboard = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame : .null
        return app.descendants(matching: .any).allElementsBoundByIndex.prefix(300).compactMap { element in
            guard element.exists, !keyboard.contains(element.frame) || element.elementType == .button else { return nil }
            let value = (element.value as? String).flatMap { $0.isEmpty ? nil : " = \($0)" } ?? ""
            let id = element.identifier.isEmpty ? "" : " [\(element.identifier)]"
            guard !element.label.isEmpty || !id.isEmpty || !value.isEmpty else { return nil }
            return "\(Self.kinds[element.elementType] ?? "other"): \(element.label)\(value)\(id)"
        }.joined(separator: "\n")
    }

    private static let kinds: [XCUIElement.ElementType: String] = [
        .button: "button", .staticText: "text", .textField: "field", .secureTextField: "password field", .textView: "text view",
        .searchField: "search field", .switch: "switch", .cell: "cell", .image: "image", .link: "link", .navigationBar: "title bar",
        .tabBar: "tab bar", .tab: "tab", .alert: "alert", .sheet: "sheet", .slider: "slider", .stepper: "stepper", .picker: "picker",
    ]
}
