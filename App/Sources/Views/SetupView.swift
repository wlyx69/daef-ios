import SwiftUI

/// How to turn on the save-time question: one automation in Shortcuts that runs DAEF's action.
/// Apple gives apps no way to notice a saved photo by themselves, so this is the only route.
struct SetupView: View {
    @Environment(QuestionCenter.self) private var questions
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var apps: [String] {
        [L("setup.app.screenshot"), L("setup.app.camera"), L("setup.app.whatsapp"),
         L("setup.app.tiktok"), L("setup.app.snapchat"), L("setup.app.instagram"),
         L("setup.app.x"), L("setup.app.pinterest"), L("setup.app.safari")]
    }

    private var steps: [String] {
        [L("setup.step1"), L("setup.step2"), L("setup.step3"), L("setup.step4"), L("setup.step5")]
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("setup.title"), subtitle: L("setup.subtitle")) { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    status
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L("setup.after")).font(.plex(14, .semibold))
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8)], alignment: .leading, spacing: 8) {
                                ForEach(apps, id: \.self) { name in
                                    Text(name)
                                        .font(.plex(13, .medium))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .frame(maxWidth: .infinity, minHeight: 34)
                                        .background(Capsule().fill(Color.fill))
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(Array(steps.enumerated()), id: \.offset) { index, text in
                                StepRow(number: index + 1, text: text)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("setup.steps")
                    Text(L("setup.note"))
                        .font(.plex(13))
                        .foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(L("setup.open")) { openURL(Links.shortcuts) }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("setup.open")
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .background(Color.paper)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { questions.collectNew() }
    }

    private var status: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(questions.lastAskRun == nil ? Color.ink2 : Color.coral)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            Text(questions.lastAskRun.map { L("setup.status.last", Fmt.date($0)) } ?? L("setup.status.never"))
                .font(.plex(14, .medium))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("setup.status")
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.fill))
    }
}
