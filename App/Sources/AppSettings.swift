import SwiftUI
import Observation

enum AppLanguage: String, CaseIterable, Identifiable {
    case ar, en

    var id: String { rawValue }
    var layoutDirection: LayoutDirection { self == .ar ? .rightToLeft : .leftToRight }
    var locale: Locale { Locale(identifier: self == .ar ? "ar_SA@numbers=latn" : "en_US") }
    var nativeName: String { self == .ar ? "العربية" : "English" }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
    var titleKey: String { "appearance.\(rawValue)" }
}

/// What the cleanup touches. Taken as a value so background fetches never read live settings.
struct CleanupFilter: Equatable {
    var photos: Bool
    var videos: Bool
    var hidden: Bool
}

@Observable
final class AppSettings {
    static let shared = AppSettings()

    @ObservationIgnored private let defaults = UserDefaults.standard

    var language: AppLanguage { didSet { defaults.set(language.rawValue, forKey: Keys.language) } }
    var appearance: AppAppearance { didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) } }
    var includePhotos: Bool { didSet { defaults.set(includePhotos, forKey: Keys.includePhotos) } }
    var includeVideos: Bool { didSet { defaults.set(includeVideos, forKey: Keys.includeVideos) } }
    var includeHidden: Bool { didSet { defaults.set(includeHidden, forKey: Keys.includeHidden) } }
    var requireFaceID: Bool { didSet { defaults.set(requireFaceID, forKey: Keys.requireFaceID) } }
    /// The save-time question also asks about videos.
    var askVideos: Bool { didSet { defaults.set(askVideos, forKey: Keys.askVideos) } }
    var onboarded: Bool { didSet { defaults.set(onboarded, forKey: Keys.onboarded) } }
    var reviewAskedVersion: String { didSet { defaults.set(reviewAskedVersion, forKey: Keys.reviewAskedVersion) } }

    var filter: CleanupFilter {
        CleanupFilter(photos: includePhotos, videos: includeVideos, hidden: includeHidden)
    }

    private enum Keys {
        static let language = "settings.language"
        static let appearance = "settings.appearance"
        static let includePhotos = "settings.includePhotos"
        static let includeVideos = "settings.includeVideos"
        static let includeHidden = "settings.includeHidden"
        static let requireFaceID = "settings.requireFaceID"
        static let askVideos = "settings.askVideos"
        static let onboarded = "settings.onboarded"
        static let reviewAskedVersion = "settings.reviewAskedVersion"
        static let all = [language, appearance, includePhotos, includeVideos, includeHidden, requireFaceID, askVideos, onboarded, reviewAskedVersion]
    }

    init() {
        let d = UserDefaults.standard
        language = AppLanguage(rawValue: d.string(forKey: Keys.language) ?? "") ?? .ar
        appearance = AppAppearance(rawValue: d.string(forKey: Keys.appearance) ?? "") ?? .system
        includePhotos = d.object(forKey: Keys.includePhotos) as? Bool ?? true
        includeVideos = d.object(forKey: Keys.includeVideos) as? Bool ?? true
        includeHidden = d.object(forKey: Keys.includeHidden) as? Bool ?? false
        requireFaceID = d.object(forKey: Keys.requireFaceID) as? Bool ?? false
        askVideos = d.object(forKey: Keys.askVideos) as? Bool ?? true
        onboarded = d.bool(forKey: Keys.onboarded)
        reviewAskedVersion = d.string(forKey: Keys.reviewAskedVersion) ?? ""
    }

    /// Back to first-launch state (used by tests and by nothing else).
    func resetAll() {
        for key in Keys.all { defaults.removeObject(forKey: key) }
        language = .ar
        appearance = .system
        includePhotos = true
        includeVideos = true
        includeHidden = false
        requireFaceID = false
        askVideos = true
        onboarded = false
        reviewAskedVersion = ""
    }
}

enum AppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
    static var versionLine: String { "\(version) (\(build))" }
}

/// Contact and store details. Empty values hide the matching row.
enum AppConfig {
    static let contactEmail = ""
    static let whatsAppNumber = ""      // international digits only, e.g. 9665XXXXXXXX
    static let appStoreID = ""          // filled after the App Store listing exists
}
