import SwiftUI

/// La Boutique, une vitrine : un bon à présenter, la série du mois en grand, puis ce que mes woffees permettent. Le solde est dans la barre du haut.
struct ShopView: View {
    @ObservedObject var model: ShopModel
    let active: Bool
    let toTop: Int
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var still
    private static let topID = "haut"

    var body: some View {
        ScrollViewReader { proxy in
            PageScroll(active: active, read: model.follow) {
                if let shop = model.shop {
                    TimelineView(.everyMinute) { tick in page(shop, now: Clock.now(tick.date)) }.id(Self.topID)
                } else if model.failed {
                    StateMessage(title: "Pas de réponse du site", text: "Rien n’est perdu. Vérifie ta connexion, puis réessaie.", drawing: "Pluie") { Button("Réessayer") { model.retry() }.buttonStyle(ActStyle()) }.padding(.vertical, T.s4)
                } else { ShopShape() }
            }
            .onChange(of: toTop) { _ in guard active else { return }; if still { proxy.scrollTo(Self.topID, anchor: .top) } else { withAnimation(Motion.morph) { proxy.scrollTo(Self.topID, anchor: .top) } } }
            #if DEBUG
            .onChange(of: router.anchor) { step in guard active, let step, step.hasPrefix("boutique:") else { return }; proxy.scrollTo(String(step.dropFirst(9)), anchor: .top); router.anchor = nil }
            #endif
        }
    }

    private func page(_ shop: Shop, now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s6) {
            if model.failed { OfflineBanner(text: "Le site ne répond pas. Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
            if shop.signedIn {
                mine(shop, now: now).background(ScrollKeeper())
                if let serie = shop.sections.first { Vitrine(section: serie, now: now).id(serie.id) }
            } else { guest; ForEach(shop.sections) { shelf($0, shop, now: now) } }
            if !shop.offers.isEmpty {
                VStack(alignment: .leading, spacing: T.s2) {
                    heading("Offres", "Un bon à utiliser dans un café partenaire.")
                    VStack(spacing: 0) { ForEach(shop.offers, id: \.id) { OfferRow(offer: $0, photo: router.store.cafe($0.cafe.route), now: now) } }
                }
                .id("offres")
            }
            if shop.signedIn { ForEach(shop.sections.dropFirst()) { shelf($0, shop, now: now) } }
            earn(shop).id("gagner")
        }
    }

    private func shelf(_ section: Shop.Section, _ shop: Shop, now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            heading(section.title, section.intro)
            StickerGrid(items: section.items, guest: !shop.signedIn, now: now)
        }
        .id(section.id)
    }

    private func heading(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: T.s1) {
            SectionTitle(text: title)
            Text(note).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var guest: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            Text("Tes visites rapportent des woffees. Connecte-toi pour les échanger.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            Button("Me connecter") { Haptic.action(); router.signIn() }.buttonStyle(SmallAct(main: true))
        }
    }

    @ViewBuilder private func mine(_ shop: Shop, now: Date) -> some View {
        let today = Heure.key(now), usable = shop.usable(on: today).count
        VStack(alignment: .leading, spacing: T.s1) {
            if let bon = shop.next(on: today) {
                SmallTicket(title: bon.title, detail: "\(bon.cafe.name)\n\(bon.said(now: now))", bon: bon.id, main: true) { router.nav.push(.shop(.bon(bon.id))) }
            }
            if !shop.bons.isEmpty {
                Button { router.nav.push(.shop(.bons)) } label: { NavRow(title: "Tous mes bons", value: usable > 1 ? "\(usable) à utiliser" : nil) }.buttonStyle(PressStyle())
            }
        }
    }

    private func earn(_ shop: Shop) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            SectionTitle(text: "Gagner des woffees")
            VStack(spacing: 0) {
                ForEach(Array(shop.rules.enumerated()), id: \.offset) { _, rule in
                    HStack(alignment: .firstTextBaseline, spacing: T.s3) {
                        Text(rule.label).font(.body).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        Text(Releve.signed(rule.woffees)).font(.body.bold().monospacedDigit())
                    }
                    .foregroundStyle(T.cobalt).padding(.vertical, T.s3).overlay(alignment: .bottom) { Hairline() }
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(rule.label) : \(Releve.said(rule.woffees))")
                }
            }
            Text(shop.rulesNote).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.top, T.s1)
        }
    }
}

/// La Boutique avant sa première réponse : sa forme, sans rien inventer.
private struct ShopShape: View {
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        PageShape(label: "Chargement de la Boutique") {
            NavRow(title: "Tous mes bons", leads: false)
            SectionTitle(text: "Série du mois").padding(.top, T.s4)
            HStack(spacing: T.s4) {
                ForEach(0..<(size.isAccessibilitySize ? 1 : 2), id: \.self) { _ in
                    VStack(spacing: T.s2) { Circle().fill(T.paperLo).frame(width: 140, height: 140); Text("Sticker").font(.footnote) }
                }
            }
            SectionTitle(text: "Offres").padding(.top, T.s4)
            ForEach(0..<3, id: \.self) { _ in NavRow(title: "Une offre", detail: "Le café partenaire", leads: false) }
        }
    }
}

/// La série du mois, sur un bandeau Cobalt bord à bord : ses stickers en grand, ceux qu'on peut s'offrir d'abord.
private struct Vitrine: View {
    /// Deux stickers et le bord franc du troisième : ça se fait glisser, et ça se voit.
    private var side: CGFloat { max(96, (wide - T.s4) / 2.4 - T.s4) }
    @State private var wide: CGFloat = 393
    let section: Shop.Section
    let now: Date
    /// L'ordre se fixe à l'arrivée : un sticker qu'on vient d'échanger garde sa place.
    @State private var order: [String] = []
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            VStack(alignment: .leading, spacing: T.s1) {
                PosterText(text: section.title, font: .poster).accessibilityAddTraits(.isHeader)
                Text(section.intro).font(.subheadline)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: T.s1) {
                    ForEach(section.items.sorted { (order.firstIndex(of: $0.id) ?? .max) < (order.firstIndex(of: $1.id) ?? .max) }, id: \.id) { piece($0).modifier(Drift()) }
                }
                .modifier(Stops()).padding(.vertical, T.s2) // la place de l'ombre
            }
            .modifier(Snap())
        }
        .foregroundStyle(T.crema).padding(.top, T.s5).padding(.bottom, T.s4)
        .background { GeometryReader { g in T.cobalt.onAppear { wide = g.size.width }.onChange(of: g.size.width) { wide = $0 } } }.padding(.horizontal, -T.s4)
        .onAppear { sort() }.onChange(of: section.items.map(\.id)) { _ in sort() }
    }
    private func sort() { if Set(order) != Set(section.items.map(\.id)) { order = Shop.window(section.items) } }

    private func piece(_ s: Shop.Sticker) -> some View {
        let item = Shop.Item.sticker(s), said = item.short(now: now)
        return Button { Haptic.choice(); router.sheet = .exchange(s.id) } label: {
            VStack(spacing: T.s2) {
                StickerArt(path: s.art, side: side, won: s.state != .locked).rotationEffect(.degrees(s.state == .owned ? Cachet.tilt(sticker: s.id) : 0)).modifier(Vinyl())
                Text(s.name).font(.headline)
                ViewThatFits(in: .horizontal) { // le prix et ce qui manque sur une ligne : la rangée garde une seule hauteur
                    HStack(spacing: T.s1) { facts(s, said) }.lineLimit(1).fixedSize()
                    VStack(spacing: T.s1) { facts(s, said) }
                }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).foregroundStyle(T.crema)
            .frame(width: size.isAccessibilitySize ? min(270, wide * 0.7) : side + T.s3).contentShape(Rectangle())
        }
        .buttonStyle(PeelStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel([s.name, s.state == .owned ? nil : Releve.said(s.price), item.why(now: now)].compactMap { $0 }.joined(separator: ", "))
    }

    @ViewBuilder private func facts(_ s: Shop.Sticker, _ said: String?) -> some View {
        if s.state != .owned { Price(woffees: s.price, ready: s.state == .available, onCobalt: true) }
        if let said { Text(said).font(.footnote.weight(.semibold)) }
    }

    /// On s'arrête sur un sticker, jamais entre deux (iOS 17).
    private struct Snap: ViewModifier { func body(content: Content) -> some View { if #available(iOS 17.0, *) { content.scrollTargetBehavior(.viewAligned).contentMargins(.horizontal, T.s4, for: .scrollContent) } else { content } } }
    private struct Stops: ViewModifier { func body(content: Content) -> some View { if #available(iOS 17.0, *) { content.scrollTargetLayout() } else { content.padding(.horizontal, T.s4) } } }
    /// Au bord, un sticker penche à peine ; il se redresse en arrivant.
    private struct Drift: ViewModifier {
        @Environment(\.accessibilityReduceMotion) private var still
        func body(content: Content) -> some View {
            if #available(iOS 17.0, *), !still { content.scrollTransition(axis: .horizontal) { view, phase in view.rotationEffect(.degrees(phase.value * 5)).scaleEffect(1 - abs(phase.value) * 0.06) } } else { content }
        }
    }
}

/// Un bon à utiliser : le ticket ouvre son détail, « Présenter » le tend au comptoir.
struct BonTicket: View {
    let bon: Shop.Bon
    let now: Date
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        TicketCard {
            Button { Haptic.choice(); router.nav.push(.shop(.bon(bon.id))) } label: {
                HStack(spacing: T.s3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(bon.title).font(.title3.bold())
                        Text(bon.cafe.name).font(.subheadline)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.footnote.bold())
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(bon.title), \(bon.cafe.name). \(bon.said(now: now))").accessibilityHint("Affiche le bon et ses conditions")
        } stub: {
            let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
            layout {
                Text(bon.said(now: now)).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
                PresentButton(bon: bon.id, title: bon.title, main: true)
            }
        }
        .foregroundStyle(T.cobalt)
    }
}

/// Les stickers à échanger, trois par rangée, la dernière centrée.
private struct StickerGrid: View {
    let items: [Shop.Sticker]
    /// Sans compte, rien n'est encore hors de portée : tout reste en couleur.
    let guest: Bool
    let now: Date
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        Rangs(columns: big ? 1 : 3, gap: T.s2, rowGap: T.s5) {
            ForEach(items, id: \.id) { s in
                let item = Shop.Item.sticker(s), why = item.why(now: now)
                Button { Haptic.choice(); router.sheet = .exchange(s.id) } label: {
                    VStack(spacing: T.s1) {
                        StickerArt(path: s.art, side: big ? 140 : 92, won: guest || s.state != .locked).rotationEffect(.degrees(s.state == .owned ? Cachet.tilt(sticker: s.id) : 0)).modifier(Vinyl())
                        Text(s.name).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        if s.state != .owned { Price(woffees: s.price, ready: s.state == .available) }
                        if !guest, let said = item.short(now: now) { Text(said).font(.footnote).foregroundStyle(T.muted) }
                    }
                    .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap).contentShape(Rectangle())
                }
                .buttonStyle(PeelStyle())
                .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
                .accessibilityLabel([s.name, s.state == .owned ? nil : Releve.said(s.price), why].compactMap { $0 }.joined(separator: ", "))
            }
        }
    }
}

/// Une offre : le café d'abord par sa photo, ce qu'on y gagne, le prix.
private struct OfferRow: View {
    let offer: Shop.Offer
    /// Le café du guide, s'il y est.
    let photo: Cafe?
    let now: Date
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        // Rien à échanger pour l'instant : l'état se dit en mots, à la place d'un prix qui n'engage plus à rien. Il reste dans la feuille.
        let note = Shop.note(offer, now: now), big = size.isAccessibilitySize, gone = ![.available, .missing, .guest].contains(offer.state)
        Button { Haptic.choice(); router.sheet = .exchange(offer.id) } label: {
            let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
            layout {
                if !big { RemoteImage(url: Site.media(photo?.photo?.thumb ?? photo?.photo?.url)).frame(width: 64, height: 64) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.title).font(.body.bold())
                    Text(offer.cafe.name).font(.subheadline)
                    if let note { Text(note).font(gone ? .subheadline.bold() : .subheadline).foregroundStyle(gone ? T.cobalt : T.muted) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if !gone { Price(woffees: offer.price, ready: offer.state == .available) }
            }
            .foregroundStyle(T.cobalt).padding(.vertical, T.s3).contentShape(Rectangle()).overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel([offer.title, offer.cafe.name, Releve.said(offer.price), note].compactMap { $0 }.joined(separator: ", "))
    }
}

/// Mes bons : à utiliser, puis utilisés ou expirés.
struct BonsView: View {
    @ObservedObject var model: ShopModel
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        PageFrame(title: "Mes bons", active: active, read: model.follow) {
            if router.signedIn == false || model.shop?.signedIn == false {
                StateMessage(title: "Ton passeport t’attend", text: "Connecte-toi pour retrouver tes bons.") { Button("Me connecter") { Haptic.action(); router.signIn() }.buttonStyle(ActStyle(main: true)) }.padding(.vertical, T.s4)
            } else if let shop = model.shop {
                if model.unsure { Text("On n’a pas pu vérifier ton dernier échange. S’il a abouti, ton bon est ici\u{00A0}: regarde avant d’en refaire un.").font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                TimelineView(.everyMinute) { tick in list(shop, now: Clock.now(tick.date)) }
            } else if model.failed {
                StateMessage(title: "Pas de réponse du site", text: "Tes bons sont toujours à toi. Vérifie ta connexion, puis réessaie.", drawing: "Pluie") { Button("Réessayer") { model.retry() }.buttonStyle(ActStyle()) }.padding(.vertical, T.s4)
            } else { Waiting(label: "Chargement de tes bons").frame(height: 160) }
        }
        .onDisappear { model.unsure = false }
    }

    private func list(_ shop: Shop, now: Date) -> some View {
        let today = Heure.key(now), usable = shop.usable(on: today), past = shop.past(on: today)
        return VStack(alignment: .leading, spacing: T.s6) {
            if model.failed { OfflineBanner(text: "Le site ne répond pas. Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
            if usable.isEmpty {
                StateMessage(title: "Aucun bon à utiliser", text: "Échange tes woffees contre un café, une remise ou une douceur chez nos partenaires.", drawing: past.isEmpty ? "Vide" : nil) { Button("Voir les offres") { router.shopHome() }.buttonStyle(ActStyle()) }.padding(.vertical, T.s4)
            } else {
                VStack(alignment: .leading, spacing: T.s3) { SectionTitle(text: "À utiliser"); ForEach(usable) { BonTicket(bon: $0, now: now) } }
            }
            if !past.isEmpty {
                VStack(alignment: .leading, spacing: T.s1) {
                    SectionTitle(text: "Utilisés ou expirés")
                    ForEach(past) { bon in Button { router.nav.push(.shop(.bon(bon.id))) } label: { NavRow(title: bon.title, detail: "\(bon.cafe.name) · \(bon.said(now: now))") }.buttonStyle(PressStyle()) }
                }
            }
        }
    }
}
