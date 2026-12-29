import SwiftUI

/// Les stickers gagnés ailleurs, collés à l'arrivée au Passeport. Toute la file tient dans une scène (StickerReveal) ; chacun ne compte comme vu qu'au
/// moment où il touche le papier.
struct RevealLayer: View {
    @ObservedObject var model: PassportModel
    /// Le Passeport est devant, sans feuille par-dessus.
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var now: [Passport.Sticker] = []
    /// Jamais par-dessus un autre écran : parti entre-temps, le membre le retrouve au retour.
    private var seen: [Passport.Sticker] { active ? now : [] }

    var body: some View {
        ZStack {
            if !seen.isEmpty {
                StickerReveal(stickers: seen, onStuck: { model.stuck($0.id) }, onBoard: { close(); router.nav.push(.passport(.board(.all))) }, onContinue: close)
                    .transition(.flood(.bottom))
            }
        }
        .allowsHitTesting(!seen.isEmpty)
        .task(id: Due(active: active, free: now.isEmpty, first: model.reveal.queue.first?.id)) { // pas `onChange` : il garderait l'ancien `active`
            guard now.isEmpty, let first = model.reveal.queue.first else { return }
            await model.art(first) // l'image d'abord, même derrière une feuille : il se colle dessiné, sans page blanche avant lui
            if active, now.isEmpty, !Task.isCancelled { show() }
        }
        .onChange(of: model.life) { _ in PlancheFresh.reset(); if !now.isEmpty { now = []; model.revealing = false } } // un autre membre : rien de l'ancien ne reste
    }

    private struct Due: Equatable { let active, free: Bool, first: String? }
    private func show() {
        model.revealing = true
        withAnimation(still ? Motion.touch : Motion.flat) { now = model.reveal.queue }
    }
    private func close() {
        withAnimation(still ? Motion.touch : Motion.flat) { now = [] }
        model.revealing = false
        model.revealed()
    }
}

extension PassportModel {
    /// L'image d'un sticker, prête avant qu'il se colle.
    func art(_ s: Passport.Sticker) async {
        if let path = s.art, path.hasPrefix("/api/") { _ = await image(path) }
        else if let url = Site.media(s.art) { _ = await firstAnswer(within: 1.5) { await RemoteImage.load(url, side: 240) } }
    }
}
