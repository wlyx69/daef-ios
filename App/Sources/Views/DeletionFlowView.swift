import SwiftUI
import StoreKit

/// Full-screen: waiting for Apple's dialog, deleting, then the result.
struct DeletionFlowView: View {
    @Environment(PhotoLibraryModel.self) private var library

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            switch library.stage {
            case .idle:
                EmptyView()
            case .waitingForApple:
                if library.looksStuck { StuckView() } else {
                    WaitingView(title: L("flow.waiting.title"), detail: L("flow.waiting.body"), id: "flow.waiting")
                }
            case .deleting:
                WaitingView(title: L("flow.deleting.title"), detail: L("flow.deleting.body"), id: "flow.deleting")
            case .done(let deleted, let kept):
                ResultView(deleted: deleted, kept: kept)
            case .cancelled:
                MessageView(icon: "xmark", title: L("flow.cancelled.title"), detail: L("flow.cancelled.body"), id: "flow.cancelled")
            case .failed(let reason):
                MessageView(icon: "exclamationmark.triangle", title: L("flow.failed.title"),
                            detail: L("flow.failed.body", reason), id: "flow.failed")
            }
        }
        .animation(.easeInOut(duration: 0.25), value: library.stage)
        .interactiveDismissDisabled()
    }
}

private struct WaitingView: View {
    let title: String
    let detail: String
    let id: String

    var body: some View {
        VStack(spacing: 18) {
            Halo(size: 170) {
                MascotView().frame(width: 120, height: 120)
            }
            ProgressView()
                .controlSize(.large)
                .tint(Color.ink)
                .padding(.top, 6)
            Text(title)
                .font(.plex(22, .semibold, relativeTo: .title2))
                .accessibilityIdentifier(id)
            Text(detail)
                .font(.plex(15))
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(Color.ink)
        .padding(32)
    }
}

private struct StuckView: View {
    @Environment(PhotoLibraryModel.self) private var library

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            Image(systemName: "hourglass")
                .font(.system(size: 28, weight: .medium))
                .frame(width: 64, height: 64)
                .background(Circle().fill(Color.hero))
                .foregroundStyle(Color.heroInk)
            Text(L("flow.stuck.title"))
                .font(.plex(24, .semibold, relativeTo: .title2))
                .accessibilityIdentifier("flow.stuck")
            Text(L("flow.stuck.body"))
                .font(.plex(15))
                .foregroundStyle(Color.ink2)
            VStack(alignment: .leading, spacing: 10) {
                StepRow(number: 1, text: L("flow.stuck.step1"))
                StepRow(number: 2, text: L("flow.stuck.step2"))
                StepRow(number: 3, text: L("flow.stuck.step3"))
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.surface))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
            Spacer()
            Button(L("common.back")) { library.closeDeletion() }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("flow.back")
        }
        .foregroundStyle(Color.ink)
        .padding(24)
    }
}

private struct MessageView: View {
    @Environment(PhotoLibraryModel.self) private var library
    let icon: String
    let title: String
    let detail: String
    let id: String

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 28, weight: .medium))
                .frame(width: 76, height: 76)
                .background(Circle().fill(Color.fill))
            Text(title)
                .font(.plex(24, .semibold, relativeTo: .title2))
                .accessibilityIdentifier(id)
            Text(detail)
                .font(.plex(15))
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
            Spacer()
            Button(L("common.back")) { library.closeDeletion() }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("flow.back")
        }
        .foregroundStyle(Color.ink)
        .padding(24)
    }
}

struct StepRow: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)")
                .font(.plexFixed(12, .medium))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.fill))
            Text(text)
                .font(.plex(15))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 1)
        }
    }
}

private struct ResultView: View {
    @Environment(PhotoLibraryModel.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview
    let deleted: Int
    let kept: Int

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    Halo(size: 170) {
                        MascotView().frame(width: 128, height: 128)
                    }
                    .padding(.top, 28)
                    Text(L("result.title"))
                        .font(.plex(26, .semibold, relativeTo: .title))
                        .padding(.top, 22)
                    Text(verbatim: Fmt.n(deleted))
                        .font(.plexFixed(64, .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .padding(.top, 6)
                        .accessibilityIdentifier("result.deleted")
                    Text(L("result.deleted"))
                        .font(.plex(16))
                        .foregroundStyle(Color.ink2)
                    HStack(spacing: 8) {
                        Image(systemName: "heart.fill").font(.system(size: 13)).foregroundStyle(Color.coral)
                        Text(L("result.kept", Fmt.n(kept))).font(.plex(15, .medium))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.fill))
                    .padding(.top, 14)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("result.kept")

                    VStack(alignment: .leading, spacing: 12) {
                        Text(L("result.freeSpace.title")).font(.plex(16, .semibold))
                        StepRow(number: 1, text: L("result.freeSpace.step1"))
                        StepRow(number: 2, text: L("result.freeSpace.step2"))
                        StepRow(number: 3, text: L("result.freeSpace.step3"))
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.surface))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                    .padding(.top, 26)
                }
                .foregroundStyle(Color.ink)
                .padding(.horizontal, 24)
            }
            .scrollIndicators(.hidden)

            VStack(spacing: 6) {
                Button(L("result.openPhotos")) { openURL(Links.photosApp) }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("result.openPhotos")
                Button(L("common.done")) { done() }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("result.done")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .sensoryFeedback(.success, trigger: deleted)
    }

    private func done() {
        library.closeDeletion()
        // Ask Apple's own rating prompt after a real cleanup, once per version.
        if deleted >= 20 && settings.reviewAskedVersion != AppInfo.version && !DebugHooks.isUITest {
            settings.reviewAskedVersion = AppInfo.version
            Task {
                try? await Task.sleep(nanoseconds: 800_000_000)
                requestReview()
            }
        }
    }
}
