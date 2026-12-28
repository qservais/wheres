import SwiftUI

/// « Ma planche » : les stickers collés, puis ceux qui restent à gagner, par thème. Ceux de la Boutique et des partenaires ont leur feuille.
struct BoardScreen: View {
    let active: Bool
    @ObservedObject var model: PassportModel
    @State private var view: BoardView
    @State private var open: Passport.Slot?
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    init(view: BoardView, active: Bool, model: PassportModel) { self.active = active; self.model = model; _view = State(initialValue: view) }

    var body: some View {
        PassportPage(title: "Ma planche", active: active) {
            MemberGate(heard: model.heard, waiting: "Chargement de ta planche", retry: model.retry) { p in
                Seg(label: "Stickers montrés", items: [(.all, "Tout"), (.held, "Obtenus"), (.toWin, "À gagner")], on: view) { view = $0 }.dynamicTypeSize(...DynamicTypeSize.xxxLarge) // trois mots par ligne ; l'appui long les agrandit
                if view != .toWin { held(p) }
                if view != .held { toWin(p) }
            }
        }
        .sheet(item: $open) { StickerSheet(slot: $0).environmentObject(router) }
        .onAppear { model.load() } // ouverte par un lien, hors de l'onglet Passeport
    }

    @ViewBuilder private func held(_ p: Passport) -> some View {
        let all = model.stickers, partner = all.filter { $0.id.hasPrefix("partenaire-") }, shop = all.filter { $0.family == "boutique" }
        let own = all.filter { s in !partner.contains(s) && !shop.contains(s) }
        if all.isEmpty { StateMessage(title: "Aucun sticker collé", text: "Le premier arrive avec ta première visite.", drawing: "Vide") { EmptyView() } }
        else { Text(plural(p.stickerCount, "sticker obtenu", "stickers obtenus") + " en tout").font(.subheadline.weight(.semibold)).foregroundStyle(T.muted) }
        sheet("Obtenus", own)
        sheet("Boutique", shop)
        sheet("Partenaires", partner)
    }
    @ViewBuilder private func sheet(_ title: String, _ stickers: [Passport.Sticker]) -> some View {
        if !stickers.isEmpty {
            VStack(alignment: .leading, spacing: T.s3) {
                SectionTitle(text: title)
                grid(stickers.map(Passport.Slot.held)).padding(.vertical, T.s5).padding(.horizontal, T.s2).background(T.paperHi)
            }
        }
    }

    @ViewBuilder private func toWin(_ p: Passport) -> some View {
        if p.goals.isEmpty { Text("Aucun objectif en cours.").font(.body).foregroundStyle(T.cobalt) }
        ForEach(p.goalGroups, id: \.id) { g in
            VStack(alignment: .leading, spacing: T.s3) { SectionTitle(text: g.title); grid(g.goals.map(Passport.Slot.toWin)) }
        }
        Text("Chaque café compte une fois.").font(.footnote).foregroundStyle(T.muted)
    }

    private func grid(_ slots: [Passport.Slot]) -> some View {
        Rangs(columns: size.isAccessibilitySize ? 1 : 3, gap: T.s2, rowGap: T.s5) { ForEach(slots) { s in StickerCell(slot: s, side: 92) { open = $0 } } }
    }
}
