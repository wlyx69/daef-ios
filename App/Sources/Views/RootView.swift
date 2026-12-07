import SwiftUI

/// Screens pushed over the main shell (they cover the dock).
enum Route: Hashable {
    case review, privacy, history
}

@MainActor @Observable
final class Router {
    var path: [Route] = []
}

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoLibraryModel.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = Router()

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
        .onChange(of: scenePhase) { _, phase in
            library.scenePhaseChanged(phase)
            if phase == .active { library.recheckAccess() }
        }
        .onChange(of: settings.filter) {
            library.refresh(immediately: true)
        }
        .overlay(alignment: .topLeading) { DebugInfoView() }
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

/// Home and Settings with the floating dock.
struct MainShell: View {
    @State private var tab: AppTab = .home

    var body: some View {
        Group {
            switch tab {
            case .home: HomeView()
            case .settings: SettingsView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.paper)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FloatingDock(selection: $tab, items: [
                .init(tab: .home, title: L("tab.home"), systemImage: "house", testID: "dock.home"),
                .init(tab: .settings, title: L("tab.settings"), systemImage: "slider.horizontal.3", testID: "dock.settings"),
            ])
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Invisible line the UI tests read (debug builds only).
struct DebugInfoView: View {
    @Environment(PhotoLibraryModel.self) private var library

    var body: some View {
        #if DEBUG
        if DebugHooks.isUITest {
            Text(verbatim: "fonts=\(FontRegistry.availableCount);access=\(library.access.rawValue);stage=\(stageName);dialog=\(library.appleDialogSeen);phases=\(library.phaseLog.joined(separator: ","))")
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
