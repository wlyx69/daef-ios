import SwiftUI
import LocalAuthentication
import UIKit

// MARK: - Face ID / passcode before deleting

enum Biometrics {
    /// Face ID (or the passcode as fallback). True when the person confirmed.
    static func confirm(reason: String) async -> Bool {
        #if DEBUG
        if DebugHooks.isUITest { return true }
        #endif
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No passcode on the device: nothing to check against, let the person continue.
            return true
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }

    static var kindName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Face ID"
        }
    }
}

// MARK: - Cleanup history (on this device only)

struct CleanupRun: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var deleted: Int
    var kept: Int
}

enum CleanupHistory {
    private static let key = "history.v1"

    static func all() -> [CleanupRun] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let runs = try? JSONDecoder().decode([CleanupRun].self, from: data) else { return [] }
        return runs
    }

    static func add(deleted: Int, kept: Int) {
        var runs = all()
        runs.insert(CleanupRun(date: Date(), deleted: deleted, kept: kept), at: 0)
        save(Array(runs.prefix(50)))
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    private static func save(_ runs: [CleanupRun]) {
        if let data = try? JSONEncoder().encode(runs) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Links out of the app

enum Links {
    static let photosApp = URL(string: "photos-redirect://")!
    static let shortcuts = URL(string: "shortcuts://")!
    static let systemSettings = URL(string: UIApplication.openSettingsURLString)!

    static func mail(subject: String, body: String = "") -> URL? {
        guard !AppConfig.contactEmail.isEmpty else { return nil }
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = AppConfig.contactEmail
        c.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return c.url
    }

    static func whatsApp(text: String) -> URL? {
        guard !AppConfig.whatsAppNumber.isEmpty else { return nil }
        var c = URLComponents(string: "https://wa.me/\(AppConfig.whatsAppNumber)")
        c?.queryItems = [URLQueryItem(name: "text", value: text)]
        return c?.url
    }

    static var writeReview: URL? {
        guard !AppConfig.appStoreID.isEmpty else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(AppConfig.appStoreID)?action=write-review")
    }

    static var appStorePage: URL? {
        guard !AppConfig.appStoreID.isEmpty else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(AppConfig.appStoreID)")
    }

    /// Facts attached to a problem report: no photos, no identifiers.
    static var diagnostics: String {
        let device = UIDevice.current
        return "DAEF \(AppInfo.versionLine) · iOS \(device.systemVersion) · \(device.model)"
    }
}

// MARK: - Test hooks (debug builds only)

enum DebugHooks {
    #if DEBUG
    static var isUITest = false
    static var forcedAccess: LibraryAccess?
    static var seedFavorites = 0
    /// UI tests only: never send the delete request, as if Apple's dialog never came.
    static var fakeStuck = false
    /// UI tests only: queue this many old photos in the Inbox as if just saved.
    static var seedInbox = 0
    /// UI tests only: save this many copies into the library after the starting point is set.
    static var simulateSaves = 0
    /// UI tests only: open the save-time card inside the app (the one Shortcuts shows).
    static var cardPreview = false

    @MainActor
    static func applyLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        func value(after flag: String) -> String? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        isUITest = args.contains("-daefUITest")
        let settings = AppSettings.shared
        if args.contains("-daefResetState") || args.contains("-daefResetQuestion") {
            QuestionCenter.shared.resetAll()
        }
        if args.contains("-daefResetState") {
            settings.resetAll()
            CleanupHistory.clear()
        }
        if let lang = value(after: "-daefLang"), let l = AppLanguage(rawValue: lang) { settings.language = l }
        if let ap = value(after: "-daefAppearance"), let a = AppAppearance(rawValue: ap) { settings.appearance = a }
        if args.contains("-daefSkipOnboarding") { settings.onboarded = true }
        if let forced = value(after: "-daefForceAuth") { forcedAccess = LibraryAccess(rawValue: forced) }
        if args.contains("-daefFaceIDOn") { settings.requireFaceID = true }
        if let seed = value(after: "-daefSeedFavorites"), let n = Int(seed) { seedFavorites = n }
        fakeStuck = args.contains("-daefFakeStuck")
        if let n = value(after: "-daefSeedInbox").flatMap({ Int($0) }) { seedInbox = n }
        if let n = value(after: "-daefSimulateSaves").flatMap({ Int($0) }) { simulateSaves = n }
        cardPreview = args.contains("-daefCardPreview")
        if args.contains("-daefNoVideoQuestion") { settings.askVideos = false }
    }
    #else
    static let isUITest = false
    static let fakeStuck = false
    static func applyLaunchArguments() {}
    #endif
}
