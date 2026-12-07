import Foundation

/// Strings come from the language picked inside the app (Arabic by default),
/// not from the iPhone's language, so the app can switch live.
enum L10n {
    private static var bundles: [AppLanguage: Bundle] = [:]

    static func bundle(for language: AppLanguage) -> Bundle {
        if let cached = bundles[language] { return cached }
        let found = Bundle.main.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        bundles[language] = found
        return found
    }

    static func string(_ key: String) -> String {
        bundle(for: AppSettings.shared.language).localizedString(forKey: key, value: key, table: nil)
    }
}

/// Localized text for `key`. `%@` placeholders are filled in order with `args`.
func L(_ key: String, _ args: String...) -> String {
    var text = L10n.string(key)
    for arg in args {
        guard let range = text.range(of: "%@") else { break }
        text.replaceSubrange(range, with: arg)
    }
    return text
}

enum Fmt {
    private static let numberFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        return f
    }()

    /// 12483 → "12,483" (always Western digits).
    static func n(_ value: Int) -> String {
        numberFormatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// Share of `part` in `total` as "1.7%".
    static func percent(_ part: Int, of total: Int) -> String {
        guard total > 0 else { return "0%" }
        let p = Double(part) / Double(total) * 100
        if p > 0 && p < 0.1 { return "<0.1%" }
        let rounded = (p * 10).rounded() / 10
        return rounded == rounded.rounded() ? "\(Int(rounded))%" : String(format: "%.1f%%", locale: Locale(identifier: "en_US"), rounded)
    }

    /// Date with month names in the app language and Western digits.
    static func date(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = AppSettings.shared.language.locale
        f.setLocalizedDateFormatFromTemplate("d MMM y, h:mm a")
        return f.string(from: date)
    }

    /// "7 ديسمبر" / "December 7" (no year, Western digits).
    static func dayMonth(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = AppSettings.shared.language.locale
        f.setLocalizedDateFormatFromTemplate("d MMMM")
        return f.string(from: date)
    }

    /// 42 → "0:42", 3725 → "1:02:05".
    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}
