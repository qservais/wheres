import Messages
import SwiftUI
import UIKit

/// iMessage : ma planche, à coller dans une conversation. La collection vient de l'app (StickerBook), les dessins du site, tels quels.
/// La grille est celle d'iOS : toucher, garder le doigt pour décoller, poser sur une bulle.
@objc(StickersViewController)
final class StickersViewController: MSMessagesAppViewController, MSStickerBrowserViewDataSource {
    private let browser = MSStickerBrowserView(frame: .zero, stickerSize: .regular)
    private let planche = Planche()
    private var stickers: [MSSticker] = []
    /// La collection à l'écran, quand elle est complète : revenir dans le panneau ne la recharge pas.
    private var whole: [StickerBook.Sticker]?
    /// La collection demandée, et les dessins déjà lus, par rang.
    private var asked: [StickerBook.Sticker] = [], ready: [Int: MSSticker] = [:]
    private var reading: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        browser.dataSource = self
        browser.backgroundColor = .clear
        planche.retry = { [weak self] in self?.reload() }
        planche.openApp = { [weak self] in self?.openApp() }
        let host = UIHostingController(rootView: PlancheView(planche: planche, browser: browser))
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor), host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor), host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        planche.big = presentationStyle == .expanded
        reload()
    }
    override func didResignActive(with conversation: MSConversation) {
        super.didResignActive(with: conversation)
        reading?.cancel()
    }
    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.willTransition(to: presentationStyle)
        planche.big = presentationStyle == .expanded
    }

    /// Une extension iMessage n'ouvre que son app. Si iOS refuse, la phrase dit le geste à faire.
    private func openApp() {
        guard let url = URL(string: "https://wheres.coffee/fr/passport/"), let context = extensionContext else { return planche.refused = true }
        context.open(url) { done in
            guard !done else { return }
            Task { @MainActor [weak self] in self?.planche.refused = true }
        }
    }

    // MARK: Lire

    private func reload() {
        let mine = StickerBook.load()?.stickers ?? []
        planche.refused = false
        if !mine.isEmpty, whole == mine { return }
        reading?.cancel()
        whole = nil
        if asked != mine { // une autre collection, ou un autre compte : rien de l'ancienne ne reste
            asked = mine
            ready = [:]
            stickers = []
            browser.reloadData()
        }
        planche.count = mine.count
        planche.missing = 0
        planche.stage = mine.isEmpty ? .empty : stickers.isEmpty ? .waiting : .full
        guard !mine.isEmpty else { return }
        reading = Task { @MainActor [weak self] in await self?.read(mine) }
    }

    /// Les dessins gardés arrivent tout de suite, les autres quand le réseau les donne : la grille se remplit en trois fois au plus, toujours dans
    /// l'ordre de la planche. Au bout de huit secondes on dit ce qui manque, sans arrêter la lecture.
    @MainActor private func read(_ mine: [StickerBook.Sticker]) async {
        let pace = Task { @MainActor [weak self] in
            for wait in [0.4, 2, 5.6] {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.show()
            }
            guard let self else { return }
            self.planche.missing = mine.count - self.ready.count
        }
        defer { pace.cancel() }
        var offline = false
        await withTaskGroup(of: (Int, Result<URL, Error>).self) { group in
            for (i, sticker) in mine.enumerated() where ready[i] == nil {
                group.addTask { do { return (i, .success(try await sticker.file())) } catch { return (i, .failure(error)) } }
            }
            for await (i, answer) in group {
                if Task.isCancelled { return }
                switch answer {
                case .success(let file):
                    if let made = try? MSSticker(contentsOfFileURL: file, localizedDescription: mine[i].name) { ready[i] = made }
                    else { try? FileManager.default.removeItem(at: file) } // un dessin abîmé se retélécharge la prochaine fois
                case .failure(let error): offline = offline || [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff].contains((error as? URLError)?.code)
                }
            }
        }
        guard !Task.isCancelled else { return }
        show()
        planche.missing = mine.count - ready.count
        if ready.isEmpty { planche.stage = .broken(offline: offline) }
        if ready.count == mine.count { whole = mine }
    }

    @MainActor private func show() {
        guard ready.count > stickers.count else { return }
        stickers = ready.sorted { $0.key < $1.key }.map(\.value)
        browser.reloadData()
        planche.stage = .full
    }

    func numberOfStickers(in stickerBrowserView: MSStickerBrowserView) -> Int { stickers.count }
    func stickerBrowserView(_ stickerBrowserView: MSStickerBrowserView, stickerAt index: Int) -> MSSticker { stickers[index] }
}
