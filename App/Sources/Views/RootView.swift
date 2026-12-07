import SwiftUI

enum AppTab: Hashable {
    case home, review, settings
}

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoLibraryModel.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: AppTab = .home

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
                MainTabs(tab: $tab)
                    .transition(.opacity)
            }
        }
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

struct MainTabs: View {
    @Binding var tab: AppTab

    var body: some View {
        TabView(selection: $tab) {
            HomeView(tab: $tab)
                .tabItem { Label(L("tab.home"), systemImage: "house") }
                .tag(AppTab.home)
            ReviewView()
                .tabItem { Label(L("tab.review"), systemImage: "square.grid.2x2") }
                .tag(AppTab.review)
            SettingsView()
                .tabItem { Label(L("tab.settings"), systemImage: "slider.horizontal.3") }
                .tag(AppTab.settings)
        }
        .tint(Color.ink)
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
