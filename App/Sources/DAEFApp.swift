import SwiftUI

@main
struct DAEFApp: App {
    @State private var settings = AppSettings.shared
    @State private var library = PhotoLibraryModel()
    @State private var questions = QuestionCenter.shared

    init() {
        FontRegistry.registerAll()
        DebugHooks.applyLaunchArguments()
        Theme.applyUIKitAppearance()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(library)
                .environment(questions)
                .environment(\.layoutDirection, settings.language.layoutDirection)
                .environment(\.locale, settings.language.locale)
                .preferredColorScheme(settings.appearance.colorScheme)
                .id(settings.language)
        }
    }
}
