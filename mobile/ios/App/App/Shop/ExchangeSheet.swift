import SwiftUI

/// L'échange : ce que c'est, ce que ça coûte, ce qu'il me restera, à quelles conditions. Rien ne part sans une confirmation.
struct ExchangeSheet: View {
    let id: String
    @ObservedObject var model: ShopModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @State private var asking = false
    @State private var problem: String?
    @State private var got: ShopModel.Got?
    /// Le solde d'avant, gardé pendant l'envoi et le fondu qui suit : le calcul affiché reste celui qu'on a confirmé.
    @State private var before: Int?
    /// Retirée de la vente pendant qu'on la regardait, une offre quitte le catalogue : la feuille garde ce qu'elle montrait, et le dit.
    @State private var last: Shop.Item?
    @State private var tall: CGFloat = 0
    @AccessibilityFocusState private var spoken: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s4) {
                if let shop = model.shop, let item = shop.item(id) ?? last {
                    if let got { done(item, got) } else { offer(item, why: why) }
                } else if model.shop != nil {
                    StateMessage(title: "Plus en vente", text: "Elle vient de quitter la Boutique.") { EmptyView() }
                } else if model.failed {
                    StateMessage(title: "Pas de réponse du site", text: "Rien n’est parti. Réessaie dans un moment.") { Button("Réessayer") { model.retry() }.buttonStyle(ActStyle()) }
                } else { Waiting(label: "Chargement").frame(height: 160) }
                Button(got == nil && why == nil ? "Annuler" : "Fermer") { dismiss() }.buttonStyle(ActStyle()).disabled(model.busy == id)
            }
            .padding(.horizontal, T.s4).padding(.top, 28).padding(.bottom, T.s4)
            .background { GeometryReader { g in Color.clear.onAppear { tall = g.size.height }.onChange(of: g.size.height) { tall = $0 } } }
        }
        .background(T.crema.ignoresSafeArea())
        .onReceive(model.$shop) { if let item = $0?.item(id) { last = item } }
        .presentationDetents(tall > 0 ? [.height(tall)] : [.medium]).presentationDragIndicator(.visible)
        .interactiveDismissDisabled(model.busy == id)
        .tint(T.cobalt)
        #if DEBUG
        .onChange(of: router.anchor) { step in // pilote : « scroll:echange:demander », « scroll:echange:confirmer »
            guard let step, step.hasPrefix("echange:") else { return }
            if step == "echange:demander" { asking = true } else if Debug.mayWrite(step), let item = model.shop?.item(id) { asking = false; confirm(item); confirm(item) } // deux touchers : un seul envoi
            router.anchor = nil
        }
        #endif
    }

    /// Pourquoi rien n'est possible ici ; nil : l'échange, ou la connexion.
    private var why: String? { model.shop.flatMap { $0.item(id).map { $0.why(now: Clock.now()) } ?? "Plus en vente" } }

    // MARK: Avant

    @ViewBuilder private func offer(_ item: Shop.Item, why: String?) -> some View {
        let now = Clock.now(), balance = before ?? model.shop?.woffees
        VStack(alignment: .leading, spacing: T.s3) {
            if case .sticker(let s) = item { StickerArt(path: s.art, side: 176, won: s.state != .locked).frame(maxWidth: .infinity) }
            PosterText(text: item.name, font: .poster).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityLabel(item.name).accessibilityAddTraits(.isHeader)
            switch item {
            case .sticker(let s): if let line = s.line { Text(line).font(.body) }
            case .offer(let o): Text(o.cafe.name).font(.body.weight(.semibold))
            }
        }
        .foregroundStyle(T.cobalt)
        if item.state != .owned {
            VStack(spacing: 0) {
                figure("Prix", item.price)
                if let balance {
                    figure("Ton solde", balance)
                    if why == nil { figure("Après l’échange", balance - item.price, strong: true) }
                }
            }
        }
        if case .offer(let o) = item {
            VStack(alignment: .leading, spacing: T.s2) {
                ForEach(o.conditions(now: now), id: \.self) { Text($0) }
                if let gift = o.sticker { Text(gift.owned ? "Sticker déjà dans ta collection." : "Sticker exclusif « \(gift.name) » inclus.").fontWeight(.semibold) }
                if o.stock > 0 { Text(o.stock == 1 ? "1 bon disponible." : "\(o.stock) bons disponibles.") }
            }
            .font(.subheadline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        }
        if let said = problem ?? why { Text(said).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityFocused($spoken) }
        actions(item, blocked: why != nil)
    }

    @ViewBuilder private func actions(_ item: Shop.Item, blocked: Bool) -> some View {
        if item.state == .guest || router.signedIn == false {
            if !blocked { Button("Me connecter pour échanger") { signIn() }.buttonStyle(ActStyle(main: true)) }
        } else if !blocked {
            Button { asking = true } label: {
                HStack(spacing: T.s2) { if model.busy == id { ProgressView().tint(T.cobalt) }; Text(model.busy == id ? "Échange en cours" : problem == nil ? "Échanger \(Releve.said(item.price))" : "Réessayer") }
            }
            .buttonStyle(ActStyle(main: true)).disabled(model.busy != nil)
            .alert("Échanger \(Releve.said(item.price)) contre ce \(item.isSticker ? "sticker" : "bon") ?", isPresented: $asking) {
                Button("Échanger") { confirm(item) }
                Button("Annuler", role: .cancel) {}
            } message: { Text((model.shop?.woffees).map { "Il te restera \(Releve.said($0 - item.price)). " } ?? "") + Text("L’échange est définitif.") }
        } else if item.state == .owned {
            Button("Voir ma planche") { dismiss(); router.visit("/fr/passport/planche/") }.buttonStyle(ActStyle(main: true))
        }
        if case .offer(let o) = item, !o.bons.isEmpty { // un bon déjà pris pour cette offre
            Button(o.bons.count == 1 ? "Voir mon bon" : "Voir mes bons") { dismiss(); router.nav.push(.shop(o.bons.count == 1 ? .bon(o.bons[0]) : .bons)) }.buttonStyle(ActStyle(main: blocked))
        }
    }

    private func figure(_ label: String, _ woffees: Int, strong: Bool = false) -> some View {
        let row = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        return row {
            Text(label).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Text(Releve.said(woffees)).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        }
        .font(strong ? .body.bold() : .body).foregroundStyle(T.cobalt).padding(.vertical, T.s2).overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }

    private func signIn() { Haptic.action(); dismiss(); router.shellSignIn(.exchange(id)) }

    private func confirm(_ item: Shop.Item) {
        problem = nil
        before = model.shop?.woffees
        Task {
            guard let r = await model.exchange(item) else { before = nil; return }
            if r.outcome == .guest { return signIn() } // la session a expiré : on se reconnecte, puis on confirme de nouveau
            guard r.outcome == .done else { before = nil; problem = r.outcome.said; spoken = true; return }
            withAnimation(Motion.change) { got = r.got }
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    // MARK: Après

    @ViewBuilder private func done(_ item: Shop.Item, _ got: ShopModel.Got) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if got.bon == nil, let s = got.sticker { StickOn(id: s.id, art: s.art).frame(maxWidth: .infinity) }
            PosterText(text: got.bon == nil ? "Il est à toi" : "Ton bon est prêt", font: .poster).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            switch item {
            case .sticker(let s): Text("\(s.name) a rejoint ta collection.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            case .offer(let o):
                let now = Clock.now(), bon = model.shop?.bons.first { $0.id == got.bon }
                TornTicket(title: o.title, cafe: o.cafe.name, until: bon?.said(now: now))
                if let s = got.sticker {
                    HStack(spacing: T.s3) {
                        StickOn(id: s.id, art: s.art, side: 72)
                        Text("Le sticker « \(s.name) » reste dans ta collection, même quand le bon a servi.").font(.subheadline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let left = router.woffees { figure("Solde restant", left, strong: true) }
        }
        if let bon = got.bon { Button("Voir mon bon") { dismiss(); router.nav.push(.shop(.bon(bon))) }.buttonStyle(ActStyle(main: true)) }
        else { Button("Voir ma planche") { dismiss(); router.visit("/fr/passport/planche/") }.buttonStyle(ActStyle(main: true)) }
    }
}

/// Le bon qui vient d'être pris : il sort de sa fente, puis se détache et se pose un peu de travers. « Réduire les animations » : il est là.
private struct TornTicket: View {
    let title: String, cafe: String, until: String?
    @State private var out = false
    @State private var torn = false
    @State private var tall: CGFloat = 200
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TicketCard {
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.title3.bold()); Text(cafe).font(.subheadline) }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        } stub: { Text(until ?? "À utiliser").font(.subheadline.bold()).frame(maxWidth: .infinity, alignment: .leading) }
            .fixedSize(horizontal: false, vertical: true).foregroundStyle(T.cobalt)
            .background { GeometryReader { g in Color.clear.onAppear { tall = g.size.height }.onChange(of: g.size.height) { tall = $0 } } }
            .offset(y: out || still ? 0 : -tall)
            .padding(.top, 2).mask { Rectangle().padding(.horizontal, torn ? -T.s4 : 0).padding(.bottom, -T.s5).padding(.top, torn ? -T.s4 : 0) }
            .overlay(alignment: .top) { Capsule().fill(T.cobalt).frame(height: 4).padding(.horizontal, -T.s1).opacity(torn || still ? 0 : 1) }
            .rotationEffect(.degrees(torn && !still ? -1.4 : 0), anchor: .topTrailing).offset(y: torn && !still ? T.s1 : 0)
            .padding(.bottom, T.s2)
            .accessibilityElement(children: .combine)
            .task {
                guard !still else { return }
                withAnimation(.easeOut(duration: 0.5)) { out = true }
                try? await Task.sleep(nanoseconds: 560_000_000)
                withAnimation(Motion.press) { torn = true }
            }
    }
}

private extension Shop.Item { var isSticker: Bool { if case .sticker = self { true } else { false } } }
