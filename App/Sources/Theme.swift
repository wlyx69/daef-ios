import SwiftUI
import UIKit
import CoreText

// MARK: - Colors (black and white only)

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }

    static func dynamic(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
    }
}

extension Color {
    static let ink = Color(uiColor: .dynamic(light: 0x0A0A0A, dark: 0xF5F5F5))
    static let ink2 = Color(uiColor: .dynamic(light: 0x6B6B6B, dark: 0xA3A3A3))
    static let paper = Color(uiColor: .dynamic(light: 0xFFFFFF, dark: 0x000000))
    static let line = Color(uiColor: .dynamic(light: 0xE6E6E6, dark: 0x262626))
    static let fill = Color(uiColor: .dynamic(light: 0xF4F4F4, dark: 0x141414))
}

// MARK: - Type (IBM Plex Sans Arabic, bundled)

enum PlexWeight: CaseIterable {
    case extraLight, light, regular, medium, semibold

    /// PostScript names inside the bundled font files.
    var postScriptName: String {
        switch self {
        case .extraLight: return "IBMPlexSansArabic-ExtLt"
        case .light: return "IBMPlexSansArabic-Light"
        case .regular: return "IBMPlexSansArabic"
        case .medium: return "IBMPlexSansArabic-Medm"
        case .semibold: return "IBMPlexSansArabic-SmBld"
        }
    }
}

extension Font {
    /// Scales with Dynamic Type.
    static func plex(_ size: CGFloat, _ weight: PlexWeight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(weight.postScriptName, size: size, relativeTo: style)
    }

    /// Fixed size, for the big numbers.
    static func plexFixed(_ size: CGFloat, _ weight: PlexWeight = .regular) -> Font {
        .custom(weight.postScriptName, fixedSize: size)
    }
}

enum FontRegistry {
    static func registerAll() {
        guard let root = Bundle.main.resourceURL,
              let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in walker where url.pathExtension.lowercased() == "ttf" {
            _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static var availableCount: Int {
        PlexWeight.allCases.filter { UIFont(name: $0.postScriptName, size: 12) != nil }.count
    }
}

enum Theme {
    static func applyUIKitAppearance() {
        let item = UITabBarItem.appearance()
        if let font = UIFont(name: PlexWeight.medium.postScriptName, size: 11) {
            item.setTitleTextAttributes([.font: font], for: .normal)
            item.setTitleTextAttributes([.font: font], for: .selected)
        }
        let nav = UINavigationBar.appearance()
        if let title = UIFont(name: PlexWeight.semibold.postScriptName, size: 17),
           let large = UIFont(name: PlexWeight.semibold.postScriptName, size: 32) {
            nav.titleTextAttributes = [.font: title]
            nav.largeTitleTextAttributes = [.font: large]
        }
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.plex(17, .semibold, relativeTo: .headline))
            .foregroundStyle(isEnabled ? Color.paper : Color.ink2)
            .frame(maxWidth: .infinity, minHeight: 56)
            .padding(.horizontal, 20)
            .background(Capsule().fill(isEnabled ? Color.ink : Color.fill))
            .overlay(Capsule().strokeBorder(Color.line, lineWidth: isEnabled ? 0 : 1))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.plex(17, .medium, relativeTo: .headline))
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .padding(.horizontal, 20)
            .background(Capsule().strokeBorder(Color.ink, lineWidth: 1))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.plex(15, .medium, relativeTo: .subheadline))
            .foregroundStyle(Color.ink)
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

// MARK: - Small building blocks

struct Hairline: View {
    var body: some View { Rectangle().fill(Color.line).frame(height: 1) }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.plex(14, .medium, relativeTo: .subheadline))
            .foregroundStyle(Color.ink2)
    }
}

/// White card with a thin border, the house container.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(Color.paper)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
    }
}

/// The DAEF mark: a bin whose lid handle is a heart.
struct DAEFMark: Shape {
    func path(in rect: CGRect) -> Path {
        // Drawn in a 580 x 724 box (the logo's own grid), then scaled to fit.
        let w: CGFloat = 580, h: CGFloat = 724
        let s = min(rect.width / w, rect.height / h)
        let ox = rect.minX + (rect.width - w * s) / 2 - 222 * s
        let oy = rect.minY + (rect.height - h * s) / 2 - 150 * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }

        var path = Path()
        // Heart
        path.move(to: p(512, 374.7))
        path.addCurve(to: p(394.1, 230.9), control1: p(512, 374.7), control2: p(394.1, 298.2))
        path.addCurve(to: p(472.7, 161.3), control1: p(394.1, 189.1), control2: p(433.4, 161.3))
        path.addCurve(to: p(512, 184.5), control1: p(493.7, 161.3), control2: p(506.8, 170.6))
        path.addCurve(to: p(551.3, 161.3), control1: p(517.2, 170.6), control2: p(530.3, 161.3))
        path.addCurve(to: p(629.9, 230.9), control1: p(590.6, 161.3), control2: p(629.9, 189.1))
        path.addCurve(to: p(512, 374.7), control1: p(629.9, 298.2), control2: p(512, 374.7))
        path.closeSubpath()
        // Lid
        path.addRoundedRect(in: CGRect(origin: p(232, 378.7), size: CGSize(width: 560 * s, height: 58 * s)),
                            cornerSize: CGSize(width: 29 * s, height: 29 * s))
        // Bin
        path.move(to: p(296, 470.7))
        path.addLine(to: p(728, 470.7))
        path.addQuadCurve(to: p(749, 492.7), control: p(750, 470.7))
        path.addLine(to: p(710, 806.7))
        path.addQuadCurve(to: p(652, 862.7), control: p(708, 862.7))
        path.addLine(to: p(372, 862.7))
        path.addQuadCurve(to: p(314, 806.7), control: p(316, 862.7))
        path.addLine(to: p(275, 492.7))
        path.addQuadCurve(to: p(296, 470.7), control: p(274, 470.7))
        path.closeSubpath()
        // Three slits, cut out with even-odd filling
        for cx in [394.0, 512.0, 630.0] as [CGFloat] {
            path.addRoundedRect(in: CGRect(origin: p(cx - 19, 549), size: CGSize(width: 38 * s, height: 219.5 * s)),
                                cornerSize: CGSize(width: 19 * s, height: 19 * s))
        }
        return path
    }
}

struct MarkView: View {
    var color: Color = .ink
    var body: some View {
        DAEFMark().fill(color, style: FillStyle(eoFill: true))
            .aspectRatio(580.0 / 724.0, contentMode: .fit)
            .accessibilityHidden(true)
    }
}

/// The app icon, drawn (black tile, white mark).
struct AppIconView: View {
    var size: CGFloat = 120
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
            .fill(Color(uiColor: UIColor(hex: 0x000000)))
            .frame(width: size, height: size)
            .overlay {
                MarkView(color: .white).frame(height: size * 0.686)
            }
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                    .strokeBorder(Color.line, lineWidth: 1)
            }
            .accessibilityElement()
            .accessibilityLabel("DAEF")
    }
}

// MARK: - Carry the app environment into sheets and covers

extension View {
    func appEnvironment(_ settings: AppSettings, _ library: PhotoLibraryModel) -> some View {
        self.environment(settings)
            .environment(library)
            .environment(\.layoutDirection, settings.language.layoutDirection)
            .environment(\.locale, settings.language.locale)
            .preferredColorScheme(settings.appearance.colorScheme)
    }
}

// MARK: - Toast

struct ToastData: Equatable, Identifiable {
    let id = UUID()
    let text: String
    var actionTitle: String? = nil
    var systemImage: String? = nil
}

struct ToastView: View {
    let toast: ToastData
    var onAction: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            if let icon = toast.systemImage {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold))
            }
            Text(toast.text).font(.plex(14, .medium, relativeTo: .subheadline))
            Spacer(minLength: 8)
            if let action = toast.actionTitle, let onAction {
                Button(action: onAction) {
                    Text(action).font(.plex(14, .semibold, relativeTo: .subheadline)).underline()
                }
                .accessibilityIdentifier("toast.action")
            }
        }
        .foregroundStyle(Color.paper)
        .padding(.horizontal, 20)
        .frame(minHeight: 48)
        .background(Capsule().fill(Color.ink))
        .padding(.horizontal, 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toast")
    }
}
