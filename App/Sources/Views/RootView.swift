import SwiftUI

/// Screens pushed over the main shell (they cover the dock).
enum Route: Hashable {
    case review, setup, privacy, history
}

@MainActor @Observable
final class Router {
    var path: [Route] = []
    var tab: AppTab = .home
}

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoLibraryModel.self) private var library
    @Environment(QuestionCenter.self) private var questions
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = Router()
    @State private var showCardPreview = false

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            if !settings.onboarded {
                OnboardingView(mode: .firstRun) {
                    settings.onboarded = true
                }
                .transition(.opacity)
            } else if library.access != .authorized {
                PermissionView()
                    .transition(.opacity)
            } else {
                MainNavigation(router: router)
                    .transition(.opacity)
            }
        }
        .environment(router)
        .animation(.easeInOut(duration: 0.25), value: settings.onboarded)
        .animation(.easeInOut(duration: 0.25), value: library.access)
        .task { library.start() }
        .task(id: library.access) {
            // The save-time question: starting point, then whatever was saved since.
            guard library.access == .authorized else { return }
            await questions.startUp()
            #if DEBUG
            if DebugHooks.cardPreview && questions.startSession() { showCardPreview = true }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            library.scenePhaseChanged(phase)
            if phase == .active {
                library.recheckAccess()
                if library.access == .authorized { questions.collectNew() }
            }
        }
        .onChange(of: settings.filter) {
            library.refresh(immediately: true)
        }
        .onChange(of: library.changeCount) { questions.prune() }
        .onChange(of: settings.askVideos) { questions.prune() }
        .overlay(alignment: .topLeading) { DebugInfoView() }
        .overlay { cardPreview }
    }

    @ViewBuilder
    private var cardPreview: some View {
        #if DEBUG
        if showCardPreview {
            CardPreviewOverlay { showCardPreview = false }
        }
        #endif
    }
}

struct MainNavigation: View {
    @Bindable var router: Router
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoLibraryModel.self) private var library

    var body: some View {
        NavigationStack(path: $router.path) {
            MainShell()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .review: ReviewView()
                    case .setup: SetupView()
                    case .privacy: PrivacyView()
                    case .history: HistoryView()
                    }
                }
        }
        .fullScreenCover(isPresented: Binding(
            get: { library.stage != .idle },
            set: { if !$0 { library.closeDeletion() } }
        )) {
            DeletionFlowView()
                .appEnvironment(settings, library)
        }
        .onChange(of: library.stage) { old, new in
            // A finished cleanup goes back to Home; a cancel stays on Review.
            if case .done = old, new == .idle { router.path.removeAll() }
        }
    }
}

/// Home, Inbox and Settings with the floating dock.
struct MainShell: View {
    @Environment(Router.self) private var router
    @Environment(QuestionCenter.self) private var questions

    var body: some View {
        @Bindable var router = router
        Group {
            switch router.tab {
            case .home: HomeView()
            case .inbox: InboxView()
            case .settings: SettingsView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.paper)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FloatingDock(selection: $router.tab, items: [
                .init(tab: .home, title: L("tab.home"), systemImage: "house", testID: "dock.home"),
                .init(tab: .inbox, title: L("tab.inbox"), systemImage: "tray", testID: "dock.inbox",
                      badge: questions.waitingCount),
                .init(tab: .settings, title: L("tab.settings"), systemImage: "slider.horizontal.3", testID: "dock.settings"),
            ])
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Invisible line the UI tests read (debug builds only).
struct DebugInfoView: View {
    @Environment(PhotoLibraryModel.self) private var library
    @Environment(QuestionCenter.self) private var questions

    var body: some View {
        #if DEBUG
        if DebugHooks.isUITest {
            Text(verbatim: "fonts=\(FontRegistry.availableCount);access=\(library.access.rawValue);stage=\(stageName);dialog=\(library.appleDialogSeen);phases=\(library.phaseLog.joined(separator: ","));q.pending=\(questions.pending.count);q.waiting=\(questions.waitingCount);q.fav=\(questions.todayFavorites);q.normal=\(questions.todayNormals);q.session=\(questions.session?.mode.rawValue ?? "none");q.error=\(questions.lastError ?? "-")")
                .font(.system(size: 1))
                .opacity(0.01)
                .accessibilityIdentifier("debug.info")
                .allowsHitTesting(false)
        }
        #endif
    }

    private var stageName: String {
        switch library.stage {
        case .idle: return "idle"
        case .waitingForApple: return "waiting"
        case .deleting: return "deleting"
        case .done: return "done"
        case .cancelled: return "cancelled"
        case .failed: return "failed"
        }
    }
}
