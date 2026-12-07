import SwiftUI
import Photos

struct ReviewView: View {
    enum Segment: Hashable { case delete, keep }

    @Environment(PhotoLibraryModel.self) private var library
    @Environment(AppSettings.self) private var settings
    @State private var segment: Segment = .delete
    @State private var toast: ToastData?
    @State private var lastChanged: PHAsset?
    @State private var lastValue = false
    @State private var viewerItem: ViewerItem?
    @State private var toastTask: Task<Void, Never>?
    @State private var heartTaps = 0

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 4)

    private var list: AssetList? { segment == .delete ? library.deleteList : library.keepList }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .background(Color.paper)
        .overlay(alignment: .bottom) {
            if let toast {
                ToastView(toast: toast) { undo() }
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: toast)
        .onAppear { library.loadLists() }
        .onChange(of: segment) { library.loadLists() }
        .fullScreenCover(item: $viewerItem) { item in
            AssetViewer(item: item) { asset, value in
                Task { await setFavorite(asset, value) }
            }
            .appEnvironment(settings, library)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: heartTaps)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("tab.review")).font(.plex(22, .semibold, relativeTo: .title2))
                Spacer()
                Text(L("review.newestFirst")).font(.plex(13)).foregroundStyle(Color.ink2)
            }
            .frame(height: 44)

            HStack(spacing: 3) {
                segmentButton(.delete, title: L("review.segment.delete", Fmt.n(library.counts.deleteTotal)), id: "review.segment.delete")
                segmentButton(.keep, title: L("review.segment.keep", Fmt.n(library.counts.keep)), id: "review.segment.keep")
            }
            .padding(3)
            .overlay(Capsule().strokeBorder(Color.line, lineWidth: 1))

            Label(segment == .delete ? L("review.hint.delete") : L("review.hint.keep"),
                  systemImage: "heart")
                .font(.plex(13))
                .foregroundStyle(Color.ink2)
                .padding(.bottom, 4)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func segmentButton(_ value: Segment, title: String, id: String) -> some View {
        Button {
            segment = value
        } label: {
            Text(title)
                .font(.plex(14, segment == value ? .semibold : .medium))
                .foregroundStyle(segment == value ? Color.paper : Color.ink)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(Capsule().fill(segment == value ? Color.ink : Color.clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(segment == value ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    @ViewBuilder
    private var content: some View {
        if let list {
            if list.refs.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 2) {
                        ForEach(list.refs) { ref in
                            cell(ref, in: list)
                        }
                    }
                    .padding(.bottom, 80)
                }
            }
        } else {
            VStack { Spacer(); ProgressView().tint(Color.ink); Spacer() }
        }
    }

    private func cell(_ ref: AssetRef, in list: AssetList) -> some View {
        let asset = list.asset(ref)
        let isFavorite = library.isFavorite(ref.id, defaultValue: segment == .keep)
        return AssetCell(asset: asset, index: ref.index, isFavorite: isFavorite) {
            if let asset { viewerItem = ViewerItem(asset: asset) }
        } onHeart: {
            guard let asset else { return }
            heartTaps += 1
            Task { await setFavorite(asset, !isFavorite) }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: segment == .delete ? "checkmark" : "heart")
                .font(.system(size: 26, weight: .light))
                .frame(width: 64, height: 64)
                .overlay(Circle().strokeBorder(Color.ink, lineWidth: 1.2))
            Text(segment == .delete ? L("review.empty.delete") : L("review.empty.keep"))
                .font(.plex(16, .medium))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("review.empty")
            Spacer()
        }
        .foregroundStyle(Color.ink)
        .padding(32)
    }

    private func setFavorite(_ asset: PHAsset, _ value: Bool) async {
        let ok = await library.setFavorite(asset, value)
        guard ok else {
            show(ToastData(text: L("review.toast.failed"), systemImage: "exclamationmark.triangle"))
            return
        }
        lastChanged = asset
        lastValue = value
        show(ToastData(text: value ? L("review.toast.saved") : L("review.toast.unsaved"),
                       actionTitle: L("common.undo"),
                       systemImage: value ? "heart.fill" : "heart.slash"))
    }

    private func undo() {
        guard let asset = lastChanged else { return }
        lastChanged = nil
        toast = nil
        Task { _ = await library.setFavorite(asset, !lastValue) }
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

struct ViewerItem: Identifiable {
    let asset: PHAsset
    var id: String { asset.localIdentifier }
}

struct AssetCell: View {
    let asset: PHAsset?
    let index: Int
    let isFavorite: Bool
    let onOpen: () -> Void
    let onHeart: () -> Void

    var body: some View {
        Button(action: onOpen) {
            Color.line
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let asset {
                        ThumbnailView(asset: asset, grayscale: !isFavorite)
                    }
                }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(asset?.mediaType == .video ? "review.cell.video" : "review.cell.photo"))
        .accessibilityIdentifier("review.cell.\(index)")
        .overlay(alignment: .topLeading) {
            if let asset, asset.mediaType == .video {
                Text(verbatim: Fmt.duration(asset.duration))
                    .font(.plexFixed(11, .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.black.opacity(0.55)))
                    .padding(5)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button(action: onHeart) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(uiColor: UIColor(hex: 0x0A0A0A)))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(.white.opacity(0.92)))
                    .padding(5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? L("review.heart.remove") : L("review.heart.add"))
            .accessibilityIdentifier("review.heart.\(index)")
        }
    }
}
