import SwiftUI

struct ConfirmSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoLibraryModel.self) private var library
    @Environment(\.dismiss) private var dismiss

    let onConfirm: () -> Void

    @State private var understoodNoFavorites = false
    @State private var authFailed = false
    @State private var working = false

    private var counts: LibraryCounts { library.counts }
    private var noFavorites: Bool { counts.keep == 0 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(L("confirm.title"))
                    .font(.plex(26, .semibold, relativeTo: .title))
                    .padding(.top, 8)

                Card {
                    row(title: L("confirm.delete"),
                        subtitle: L("home.breakdown", Fmt.n(counts.deletePhotos), Fmt.n(counts.deleteVideos)),
                        value: Fmt.n(counts.deleteTotal), icon: nil, id: "confirm.deleteCount")
                    Hairline()
                    row(title: L("confirm.keep"), subtitle: nil, value: Fmt.n(counts.keep), icon: "heart.fill", id: "confirm.keepCount", iconColor: .coral)
                }

                VStack(alignment: .leading, spacing: 12) {
                    note(icon: "arrow.uturn.backward", text: L("confirm.note.recover"))
                    note(icon: "icloud", text: L("confirm.note.icloud"))
                    note(icon: "hand.tap", text: L("confirm.note.apple"))
                    if counts.hiddenProtected > 0 {
                        note(icon: "eye.slash", text: L("confirm.note.hidden", Fmt.n(counts.hiddenProtected)))
                    }
                }

                if noFavorites {
                    VStack(alignment: .leading, spacing: 10) {
                        Label {
                            Text(L("home.noFavorites.title")).font(.plex(15, .semibold))
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.coral)
                        }
                        Toggle(isOn: $understoodNoFavorites) {
                            Text(L("confirm.noFavorites.ack")).font(.plex(14))
                        }
                        .tint(Color.toggleOn)
                        .accessibilityIdentifier("confirm.ack")
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.surface))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.coral, lineWidth: 1.5))
                }

                if authFailed {
                    Text(L("confirm.authFailed", Biometrics.kindName))
                        .font(.plex(14, .medium))
                        .foregroundStyle(Color.ink)
                }

                VStack(spacing: 10) {
                    Button {
                        Task { await confirm() }
                    } label: {
                        if working {
                            ProgressView().tint(Color.inv)
                        } else {
                            Text(L("home.deleteButton", Fmt.n(counts.deleteTotal)))
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(working || counts.deleteTotal == 0 || (noFavorites && !understoodNoFavorites))
                    .accessibilityIdentifier("confirm.delete")

                    Button(L("common.cancel")) { dismiss() }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("confirm.cancel")
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Color.paper)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private func row(title: String, subtitle: String?, value: String, icon: String?, id: String, iconColor: Color = .ink) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    if let icon { Image(systemName: icon).font(.system(size: 14)).foregroundStyle(iconColor) }
                    Text(title).font(.plex(16, .medium))
                }
                if let subtitle {
                    Text(subtitle).font(.plex(13)).foregroundStyle(Color.ink2)
                }
            }
            Spacer()
            Text(verbatim: value)
                .font(.plexFixed(26, .semibold))
                .accessibilityIdentifier(id)
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func note(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundStyle(Color.ink2)
                .frame(width: 22)
                .padding(.top, 2)
            Text(text)
                .font(.plex(14))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.ink)
    }

    private func confirm() async {
        authFailed = false
        if settings.requireFaceID {
            working = true
            let ok = await Biometrics.confirm(reason: L("faceid.reason"))
            working = false
            guard ok else { authFailed = true; return }
        }
        onConfirm()
        dismiss()
    }
}
