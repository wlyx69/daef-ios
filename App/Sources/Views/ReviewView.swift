import SwiftUI
import Photos

/// Opened from «نظّف الحين»: what goes, what stays, hearts to rescue, and the delete button.
struct ReviewView: View {
    enum Segment: Hashable { case delete, keep }

    @Environment(PhotoLibraryModel.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var segment: Segment = .delete
    @State private var didPickStart = false
    @State private var toast: ToastData?
    @State private var lastChanged: PHAsset?
    @State private var lastValue = false
    @State private var viewerItem: ViewerItem?
    @State private var toastTask: Task<Void, Never>?
    @State private var heartTaps = 0
    @State private var showConfirm = false
    @State private var confirmed = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 4)
    private var counts: LibraryCounts { library.counts }
    private var list: AssetList? { segment == .delete ? library.deleteList : library.keepList }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("review.title"), subtitle: L("review.subtitle")) { dismiss() }
            controls
            content
        }
        .background(Color.paper)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .overlay(alignment: .bottom) {
            if let toast {
                ToastView(toast: toast) { undo() }
                    .padding(.bottom, 150)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: toast)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !didPickStart {
                didPickStart = true
                if library.hasLoaded && counts.deleteTotal == 0 && counts.keep > 0 { segment = .keep }
            }
            library.loadLists()
        }
        .onChange(of: segment) { library.loadLists() }
        .sheet(isPresented: $showConfirm, onDismiss: {
            if confirmed {
                confirmed = false
                library.startDeletion()
            }
        }) {
            ConfirmSheet { confirmed = true }
                .appEnvironment(settings, library)
        }
        .fullScreenCover(item: $viewerItem) { item in
            AssetViewer(item: item) { asset, value in
                Task { await setFavorite(asset, value) }
            }
            .appEnvironment(settings, library)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: heartTaps)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                segmentButton(.delete, title: L("review.segment.delete", Fmt.n(counts.deleteTotal)), id: "review.segment.delete")
                segmentButton(.keep, title: L("review.segment.keep", Fmt.n(counts.keep)), id: "review.segment.keep")
            }
            .padding(4)
            .background(Capsule().fill(Color.fill))

            Text(segment == .delete ? L("review.hint.delete") : L("review.hint.keep"))
                .font(.plex(13))
                .foregroundStyle(Color.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func segmentButton(_ value: Segment, title: String, id: String) -> some View {
        Button {
            segment = value
        } label: {
            Text(title)
                .font(.plex(14, segment == value ? .semibold : .medium))
                .foregroundStyle(segment == value ? Color.inv : Color.ink)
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
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(list.refs) { ref in
                            cell(ref, in: list)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)
            }
        } else {
            VStack { Spacer(); ProgressView().tint(Color.ink); Spacer() }
                .frame(maxWidth: .infinity)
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
        VStack(spacing: 14) {
            Spacer()
            Halo(size: 120) {
                Image(systemName: segment == .delete ? "checkmark" : "heart")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(Color.heroInk)
            }
            Text(segment == .delete ? L("review.empty.delete") : L("review.empty.keep"))
                .font(.plex(16, .medium))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("review.empty")
            Spacer()
        }
        .foregroundStyle(Color.ink)
        .frame(maxWidth: .infinity)
        .padding(32)
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            Button {
                showConfirm = true
            } label: {
                if library.hasLoaded && counts.deleteTotal == 0 {
                    Text(L("home.nothingToDelete"))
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
            .accessibilityIdentifier("review.delete")

            Text(L("home.recoverNote"))
                .font(.plex(12, relativeTo: .caption))
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.paper)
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

    private let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    var body: some View {
        Button(action: onOpen) {
            Color.fill
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let asset {
                        ThumbnailView(asset: asset, grayscale: !isFavorite)
                    }
                }
                .clipShape(shape)
                .overlay {
                    if isFavorite { shape.strokeBorder(Color.coral, lineWidth: 3) }
                }
                .contentShape(shape)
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
                    .padding(6)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button(action: onHeart) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isFavorite ? Color.coral : Color.fixedInk)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color(uiColor: UIColor(hex: 0xFFFDF9)).opacity(0.94)))
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? L("review.heart.remove") : L("review.heart.add"))
            .accessibilityIdentifier("review.heart.\(index)")
        }
    }
}
