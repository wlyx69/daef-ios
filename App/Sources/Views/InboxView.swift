import SwiftUI
import Photos

/// Photos and videos saved since the last look that never got an answer.
/// Hearts on the ones to keep; «خلصت» answers the rest as normal.
struct InboxView: View {
    @Environment(QuestionCenter.self) private var questions
    @Environment(Router.self) private var router

    @State private var items: [PHAsset] = []
    @State private var selected: Set<String> = []
    @State private var saving = false
    @State private var toast: ToastData?
    @State private var toastTask: Task<Void, Never>?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if items.isEmpty {
                        emptyState
                    } else {
                        Label(L("inbox.hint"), systemImage: "heart")
                            .font(.plex(13))
                            .foregroundStyle(Color.ink2)
                            .padding(.horizontal, 4)
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(Array(items.enumerated()), id: \.element.localIdentifier) { index, asset in
                                tile(asset, index: index)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            if !items.isEmpty { finishButton }
        }
        .background(Color.paper)
        .foregroundStyle(Color.ink)
        .overlay(alignment: .bottom) {
            if let toast {
                ToastView(toast: toast)
                    .padding(.bottom, 90)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: toast)
        .task(id: questions.revision) { reload() }
        .onAppear {
            questions.collectNew()
            reload()
        }
    }

    // MARK: Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("inbox.title"))
                .font(.plex(26, .semibold, relativeTo: .largeTitle))
                .accessibilityAddTraits(.isHeader)
            Text(L("inbox.subtitle"))
                .font(.plex(14))
                .foregroundStyle(Color.ink2)
        }
        .padding(.top, 8)
        .padding(.horizontal, 4)
    }

    private func tile(_ asset: PHAsset, index: Int) -> some View {
        let id = asset.localIdentifier
        let on = selected.contains(id)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            if on { selected.remove(id) } else { selected.insert(id) }
        } label: {
            Color.fill
                .aspectRatio(1, contentMode: .fit)
                .overlay { ThumbnailView(asset: asset, grayscale: false) }
                .clipShape(shape)
                .overlay {
                    if on { shape.strokeBorder(Color.coral, lineWidth: 3) }
                }
                .overlay(alignment: .bottomLeading) {
                    HeartBadge(isOn: on).padding(6)
                }
                .overlay(alignment: .topLeading) {
                    if asset.mediaType == .video {
                        Text(verbatim: Fmt.duration(asset.duration))
                            .font(.plexFixed(11, .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(.black.opacity(0.55)))
                            .padding(6)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(on ? "inbox.tile.on" : "inbox.tile.off"))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("inbox.tile.\(index)")
        .sensoryFeedback(.selection, trigger: on)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Halo(size: 170) {
                MascotView().frame(width: 128, height: 128)
            }
            .padding(.top, 28)
            Text(L("inbox.empty.title"))
                .font(.plex(20, .semibold))
                .accessibilityIdentifier("inbox.empty")
            Text(L("inbox.empty.body"))
                .font(.plex(15))
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if questions.lastAskRun == nil {
                Button(L("inbox.empty.setup")) { router.path.append(.setup) }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("inbox.setup")
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
    }

    private var finishButton: some View {
        Button {
            Task { await finish() }
        } label: {
            if saving {
                ProgressView().tint(Color.inv)
            } else if selected.isEmpty {
                Text(L("inbox.finishNone"))
            } else {
                Label {
                    Text(L("inbox.finish", Fmt.n(selected.count)))
                } icon: {
                    Image(systemName: "heart.fill").foregroundStyle(Color.coral)
                }
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(saving)
        .accessibilityIdentifier("inbox.finish")
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    // MARK: Actions

    private func reload() {
        let fresh = questions.visibleAssets()
        items = fresh
        let ids = Set(fresh.map(\.localIdentifier))
        selected = selected.filter { ids.contains($0) }
    }

    private func finish() async {
        saving = true
        let ids = items.map(\.localIdentifier)
        let picked = selected
        let ok = await questions.commit(ids: ids, favorites: picked)
        saving = false
        if ok {
            selected = []
            show(ToastData(text: L("inbox.toast.done", Fmt.n(picked.count)), systemImage: "heart.fill"))
        } else {
            show(ToastData(text: L("review.toast.failed"), systemImage: "exclamationmark.triangle"))
        }
    }

    private func show(_ data: ToastData) {
        toast = data
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled { toast = nil }
        }
    }
}
