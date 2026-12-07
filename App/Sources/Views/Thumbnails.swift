import SwiftUI
import Photos
import UIKit

/// Loads pictures from Photos as an async stream: a quick low-res frame first, then the sharp one.
enum ImageLoader {
    static let manager = PHCachingImageManager()

    static func images(for asset: PHAsset, size: CGSize, fast: Bool) -> AsyncStream<UIImage> {
        AsyncStream { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.resizeMode = fast ? .fast : .exact
            options.isNetworkAccessAllowed = !fast
            let id = manager.requestImage(for: asset, targetSize: size, contentMode: fast ? .aspectFill : .aspectFit, options: options) { image, info in
                if let image { continuation.yield(image) }
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                let failed = info?[PHImageErrorKey] != nil
                if !degraded || cancelled || failed { continuation.finish() }
            }
            continuation.onTermination = { _ in manager.cancelImageRequest(id) }
        }
    }
}

struct ThumbnailView: View {
    let asset: PHAsset
    var grayscale: Bool

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.line
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .grayscale(grayscale ? 1 : 0)
                        .animation(.easeInOut(duration: 0.25), value: grayscale)
                }
            }
            .task(id: asset.localIdentifier) {
                let side = max(geo.size.width, 60) * displayScale
                for await img in ImageLoader.images(for: asset, size: CGSize(width: side, height: side), fast: true) {
                    image = img
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Full-screen look at one item, with the heart.
struct AssetViewer: View {
    let item: ViewerItem
    let onFavorite: (PHAsset, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @Environment(PhotoLibraryModel.self) private var library
    @State private var image: UIImage?

    private var isFavorite: Bool { library.isFavorite(item.asset.localIdentifier, defaultValue: item.asset.isFavorite) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .grayscale(isFavorite ? 0 : 1)
                    .animation(.easeInOut(duration: 0.3), value: isFavorite)
                    .ignoresSafeArea()
            } else {
                ProgressView().tint(.white)
            }
        }
        .overlay(alignment: .top) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(.white.opacity(0.14)))
                }
                .accessibilityLabel(L("common.close"))
                .accessibilityIdentifier("viewer.close")
                Spacer()
                if let date = item.asset.creationDate {
                    Text(verbatim: Fmt.date(date))
                        .font(.plex(13, .medium))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
        }
        .overlay(alignment: .bottom) {
            Button {
                onFavorite(item.asset, !isFavorite)
            } label: {
                Label(isFavorite ? L("viewer.kept") : L("viewer.keep"),
                      systemImage: isFavorite ? "heart.fill" : "heart")
                    .font(.plex(16, .semibold))
                    .foregroundStyle(Color(uiColor: UIColor(hex: 0x0A0A0A)))
                    .padding(.horizontal, 24)
                    .frame(minHeight: 52)
                    .background(Capsule().fill(.white))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("viewer.heart")
            .padding(.bottom, 24)
        }
        .task {
            let side = 900 * displayScale
            let size = CGSize(width: side, height: side)
            for await img in ImageLoader.images(for: item.asset, size: size, fast: false) {
                image = img
            }
        }
    }
}
