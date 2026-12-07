import Photos
import SwiftUI
import Observation
import UIKit

/// One answer to the save-time question, kept a few days for the "today" numbers.
struct AnswerRecord: Codable, Hashable {
    var date: Date
    var favorite: Bool
}

/// The card on screen: which items it asks about, and how.
struct CardSession: Codable, Equatable {
    enum Mode: String, Codable { case single, grid }
    var ids: [String]
    var mode: Mode
    /// Grid picks, saved together when the card is closed with «تم».
    var selected: [String] = []
    var favorites = 0
    var normals = 0
}

enum QuestionError: Error, CustomLocalizedStringResourceConvertible {
    case noAccess

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noAccess: return "intent.error.noAccess"
        }
    }
}

/// Resumes a continuation once, even when PhotoKit calls back twice.
final class ResumeOnce<T>: @unchecked Sendable {
    private var continuation: CheckedContinuation<T, Never>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<T, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: T) {
        lock.lock()
        let c = continuation
        continuation = nil
        lock.unlock()
        c?.resume(returning: value)
    }
}

/// The save-time question: what was saved since the last look, what got an answer, and the card.
/// Lives in the app process; the Shortcuts actions and the app screens share it.
@MainActor
@Observable
final class QuestionCenter {
    static let shared = QuestionCenter()

    /// Saved since the baseline and not answered yet, newest first.
    private(set) var pending: [String] = []
    /// How many of `pending` the app shows now (still there, no heart, video setting applied).
    private(set) var waitingCount = 0
    private(set) var session: CardSession?
    private(set) var lastAskRun: Date?
    private(set) var lastError: String?
    private(set) var todayFavorites = 0
    private(set) var todayNormals = 0
    /// Bumps on every change, so screens can rebuild.
    private(set) var revision = 0

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var answered: [String] = []
    @ObservationIgnored private var answeredSet: Set<String> = []
    @ObservationIgnored private var log: [AnswerRecord] = []
    @ObservationIgnored private var started = false

    private enum Keys {
        static let token = "question.token"
        static let pending = "question.pending"
        static let answered = "question.answered"
        static let log = "question.log"
        static let session = "question.session"
        static let lastAskRun = "question.lastAskRun"
        static let all = [token, pending, answered, log, session, lastAskRun]
    }

    init() {
        load()
    }

    nonisolated static var hasFullAccess: Bool {
        PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized
    }

    // MARK: Looking for new items

    /// First look after access is granted: sets the starting point, then catches up.
    func startUp() async {
        guard !started, Self.hasFullAccess else { return }
        started = true
        if storedToken() == nil { store(token: PHPhotoLibrary.shared().currentChangeToken) }
        #if DEBUG
        if DebugHooks.seedInbox > 0 { seedInboxForTests(DebugHooks.seedInbox) }
        if DebugHooks.simulateSaves > 0 { await simulateSavesForTests(DebugHooks.simulateSaves) }
        #endif
        collectNew()
    }

    /// Queues everything added to the library since the last look. Returns how many are new.
    @discardableResult
    func collectNew() -> Int {
        guard Self.hasFullAccess else { return 0 }
        let library = PHPhotoLibrary.shared()
        guard let token = storedToken() else {
            store(token: library.currentChangeToken)
            prune()
            return 0
        }
        var inserted: [String] = []
        var deleted = Set<String>()
        var latest: PHPersistentChangeToken?
        do {
            for change in try library.fetchPersistentChanges(since: token) {
                if let details = try? change.changeDetails(for: .asset) {
                    inserted.append(contentsOf: details.insertedLocalIdentifiers)
                    deleted.formUnion(details.deletedLocalIdentifiers)
                }
                latest = change.changeToken
            }
        } catch {
            // History too old or unavailable: start again from now.
            appLog.error("change history: \(error.localizedDescription, privacy: .public)")
            store(token: library.currentChangeToken)
            prune()
            return 0
        }
        if let latest { store(token: latest) }

        let known = Set(pending).union(answeredSet)
        var seen = Set<String>()
        let fresh = inserted.filter { !deleted.contains($0) && !known.contains($0) && seen.insert($0).inserted }
        let added = Self.fetch(fresh)
            .filter { !$0.isFavorite && ($0.mediaType == .image || $0.mediaType == .video) }
            .sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
            .map(\.localIdentifier)
        if !added.isEmpty {
            pending.insert(contentsOf: added, at: 0)
            if pending.count > 400 { pending.removeLast(pending.count - 400) }
            appLog.notice("queued \(added.count, privacy: .public) new items")
        }
        prune()
        return added.count
    }

    /// Drops what was deleted or got a heart somewhere else, then saves and recounts.
    func prune() {
        let found = Self.fetch(pending)
        let byID = Dictionary(found.map { ($0.localIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        var kept: [String] = []
        for id in pending {
            guard let asset = byID[id] else { continue }
            if asset.isFavorite {
                remember(id)
                continue
            }
            kept.append(id)
        }
        pending = kept
        waitingCount = kept.compactMap { byID[$0] }.filter { shows($0) }.count
        changed()
    }

    /// What the Inbox and the card show, newest first.
    func visibleAssets(limit: Int? = nil) -> [PHAsset] {
        let all = Self.fetch(pending).filter { !$0.isFavorite && shows($0) }
        if let limit { return Array(all.prefix(limit)) }
        return all
    }

    private func shows(_ asset: PHAsset) -> Bool {
        asset.mediaType == .image || (AppSettings.shared.askVideos && asset.mediaType == .video)
    }

    // MARK: Answers

    /// ❤️ or 💔 for one item. ❤️ puts the heart on it in Photos. False when Photos refused.
    @discardableResult
    func answer(_ id: String, favorite: Bool) async -> Bool {
        if favorite, let asset = Self.fetch([id]).first {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest(for: asset).isFavorite = true
                }
            } catch {
                lastError = error.localizedDescription
                appLog.error("heart from the question failed: \(error.localizedDescription, privacy: .public)")
                changed()
                return false
            }
        }
        lastError = nil
        if var s = session, s.ids.contains(id), pending.contains(id) {
            if favorite { s.favorites += 1 } else { s.normals += 1 }
            session = s
        }
        record([id], favorites: favorite ? [id] : [])
        prune()
        return true
    }

    /// Hearts for `favorites`; every id in `ids` counts as answered. False when Photos refused.
    @discardableResult
    func commit(ids: [String], favorites: Set<String>) async -> Bool {
        let picked = Self.fetch(ids.filter { favorites.contains($0) })
        if !picked.isEmpty {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    for asset in picked { PHAssetChangeRequest(for: asset).isFavorite = true }
                }
            } catch {
                lastError = error.localizedDescription
                appLog.error("hearts from the inbox failed: \(error.localizedDescription, privacy: .public)")
                changed()
                return false
            }
        }
        lastError = nil
        record(ids, favorites: favorites)
        prune()
        appLog.notice("answered \(ids.count, privacy: .public), \(picked.count, privacy: .public) favorites")
        return true
    }

    private func record(_ ids: [String], favorites: Set<String>) {
        let now = Date()
        let done = Set(ids)
        pending.removeAll { done.contains($0) }
        for id in ids {
            remember(id)
            log.append(AnswerRecord(date: now, favorite: favorites.contains(id)))
        }
        let cutoff = now.addingTimeInterval(-3 * 24 * 3600)
        log.removeAll { $0.date < cutoff }
        recountToday()
    }

    private func remember(_ id: String) {
        guard answeredSet.insert(id).inserted else { return }
        answered.append(id)
        if answered.count > 4000 {
            let drop = answered.count - 4000
            for old in answered.prefix(drop) { answeredSet.remove(old) }
            answered.removeFirst(drop)
        }
    }

    private func recountToday() {
        let calendar = Calendar.current
        let today = log.filter { calendar.isDateInToday($0.date) }
        todayFavorites = today.filter(\.favorite).count
        todayNormals = today.count - todayFavorites
    }

    // MARK: The card

    /// Opens the card on up to 9 waiting items. False when nothing is waiting.
    @discardableResult
    func startSession() -> Bool {
        let ids = visibleAssets(limit: 9).map(\.localIdentifier)
        guard !ids.isEmpty else {
            session = nil
            changed()
            return false
        }
        session = CardSession(ids: ids, mode: ids.count <= 3 ? .single : .grid)
        lastError = nil
        changed()
        return true
    }

    func toggle(_ id: String) {
        guard var s = session, s.ids.contains(id) else { return }
        if let i = s.selected.firstIndex(of: id) {
            s.selected.remove(at: i)
        } else {
            s.selected.append(id)
        }
        session = s
        changed()
    }

    /// Closes the card. «تم» saves the grid picks; single answers are saved as they come.
    func endSession(accepted: Bool) async {
        guard let s = session else { return }
        if accepted && s.mode == .grid {
            let open = s.ids.filter { pending.contains($0) }
            _ = await commit(ids: open, favorites: Set(s.selected))
        }
        session = nil
        changed()
    }

    func markAskRun() {
        lastAskRun = Date()
        changed()
    }

    // MARK: Photos helpers

    /// The assets for `ids` that still exist, in the same order.
    static func fetch(_ ids: [String]) -> [PHAsset] {
        guard !ids.isEmpty else { return [] }
        let options = PHFetchOptions()
        options.includeHiddenAssets = false
        options.includeAssetSourceTypes = [.typeUserLibrary]
        let result = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: options)
        var byID: [String: PHAsset] = [:]
        result.enumerateObjects { asset, _, _ in byID[asset.localIdentifier] = asset }
        return ids.compactMap { byID[$0] }
    }

    nonisolated static func thumbnail(_ asset: PHAsset, side: CGFloat) async -> UIImage? {
        await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            let once = ResumeOnce(continuation)
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side, height: side),
                                                  contentMode: .aspectFill, options: options) { image, _ in
                once.resume(image)
            }
        }
    }

    // MARK: Storage

    private func storedToken() -> PHPersistentChangeToken? {
        guard let data = defaults.data(forKey: Keys.token) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: PHPersistentChangeToken.self, from: data)
    }

    private func store(token: PHPersistentChangeToken) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) {
            defaults.set(data, forKey: Keys.token)
        }
    }

    private func load() {
        pending = defaults.stringArray(forKey: Keys.pending) ?? []
        answered = defaults.stringArray(forKey: Keys.answered) ?? []
        answeredSet = Set(answered)
        if let data = defaults.data(forKey: Keys.log),
           let items = try? JSONDecoder().decode([AnswerRecord].self, from: data) {
            log = items
        }
        if let data = defaults.data(forKey: Keys.session),
           let saved = try? JSONDecoder().decode(CardSession.self, from: data) {
            session = saved
        }
        lastAskRun = defaults.object(forKey: Keys.lastAskRun) as? Date
        recountToday()
    }

    private func changed() {
        defaults.set(pending, forKey: Keys.pending)
        defaults.set(answered, forKey: Keys.answered)
        if let data = try? JSONEncoder().encode(log) { defaults.set(data, forKey: Keys.log) }
        if let session, let data = try? JSONEncoder().encode(session) {
            defaults.set(data, forKey: Keys.session)
        } else {
            defaults.removeObject(forKey: Keys.session)
        }
        if let lastAskRun { defaults.set(lastAskRun, forKey: Keys.lastAskRun) }
        revision += 1
    }

    /// Back to first-launch state (tests only).
    func resetAll() {
        for key in Keys.all { defaults.removeObject(forKey: key) }
        pending = []
        answered = []
        answeredSet = []
        log = []
        session = nil
        lastAskRun = nil
        lastError = nil
        waitingCount = 0
        started = false
        recountToday()
        revision += 1
    }

    // MARK: Test helpers (debug builds only)

    #if DEBUG
    /// Queues the `count` oldest photos as if they were just saved.
    func seedInboxForTests(_ count: Int) {
        var ids: [String] = []
        Self.oldestPhotos(count).enumerateObjects { asset, _, _ in ids.append(asset.localIdentifier) }
        pending = ids.reversed()
        answered = []
        answeredSet = []
        log = []
        session = nil
        recountToday()
        prune()
        appLog.notice("test: seeded \(ids.count, privacy: .public) inbox items")
    }

    /// Saves copies of `count` photos into the library, the way saving from another app does.
    func simulateSavesForTests(_ count: Int) async {
        var sources: [PHAsset] = []
        Self.oldestPhotos(count).enumerateObjects { asset, _, _ in sources.append(asset) }
        var datas: [Data] = []
        for asset in sources {
            if let data = await Self.imageData(asset) { datas.append(data) }
        }
        guard !datas.isEmpty else {
            appLog.error("test save: no photo to copy")
            return
        }
        // Fewer photos than asked (earlier tests deleted most): copy some twice.
        let payload = (0..<count).map { datas[$0 % datas.count] }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for data in payload {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
                }
            }
            appLog.notice("test: saved \(payload.count, privacy: .public) copies")
        } catch {
            appLog.error("test save failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func oldestPhotos(_ count: Int) -> PHFetchResult<PHAsset> {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = [.typeUserLibrary]
        options.predicate = NSPredicate(format: "favorite == NO AND mediaType == %d", PHAssetMediaType.image.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        options.fetchLimit = count
        return PHAsset.fetchAssets(with: options)
    }

    nonisolated static func imageData(_ asset: PHAsset) async -> Data? {
        await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
            let once = ResumeOnce(continuation)
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                once.resume(data)
            }
        }
    }
    #endif
}
