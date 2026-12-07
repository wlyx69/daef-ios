import AppIntents
import SwiftUI
import Photos
import UIKit

// MARK: - Shortcuts actions

/// The action the automation runs after a save (an app closes, or a screenshot).
/// Nothing new: ends without showing anything. Something new: the ❤️ / 💔 card.
struct AskNewPhotosIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.ask.title"
    static let description = IntentDescription("intent.ask.description")
    static let openAppWhenRun = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        let center = QuestionCenter.shared
        guard QuestionCenter.hasFullAccess else { throw QuestionError.noAccess }
        center.markAskRun()
        center.collectNew()
        guard #available(iOS 26.0, *) else { return .result() }
        guard center.startSession() else { return .result() }
        do {
            // The card stays up while the person answers; «تم» closes it, «بعدين» leaves the rest in the Inbox.
            try await requestConfirmation(
                actionName: .custom(acceptLabel: "card.accept", acceptAlternatives: [],
                                    denyLabel: "card.later", denyAlternatives: []),
                snippetIntent: QuestionSnippetIntent()
            )
            await center.endSession(accepted: true)
        } catch {
            await center.endSession(accepted: false)
        }
        return .result()
    }
}

/// Puts «اسأل عن الصور الجديدة» in the Shortcuts app and Spotlight right after install,
/// so it can be tried with one tap and picked straight into an automation.
struct DAEFShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskNewPhotosIntent(),
            phrases: [
                "Ask about new photos in \(.applicationName)",
                "اسأل عن الصور الجديدة في \(.applicationName)",
            ],
            shortTitle: "intent.ask.short",
            systemImageName: "heart.square"
        )
    }
}

/// Draws the card. The system runs it again after every tap inside the card.
@available(iOS 26.0, *)
struct QuestionSnippetIntent: SnippetIntent {
    static let title: LocalizedStringResource = "intent.card.title"
    static let isDiscoverable = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ShowsSnippetView {
        let model = await QuestionCenter.shared.cardModel()
        return .result(view: QuestionCardView(model: model))
    }
}

/// ❤️ or 💔 on one item, from the card.
struct AnswerPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.answer.title"
    static let isDiscoverable = false
    static let openAppWhenRun = false

    @Parameter(title: "intent.param.photo")
    var assetID: String

    @Parameter(title: "intent.param.favorite")
    var favorite: Bool

    init() {}

    init(assetID: String, favorite: Bool) {
        self.assetID = assetID
        self.favorite = favorite
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await QuestionCenter.shared.answer(assetID, favorite: favorite)
        return .result()
    }
}

/// Picks or unpicks one tile in the grid card. Saved together when the card closes with «تم».
struct ToggleTileIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.toggle.title"
    static let isDiscoverable = false
    static let openAppWhenRun = false

    @Parameter(title: "intent.param.photo")
    var assetID: String

    init() {}

    init(assetID: String) {
        self.assetID = assetID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        QuestionCenter.shared.toggle(assetID)
        return .result()
    }
}

// MARK: - What the card shows

struct CardTile: Identifiable {
    let id: String
    let index: Int
    let image: UIImage?
    let isVideo: Bool
    let duration: TimeInterval
    let selected: Bool
}

struct CardModel {
    enum Phase {
        case single(CardTile, position: Int, total: Int)
        case grid([CardTile], picked: Int, extra: Int)
        case done(favorites: Int, normals: Int)
        case empty
    }

    var phase: Phase
    var error: String?
    var layoutDirection: LayoutDirection
}

extension QuestionCenter {
    /// What the card shows now.
    func cardModel() async -> CardModel {
        let direction = AppSettings.shared.language.layoutDirection
        let errorText: String? = lastError == nil ? nil : L("card.error")
        guard let s = session else {
            return CardModel(phase: .empty, error: errorText, layoutDirection: direction)
        }
        let open = Self.fetch(s.ids.filter { pending.contains($0) })
        guard !open.isEmpty else {
            return CardModel(phase: .done(favorites: s.favorites, normals: s.normals), error: errorText, layoutDirection: direction)
        }
        switch s.mode {
        case .single:
            let asset = open[0]
            let image = await Self.thumbnail(asset, side: 720)
            let tile = CardTile(id: asset.localIdentifier, index: 0, image: image,
                                isVideo: asset.mediaType == .video, duration: asset.duration, selected: false)
            return CardModel(phase: .single(tile, position: s.ids.count - open.count + 1, total: s.ids.count),
                             error: errorText, layoutDirection: direction)
        case .grid:
            var tiles: [CardTile] = []
            for (index, asset) in open.enumerated() {
                let image = await Self.thumbnail(asset, side: 300)
                tiles.append(CardTile(id: asset.localIdentifier, index: index, image: image,
                                      isVideo: asset.mediaType == .video, duration: asset.duration,
                                      selected: s.selected.contains(asset.localIdentifier)))
            }
            let picked = tiles.filter(\.selected).count
            return CardModel(phase: .grid(tiles, picked: picked, extra: max(0, waitingCount - open.count)),
                             error: errorText, layoutDirection: direction)
        }
    }
}

// MARK: - The card

/// Shown by Shortcuts over whatever app is open (and inside the app for the tests).
/// System fonts and colors only: the system draws it outside the app.
struct QuestionCardView: View {
    let model: CardModel

    private static let coral = Color(red: 1, green: 74.0 / 255, blue: 46.0 / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            switch model.phase {
            case let .single(tile, _, _):
                single(tile)
            case let .grid(tiles, _, extra):
                grid(tiles, extra: extra)
            case let .done(favorites, normals):
                done(favorites, normals)
            case .empty:
                Text(L("card.empty"))
                    .font(.system(size: 16, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            if let error = model.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Self.coral)
                    .accessibilityIdentifier("card.error")
            }
        }
        .padding(16)
        .environment(\.layoutDirection, model.layoutDirection)
    }

    // MARK: Parts

    private var header: some View {
        HStack(spacing: 10) {
            if let icon = UIImage(named: "BrandIcon") {
                Image(uiImage: icon)
                    .resizable()
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "DAEF").font(.system(size: 14, weight: .semibold))
                Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if let counter {
                Text(counter)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))
                    .accessibilityIdentifier("card.counter")
            }
        }
    }

    private var subtitle: String {
        switch model.phase {
        case let .single(tile, _, _):
            return tile.isVideo ? L("card.single.video") : L("card.single.photo")
        case let .grid(tiles, _, _):
            return L("card.grid.subtitle", Fmt.n(tiles.count))
        case .done, .empty:
            return L("card.done.subtitle")
        }
    }

    private var counter: String? {
        switch model.phase {
        case let .single(_, position, total):
            return L("card.counter", Fmt.n(position), Fmt.n(total))
        case let .grid(_, picked, _):
            return L("card.grid.picked", Fmt.n(picked))
        case .done, .empty:
            return nil
        }
    }

    private func single(_ tile: CardTile) -> some View {
        VStack(spacing: 12) {
            picture(tile)
                .frame(maxWidth: .infinity)
                .frame(height: 230)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            Text(L("card.question"))
                .font(.system(size: 21, weight: .semibold))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("card.question")
            HStack(spacing: 10) {
                Button(intent: AnswerPhotoIntent(assetID: tile.id, favorite: false)) {
                    Label(L("card.no"), systemImage: "heart.slash")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(uiColor: .label))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().strokeBorder(Color(uiColor: .separator), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("card.no")

                Button(intent: AnswerPhotoIntent(assetID: tile.id, favorite: true)) {
                    HStack(spacing: 8) {
                        Image(systemName: "heart.fill").foregroundStyle(Self.coral)
                        Text(L("card.yes"))
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(uiColor: .systemBackground))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Capsule().fill(Color(uiColor: .label)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("card.yes")
            }
        }
    }

    private func grid(_ tiles: [CardTile], extra: Int) -> some View {
        VStack(spacing: 10) {
            Text(L("card.grid.title"))
                .font(.system(size: 19, weight: .semibold))
                .frame(maxWidth: .infinity)
            VStack(spacing: 6) {
                ForEach(rows(tiles), id: \.first?.id) { row in
                    HStack(spacing: 6) {
                        ForEach(row) { tile in tileButton(tile) }
                        ForEach(0..<(3 - row.count), id: \.self) { _ in
                            Color.clear.aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Text(L("card.grid.rest"))
                Spacer(minLength: 8)
                if extra > 0 {
                    Text(L("card.grid.extra", Fmt.n(extra))).fontWeight(.semibold)
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
    }

    private func rows(_ tiles: [CardTile]) -> [[CardTile]] {
        stride(from: 0, to: tiles.count, by: 3).map { Array(tiles[$0..<min($0 + 3, tiles.count)]) }
    }

    private func tileButton(_ tile: CardTile) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button(intent: ToggleTileIntent(assetID: tile.id)) {
            Color(uiColor: .tertiarySystemFill)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let image = tile.image {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                }
                .clipShape(shape)
                .overlay {
                    if tile.selected { shape.strokeBorder(Self.coral, lineWidth: 3) }
                }
                .overlay(alignment: .bottomLeading) {
                    Image(systemName: tile.selected ? "heart.fill" : "heart")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(tile.selected ? Self.coral : Color.black)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.94)))
                        .padding(5)
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(tile.selected ? "card.tile.on" : "card.tile.off"))
        .accessibilityIdentifier("card.tile.\(tile.index)")
    }

    private func picture(_ tile: CardTile) -> some View {
        Color(uiColor: .tertiarySystemFill)
            .overlay {
                if let image = tile.image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .overlay(alignment: .topLeading) {
                if tile.isVideo {
                    Label(Fmt.duration(tile.duration), systemImage: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(.black.opacity(0.55)))
                        .padding(10)
                        .environment(\.layoutDirection, .leftToRight)
                }
            }
            .accessibilityHidden(true)
    }

    private func done(_ favorites: Int, _ normals: Int) -> some View {
        VStack(spacing: 6) {
            if let mascot = UIImage(named: "Mascot") {
                Image(uiImage: mascot)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
            }
            Text(L("card.done.title"))
                .font(.system(size: 20, weight: .semibold))
                .accessibilityIdentifier("card.done")
            Text(L("card.done.summary", Fmt.n(favorites), Fmt.n(normals)))
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

#if DEBUG
/// Tests only: the card as Shortcuts shows it, with the system's two buttons drawn under it.
/// The heart buttons run the same actions the real card runs.
struct CardPreviewOverlay: View {
    @Environment(QuestionCenter.self) private var center
    @State private var model: CardModel?
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.3).ignoresSafeArea()
            VStack(spacing: 0) {
                if let model {
                    QuestionCardView(model: model)
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                }
                HStack(spacing: 10) {
                    Button { close(accepted: false) } label: {
                        Text(L("card.later")).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("card.later")
                    Button { close(accepted: true) } label: {
                        Text(L("card.accept")).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("card.accept")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .background(RoundedRectangle(cornerRadius: 34, style: .continuous).fill(.regularMaterial))
            .padding(.horizontal, 10)
            .padding(.top, 6)
        }
        .task(id: center.revision) { model = await center.cardModel() }
    }

    private func close(accepted: Bool) {
        Task {
            await center.endSession(accepted: accepted)
            onClose()
        }
    }
}
#endif
