import SwiftUI
import StoreKit

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoLibraryModel.self) private var library
    @Environment(QuestionCenter.self) private var questions
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview

    @State private var showContact = false
    @State private var showHowItWorks = false
    @State private var toast: ToastData?
    @State private var lastRunText = ""

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(L("tab.settings"))
                        .font(.plex(26, .semibold, relativeTo: .largeTitle))
                        .padding(.top, 8)
                        .padding(.horizontal, 4)

                    group(L("settings.section.question")) {
                        NavigationLink(value: Route.setup) {
                            ValueRow(title: L("settings.setup"),
                                     value: questions.lastAskRun == nil ? L("settings.setup.off") : L("settings.setup.on"))
                        }
                        .accessibilityIdentifier("settings.setup")
                        Hairline().padding(.leading, 16)
                        ToggleRow(title: L("settings.askVideos"),
                                  subtitle: L("settings.askVideos.sub"),
                                  isOn: $settings.askVideos, id: "settings.askVideos")
                    }

                    group(L("settings.section.deletion")) {
                        ToggleRow(title: L("settings.hidden"),
                                  subtitle: settings.includeHidden ? L("settings.hidden.on") : L("settings.hidden.off"),
                                  isOn: $settings.includeHidden, id: "settings.hidden")
                        Hairline().padding(.leading, 16)
                        ToggleRow(title: L("settings.faceid", Biometrics.kindName),
                                  subtitle: L("settings.faceid.sub"),
                                  isOn: $settings.requireFaceID, id: "settings.faceid")
                    }

                    group(L("settings.section.display")) {
                        Menu {
                            Picker(selection: $settings.appearance) {
                                ForEach(AppAppearance.allCases) { Text(L($0.titleKey)).tag($0) }
                            } label: { EmptyView() }
                        } label: {
                            ValueRow(title: L("settings.appearance"), value: L(settings.appearance.titleKey))
                        }
                        .accessibilityIdentifier("settings.appearance")
                        Hairline().padding(.leading, 16)
                        Menu {
                            Picker(selection: $settings.language) {
                                ForEach(AppLanguage.allCases) { Text(verbatim: $0.nativeName).tag($0) }
                            } label: { EmptyView() }
                        } label: {
                            ValueRow(title: L("settings.language"), value: settings.language.nativeName)
                        }
                        .accessibilityIdentifier("settings.language")
                    }

                    group(L("settings.section.support")) {
                        Button { showHowItWorks = true } label: { ValueRow(title: L("settings.how"), value: nil) }
                            .accessibilityIdentifier("settings.how")
                        Hairline().padding(.leading, 16)
                        Button { showContact = true } label: { ValueRow(title: L("settings.contact"), value: nil) }
                            .accessibilityIdentifier("settings.contact")
                        Hairline().padding(.leading, 16)
                        Button { rate() } label: { ValueRow(title: L("settings.rate"), value: nil) }
                            .accessibilityIdentifier("settings.rate")
                        if let page = Links.appStorePage {
                            Hairline().padding(.leading, 16)
                            ShareLink(item: page, message: Text(L("settings.share.message"))) {
                                ValueRow(title: L("settings.share"), value: nil)
                            }
                            .accessibilityIdentifier("settings.share")
                        }
                    }

                    group(L("settings.section.about")) {
                        NavigationLink(value: Route.privacy) { ValueRow(title: L("settings.privacy"), value: nil) }
                            .accessibilityIdentifier("settings.privacy")
                        Hairline().padding(.leading, 16)
                        NavigationLink(value: Route.history) { ValueRow(title: L("settings.history"), value: lastRunText) }
                            .accessibilityIdentifier("settings.history")
                        Hairline().padding(.leading, 16)
                        ValueRow(title: L("settings.version"), value: AppInfo.versionLine, showsChevron: false)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("settings.version")
                    }

                    VStack(spacing: 6) {
                        BrandIconView(size: 30)
                        Text(L("settings.footer")).font(.plex(12)).foregroundStyle(Color.ink2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .background(Color.paper)
            .overlay(alignment: .top) {
                Color.paper.ignoresSafeArea(edges: .top).frame(height: 0)
            }
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) {
                if let toast {
                    ToastView(toast: toast).padding(.bottom, 12).transition(.opacity)
                }
            }
            .animation(.snappy, value: toast)
        }
        .tint(Color.ink)
        .foregroundStyle(Color.ink)
        .sheet(isPresented: $showContact) { ContactSheet().appEnvironment(settings, library) }
        .sheet(isPresented: $showHowItWorks) {
            OnboardingView(mode: .howItWorks) { showHowItWorks = false }
                .appEnvironment(settings, library)
        }
        .onAppear { lastRunText = CleanupHistory.all().first.map { Fmt.date($0.date) } ?? L("settings.history.none") }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.plex(13, .semibold, relativeTo: .footnote))
                .foregroundStyle(Color.ink2)
                .padding(.horizontal, 6)
            Card { content() }
        }
    }

    private func rate() {
        if let url = Links.writeReview {
            openURL(url)
        } else {
            requestReview()
            toast = ToastData(text: L("settings.rate.later"), systemImage: "star")
            Task {
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                toast = nil
            }
        }
    }
}

struct ToggleRow: View {
    let title: String
    let subtitle: String?
    @Binding var isOn: Bool
    let id: String

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.plex(16))
                if let subtitle {
                    Text(subtitle).font(.plex(12)).foregroundStyle(Color.ink2)
                }
            }
        }
        .tint(Color.toggleOn)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 58)
        .accessibilityIdentifier(id)
    }
}

struct ValueRow: View {
    let title: String
    let value: String?
    var showsChevron = true

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.plex(16)).foregroundStyle(Color.ink)
            Spacer(minLength: 12)
            if let value, !value.isEmpty {
                Text(value).font(.plex(15)).foregroundStyle(Color.ink2).lineLimit(1)
            }
            if showsChevron {
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.ink2)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
        .contentShape(Rectangle())
    }
}
