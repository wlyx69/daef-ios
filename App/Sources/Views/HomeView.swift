import SwiftUI

struct HomeView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoLibraryModel.self) private var library
    @Environment(Router.self) private var router
    @Environment(QuestionCenter.self) private var questions

    @State private var showHowItWorks = false
    @State private var lastTypeWarning = 0
    @State private var lastRun: CleanupRun?

    private var counts: LibraryCounts { library.counts }
    private var nothingToDelete: Bool { library.hasLoaded && counts.deleteTotal == 0 }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    hero
                    // Right under the big number so it is seen without scrolling.
                    if library.hasLoaded && counts.keep == 0 && counts.deleteTotal > 0 {
                        noFavoritesWarning
                    }
                    HStack(spacing: 12) {
                        keepTile
                        lastRunTile
                    }
                    questionCard
                    typeBar
                    if counts.hiddenProtected > 0 {
                        Label(L("home.hiddenProtected", Fmt.n(counts.hiddenProtected)), systemImage: "eye.slash")
                            .font(.plex(13))
                            .foregroundStyle(Color.ink2)
                            .padding(.horizontal, 6)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            cleanButton
        }
        .background(Color.paper)
        .sheet(isPresented: $showHowItWorks) {
            OnboardingView(mode: .howItWorks) { showHowItWorks = false }
                .appEnvironment(settings, library)
        }
        .sensoryFeedback(.warning, trigger: lastTypeWarning)
        .onAppear { lastRun = CleanupHistory.all().first }
        .onChange(of: library.stage) { lastRun = CleanupHistory.all().first }
    }

    // MARK: Parts

    private var topBar: some View {
        HStack(spacing: 10) {
            BrandIconView(size: 34)
            Text(verbatim: "DAEF")
                .font(.plex(19, .semibold, relativeTo: .title3))
                .environment(\.layoutDirection, .leftToRight)
            Spacer()
            CircleIconButton(systemImage: "info", label: L("home.how"), id: "home.how") {
                showHowItWorks = true
            }
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 20)
        .frame(height: 56)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(nothingToDelete ? L("home.nothingToDelete") : L("home.hero.label"))
                .font(.plex(14, .medium))
            Text(verbatim: library.hasLoaded ? Fmt.n(counts.deleteTotal) : "—")
                .font(.plexFixed(44, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .animation(.snappy, value: counts.deleteTotal)
                .padding(.top, 2)
                .accessibilityIdentifier("home.deleteCount")
            Text(L("home.breakdown", Fmt.n(counts.deletePhotos), Fmt.n(counts.deleteVideos)))
                .font(.plex(14))
                .padding(.top, 4)
                .accessibilityIdentifier("home.breakdown")
        }
        .frame(maxWidth: 210, alignment: .leading)
        .foregroundStyle(Color.heroInk)
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 176, alignment: .topLeading)
        .background(alignment: .bottomTrailing) {
            MascotView()
                .frame(width: 140, height: 140)
                .padding(.trailing, 8)
                .offset(y: 16)
        }
        .background(Color.hero)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var keepTile: some View {
        Tile {
            Image(systemName: "heart.fill")
                .font(.system(size: 20))
                .foregroundStyle(Color.coral)
        } value: {
            Text(verbatim: library.hasLoaded ? Fmt.n(counts.keep) : "—")
                .font(.plexFixed(26, .semibold))
                .contentTransition(.numericText())
                .animation(.snappy, value: counts.keep)
                .accessibilityIdentifier("home.keepCount")
        } caption: {
            Text(L("home.keepTile"))
        }
    }

    private var lastRunTile: some View {
        Tile {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 19))
                .foregroundStyle(Color.ink)
        } value: {
            Text(lastRun.map { Fmt.dayMonth($0.date) } ?? L("home.lastRun.none"))
                .font(.plex(17, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("home.lastRun")
        } caption: {
            Text(L("home.lastRun"))
        }
    }

    /// The save-time question: what waits in the Inbox, or how to turn it on.
    private var questionCard: some View {
        let waiting = questions.waitingCount
        return Button {
            if waiting > 0 { router.tab = .inbox } else { router.path.append(.setup) }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(waiting > 0 ? Color.coral : Color.hero)
                    if waiting > 0 {
                        Text(verbatim: waiting > 99 ? "99+" : "\(waiting)")
                            .font(.plexFixed(15, .semibold))
                            .foregroundStyle(Color.fixedInk)
                    } else {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(Color.coral)
                    }
                }
                .frame(width: 42, height: 42)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(questionTitle)
                        .font(.plex(15, .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(questionSubtitle)
                        .font(.plex(13))
                        .foregroundStyle(Color.ink2)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.ink2)
            }
            .foregroundStyle(Color.ink)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.surface))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.question")
    }

    private var questionTitle: String {
        if questions.waitingCount > 0 { return L("home.question.waiting", Fmt.n(questions.waitingCount)) }
        return questions.lastAskRun == nil ? L("home.question.off") : L("home.question.on")
    }

    private var questionSubtitle: String {
        if questions.waitingCount > 0 { return L("home.question.waiting.sub") }
        if questions.todayFavorites + questions.todayNormals > 0 {
            return L("home.question.today", Fmt.n(questions.todayFavorites), Fmt.n(questions.todayNormals))
        }
        if let last = questions.lastAskRun { return L("home.question.last", Fmt.date(last)) }
        return L("home.question.off.sub")
    }

    private var typeBar: some View {
        HStack(spacing: 6) {
            Text(L("home.includes"))
                .font(.plex(13, .medium))
                .foregroundStyle(Color.ink2)
                .padding(.horizontal, 12)
            Spacer(minLength: 4)
            TypeChip(title: L("home.photos"), isOn: settings.includePhotos, id: "home.chip.photos") {
                toggle(photos: true)
            }
            TypeChip(title: L("home.videos"), isOn: settings.includeVideos, id: "home.chip.videos") {
                toggle(photos: false)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.fill))
    }

    private var noFavoritesWarning: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 17))
                .foregroundStyle(Color.coral)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("home.noFavorites.title")).font(.plex(15, .semibold))
                Text(L("home.noFavorites.body")).font(.plex(14)).foregroundStyle(Color.ink2)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.surface))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.coral, lineWidth: 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.noFavorites")
    }

    @ViewBuilder
    private var cleanButton: some View {
        Group {
            if nothingToDelete && counts.keep > 0 {
                // Nothing to clean: the button still opens Review, on the favorites.
                Button {
                    router.path.append(.review)
                } label: {
                    Label(L("home.seeFavorites", Fmt.n(counts.keep)), systemImage: "heart")
                }
                .buttonStyle(SecondaryButtonStyle())
            } else {
                Button {
                    router.path.append(.review)
                } label: {
                    if nothingToDelete {
                        Label(L("home.allClean"), systemImage: "checkmark")
                    } else {
                        Text(L("home.clean"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!library.hasLoaded || nothingToDelete)
            }
        }
        .accessibilityIdentifier("home.clean")
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func toggle(photos: Bool) {
        if photos {
            if settings.includePhotos && !settings.includeVideos { lastTypeWarning += 1; return }
            settings.includePhotos.toggle()
        } else {
            if settings.includeVideos && !settings.includePhotos { lastTypeWarning += 1; return }
            settings.includeVideos.toggle()
        }
    }
}

/// Small card on Home: an icon at the top, a value and a caption at the bottom.
struct Tile<Icon: View, Value: View, Caption: View>: View {
    @ViewBuilder var icon: Icon
    @ViewBuilder var value: Value
    @ViewBuilder var caption: Caption

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            icon
            Spacer(minLength: 10)
            value
            caption
                .font(.plex(13))
                .foregroundStyle(Color.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(Color.ink)
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.surface))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
    }
}

struct TypeChip: View {
    let title: String
    let isOn: Bool
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "checkmark" : "plus")
                    .font(.system(size: 12, weight: .bold))
                Text(title).font(.plex(14, .medium))
            }
            .foregroundStyle(isOn ? Color.inv : Color.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(Capsule().fill(isOn ? Color.ink : Color.surface))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}
