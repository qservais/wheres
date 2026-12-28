import SwiftUI

/// La Boutique : ce que j'ai à utiliser, puis ce que mes woffees permettent. Le solde est dans la barre du haut.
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
            if shop.signedIn { mine(shop, now: now).background(ScrollKeeper()) } else { guest }
            ForEach(shop.sections) { section in
                VStack(alignment: .leading, spacing: T.s4) {
                    heading(section.title, section.intro)
                    StickerGrid(items: section.items, guest: !shop.signedIn, now: now)
                }
                .id(section.id)
            }
            if !shop.offers.isEmpty {
                VStack(alignment: .leading, spacing: T.s2) {
                    heading("Offres", "Un bon à utiliser dans un café partenaire.")
                    VStack(spacing: 0) { ForEach(shop.offers, id: \.id) { OfferRow(offer: $0, photo: router.store.cafe($0.cafe.route), now: now) } }
                }
                .id("offres")
            }
            earn(shop).id("gagner")
        }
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
        let usable = shop.usable(on: Heure.key(now))
        VStack(alignment: .leading, spacing: T.s3) {
            if !usable.isEmpty {
                SectionTitle(text: "À utiliser")
                ForEach(usable.prefix(3)) { BonTicket(bon: $0, now: now) }
            }
            if !shop.bons.isEmpty {
                Button { router.nav.push(.shop(.bons)) } label: { NavRow(title: "Tous mes bons", value: "\(shop.bons.count)") }.buttonStyle(PressStyle())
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
            SectionTitle(text: "Stickers")
            Rangs(columns: size.isAccessibilitySize ? 1 : 3, gap: T.s2, rowGap: T.s5) {
                ForEach(0..<6, id: \.self) { _ in
                    VStack(spacing: T.s2) { Circle().fill(T.paperLo).frame(width: 92, height: 92); Text("Sticker").font(.footnote) }.frame(maxWidth: .infinity)
                }
            }
            SectionTitle(text: "Offres").padding(.top, T.s4)
            ForEach(0..<3, id: \.self) { _ in NavRow(title: "Une offre", detail: "Le café partenaire", leads: false) }
        }
    }
}

/// Un bon à utiliser : le ticket entier l'ouvre.
struct BonTicket: View {
    let bon: Shop.Bon
    let now: Date
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Button { Haptic.action(); router.nav.push(.shop(.bon(bon.id))) } label: {
            TicketCard {
                VStack(alignment: .leading, spacing: 2) {
                    Text(bon.title).font(.title3.bold())
                    Text(bon.cafe.name).font(.subheadline)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            } stub: {
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
                layout {
                    Text(bon.said(now: now)).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Text("Présenter").font(.subheadline.bold()).padding(.horizontal, T.s4).frame(minHeight: 36).background(Capsule().fill(T.miel))
                }
            }
            .foregroundStyle(T.cobalt)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(bon.title), \(bon.cafe.name). \(bon.said(now: now))").accessibilityHint("Présente le bon, avec son code")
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
                let why = Shop.Item.sticker(s).why(now: now)
                Button { Haptic.choice(); router.sheet = .exchange(s.id) } label: {
                    VStack(spacing: T.s1) {
                        StickerArt(path: s.art, side: big ? 140 : 92, won: guest || s.state != .locked).rotationEffect(.degrees(s.state == .owned ? Cachet.tilt(sticker: s.id) : 0))
                        Text(s.name).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        if s.state == .owned { Text("Obtenu").font(.footnote).foregroundStyle(T.muted).padding(.vertical, T.s1) } else { Price(woffees: s.price, ready: s.state == .available) }
                    }
                    .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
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
        let note = Shop.note(offer, now: now), big = size.isAccessibilitySize
        Button { Haptic.choice(); router.sheet = .exchange(offer.id) } label: {
            let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
            layout {
                if !big { RemoteImage(url: Site.media(photo?.photo?.thumb ?? photo?.photo?.url)).frame(width: 64, height: 64) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.title).font(.body.bold())
                    Text(offer.cafe.name).font(.subheadline)
                    if let note { Text(note).font(.subheadline).foregroundStyle(T.muted) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Price(woffees: offer.price, ready: offer.state == .available)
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
