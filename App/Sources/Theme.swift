import SwiftUI
import UIKit
import CoreText

// MARK: - Colors (DAEF 1.1: warm off-white, ink, one coral)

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

private func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
    Color(uiColor: .dynamic(light: light, dark: dark))
}

extension Color {
    /// Page background.
    static let paper = dyn(0xF6F1EA, 0x121110)
    /// Cards and rows.
    static let surface = dyn(0xFFFDF9, 0x1C1A18)
    static let line = dyn(0xE9E1D6, 0x2E2A26)
    static let ink = dyn(0x151413, 0xF6F1EA)
    static let ink2 = dyn(0x6E645C, 0xA39A91)
    /// Text on ink.
    static let inv = dyn(0xFFFDF9, 0x151413)
    /// Chips, segmented controls, empty tiles.
    static let fill = dyn(0xEFE7DC, 0x26231F)
    /// Hearts and badges only; text on coral is ink.
    static let coral = dyn(0xFF4A2E, 0xFF5A3F)
    static let hero = dyn(0xF7C9A8, 0x3A2B22)
    static let heroInk = dyn(0x151413, 0xF6F1EA)
    static let dock = dyn(0x151413, 0x26231F)
    static let dockOn = dyn(0xF6F1EA, 0xF6F1EA)
    static let dockOnInk = dyn(0x151413, 0x151413)
    static let dockInk = dyn(0xE9E1D6, 0xCFC6BC)
    static let toggleOn = dyn(0x151413, 0xFF5A3F)
    /// Inactive page dots.
    static let dot = dyn(0xD9CFC3, 0x3A3530)
    /// Fixed near-black for icons drawn on the light heart buttons.
    static let fixedInk = Color(uiColor: UIColor(hex: 0x151413))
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
            .foregroundStyle(isEnabled ? Color.inv : Color.ink2)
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
            .background(Capsule().fill(Color.surface))
            .overlay(Capsule().strokeBorder(Color.line, lineWidth: 1))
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

/// Round 44 pt button with a thin border (back, info).
struct CircleIconButton: View {
    let systemImage: String
    let label: String
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.ink)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.surface))
                .overlay(Circle().strokeBorder(Color.line, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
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
            .font(.plex(13, .semibold, relativeTo: .footnote))
            .foregroundStyle(Color.ink2)
    }
}

/// Warm white card with a thin border, the house container.
struct Card<Content: View>: View {
    var radius: CGFloat = 22
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
    }
}

/// The app icon as a small tile (the guardian on its peach gradient).
struct BrandIconView: View {
    var size: CGFloat = 34
    var body: some View {
        Image("BrandIcon")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.29, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The guardian: a photo card hugging a heart.
struct MascotView: View {
    var body: some View {
        Image("Mascot")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

/// Small round heart drawn over a thumbnail.
struct HeartBadge: View {
    let isOn: Bool
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: isOn ? "heart.fill" : "heart")
            .font(.system(size: size * 0.47, weight: .semibold))
            .foregroundStyle(isOn ? Color.coral : Color.fixedInk)
            .frame(width: size, height: size)
            .background(Circle().fill(Color(uiColor: UIColor(hex: 0xFFFDF9)).opacity(0.94)))
            .accessibilityHidden(true)
    }
}

/// Peach circle behind art on the big screens.
struct Halo<Content: View>: View {
    var size: CGFloat = 260
    @ViewBuilder var content: Content
    var body: some View {
        Circle()
            .fill(Color.hero)
            .frame(width: size, height: size)
            .overlay { content }
    }
}

// MARK: - Floating dock (replaces the system tab bar)

enum AppTab: Hashable {
    case home, inbox, settings
}

struct FloatingDock: View {
    struct Item: Identifiable {
        let tab: AppTab
        let title: String
        let systemImage: String
        let testID: String
        /// Coral count on the item (0 hides it).
        var badge: Int = 0
        var id: AppTab { tab }
    }

    @Binding var selection: AppTab
    let items: [Item]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let on = item.tab == selection
                Button {
                    selection = item.tab
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 17, weight: .medium))
                            .accessibilityHidden(true)
                        Text(item.title)
                            .font(.plex(13, on ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(on ? Color.dockOnInk : Color.dockInk)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(on ? Color.dockOn : Color.clear))
                    .overlay(alignment: .topTrailing) {
                        if item.badge > 0 {
                            Text(verbatim: item.badge > 99 ? "99+" : "\(item.badge)")
                                .font(.plexFixed(11, .semibold))
                                .foregroundStyle(Color.fixedInk)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 19, minHeight: 19)
                                .background(Capsule().fill(Color.coral))
                                .padding(.top, 2)
                                .padding(.trailing, 6)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityValue(item.badge > 0 ? Text(verbatim: "\(item.badge)") : Text(verbatim: ""))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier(item.testID)
            }
        }
        .padding(6)
        .background(Capsule().fill(Color.dock))
        .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - Header for pushed screens

struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            CircleIconButton(systemImage: "chevron.backward", label: L("common.back"), id: "nav.back", action: onBack)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.plex(20, .semibold, relativeTo: .title3))
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).font(.plex(13)).foregroundStyle(Color.ink2)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 20)
        .frame(minHeight: 56)
    }
}

// MARK: - Carry the app environment into sheets and covers

extension View {
    @MainActor
    func appEnvironment(_ settings: AppSettings, _ library: PhotoLibraryModel) -> some View {
        self.environment(settings)
            .environment(library)
            .environment(QuestionCenter.shared)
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
        .foregroundStyle(Color.inv)
        .padding(.horizontal, 20)
        .frame(minHeight: 48)
        .background(Capsule().fill(Color.ink))
        .padding(.horizontal, 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toast")
    }
}
