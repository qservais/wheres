import Messages
import UIKit

/// iMessage : mes stickers gagnés, à coller dans une conversation. La collection vient de l'app (StickerBook), les dessins du site.
@objc(StickersViewController)
final class StickersViewController: MSMessagesAppViewController, MSStickerBrowserViewDataSource {
    private let browser = MSStickerBrowserView(frame: .zero, stickerSize: .regular)
    private let hint = UILabel()
    private var stickers: [MSSticker] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        browser.dataSource = self
        hint.numberOfLines = 0
        hint.textAlignment = .center
        hint.font = .preferredFont(forTextStyle: .body)
        hint.adjustsFontForContentSizeCategory = true
        hint.isHidden = true
        for (box, margin) in [(browser as UIView, CGFloat(0)), (hint, 24)] {
            box.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(box)
            NSLayoutConstraint.activate([
                box.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: margin),
                box.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -margin),
                box.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
                box.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }
    }

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        Task { @MainActor in await reload() }
    }

    @MainActor private func reload() async {
        let mine = StickerBook.load()?.stickers ?? []
        var ready: [MSSticker] = []
        for sticker in mine {
            guard let file = try? await sticker.file(), let ms = try? MSSticker(contentsOfFileURL: file, localizedDescription: sticker.name) else { continue }
            ready.append(ms)
        }
        stickers = ready
        hint.text = mine.isEmpty
            ? "Tes stickers gagnés arrivent ici. Ouvre Where’s Coffee?, connecte-toi et tamponne ton premier café."
            : "Tes stickers n’ont pas pu être chargés. Vérifie ta connexion, puis rouvre."
        hint.isHidden = !ready.isEmpty
        browser.isHidden = ready.isEmpty
        browser.reloadData()
    }

    func numberOfStickers(in stickerBrowserView: MSStickerBrowserView) -> Int { stickers.count }
    func stickerBrowserView(_ stickerBrowserView: MSStickerBrowserView, stickerAt index: Int) -> MSSticker { stickers[index] }
}
