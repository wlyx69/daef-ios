import Photos
import SwiftUI
import Observation
import os

let appLog = Logger(subsystem: "sa.daef.app", category: "app")

enum LibraryAccess: String, Equatable {
    case notDetermined, limited, denied, authorized
}

/// PhotoKit results are safe to read from any thread but are not marked Sendable.
struct Unchecked<T>: @unchecked Sendable {
    let value: T
}

// MARK: - Queries

enum PhotoQueries {
    /// Everything the cleanup would delete: not a favorite, from the user's own library.
    static func deleteOptions(_ filter: CleanupFilter, includeHidden: Bool) -> PHFetchOptions {
        let o = PHFetchOptions()
        o.includeHiddenAssets = includeHidden
        o.includeAssetSourceTypes = [.typeUserLibrary]
        var kinds: [String] = []
        if filter.photos { kinds.append("mediaType == \(PHAssetMediaType.image.rawValue)") }
        if filter.videos { kinds.append("mediaType == \(PHAssetMediaType.video.rawValue)") }
        if kinds.isEmpty { kinds.append("mediaType == -1") }
        o.predicate = NSPredicate(format: "favorite == NO AND (\(kinds.joined(separator: " OR ")))")
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        return o
    }

    /// Everything that stays: the favorites (hidden favorites included).
    static func keepOptions() -> PHFetchOptions {
        let o = PHFetchOptions()
        o.includeHiddenAssets = true
        o.includeAssetSourceTypes = [.typeUserLibrary]
        o.predicate = NSPredicate(format: "favorite == YES")
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        return o
    }
}

/// A frozen list for the review grid. `refs` keep stable ids for ForEach.
struct AssetRef: Identifiable, Hashable {
    let id: String
    let index: Int
}

struct AssetList {
    let result: PHFetchResult<PHAsset>
    let refs: [AssetRef]

    init(result: PHFetchResult<PHAsset>) {
        self.result = result
        var refs: [AssetRef] = []
        refs.reserveCapacity(result.count)
        result.enumerateObjects { asset, index, _ in
            refs.append(AssetRef(id: asset.localIdentifier, index: index))
        }
        self.refs = refs
    }

    func asset(_ ref: AssetRef) -> PHAsset? {
        guard ref.index < result.count else { return nil }
        let a = result.object(at: ref.index)
        return a.localIdentifier == ref.id ? a : nil
    }
}

struct LibraryCounts: Equatable {
    var deletePhotos = 0
    var deleteVideos = 0
    var keep = 0
    var hiddenProtected = 0

    var deleteTotal: Int { deletePhotos + deleteVideos }

    static func load(_ filter: CleanupFilter) -> LibraryCounts {
        var c = LibraryCounts()
        let del = PHAsset.fetchAssets(with: PhotoQueries.deleteOptions(filter, includeHidden: filter.hidden))
        c.deletePhotos = del.countOfAssets(with: .image)
        c.deleteVideos = del.countOfAssets(with: .video)
        c.keep = PHAsset.fetchAssets(with: PhotoQueries.keepOptions()).count
        if !filter.hidden {
            let all = PHAsset.fetchAssets(with: PhotoQueries.deleteOptions(filter, includeHidden: true)).count
            c.hiddenProtected = max(0, all - del.count)
        }
        return c
    }
}

// MARK: - Deletion stages

enum DeleteStage: Equatable {
    case idle
    case waitingForApple        // request sent, Apple's own dialog should be up
    case deleting               // the dialog was answered, waiting for Photos to finish
    case done(deleted: Int, kept: Int)
    case cancelled
    case failed(String)
}

// MARK: - Model

@MainActor
@Observable
final class PhotoLibraryModel {
    private(set) var access: LibraryAccess = .notDetermined
    private(set) var counts = LibraryCounts()
    private(set) var hasLoaded = false

    private(set) var deleteList: AssetList?
    private(set) var keepList: AssetList?
    private(set) var listsLoading = false
    /// Favorite changes made from the review grid, shown before the lists reload.
    private(set) var favoriteOverrides: [String: Bool] = [:]

    private(set) var stage: DeleteStage = .idle
    private(set) var appleDialogSeen = false
    private(set) var looksStuck = false
    private(set) var phaseLog: [String] = []
    /// Bumps whenever Photos reports a change (the question store tidies its queue on it).
    private(set) var changeCount = 0

    @ObservationIgnored private let observer = LibraryObserver()
    @ObservationIgnored private var observing = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var listsTask: Task<Void, Never>?
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    @ObservationIgnored private var requested = 0
    @ObservationIgnored private var keptAtStart = 0

    init() {
        // The model lives as long as the app, so strong references are fine here.
        observer.onChange = { [unowned self] in
            Task { @MainActor in self.libraryChanged() }
        }
    }

    // MARK: Access

    func start() {
        guard !started else { return }
        started = true
        access = Self.currentAccess()
        if access == .authorized { beginObserving() }
    }

    static func currentAccess() -> LibraryAccess {
        #if DEBUG
        if let forced = DebugHooks.forcedAccess { return forced }
        #endif
        return map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    private static func map(_ status: PHAuthorizationStatus) -> LibraryAccess {
        switch status {
        case .authorized: return .authorized
        case .limited: return .limited
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    func requestAccess() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        access = Self.map(status)
        appLog.notice("access after request: \(self.access.rawValue, privacy: .public)")
        if access == .authorized { beginObserving() }
    }

    func recheckAccess() {
        guard started else { return }
        let now = Self.currentAccess()
        guard now != access else { return }
        access = now
        if now == .authorized { beginObserving() }
    }

    private func beginObserving() {
        if !observing {
            PHPhotoLibrary.shared().register(observer)
            observing = true
        }
        refresh(immediately: true)
        #if DEBUG
        if DebugHooks.seedFavorites > 0 {
            Task { await seedFavoritesForTests(DebugHooks.seedFavorites) }
        }
        #endif
    }

    #if DEBUG
    /// Test helper: makes sure at least `count` photos carry a heart.
    private func seedFavoritesForTests(_ count: Int) async {
        let existing = PHAsset.fetchAssets(with: PhotoQueries.keepOptions()).count
        guard existing < count else { return }
        let photosOnly = CleanupFilter(photos: true, videos: false, hidden: false)
        let candidates = PHAsset.fetchAssets(with: PhotoQueries.deleteOptions(photosOnly, includeHidden: false))
        var collected: [PHAsset] = []
        let needed = count - existing
        candidates.enumerateObjects { asset, _, stop in
            if collected.count < needed { collected.append(asset) } else { stop.pointee = true }
        }
        let picked = collected
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for asset in picked { PHAssetChangeRequest(for: asset).isFavorite = true }
            }
            appLog.notice("seeded \(picked.count, privacy: .public) favorites")
        } catch {
            appLog.error("seeding favorites failed: \(error.localizedDescription, privacy: .public)")
        }
        refresh(immediately: true)
    }
    #endif

    // MARK: Counts

    func refresh(immediately: Bool = false) {
        guard access == .authorized else { return }
        refreshTask?.cancel()
        let filter = AppSettings.shared.filter
        refreshTask = Task {
            if !immediately { try? await Task.sleep(nanoseconds: 250_000_000) }
            if Task.isCancelled { return }
            let counts = await Task.detached(priority: .userInitiated) { LibraryCounts.load(filter) }.value
            if Task.isCancelled { return }
            self.counts = counts
            self.hasLoaded = true
        }
    }

    private func libraryChanged() {
        changeCount += 1
        refresh()
    }

    // MARK: Review lists

    func loadLists() {
        guard access == .authorized else { return }
        listsTask?.cancel()
        listsLoading = true
        let filter = AppSettings.shared.filter
        listsTask = Task {
            let lists = await Task.detached(priority: .userInitiated) { () -> Unchecked<(AssetList, AssetList)> in
                let del = PHAsset.fetchAssets(with: PhotoQueries.deleteOptions(filter, includeHidden: filter.hidden))
                let keep = PHAsset.fetchAssets(with: PhotoQueries.keepOptions())
                return Unchecked(value: (AssetList(result: del), AssetList(result: keep)))
            }.value.value
            if Task.isCancelled { return }
            self.deleteList = lists.0
            self.keepList = lists.1
            self.favoriteOverrides = [:]
            self.listsLoading = false
        }
    }

    func isFavorite(_ id: String, defaultValue: Bool) -> Bool {
        favoriteOverrides[id] ?? defaultValue
    }

    /// Adds or removes the heart on one item. Returns false when Photos refused.
    @discardableResult
    func setFavorite(_ asset: PHAsset, _ value: Bool) async -> Bool {
        let id = asset.localIdentifier
        favoriteOverrides[id] = value
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest(for: asset).isFavorite = value
            }
            appLog.notice("favorite set \(value, privacy: .public)")
            refresh(immediately: true)
            return true
        } catch {
            appLog.error("favorite failed: \(error.localizedDescription, privacy: .public)")
            favoriteOverrides[id] = nil
            return false
        }
    }

    // MARK: Delete everything except favorites

    func startDeletion() {
        guard stage == .idle, access == .authorized else { return }
        let filter = AppSettings.shared.filter
        stage = .waitingForApple
        appleDialogSeen = false
        looksStuck = false
        phaseLog = []
        appLog.notice("deletion requested")
        Task {
            let fetched = await Task.detached(priority: .userInitiated) { () -> Unchecked<(PHFetchResult<PHAsset>, Int)> in
                let toDelete = PHAsset.fetchAssets(with: PhotoQueries.deleteOptions(filter, includeHidden: filter.hidden))
                let kept = PHAsset.fetchAssets(with: PhotoQueries.keepOptions()).count
                return Unchecked(value: (toDelete, kept))
            }.value
            let toDelete = fetched.value.0
            self.requested = toDelete.count
            self.keptAtStart = fetched.value.1
            guard toDelete.count > 0 else {
                self.finish(success: true, error: nil)
                return
            }
            if DebugHooks.fakeStuck {
                appLog.notice("test: delete request not sent")
                return
            }
            let request = Unchecked(value: toDelete)
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(request.value)
            }, completionHandler: { success, error in
                Task { @MainActor in self.finish(success: success, error: error) }
            })
        }
        startWatchdog()
    }

    /// Apple's dialog moves the app to "inactive"; coming back to "active" means it was answered.
    func scenePhaseChanged(_ phase: ScenePhase) {
        guard stage == .waitingForApple || stage == .deleting else { return }
        phaseLog.append(String(describing: phase))
        appLog.notice("scene phase during deletion: \(String(describing: phase), privacy: .public)")
        switch phase {
        case .inactive, .background:
            appleDialogSeen = true
            looksStuck = false
        case .active:
            if appleDialogSeen && stage == .waitingForApple { stage = .deleting }
        @unknown default:
            break
        }
    }

    private func startWatchdog() {
        watchdog?.cancel()
        watchdog = Task {
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard !Task.isCancelled else { return }
            if self.stage == .waitingForApple && !self.appleDialogSeen {
                self.looksStuck = true
                appLog.error("no answer from Photos after 15s")
            }
        }
    }

    private func finish(success: Bool, error: Error?) {
        watchdog?.cancel()
        looksStuck = false
        if success {
            appLog.notice("deletion finished: \(self.requested, privacy: .public) items")
            if requested > 0 { CleanupHistory.add(deleted: requested, kept: keptAtStart) }
            stage = .done(deleted: requested, kept: keptAtStart)
        } else if let error, Self.isUserCancel(error) {
            appLog.notice("deletion cancelled in Apple's dialog")
            stage = .cancelled
        } else {
            let text = error?.localizedDescription ?? "—"
            appLog.error("deletion failed: \(text, privacy: .public)")
            stage = .failed(text)
        }
        refresh(immediately: true)
    }

    private static func isUserCancel(_ error: Error) -> Bool {
        let ns = error as NSError
        return ns.domain == PHPhotosErrorDomain && ns.code == PHPhotosError.Code.userCancelled.rawValue
    }

    /// Back to the home screen after a run (or after giving up on a stuck one).
    func closeDeletion() {
        watchdog?.cancel()
        stage = .idle
        looksStuck = false
        appleDialogSeen = false
        refresh(immediately: true)
    }
}

/// PhotoKit calls this on a background queue whenever the library changes.
final class LibraryObserver: NSObject, PHPhotoLibraryChangeObserver {
    var onChange: (() -> Void)?

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        onChange?()
    }
}
