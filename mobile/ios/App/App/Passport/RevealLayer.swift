import SwiftUI

/// Un sticker gagné se colle : il descend sur le papier, un petit choc, son nom. Un toucher n'importe où passe à la suite, même en plein
/// mouvement. « Réduire les animations » : un fondu, sur place.
struct RevealLayer: View {
    @ObservedObject var model: PassportModel
    /// Le Passeport est devant, sans feuille par-dessus.
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var now: Passport.Sticker?
    @State private var stuck = false
    /// Jamais par-dessus un autre écran : parti entre-temps, le membre le retrouve au retour.
    private var seen: Passport.Sticker? { active ? now : nil }

    var body: some View {
        ZStack {
            if let s = seen {
                Rectangle().fill(T.crema).ignoresSafeArea()
                VStack(spacing: T.s5) {
                    StickerDrop(id: s.id, art: s.art, side: 240, stuck: stuck)
                        .padding(T.s5).background(T.paperHi)
                    VStack(spacing: T.s2) {
                        Text("Nouveau sticker").font(.subheadline.bold())
                        SectionTitle(text: s.name)
                        if !s.text.isEmpty { Text(s.text).font(.body).fixedSize(horizontal: false, vertical: true) }
                    }
                    .multilineTextAlignment(.center).opacity(stuck ? 1 : 0)
                    Text(model.reveal.queue.isEmpty ? "Touche pour continuer" : "Touche pour voir le suivant").font(.footnote).foregroundStyle(T.muted)
                }
                .foregroundStyle(T.cobalt).padding(T.s5).id(s.id)
            }
        }
        .contentShape(Rectangle()).onTapGesture(perform: next).allowsHitTesting(seen != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(seen.map { "Nouveau sticker : \($0.name). \($0.text)" } ?? "").accessibilityHint("Touche deux fois pour continuer")
        .accessibilityAddTraits(seen == nil ? [] : [.isModal, .isButton]).accessibilityHidden(seen == nil).accessibilityAction(.default, next)
        .task(id: Due(active: active, first: model.reveal.queue.first?.id)) { // pas `onChange` : il garderait l'ancien `active`
            guard now == nil, let first = model.reveal.queue.first else { return }
            await model.art(first) // l'image d'abord, même derrière une feuille : il se colle dessiné, sans page blanche avant lui
            if active, now == nil, !Task.isCancelled { next() }
        }
        .onChange(of: model.life) { _ in now = nil }
    }

    private struct Due: Equatable { let active: Bool, first: String? }
    private func next() {
        guard let s = model.take() else {
            withAnimation(Motion.change) { now = nil }
            model.revealing = false
            return model.revealed()
        }
        stuck = false
        now = s
        model.revealing = true
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        Task {
            await model.art(s)
            guard now?.id == s.id else { return }
            withAnimation(still ? Motion.change : Motion.press) { stuck = true }
            if !still { try? await Task.sleep(nanoseconds: UInt64(DesignTokens.tTouch * 1_000_000_000)) }
            if now?.id == s.id { Haptic.action() }
        }
    }
}

extension PassportModel {
    /// L'image d'un sticker, prête avant qu'il se colle.
    func art(_ s: Passport.Sticker) async {
        if let path = s.art, path.hasPrefix("/api/") { _ = await image(path) }
        else if let url = Site.media(s.art) { _ = await firstAnswer(within: 1.5) { await RemoteImage.load(url, side: 240) } }
    }
}

/// Le geste d'un sticker qui se colle, du Passeport comme de la Boutique : en l'air tant que `stuck` est faux, à plat ensuite.
struct StickerDrop: View {
    let id: String
    let art: String?
    let side: CGFloat
    let stuck: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let flat = stuck || still
        StickerArt(path: art, side: side)
            .rotationEffect(.degrees(Cachet.tilt(sticker: id) + (flat ? 0 : 14))).scaleEffect(flat ? 1 : 1.5).opacity(stuck ? 1 : 0)
            .shadow(color: T.espresso.opacity(flat ? 0 : 0.25), radius: 18, y: 22) // il quitte la main, puis il est à plat
    }
}
