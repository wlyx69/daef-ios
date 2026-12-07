import SwiftUI

struct OnboardingView: View {
    enum Mode { case firstRun, howItWorks }

    let mode: Mode
    let onFinish: () -> Void

    @State private var page = 0
    private let pageCount = 3

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if mode == .firstRun && page < pageCount - 1 {
                    Button(L("onboarding.skip")) { onFinish() }
                        .buttonStyle(QuietButtonStyle())
                        .foregroundStyle(Color.ink2)
                        .accessibilityIdentifier("onboarding.skip")
                } else if mode == .howItWorks {
                    Button(L("common.close")) { onFinish() }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("onboarding.close")
                }
            }
            .frame(height: 52)
            .padding(.horizontal, 12)

            TabView(selection: $page) {
                pageView(index: 0) {
                    Halo(size: 270) {
                        MascotView().frame(width: 216, height: 216)
                    }
                } title: {
                    Text(L("onboarding.1.title")).font(.plex(30, .semibold, relativeTo: .largeTitle))
                } copy: {
                    Text(L("onboarding.1.body"))
                }
                .tag(0)

                pageView(index: 1) {
                    bigSymbol("heart.fill", color: .coral)
                } title: {
                    Text(L("onboarding.2.title")).font(.plex(30, .semibold, relativeTo: .largeTitle))
                } copy: {
                    Text(L("onboarding.2.body"))
                }
                .tag(1)

                pageView(index: 2) {
                    bigSymbol("arrow.uturn.backward", color: .heroInk)
                } title: {
                    Text(L("onboarding.3.title")).font(.plex(30, .semibold, relativeTo: .largeTitle))
                } copy: {
                    Text(L("onboarding.3.body"))
                }
                .tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.snappy, value: page)

            VStack(spacing: 22) {
                HStack(spacing: 6) {
                    ForEach(0..<pageCount, id: \.self) { i in
                        Capsule()
                            .fill(i == page ? Color.ink : Color.dot)
                            .frame(width: i == page ? 22 : 6, height: 6)
                    }
                }
                .animation(.snappy, value: page)
                .accessibilityElement()
                .accessibilityLabel(L("onboarding.pageOf", "\(page + 1)", "\(pageCount)"))

                Button(page < pageCount - 1 ? L("onboarding.next") : (mode == .firstRun ? L("onboarding.start") : L("common.done"))) {
                    if page < pageCount - 1 { page += 1 } else { onFinish() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("onboarding.next")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .background(Color.paper)
        .foregroundStyle(Color.ink)
    }

    private func pageView<Art: View, Title: View, Copy: View>(
        index: Int,
        @ViewBuilder art: () -> Art,
        @ViewBuilder title: () -> Title,
        @ViewBuilder copy: () -> Copy
    ) -> some View {
        VStack(spacing: 18) {
            Spacer()
            art()
            title()
                .multilineTextAlignment(.center)
                .padding(.top, 10)
            copy()
                .font(.plex(16))
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .frame(maxWidth: 320)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 28)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.page.\(index)")
    }

    private func bigSymbol(_ name: String, color: Color) -> some View {
        Halo(size: 220) {
            Image(systemName: name)
                .font(.system(size: 72, weight: .medium))
                .foregroundStyle(color)
        }
    }
}
