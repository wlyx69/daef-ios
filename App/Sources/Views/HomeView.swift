import SwiftUI

struct HomeView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoLibraryModel.self) private var library
    @Binding var tab: AppTab

    @State private var showConfirm = false
    @State private var confirmed = false
    @State private var showHowItWorks = false
    @State private var lastTypeWarning = 0

    private var counts: LibraryCounts { library.counts }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    deleteBlock
                    // Shown right under the big number so it is seen without scrolling.
                    if library.hasLoaded && counts.keep == 0 && counts.deleteTotal > 0 {
                        noFavoritesWarning.padding(.top, 18)
                    }
                    Hairline().padding(.vertical, 20)
                    keepBlock
                    Hairline().padding(.vertical, 20)
                    typeBlock
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            bottomBar
        }
        .background(Color.paper)
        .sheet(isPresented: $showConfirm, onDismiss: {
            if confirmed {
                confirmed = false
                library.startDeletion()
            }
        }) {
            ConfirmSheet { confirmed = true }
                .appEnvironment(settings, library)
        }
        .sheet(isPresented: $showHowItWorks) {
            OnboardingView(mode: .howItWorks) { showHowItWorks = false }
                .appEnvironment(settings, library)
        }
        .fullScreenCover(isPresented: Binding(
            get: { library.stage != .idle },
            set: { if !$0 { library.closeDeletion() } }
        )) {
            DeletionFlowView()
                .appEnvironment(settings, library)
        }
        .sensoryFeedback(.warning, trigger: lastTypeWarning)
    }

    // MARK: Parts

    private var topBar: some View {
        HStack(spacing: 10) {
            MarkView().frame(height: 25)
            Text(verbatim: "DAEF")
                .font(.plex(20, .semibold, relativeTo: .title3))
                .tracking(1)
                .environment(\.layoutDirection, .leftToRight)
            Spacer()
            Button {
                showHowItWorks = true
            } label: {
                Image(systemName: "info")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(Color.line, lineWidth: 1))
                    .contentShape(Circle())
            }
            .accessibilityLabel(L("home.how"))
            .accessibilityIdentifier("home.how")
        }
        .padding(.horizontal, 20)
        .frame(height: 56)
    }

    private var deleteBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionLabel(text: L("home.toDelete"))
            Text(verbatim: library.hasLoaded ? Fmt.n(counts.deleteTotal) : "—")
                .font(.plexFixed(88, .extraLight))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .contentTransition(.numericText())
                .animation(.snappy, value: counts.deleteTotal)
                .accessibilityIdentifier("home.deleteCount")
            if counts.deleteTotal == 0 && library.hasLoaded {
                Label(L("home.nothingToDelete"), systemImage: "checkmark")
                    .font(.plex(15, .medium))
                    .foregroundStyle(Color.ink)
            } else {
                Text(L("home.breakdown", Fmt.n(counts.deletePhotos), Fmt.n(counts.deleteVideos)))
                    .font(.plex(15))
                    .foregroundStyle(Color.ink2)
                    .accessibilityIdentifier("home.breakdown")
            }
        }
    }

    private var keepBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "heart.fill").font(.system(size: 14)).foregroundStyle(Color.ink)
                SectionLabel(text: L("home.toKeep"))
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(verbatim: library.hasLoaded ? Fmt.n(counts.keep) : "—")
                    .font(.plexFixed(48, .light))
                    .contentTransition(.numericText())
                    .animation(.snappy, value: counts.keep)
                    .accessibilityIdentifier("home.keepCount")
                Text(L("home.favorites"))
                    .font(.plex(15))
                    .foregroundStyle(Color.ink2)
            }
            RatioBar(kept: counts.keep, total: counts.keep + counts.deleteTotal)
                .padding(.top, 14)
            Text(L("home.keptShare", Fmt.percent(counts.keep, of: counts.keep + counts.deleteTotal)))
                .font(.plex(13))
                .foregroundStyle(Color.ink2)
                .padding(.top, 6)
            if counts.hiddenProtected > 0 {
                Text(L("home.hiddenProtected", Fmt.n(counts.hiddenProtected)))
                    .font(.plex(13))
                    .foregroundStyle(Color.ink2)
            }
        }
    }

    private var typeBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: L("home.includes"))
            HStack(spacing: 10) {
                TypeChip(title: L("home.photos"), isOn: settings.includePhotos, id: "home.chip.photos") {
                    toggle(photos: true)
                }
                TypeChip(title: L("home.videos"), isOn: settings.includeVideos, id: "home.chip.videos") {
                    toggle(photos: false)
                }
            }
        }
    }

    private var noFavoritesWarning: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 18, weight: .medium))
            VStack(alignment: .leading, spacing: 4) {
                Text(L("home.noFavorites.title")).font(.plex(15, .semibold))
                Text(L("home.noFavorites.body")).font(.plex(14)).foregroundStyle(Color.ink2)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ink, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.noFavorites")
    }

    private var bottomBar: some View {
        VStack(spacing: 6) {
            Button {
                showConfirm = true
            } label: {
                if library.hasLoaded && counts.deleteTotal == 0 {
                    Label(L("home.allClean"), systemImage: "checkmark")
                } else {
                    Label {
                        Text(L("home.deleteButton", Fmt.n(counts.deleteTotal)))
                    } icon: {
                        Image(systemName: "trash")
                    }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!library.hasLoaded || counts.deleteTotal == 0)
            .accessibilityIdentifier("home.delete")

            Button(L("home.reviewFirst")) { tab = .review }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("home.reviewFirst")

            Text(L("home.recoverNote"))
                .font(.plex(12, relativeTo: .caption))
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Color.paper)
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

struct TypeChip: View {
    let title: String
    let isOn: Bool
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "checkmark" : "plus")
                    .font(.system(size: 13, weight: .semibold))
                Text(title).font(.plex(15, .medium))
            }
            .foregroundStyle(isOn ? Color.paper : Color.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            .background(Capsule().fill(isOn ? Color.ink : Color.clear))
            .overlay(Capsule().strokeBorder(Color.ink, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

/// Thin bar: the black part is what stays.
struct RatioBar: View {
    let kept: Int
    let total: Int

    var body: some View {
        GeometryReader { geo in
            let share = total > 0 ? CGFloat(kept) / CGFloat(total) : 0
            let width = kept > 0 ? max(6, geo.size.width * share) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Color.line)
                Capsule().fill(Color.ink).frame(width: width)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
