import SwiftUI

struct ContactSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("contact.title")).font(.plex(24, .semibold, relativeTo: .title2))
                    Text(L("contact.subtitle")).font(.plex(14)).foregroundStyle(Color.ink2)
                }
                .padding(.top, 20)
                .padding(.horizontal, 4)

                Card {
                    channelRow(icon: "envelope", title: L("contact.email"),
                               value: AppConfig.contactEmail.isEmpty ? L("contact.soon") : AppConfig.contactEmail,
                               url: Links.mail(subject: "DAEF"), id: "contact.email")
                    Hairline().padding(.leading, 68)
                    channelRow(icon: "bubble.left", title: L("contact.whatsapp"),
                               value: AppConfig.whatsAppNumber.isEmpty ? L("contact.soon") : "+" + AppConfig.whatsAppNumber,
                               url: Links.whatsApp(text: L("contact.whatsapp.hello")), id: "contact.whatsapp")
                }

                Card {
                    actionRow(icon: "lightbulb", title: L("contact.idea"),
                              url: Links.mail(subject: L("contact.idea.subject")), id: "contact.idea")
                    Hairline().padding(.leading, 16)
                    actionRow(icon: "exclamationmark.triangle", title: L("contact.bug"),
                              url: Links.mail(subject: L("contact.bug.subject"), body: "\n\n—\n" + Links.diagnostics), id: "contact.bug")
                }

                Text(L("contact.note"))
                    .font(.plex(12))
                    .foregroundStyle(Color.ink2)
                    .padding(.horizontal, 4)

                Button(L("common.close")) { dismiss() }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("contact.close")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Color.ink)
        .background(Color.paper)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private func channelRow(icon: String, title: String, value: String, url: URL?, id: String) -> some View {
        Button {
            if let url { openURL(url) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.fill))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.plex(16, .medium))
                    Text(verbatim: value).font(.plex(13)).foregroundStyle(Color.ink2)
                }
                Spacer()
                if url != nil {
                    Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink2)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(url == nil)
        .accessibilityIdentifier(id)
    }

    private func actionRow(icon: String, title: String, url: URL?, id: String) -> some View {
        Button {
            if let url { openURL(url) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16)).frame(width: 24)
                Text(title).font(.plex(16))
                Spacer()
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink2)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(url == nil)
        .opacity(url == nil ? 0.45 : 1)
        .accessibilityIdentifier(id)
    }
}

struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("settings.privacy")) { dismiss() }
            content
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(L("privacy.lead"))
                    .font(.plex(20, .semibold, relativeTo: .title3))
                ForEach(1...4, id: \.self) { i in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: ["iphone", "wifi.slash", "eye.slash", "trash"][i - 1])
                            .font(.system(size: 16))
                            .foregroundStyle(Color.ink2)
                            .frame(width: 24)
                            .padding(.top, 2)
                        Text(L("privacy.point\(i)"))
                            .font(.plex(15))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Hairline()
                Text(L("privacy.updated"))
                    .font(.plex(12))
                    .foregroundStyle(Color.ink2)
            }
            .padding(24)
            .accessibilityIdentifier("privacy.page")
        }
        .scrollIndicators(.hidden)
    }
}

struct HistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var runs: [CleanupRun] = []

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("settings.history")) { dismiss() }
            list
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { runs = CleanupHistory.all() }
    }

    private var list: some View {
        Group {
            if runs.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "clock")
                        .font(.system(size: 24, weight: .medium))
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Color.fill))
                    Text(L("history.empty")).font(.plex(16, .medium))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(runs) { run in
                            HStack(alignment: .center) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: Fmt.date(run.date)).font(.plex(15, .medium))
                                    Text(L("history.kept", Fmt.n(run.kept))).font(.plex(13)).foregroundStyle(Color.ink2)
                                }
                                Spacer()
                                Text(L("history.deleted", Fmt.n(run.deleted))).font(.plex(15))
                            }
                            .padding(.vertical, 14)
                            Hairline()
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .accessibilityIdentifier("history.page")
    }
}
