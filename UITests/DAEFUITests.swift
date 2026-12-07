import XCTest

// MARK: - Shared helpers

class DAEFTestCase: XCTestCase {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        _ = addUIInterruptionMonitor(withDescription: "System alerts") { alert in
            for label in ["Allow Full Access", "Allow Access to All Photos", "Allow", "Modify", "OK"] {
                let b = alert.buttons[label]
                if b.exists { b.tap(); return true }
            }
            return false
        }
    }

    @discardableResult
    func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-daefUITest"] + args
        app.launch()
        return app
    }

    func snap(_ app: XCUIApplication, _ name: String, fullScreen: Bool = false) {
        let shot = fullScreen ? XCUIScreen.main.screenshot() : app.screenshot()
        let a = XCTAttachment(screenshot: shot)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func note(_ name: String, _ text: String) {
        let a = XCTAttachment(string: text)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func number(_ label: String) -> Int {
        Int(label.filter(\.isNumber)) ?? -1
    }

    func fmt(_ n: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    func wait(_ element: XCUIElement, label expected: String, timeout: TimeInterval = 25, file: StaticString = #filePath, line: UInt = #line) {
        let p = NSPredicate(format: "label == %@", expected)
        let e = XCTNSPredicateExpectation(predicate: p, object: element)
        let r = XCTWaiter().wait(for: [e], timeout: timeout)
        XCTAssertEqual(r, .completed, "\(element.identifier) expected \(expected), got \(element.exists ? element.label : "missing")", file: file, line: line)
    }

    /// Home has finished counting when the big number is no longer a dash.
    func waitForCounts(_ app: XCUIApplication) -> (delete: Int, keep: Int) {
        let del = app.staticTexts["home.deleteCount"]
        XCTAssertTrue(del.waitForExistence(timeout: 25), "home.deleteCount missing")
        let p = NSPredicate(format: "label != '—'")
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: p, object: del)], timeout: 25)
        sleep(2) // let the seeding and the change observer settle
        return (number(del.label), number(app.staticTexts["home.keepCount"].label))
    }

    func tab(_ app: XCUIApplication, _ index: Int, labels: [String]) {
        let bar = app.tabBars.firstMatch
        if bar.exists, bar.buttons.count > index {
            let b = bar.buttons[labels[index]]
            if b.exists { b.tap() } else { bar.buttons.element(boundBy: index).tap() }
            return
        }
        app.buttons[labels[index]].firstMatch.tap()
    }

    /// Finds Apple's delete dialog (it can belong to SpringBoard or to the app) and answers it.
    func answerAppleDeleteDialog(_ app: XCUIApplication, allow: Bool, shotName: String) -> Bool {
        let yes = ["Delete", "حذف", "Allow"]
        let no = ["Don’t Allow", "Don't Allow", "Cancel", "عدم السماح", "إلغاء"]
        let wanted = allow ? yes : no
        let deadline = Date().addingTimeInterval(25)
        var shot = false
        while Date() < deadline {
            for source in [springboard, app] {
                for label in wanted {
                    let b = source.buttons[label]
                    if b.exists && b.isHittable {
                        if !shot { snap(app, shotName, fullScreen: true); shot = true }
                        b.tap()
                        return true
                    }
                }
            }
            usleep(500_000)
        }
        snap(app, shotName + "-not-found", fullScreen: true)
        note("springboard-tree", springboard.debugDescription)
        return false
    }
}

let arTabs = ["الرئيسية", "مراجعة", "الإعدادات"]
let enTabs = ["Home", "Review", "Settings"]

// MARK: - 1. Screens for the design review (no deletion)

final class T1_Screens: DAEFTestCase {
    func test1_ArabicLight() { tour(lang: "ar", appearance: "light", tag: "ar-light", tabs: arTabs) }
    func test2_ArabicDark() { tour(lang: "ar", appearance: "dark", tag: "ar-dark", tabs: arTabs) }
    func test3_EnglishLight() { tour(lang: "en", appearance: "light", tag: "en-light", tabs: enTabs) }

    func test4_PermissionScreens() {
        for state in ["notDetermined", "limited", "denied"] {
            let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light", "-daefForceAuth", state])
            XCTAssertTrue(app.buttons["permission.primary"].waitForExistence(timeout: 15), "permission screen for \(state)")
            snap(app, "ar-light-02-permission-\(state)")
            app.terminate()
        }
    }

    private func tour(lang: String, appearance: String, tag: String, tabs: [String]) {
        let app = launch(["-daefResetState", "-daefLang", lang, "-daefAppearance", appearance, "-daefSeedFavorites", "2"])

        // Onboarding, three pages
        let next = app.buttons["onboarding.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 15), "onboarding")
        snap(app, "\(tag)-01-onboarding-1")
        next.tap(); sleep(1); snap(app, "\(tag)-01-onboarding-2")
        next.tap(); sleep(1); snap(app, "\(tag)-01-onboarding-3")
        next.tap()

        // Permission (only if the simulator did not pre-grant it)
        if app.buttons["permission.primary"].waitForExistence(timeout: 3) {
            snap(app, "\(tag)-02-permission")
            app.buttons["permission.primary"].tap()
            sleep(2); app.tap()
        }

        // Home
        let counts = waitForCounts(app)
        note("\(tag)-counts", "delete=\(counts.delete) keep=\(counts.keep)")
        snap(app, "\(tag)-03-home")

        // Confirm sheet, then cancel
        app.buttons["home.delete"].tap()
        XCTAssertTrue(app.buttons["confirm.delete"].waitForExistence(timeout: 10), "confirm sheet")
        sleep(1)
        snap(app, "\(tag)-04-confirm")
        app.buttons["confirm.cancel"].tap()
        sleep(1)

        // Review
        tab(app, 1, labels: tabs)
        XCTAssertTrue(app.buttons["review.cell.0"].waitForExistence(timeout: 20), "review grid")
        sleep(3)
        snap(app, "\(tag)-05-review")
        app.buttons["review.segment.keep"].tap()
        sleep(3)
        snap(app, "\(tag)-06-review-keep")
        app.buttons["review.segment.delete"].tap()
        sleep(2)
        app.buttons["review.cell.0"].tap()
        if app.buttons["viewer.heart"].waitForExistence(timeout: 10) {
            sleep(2)
            snap(app, "\(tag)-07-viewer")
            app.buttons["viewer.close"].tap()
            sleep(1)
        }

        // Settings and its pages
        tab(app, 2, labels: tabs)
        XCTAssertTrue(app.buttons["settings.contact"].waitForExistence(timeout: 10), "settings")
        sleep(1)
        snap(app, "\(tag)-08-settings")
        app.swipeUp()
        sleep(1)
        snap(app, "\(tag)-08-settings-bottom")
        app.swipeDown()

        app.buttons["settings.contact"].tap()
        XCTAssertTrue(app.buttons["contact.close"].waitForExistence(timeout: 10), "contact sheet")
        sleep(1)
        snap(app, "\(tag)-09-contact")
        app.buttons["contact.close"].tap()
        sleep(1)

        app.buttons["settings.how"].tap()
        if app.buttons["onboarding.next"].waitForExistence(timeout: 10) {
            sleep(1)
            snap(app, "\(tag)-10-how-it-works")
            app.buttons["onboarding.close"].tap()
            sleep(1)
        }

        app.swipeUp()
        app.buttons["settings.privacy"].tap()
        if app.otherElements["privacy.page"].waitForExistence(timeout: 10) || app.staticTexts.count > 3 {
            sleep(1)
            snap(app, "\(tag)-11-privacy")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            sleep(1)
        }
        app.buttons["settings.history"].tap()
        sleep(2)
        snap(app, "\(tag)-12-history")
        note("\(tag)-debug", app.staticTexts["debug.info"].exists ? app.staticTexts["debug.info"].label : "no debug info")
        app.terminate()
    }
}

// MARK: - 2. The real thing: cancel, then rescue and delete

final class T2_Flow: DAEFTestCase {
    func test1_CancelInAppleDialogDeletesNothing() {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light", "-daefSeedFavorites", "2"])
        let before = waitForCounts(app)
        XCTAssertGreaterThan(before.delete, 0, "library has items to delete")

        app.buttons["home.delete"].tap()
        XCTAssertTrue(app.buttons["confirm.delete"].waitForExistence(timeout: 10))
        app.buttons["confirm.delete"].tap()
        XCTAssertTrue(answerAppleDeleteDialog(app, allow: false, shotName: "flow-00-apple-dialog-cancel"), "Apple dialog (cancel)")

        let cancelled = app.staticTexts["flow.cancelled"]
        XCTAssertTrue(cancelled.waitForExistence(timeout: 20), "cancelled message")
        snap(app, "flow-00-cancelled")
        note("flow-cancel-debug", app.staticTexts["debug.info"].exists ? app.staticTexts["debug.info"].label : "-")
        app.buttons["flow.back"].tap()

        wait(app.staticTexts["home.deleteCount"], label: fmt(before.delete))
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep))
        app.terminate()
    }

    func test2_RescueThenDeleteKeepsFavorites() {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light", "-daefSeedFavorites", "2"])
        let before = waitForCounts(app)
        note("flow-before", "delete=\(before.delete) keep=\(before.keep)")
        XCTAssertGreaterThan(before.delete, 3)

        // Rescue three items with the heart
        tab(app, 1, labels: arTabs)
        XCTAssertTrue(app.buttons["review.heart.0"].waitForExistence(timeout: 20))
        sleep(2)
        for i in 0..<3 {
            app.buttons["review.heart.\(i)"].tap()
            sleep(1)
        }
        sleep(1)
        snap(app, "flow-01-review-rescued")

        tab(app, 0, labels: arTabs)
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep + 3))
        wait(app.staticTexts["home.deleteCount"], label: fmt(before.delete - 3))
        snap(app, "flow-02-home-after-rescue")

        // Delete the rest
        app.buttons["home.delete"].tap()
        XCTAssertTrue(app.buttons["confirm.delete"].waitForExistence(timeout: 10))
        app.buttons["confirm.delete"].tap()
        XCTAssertTrue(answerAppleDeleteDialog(app, allow: true, shotName: "flow-03-apple-dialog"), "Apple dialog (delete)")

        let deleted = app.staticTexts["result.deleted"]
        XCTAssertTrue(deleted.waitForExistence(timeout: 90), "result screen")
        XCTAssertEqual(number(deleted.label), before.delete - 3, "deleted count")
        sleep(1)
        snap(app, "flow-04-result")
        note("flow-delete-debug", app.staticTexts["debug.info"].exists ? app.staticTexts["debug.info"].label : "-")
        app.buttons["result.done"].tap()

        // Only the favorites are left
        wait(app.staticTexts["home.deleteCount"], label: "0")
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep + 3))
        snap(app, "flow-05-home-after")

        // Still true after a cold start
        app.terminate()
        let again = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light"])
        let after = waitForCounts(again)
        XCTAssertEqual(after.delete, 0, "nothing left to delete after relaunch")
        XCTAssertEqual(after.keep, before.keep + 3, "favorites survived")
        tab(again, 1, labels: arTabs)
        again.buttons["review.segment.keep"].tap()
        sleep(3)
        snap(again, "flow-06-review-keep-after")
        again.terminate()
    }
}
