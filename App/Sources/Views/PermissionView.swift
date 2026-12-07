import SwiftUI

struct PermissionView: View {
    @Environment(PhotoLibraryModel.self) private var library
    @Environment(\.openURL) private var openURL
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Group {
                        if library.access == .notDetermined {
                            Halo(size: 150) { MascotView().frame(width: 116, height: 116) }
                        } else {
                            Halo(size: 120) {
                                Image(systemName: icon)
                                    .font(.system(size: 40, weight: .medium))
                                    .foregroundStyle(Color.heroInk)
                            }
                        }
                    }
                    .padding(.top, 44)
                    Text(L(titleKey))
                        .font(.plex(28, .semibold, relativeTo: .title))
                        .accessibilityIdentifier("permission.title")
                    Text(L(bodyKey))
                        .font(.plex(16))
                        .foregroundStyle(Color.ink2)
                        .lineSpacing(4)
                    Card {
                        tip(icon: "checkmark", text: L("permission.tip.full"))
                        Hairline()
                        tip(icon: "lock", text: L("permission.tip.private"))
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 28)
            }
            .scrollIndicators(.hidden)

            Button {
                primaryAction()
            } label: {
                if asking { ProgressView().tint(Color.inv) } else { Text(L(buttonKey)) }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(asking)
            .accessibilityIdentifier("permission.primary")
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper)
    }

    private var icon: String {
        switch library.access {
        case .limited: return "exclamationmark.circle"
        case .denied: return "lock"
        default: return "photo.on.rectangle"
        }
    }
    private var titleKey: String {
        switch library.access {
        case .limited: return "permission.limited.title"
        case .denied: return "permission.denied.title"
        default: return "permission.ask.title"
        }
    }
    private var bodyKey: String {
        switch library.access {
        case .limited: return "permission.limited.body"
        case .denied: return "permission.denied.body"
        default: return "permission.ask.body"
        }
    }
    private var buttonKey: String {
        library.access == .notDetermined ? "permission.ask.button" : "permission.openSettings"
    }

    private func primaryAction() {
        if library.access == .notDetermined {
            asking = true
            Task {
                await library.requestAccess()
                asking = false
            }
        } else {
            openURL(Links.systemSettings)
        }
    }

    private func tip(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 15)).foregroundStyle(Color.ink2).frame(width: 20).padding(.top, 2)
            Text(text).font(.plex(14)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
