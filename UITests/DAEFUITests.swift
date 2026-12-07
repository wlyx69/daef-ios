import XCTest
import UIKit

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

    /// Flips a SwiftUI toggle row and returns its new value ("0" or "1").
    @discardableResult
    func flip(_ toggle: XCUIElement) -> String {
        let start = toggle.value as? String ?? ""
        let inner = toggle.switches.firstMatch
        if inner.exists && inner.isHittable { inner.tap() } else { toggle.tap() }
        usleep(400_000)
        for dx in [0.08, 0.92] where (toggle.value as? String) == start {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.5)).tap()
            usleep(400_000)
        }
        return toggle.value as? String ?? ""
    }

    /// Average brightness (0 black … 1 white) of one screen point given as fractions of width and height.
    func brightness(_ app: XCUIApplication, x: CGFloat, y: CGFloat) -> CGFloat {
        guard let cg = app.screenshot().image.cgImage else { return -1 }
        let px = min(cg.width - 1, Int(x * CGFloat(cg.width)))
        let py = min(cg.height - 1, Int(y * CGFloat(cg.height)))
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn: Bool = pixel.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: -px, y: -(cg.height - 1 - py), width: cg.width, height: cg.height))
            return true
        }
        guard drawn else { return -1 }
        return (CGFloat(pixel[0]) + CGFloat(pixel[1]) + CGFloat(pixel[2])) / (3 * 255)
    }

    /// Taps a dock button ("dock.home" or "dock.settings").
    func dock(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let b = app.buttons[id]
        XCTAssertTrue(b.waitForExistence(timeout: 10), "\(id) in the dock", file: file, line: line)
        b.tap()
    }

    /// Home → «نظّف الحين» → Review.
    func openReview(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let clean = app.buttons["home.clean"]
        XCTAssertTrue(clean.waitForExistence(timeout: 10), "clean button on Home", file: file, line: line)
        clean.tap()
        XCTAssertTrue(app.buttons["review.segment.delete"].waitForExistence(timeout: 10), "review screen", file: file, line: line)
    }

    /// The round back button on pushed screens.
    func back(_ app: XCUIApplication) {
        let b = app.buttons["nav.back"]
        if b.waitForExistence(timeout: 5) { b.tap() }
        sleep(1)
    }

    /// Taps «allow» on the app's permission screen and answers Apple's photos prompt until Home shows.
    func grantPhotos(_ app: XCUIApplication) {
        let primary = app.buttons["permission.primary"]
        guard primary.waitForExistence(timeout: 4) else { return }
        primary.tap()
        let labels = ["Allow Full Access", "Allow Access to All Photos", "Allow"]
        let deadline = Date().addingTimeInterval(30)
        var described = false
        let started = Date()
        while Date() < deadline {
            if app.staticTexts["home.deleteCount"].exists { return }
            var tapped = false
            for source in [springboard, app] where !tapped {
                for label in labels where !tapped {
                    let b = source.buttons[label]
                    if b.exists && b.isHittable { b.tap(); tapped = true }
                }
            }
            if !tapped {
                if !described && Date().timeIntervalSince(started) > 4 {
                    note("permission-springboard", springboard.debugDescription)
                    described = true
                }
                app.tap()
            }
            usleep(700_000)
        }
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

// MARK: - 1. Screens for the design review (no deletion)

final class T1_Screens: DAEFTestCase {
    func test1_ArabicLight() { tour(lang: "ar", appearance: "light", tag: "ar-light") }
    func test2_ArabicDark() { tour(lang: "ar", appearance: "dark", tag: "ar-dark") }
    func test3_EnglishLight() { tour(lang: "en", appearance: "light", tag: "en-light") }

    func test4_PermissionScreens() {
        for state in ["notDetermined", "limited", "denied"] {
            let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light", "-daefForceAuth", state])
            XCTAssertTrue(app.buttons["permission.primary"].waitForExistence(timeout: 15), "permission screen for \(state)")
            snap(app, "ar-light-02-permission-\(state)")
            app.terminate()
        }
    }

    private func tour(lang: String, appearance: String, tag: String) {
        let app = launch(["-daefResetState", "-daefLang", lang, "-daefAppearance", appearance, "-daefSeedFavorites", "2",
                          "-daefSeedInbox", "6"])

        // Onboarding, three pages
        let next = app.buttons["onboarding.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 15), "onboarding")
        snap(app, "\(tag)-01-onboarding-1")
        next.tap(); sleep(1); snap(app, "\(tag)-01-onboarding-2")
        next.tap(); sleep(1); snap(app, "\(tag)-01-onboarding-3")
        next.tap()

        // Permission (the real prompt, when the simulator did not pre-grant it)
        if app.buttons["permission.primary"].waitForExistence(timeout: 4) {
            snap(app, "\(tag)-02-permission")
            grantPhotos(app)
        }

        // Home
        let counts = waitForCounts(app)
        note("\(tag)-counts", "delete=\(counts.delete) keep=\(counts.keep)")
        XCTAssertTrue(app.descendants(matching: .any)["home.question"].waitForExistence(timeout: 10), "question card on Home")
        snap(app, "\(tag)-03-home")

        // Inbox: six photos waiting, pick one (nothing is saved until «خلصت»)
        dock(app, "dock.inbox")
        XCTAssertTrue(app.buttons["inbox.tile.0"].waitForExistence(timeout: 15), "inbox grid")
        sleep(2)
        snap(app, "\(tag)-03b-inbox")
        app.buttons["inbox.tile.1"].tap()
        sleep(1)
        snap(app, "\(tag)-03c-inbox-picked")
        dock(app, "dock.home")

        // Review, opened from «نظّف الحين»
        openReview(app)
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

        // Confirm sheet from Review's delete button, then cancel
        app.buttons["review.delete"].tap()
        XCTAssertTrue(app.buttons["confirm.delete"].waitForExistence(timeout: 10), "confirm sheet")
        sleep(1)
        snap(app, "\(tag)-04-confirm")
        app.buttons["confirm.cancel"].tap()
        sleep(1)
        back(app)
        XCTAssertTrue(app.staticTexts["home.deleteCount"].waitForExistence(timeout: 10), "back on Home")

        // Settings and its pages
        dock(app, "dock.settings")
        XCTAssertTrue(app.buttons["settings.contact"].waitForExistence(timeout: 10), "settings")
        sleep(1)
        snap(app, "\(tag)-08-settings")

        // How to turn the question on
        app.buttons["settings.setup"].tap()
        XCTAssertTrue(app.buttons["setup.open"].waitForExistence(timeout: 10), "setup screen")
        sleep(1)
        snap(app, "\(tag)-08b-setup")
        app.swipeUp()
        sleep(1)
        snap(app, "\(tag)-08c-setup-bottom")
        back(app)
        XCTAssertTrue(app.buttons["settings.contact"].waitForExistence(timeout: 10), "back on settings")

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
            back(app)
        }
        app.buttons["settings.history"].tap()
        sleep(2)
        snap(app, "\(tag)-12-history")
        back(app)
        note("\(tag)-debug", app.staticTexts["debug.info"].exists ? app.staticTexts["debug.info"].label : "no debug info")
        app.terminate()
    }
}

// MARK: - 2. The real thing: cancel, then rescue and delete

final class T2_Flow: DAEFTestCase {
    /// Apple's dialog never comes (the ProRAW bug): after 15 s a help screen shows, Back returns, nothing is deleted.
    func test0_NoAnswerFromAppleShowsHelp() {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light", "-daefSeedFavorites", "2", "-daefFakeStuck"])
        grantPhotos(app)
        let before = waitForCounts(app)
        XCTAssertGreaterThan(before.delete, 0, "library has items to delete")

        openReview(app)
        app.buttons["review.delete"].tap()
        XCTAssertTrue(app.buttons["confirm.delete"].waitForExistence(timeout: 10))
        app.buttons["confirm.delete"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["flow.waiting"].waitForExistence(timeout: 10), "waiting screen")
        sleep(1)
        snap(app, "flow-0a-waiting")

        let stuck = app.staticTexts["flow.stuck"]
        XCTAssertTrue(stuck.waitForExistence(timeout: 30), "help screen when Apple never answers")
        sleep(1)
        snap(app, "flow-10-stuck")
        app.buttons["flow.back"].tap()

        back(app)
        wait(app.staticTexts["home.deleteCount"], label: fmt(before.delete))
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep))
        app.terminate()
    }

    func test1_CancelInAppleDialogDeletesNothing() {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light", "-daefSeedFavorites", "2"])
        grantPhotos(app)
        let before = waitForCounts(app)
        XCTAssertGreaterThan(before.delete, 0, "library has items to delete")

        openReview(app)
        app.buttons["review.delete"].tap()
        XCTAssertTrue(app.buttons["confirm.delete"].waitForExistence(timeout: 10))
        app.buttons["confirm.delete"].tap()
        XCTAssertTrue(answerAppleDeleteDialog(app, allow: false, shotName: "flow-00-apple-dialog-cancel"), "Apple dialog (cancel)")

        let cancelled = app.staticTexts["flow.cancelled"]
        XCTAssertTrue(cancelled.waitForExistence(timeout: 20), "cancelled message")
        snap(app, "flow-00-cancelled")
        note("flow-cancel-debug", app.staticTexts["debug.info"].exists ? app.staticTexts["debug.info"].label : "-")
        app.buttons["flow.back"].tap()

        // A cancel leaves you on Review; nothing changed
        XCTAssertTrue(app.buttons["review.delete"].waitForExistence(timeout: 10), "still on Review after a cancel")
        back(app)
        wait(app.staticTexts["home.deleteCount"], label: fmt(before.delete))
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep))
        app.terminate()
    }

    func test2_RescueThenDeleteKeepsFavorites() {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light", "-daefSeedFavorites", "2"])
        grantPhotos(app)
        let before = waitForCounts(app)
        note("flow-before", "delete=\(before.delete) keep=\(before.keep)")
        XCTAssertGreaterThan(before.delete, 3)

        // Rescue three items with the heart
        openReview(app)
        XCTAssertTrue(app.buttons["review.heart.0"].waitForExistence(timeout: 20))
        sleep(2)
        for i in 0..<3 {
            app.buttons["review.heart.\(i)"].tap()
            sleep(1)
        }
        sleep(1)
        snap(app, "flow-01-review-rescued")

        back(app)
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep + 3))
        wait(app.staticTexts["home.deleteCount"], label: fmt(before.delete - 3))
        snap(app, "flow-02-home-after-rescue")

        // Delete the rest
        openReview(app)
        app.buttons["review.delete"].tap()
        XCTAssertTrue(app.buttons["confirm.delete"].waitForExistence(timeout: 10))
        app.buttons["confirm.delete"].tap()
        XCTAssertTrue(answerAppleDeleteDialog(app, allow: true, shotName: "flow-03-apple-dialog"), "Apple dialog (delete)")

        let deleted = app.staticTexts["result.deleted"]
        XCTAssertTrue(deleted.waitForExistence(timeout: 90), "result screen")
        XCTAssertEqual(number(deleted.label), before.delete - 3, "deleted count")
        sleep(1)
        snap(app, "flow-04-result")
        note("flow-delete-debug", app.staticTexts["debug.info"].exists ? app.staticTexts["debug.info"].label : "-")

        // «افتح الصور» opens Apple's Photos app, then we come back to the result
        app.buttons["result.openPhotos"].tap()
        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
        XCTAssertTrue(photos.wait(for: .runningForeground, timeout: 15), "Photos app opened")
        sleep(2)
        snap(app, "flow-04b-photos-opened", fullScreen: true)
        app.activate()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 15), "back on the result screen")
        app.buttons["result.done"].tap()

        // Back on Home by itself, only the favorites are left
        wait(app.staticTexts["home.deleteCount"], label: "0")
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep + 3))
        snap(app, "flow-05-home-after")

        // Still true after a cold start
        app.terminate()
        let again = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light"])
        let after = waitForCounts(again)
        XCTAssertEqual(after.delete, 0, "nothing left to delete after relaunch")
        XCTAssertEqual(after.keep, before.keep + 3, "favorites survived")
        openReview(again)
        again.buttons["review.segment.keep"].tap()
        sleep(3)
        snap(again, "flow-06-review-keep-after")
        again.terminate()
    }

    func test3_NoFavoritesNeedsExtraConfirm() {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light"])
        grantPhotos(app)
        _ = waitForCounts(app)

        // Take the heart off every favorite
        openReview(app)
        app.buttons["review.segment.keep"].tap()
        sleep(3)
        var removed = 0
        while removed < 12 && app.buttons["review.heart.\(removed)"].exists {
            app.buttons["review.heart.\(removed)"].tap()
            sleep(1)
            removed += 1
        }
        note("flow-unfavorited", "\(removed)")
        XCTAssertGreaterThan(removed, 0, "there were favorites to remove")

        back(app)
        wait(app.staticTexts["home.keepCount"], label: "0")
        let warning = app.descendants(matching: .any)["home.noFavorites"]
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "no-favorites warning on Home")
        // It has to be seen without scrolling: fully on screen and above the clean button.
        let cleanButton = app.buttons["home.clean"]
        note("flow-warning-frames", "warning=\(warning.frame) cleanButton=\(cleanButton.frame) window=\(app.windows.firstMatch.frame)")
        XCTAssertGreaterThanOrEqual(warning.frame.minY, 0, "warning starts on screen")
        XCTAssertLessThanOrEqual(warning.frame.maxY, cleanButton.frame.minY, "warning visible above the clean button without scrolling")
        snap(app, "flow-07-home-no-favorites")

        openReview(app)
        app.buttons["review.delete"].tap()
        let delete = app.buttons["confirm.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        XCTAssertFalse(delete.isEnabled, "delete stays locked until the acknowledgement")
        snap(app, "flow-08-confirm-no-favorites")

        let ack = app.switches["confirm.ack"]
        XCTAssertTrue(ack.waitForExistence(timeout: 5), "acknowledgement switch")
        let inner = ack.switches.firstMatch
        if inner.exists && inner.isHittable { inner.tap() } else { ack.tap() }
        if !delete.isEnabled { ack.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).tap() }
        if !delete.isEnabled { ack.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        XCTAssertTrue(delete.isEnabled, "delete unlocked after the acknowledgement")
        snap(app, "flow-09-confirm-acknowledged")
        app.buttons["confirm.cancel"].tap()
        app.terminate()
    }
}

// MARK: - 3. Settings change things inside the app (runs last)

final class T3_Settings: DAEFTestCase {
    /// Language and look switched from the Settings menus take effect at once, and back again.
    func test1_LanguageAndLookSwitchInApp() {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light"])
        grantPhotos(app)
        _ = waitForCounts(app)
        dock(app, "dock.settings")

        // Arabic → English
        let language = app.buttons["settings.language"]
        XCTAssertTrue(language.waitForExistence(timeout: 10), "language row")
        language.tap()
        let english = app.buttons["English"].firstMatch
        XCTAssertTrue(english.waitForExistence(timeout: 5), "English in the language menu")
        english.tap()
        wait(app.buttons["dock.settings"], label: "Settings", timeout: 10)
        dock(app, "dock.settings")
        let title = app.scrollViews.staticTexts["Settings"].firstMatch  // the page title, not the dock label
        XCTAssertTrue(title.waitForExistence(timeout: 10), "Settings title in English")
        note("settings-title-frame", "\(title.frame) window=\(app.windows.firstMatch.frame)")
        XCTAssertLessThan(title.frame.midX, app.windows.firstMatch.frame.width / 2, "English reads left to right")
        snap(app, "settings-01-switched-to-english")

        // English → Arabic
        app.buttons["settings.language"].tap()
        let arabic = app.buttons["العربية"].firstMatch
        XCTAssertTrue(arabic.waitForExistence(timeout: 5), "Arabic in the language menu")
        arabic.tap()
        wait(app.buttons["dock.settings"], label: "الإعدادات", timeout: 10)
        dock(app, "dock.settings")
        XCTAssertTrue(app.buttons["settings.appearance"].waitForExistence(timeout: 10))

        // Light → Dark → Light, read from the screen itself
        let before = brightness(app, x: 0.02, y: 0.55)
        app.buttons["settings.appearance"].tap()
        let dark = app.buttons["غامق"].firstMatch
        XCTAssertTrue(dark.waitForExistence(timeout: 5), "Dark in the look menu")
        dark.tap()
        sleep(2)
        let darkValue = brightness(app, x: 0.02, y: 0.55)
        snap(app, "settings-02-dark")
        app.buttons["settings.appearance"].tap()
        let light = app.buttons["فاتح"].firstMatch
        XCTAssertTrue(light.waitForExistence(timeout: 5), "Light in the look menu")
        light.tap()
        sleep(2)
        let lightValue = brightness(app, x: 0.02, y: 0.55)
        note("settings-brightness", "before=\(before) dark=\(darkValue) light=\(lightValue)")
        XCTAssertGreaterThan(before, 0.8, "starts light")
        XCTAssertLessThan(darkValue, 0.2, "dark look applied")
        XCTAssertGreaterThan(lightValue, 0.8, "light look back")
        app.terminate()
    }

    /// The two safety switches keep their state after a restart; «قيّم التطبيق» answers.
    func test2_SwitchesStayAndRateAnswers() {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light"])
        grantPhotos(app)
        _ = waitForCounts(app)
        dock(app, "dock.settings")

        let hidden = app.switches["settings.hidden"]
        let faceID = app.switches["settings.faceid"]
        XCTAssertTrue(hidden.waitForExistence(timeout: 10), "hidden-photos switch")
        XCTAssertEqual(hidden.value as? String, "0", "hidden photos protected by default")
        XCTAssertEqual(faceID.value as? String, "0", "Face ID off by default")
        XCTAssertEqual(flip(hidden), "1", "hidden switch turns on")
        XCTAssertEqual(flip(faceID), "1", "Face ID switch turns on")
        XCTAssertTrue(app.staticTexts["تنحذف مع الباقي"].waitForExistence(timeout: 5), "hidden subtitle follows the switch")
        snap(app, "settings-03-switches-on")

        app.terminate()
        let again = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light"])
        _ = waitForCounts(again)
        dock(again, "dock.settings")
        let hidden2 = again.switches["settings.hidden"]
        let faceID2 = again.switches["settings.faceid"]
        XCTAssertTrue(hidden2.waitForExistence(timeout: 10))
        XCTAssertEqual(hidden2.value as? String, "1", "hidden switch kept after restart")
        XCTAssertEqual(faceID2.value as? String, "1", "Face ID switch kept after restart")
        XCTAssertEqual(flip(hidden2), "0", "hidden switch back off")
        XCTAssertEqual(flip(faceID2), "0", "Face ID switch back off")

        // «قيّم التطبيق» before the App Store: Apple's own prompt (debug builds) and a thank-you note
        again.buttons["settings.rate"].tap()
        let thanks = again.staticTexts["شكرًا لك! التقييم يكتمل لما ينزل التطبيق في App Store"]
        let sawThanks = thanks.waitForExistence(timeout: 6)
        snap(again, "settings-04-rate", fullScreen: true)
        var prompt = false
        for source in [again, springboard] {
            for label in ["Not Now", "ليس الآن"] where source.buttons[label].exists {
                prompt = true
                source.buttons[label].tap()
                break
            }
        }
        note("settings-rate", "thanks=\(sawThanks) applePrompt=\(prompt)")
        XCTAssertTrue(sawThanks || prompt, "rate button answers")
        again.terminate()
    }
}

// MARK: - 4. The question when you save (runs last: it adds photos to the library)

final class T4_Question: DAEFTestCase {
    /// The invisible debug line, split into key=value pairs.
    func debugValues(_ app: XCUIApplication) -> [String: String] {
        let info = app.staticTexts["debug.info"]
        guard info.exists else { return [:] }
        var out: [String: String] = [:]
        for part in info.label.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { out[kv[0]] = kv[1] }
        }
        return out
    }

    func waitDebug(_ app: XCUIApplication, _ key: String, _ expected: String, timeout: TimeInterval = 20,
                   file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        var last = "missing"
        while Date() < deadline {
            last = debugValues(app)[key] ?? "missing"
            if last == expected { return }
            usleep(500_000)
        }
        XCTFail("\(key) expected \(expected), got \(last)", file: file, line: line)
    }

    /// Counts on a plain launch, before a test adds photos.
    func baseline() -> (delete: Int, keep: Int) {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light"])
        grantPhotos(app)
        let counts = waitForCounts(app)
        app.terminate()
        return counts
    }

    /// Nothing saved since the starting point: no card, empty Inbox.
    func test1_NothingNewStaysQuiet() {
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light",
                          "-daefResetQuestion", "-daefCardPreview"])
        grantPhotos(app)
        _ = waitForCounts(app)
        sleep(3)
        XCTAssertFalse(app.staticTexts["card.counter"].exists, "no card when nothing is new")
        XCTAssertFalse(app.buttons["card.accept"].exists, "no card buttons")
        waitDebug(app, "q.waiting", "0")
        dock(app, "dock.inbox")
        XCTAssertTrue(app.staticTexts["inbox.empty"].waitForExistence(timeout: 10), "empty inbox")
        sleep(1)
        snap(app, "q-01-inbox-empty")
        note("q-01-debug", debugValues(app).description)
        app.terminate()
    }

    /// Five photos saved after the starting point are found through Photos' change history,
    /// wait in the Inbox, and two hearts + «خلصت» answer all five.
    func test2_SavedPhotosLandInInbox() {
        let before = baseline()
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light",
                          "-daefResetQuestion", "-daefSimulateSaves", "5"])
        grantPhotos(app)
        _ = waitForCounts(app)
        waitDebug(app, "q.waiting", "5", timeout: 30)
        note("q-02-debug", debugValues(app).description)
        let inboxTab = app.buttons["dock.inbox"]
        XCTAssertEqual(inboxTab.value as? String, "5", "badge on the Inbox tab")
        snap(app, "q-02-home-waiting")

        dock(app, "dock.inbox")
        XCTAssertTrue(app.buttons["inbox.tile.4"].waitForExistence(timeout: 15), "five tiles")
        XCTAssertFalse(app.buttons["inbox.tile.5"].exists, "only five")
        app.buttons["inbox.tile.0"].tap()
        app.buttons["inbox.tile.2"].tap()
        sleep(1)
        snap(app, "q-03-inbox-two-picked")
        app.buttons["inbox.finish"].tap()
        XCTAssertTrue(app.staticTexts["inbox.empty"].waitForExistence(timeout: 20), "inbox empty after «خلصت»")
        sleep(1)
        snap(app, "q-04-inbox-done")
        waitDebug(app, "q.fav", "2")
        waitDebug(app, "q.normal", "3")

        dock(app, "dock.home")
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep + 2))
        wait(app.staticTexts["home.deleteCount"], label: fmt(before.delete + 3))
        snap(app, "q-05-home-after")

        // Still answered after a restart: nothing comes back
        app.terminate()
        let again = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light"])
        _ = waitForCounts(again)
        waitDebug(again, "q.waiting", "0")
        again.terminate()
    }

    /// Three new photos: the card asks one at a time (❤️, 💔, ❤️), then «تم».
    func test3_CardOneByOne() {
        let before = baseline()
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light",
                          "-daefResetQuestion", "-daefSimulateSaves", "3", "-daefCardPreview"])
        grantPhotos(app)
        let counter = app.staticTexts["card.counter"]
        XCTAssertTrue(counter.waitForExistence(timeout: 30), "card with a counter")
        wait(counter, label: "1 من 3")
        sleep(2)
        snap(app, "q-06-card-1")
        app.buttons["card.yes"].tap()
        wait(counter, label: "2 من 3")
        sleep(1)
        snap(app, "q-07-card-2")
        app.buttons["card.no"].tap()
        wait(counter, label: "3 من 3")
        app.buttons["card.yes"].tap()
        XCTAssertTrue(app.staticTexts["card.done"].waitForExistence(timeout: 15), "done state")
        sleep(1)
        snap(app, "q-08-card-done")
        note("q-08-debug", debugValues(app).description)
        app.buttons["card.accept"].tap()
        sleep(2)
        XCTAssertFalse(app.staticTexts["card.done"].exists, "card closed")
        waitDebug(app, "q.fav", "2")
        waitDebug(app, "q.normal", "1")
        waitDebug(app, "q.waiting", "0")
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep + 2))
        app.terminate()
    }

    /// Six new photos: the grid card, two picks, «تم» saves them (dark look for the screenshots).
    func test4_CardGrid() {
        let before = baseline()
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "dark",
                          "-daefResetQuestion", "-daefSimulateSaves", "6", "-daefCardPreview"])
        grantPhotos(app)
        let counter = app.staticTexts["card.counter"]
        XCTAssertTrue(counter.waitForExistence(timeout: 30), "grid card")
        wait(counter, label: "0 مختارة")
        XCTAssertTrue(app.buttons["card.tile.5"].waitForExistence(timeout: 10), "six tiles")
        sleep(2)
        snap(app, "q-09-grid")
        app.buttons["card.tile.0"].tap()
        wait(counter, label: "1 مختارة")
        app.buttons["card.tile.4"].tap()
        wait(counter, label: "2 مختارة")
        sleep(1)
        snap(app, "q-10-grid-picked")
        app.buttons["card.accept"].tap()
        sleep(2)
        waitDebug(app, "q.fav", "2")
        waitDebug(app, "q.normal", "4")
        waitDebug(app, "q.waiting", "0")
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep + 2))
        note("q-10-debug", debugValues(app).description)
        app.terminate()
    }

    /// «بعدين» keeps everything waiting in the Inbox, and nothing gets a heart.
    func test5_LaterKeepsThemWaiting() {
        let before = baseline()
        let app = launch(["-daefSkipOnboarding", "-daefLang", "ar", "-daefAppearance", "light",
                          "-daefResetQuestion", "-daefSimulateSaves", "2", "-daefCardPreview"])
        grantPhotos(app)
        XCTAssertTrue(app.staticTexts["card.counter"].waitForExistence(timeout: 30), "card")
        app.buttons["card.later"].tap()
        sleep(2)
        waitDebug(app, "q.waiting", "2")
        waitDebug(app, "q.fav", "0")
        wait(app.staticTexts["home.keepCount"], label: fmt(before.keep))
        snap(app, "q-11-home-later")
        app.terminate()
    }
}
