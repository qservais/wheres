import SwiftUI

/// La Boutique : ce que j'ai à dépenser, en énorme ; un bon à présenter ; la série du mois en grand ; les coupons des cafés partenaires ; puis les stickers.
struct ShopView: View {
    @ObservedObject var model: ShopModel
    let active: Bool
    let toTop: Int
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var online = AppRouter.shared.dock.online
    /// L'affiche a défilé : le solde passe dans la capsule du haut. Jamais les deux à la fois.
    @State private var past = false
    private static let topID = "haut"
    private var lost: Bool { model.shop == nil && model.failed }
    private var tone: Tone { lost ? LostScene.tone(online) : .miel }

    var body: some View {
        ScrollViewReader { proxy in
            PageScroll(active: active, lazy: false, read: model.follow) {
                VStack(alignment: .leading, spacing: 0) {
                    if lost { LostScene(kept: "Rien n’est perdu.", online: online) { model.retry() } } else { head; rest }
                }
                .modifier(EdgeToEdge(tone: tone)).id(Self.topID)
            }
            .onChange(of: toTop) { _ in guard active else { return }; if still { proxy.scrollTo(Self.topID, anchor: .top) } else { withAnimation(Motion.morph) { proxy.scrollTo(Self.topID, anchor: .top) } } }
            #if DEBUG
            .onChange(of: router.anchor) { step in guard active, let step, step.hasPrefix("boutique:") else { return }; proxy.scrollTo(String(step.dropFirst(9)), anchor: .top); router.anchor = nil }
            #endif
        }
        .onReceive(AppRouter.shared.dock.$online) { online = $0 }
        .screenTop(back: nil, title: "Boutique", tone: tone, plate: .never) {
            if past, !lost, let woffees = router.woffees { Pocket(woffees: woffees).transition(.unveil(.trailing)) }
            RootActions()
        }
    }

    /// La tête est la même avant, pendant et après la lecture : son titre ne se pose qu'une fois.
    private var head: some View {
        ShopHead(guest: model.shop.map { !$0.signedIn } ?? (router.signedIn == false), woffees: router.woffees, active: active, passport: router.passport)
            .topTitle()
            .background {
                GeometryReader { g in
                    let gone = g.frame(in: .global).maxY < 120
                    Color.clear.onAppear { past = gone }.onChange(of: gone) { now in withAnimation(still ? nil : Motion.change) { past = now } }
                }
                .accessibilityHidden(true)
            }
            .zIndex(1) // la mascotte passe la couture
    }

    @ViewBuilder private var rest: some View {
        if let shop = model.shop { TimelineView(.everyMinute) { tick in page(shop, now: Clock.now(tick.date)) } } else { ShopShape() }
    }

    private func page(_ shop: Shop, now: Date) -> some View {
        VStack(alignment: .leading, spacing: -RubriqueLap.lap) {
            mine(shop, now: now).background(ScrollKeeper())
            if let serie = shop.sections.first { SerieScene(section: serie, guest: !shop.signedIn, now: now).id(serie.id) }
            if !shop.signedIn { shelves(shop, now: now) }
            if !shop.offers.isEmpty { offers(shop, now: now).id("offres") }
            if shop.signedIn { shelves(shop, now: now) }
            Earn(rules: shop.rules, note: shop.rulesNote).id("gagner")
        }
    }

    /// Entre l'affiche et la série : un bon à présenter, s'il y en a un.
    private func mine(_ shop: Shop, now: Date) -> some View {
        let today = Heure.key(now), usable = shop.usable(on: today).count, some = shop.signedIn && !shop.bons.isEmpty
        return VStack(alignment: .leading, spacing: T.s3) {
            if model.failed { OfflineBanner(text: "\(Trouble.now.title). Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
            if shop.signedIn, let bon = shop.next(on: today) {
                SmallTicket(title: bon.title, detail: "\(bon.cafe.name)\n\(bon.said(now: now))", bon: bon.id, tilt: -1.2) { router.nav.push(.shop(.bon(bon.id))) }
            }
            if some {
                Button { router.nav.push(.shop(.bons)) } label: { NavRow(title: "Tous mes bons", value: usable > 1 ? "\(usable) à utiliser" : nil, line: false) }.buttonStyle(PressStyle())
            }
        }
        .padding(.horizontal, T.s4).padding(.top, some || model.failed ? T.s6 : 0).padding(.bottom, RubriqueLap.lap + (some ? 0 : T.s3))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func offers(_ shop: Shop, now: Date) -> some View {
        Rubrique(title: "Offres", tone: .praline, tilt: 1.5, note: "Un bon à utiliser dans un café partenaire.") {
            VStack(spacing: T.s6) {
                ForEach(Array(shop.offers.enumerated()), id: \.element.id) { n, offer in Coupon(offer: offer, cafe: router.store.cafe(offer.cafe.route), now: now, tilt: n == 0 ? -1.2 : 0) }
            }
            .padding(.horizontal, T.s4).padding(.top, T.s2)
        }
    }

    @ViewBuilder private func shelves(_ shop: Shop, now: Date) -> some View {
        ForEach(shop.sections.dropFirst()) { section in
            Rubrique(title: section.title, tone: .crema, note: section.intro) { StickerWall(items: section.items, guest: !shop.signedIn, now: now) }.id(section.id)
        }
    }
}

// MARK: La tête

/// L'affiche Miel : le nom, ce que j'ai à dépenser, et le grain qui fête ça.
private struct ShopHead: View {
    let guest: Bool
    let woffees: Int?
    let active: Bool
    let passport: PassportModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    /// Sans compte, la phrase passe au-dessus du grain : il se fait plus petit.
    private var side: CGFloat { guest ? min(132, UIScreen.main.bounds.width * 0.34) : min(158, UIScreen.main.bounds.width * 0.38) }
    var body: some View {
        Affiche(tone: .miel, title: "Boutique", lines: 1...1, pose: .celebrate, side: side) {
            if guest { welcome } else if let woffees { Solde(woffees: woffees, active: active, passport: passport) } else { waiting }
        }
    }
    private var welcome: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            Text("Tes visites rapportent des woffees, les points de la maison. Connecte\u{2011}toi pour les échanger.").font(.body.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, size.isAccessibilitySize ? 0 : -(side + T.s2 * 2)) // toute la largeur : la place du grain et ses deux écarts (Affiche)
            Button("Me connecter") { Haptic.action(); router.signIn() }.buttonStyle(ActStyle(main: true, on: .miel))
                .frame(minHeight: size.isAccessibilitySize ? nil : side * 0.84 - T.s4) // aussi haut que le grain à côté : il ne touche pas la phrase
        }
    }
    /// Pas de zéro en attendant : la place du nombre.
    private var waiting: some View {
        VStack(alignment: .leading, spacing: T.s3) { EmptyLine(width: 168, height: 62, tone: .miel); EmptyLine(width: 120, tone: .miel) }.padding(.top, T.s2)
    }
}

/// Le solde. Il compte d'un montant à l'autre quand il change vraiment, sous les yeux : gagné ailleurs, il part de ce qu'on avait vu ici. Il suit
/// l'échange dès la réponse, même derrière sa feuille : les deux disent le même nombre.
private struct Solde: View {
    let woffees: Int
    let active: Bool
    @ObservedObject var passport: PassportModel
    @State private var seen: Int?
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var still
    private var clear: Bool { active && !passport.revealing && passport.reveal.queue.isEmpty }

    var body: some View {
        Button { router.open(.woffees) } label: {
            VStack(alignment: .leading, spacing: T.s3) {
                BigCount(n: Double(seen ?? woffees), size: BigCount.size(for: woffees))
                Text(woffees < 2 ? "woffee à dépenser" : "woffees à dépenser").font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading).foregroundStyle(T.espresso).padding(.top, T.s2).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(Releve.said(woffees)).accessibilityHint("Ouvre ton portefeuille")
        .onAppear { if clear { seen = woffees } }
        .onChange(of: [clear ? 1 : 0, woffees]) { now in if now[0] == 1 { withAnimation(still ? nil : Motion.land) { seen = now[1] } } } // `now` : la fermeture garde les anciennes valeurs
    }
}

/// Le solde en petit, dans la capsule du haut, une fois l'affiche passée.
private struct Pocket: View {
    let woffees: Int
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Button { router.open(.woffees) } label: {
            // Il change sous les yeux (un échange, un gain) : ses chiffres roulent, comme ceux de la capsule du Passeport.
            HStack(spacing: T.s1) { KitIcon(.bean, size: 18); Text("\(woffees)").font(.subheadline.bold().monospacedDigit()).contentTransition(still ? .identity : .numericText()).animation(still ? nil : Motion.change, value: woffees) }
                .foregroundStyle(T.cobalt).padding(.leading, T.s3).padding(.trailing, T.s1).frame(minWidth: T.tap, minHeight: T.tap).contentShape(Rectangle())
        }
        .accessibilityLabel(Releve.said(woffees)).accessibilityHint("Ouvre ton portefeuille")
    }
}

/// La Boutique avant sa première réponse : sa forme, sans rien inventer.
private struct ShopShape: View {
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: -RubriqueLap.lap) {
            Color.clear.frame(height: RubriqueLap.lap + T.s3)
            Rubrique(title: "Série du mois", tone: .cobalt) {
                VStack(alignment: .leading, spacing: T.s4) { // la même forme que la série : sa phrase, puis une rangée
                    VStack(alignment: .leading, spacing: T.s2) { EmptyLine(width: 300, tone: .cobalt); EmptyLine(width: 220, tone: .cobalt) }
                    HStack(alignment: .top, spacing: T.s3) {
                        VStack(alignment: .leading, spacing: T.s3) { EmptyLine(width: 140, height: 34, tone: .cobalt); EmptyLine(width: 76, height: 26, tone: .cobalt) }.padding(.top, T.s2).frame(maxWidth: .infinity, alignment: .leading)
                        if !size.isAccessibilitySize { EmptySlot(.round, tone: .cobalt).frame(width: 172, height: 172) }
                    }
                }
                .padding(.horizontal, T.s4)
            }
            Rubrique(title: "Offres", tone: .praline, tilt: 1.5) {
                VStack(spacing: T.s5) { ForEach(0..<2, id: \.self) { _ in EmptySlot(.rect, tone: .praline).frame(height: 168) } }.padding(.horizontal, T.s4)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Chargement de la Boutique")
    }
}

// MARK: La série du mois

/// Un sticker en vedette, entier, et les autres en rangée dessous. L'ordre : ceux qu'on peut s'offrir d'abord.
private struct SerieScene: View {
    let section: Shop.Section
    let guest: Bool
    let now: Date
    /// L'ordre se fixe à l'arrivée : un sticker qu'on vient d'échanger garde sa place.
    @State private var order: [String] = []
    /// La largeur de l'écran, jamais celle de la vue : son contenu en dépend, et se mesurer soi-même la redessinait sans fin.
    private let wide = UIScreen.main.bounds.width
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    private var items: [Shop.Sticker] {
        let order = self.order.isEmpty ? Shop.window(section.items) : self.order
        return section.items.sorted { (order.firstIndex(of: $0.id) ?? .max) < (order.firstIndex(of: $1.id) ?? .max) }
    }
    /// Trois stickers et le bord franc du suivant : ça se fait glisser, et ça se voit.
    private var side: CGFloat { max(92, (wide - T.s4) / 3.3 - T.s3) }
    /// Le côté de la vedette : un peu moins de la moitié de l'écran, son nom et son prix tiennent à côté.
    private var star: CGFloat { stacked ? min(236, wide * 0.6) : min(200, wide * 0.46) }
    /// En très grand texte ou sur un écran étroit, la vedette passe au-dessus de son nom.
    private var stacked: Bool { size.isAccessibilitySize || wide < 340 }

    var body: some View {
        let items = self.items
        Rubrique(title: section.title, tone: .cobalt, note: section.intro, whole: true) {
            VStack(alignment: .leading, spacing: T.s5) {
                // Avec un bon à présenter au-dessus, la vedette tombait aux deux tiers sous la barre, son nom coupé : elle tient entière au premier
                // écran, ou elle commence dessous.
                if let first = items.first { lead(first).wholeAboveDock() }
                if items.count > 1 { row(Array(items.dropFirst())) }
            }
            .foregroundStyle(T.crema)
        }
        .onAppear { sort() }.onChange(of: section.items.map(\.id)) { _ in sort() }
    }
    private func sort() { if Set(order) != Set(section.items.map(\.id)) { order = Shop.window(section.items) } }

    /// La vedette : la phrase de la série court au-dessus, sur toute la largeur (`Rubrique.note`) ; ici, une seule rangée, le nom et le prix puis le dessin.
    /// Calés en haut : au premier écran, le prix se lit au-dessus de la barre, et c'est le bas du dessin qui passe dessous.
    private func lead(_ s: Shop.Sticker) -> some View {
        button(s) {
            VStack(alignment: .leading, spacing: T.s3) {
                if stacked {
                    ShopSticker(sticker: s, side: star, guest: guest, leans: true).frame(maxWidth: .infinity)
                    named(s)
                } else {
                    HStack(alignment: .top, spacing: T.s3) {
                        named(s).padding(.top, T.s2).frame(maxWidth: .infinity, alignment: .leading)
                        ShopSticker(sticker: s, side: star, guest: guest, leans: true)
                    }
                }
                if let line = s.line { Text(line).font(.subheadline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, T.s4)
    }
    /// Le nom en affiche, le prix juste dessous, et ce qui manque à côté.
    private func named(_ s: Shop.Sticker) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            PosterFit(stacked ? s.name : CouponTitle.cut(s.name, at: 10), tone: .cobalt, cap: 44, lines: 1...2, slams: false)
            VStack(alignment: .leading, spacing: T.s1) { facts(s) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ items: [Shop.Sticker]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: T.s3) { ForEach(items, id: \.id) { piece($0).modifier(Drift()) } }
                .modifier(Stops()).padding(.vertical, T.s2) // la place du sticker qui se soulève
        }
        .modifier(Snap())
    }
    private func piece(_ s: Shop.Sticker) -> some View {
        button(s) {
            VStack(spacing: T.s2) {
                ShopSticker(sticker: s, side: side, guest: guest).frame(height: side * 1.12)
                Text(s.name).font(.subheadline.weight(.semibold))
                VStack(spacing: 2) { facts(s) }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(width: size.isAccessibilitySize ? min(270, wide * 0.7) : side + T.s2)
        }
    }

    private func button<L: View>(_ s: Shop.Sticker, @ViewBuilder _ label: () -> L) -> some View {
        Button { Haptic.choice(); router.show(.exchange(s.id)) } label: { label().foregroundStyle(T.crema).contentShape(Rectangle()) }
            .buttonStyle(PeelStyle())
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel([s.name, s.state == .owned ? nil : Releve.said(s.price), Shop.Item.sticker(s).why(now: now)].compactMap { $0 }.joined(separator: ", "))
    }
    @ViewBuilder private func facts(_ s: Shop.Sticker) -> some View {
        if s.state != .owned { Price(woffees: s.price, ready: s.state == .available, onCobalt: true) }
        if let said = Shop.Item.sticker(s).short(now: now) { Text(said).font(.footnote.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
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

// MARK: Les offres

/// Une offre est un vrai coupon : ce qu'on y gagne en énorme, le café, son sticker qui dépasse du papier ; au talon, le prix. Tout le coupon se touche.
private struct Coupon: View {
    let offer: Shop.Offer
    /// Le café du guide, s'il y est.
    let cafe: Cafe?
    let now: Date
    let tilt: Double
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    private var big: Bool { size.isAccessibilitySize }
    /// Sinon l'état se dit en mots, à la place du bouton.
    private var ready: Bool { offer.state == .available || offer.state == .guest }

    var body: some View {
        let note = Shop.note(offer, now: now)
        Button { Haptic.choice(); router.show(.exchange(offer.id)) } label: {
            TicketCard(side: .trailing, paper: T.miel, notch: 10) { face(ready ? note : nil) } stub: { talon(ready ? nil : note) }
                .foregroundStyle(T.cobalt).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .rotationEffect(.degrees(big ? 0 : tilt))
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel([offer.title, offer.cafe.name, Releve.said(offer.price), note].compactMap { $0 }.joined(separator: ", "))
    }

    private func face(_ until: String?) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if let cut = CouponTitle.split(offer.title) { worth(cut.value, cut.rest, until) } else { whole(until) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
    /// « -5% » seul et très grand, le sticker du café à cheval sur le bord du haut.
    @ViewBuilder private func worth(_ value: String, _ rest: String, _ until: String?) -> some View {
        HStack(alignment: .top, spacing: T.s1) {
            PosterFit(value, tone: .miel, cap: 54, lines: 1...1, slams: false).frame(maxWidth: .infinity, alignment: .leading)
            if !big { picture(over: true) }
        }
        if !rest.isEmpty { PosterText(text: rest, font: .section) }
        place(until)
    }
    /// Pas de valeur à détacher : le titre prend toute la largeur ; dessous, le sticker ou la photo, et le café à côté.
    @ViewBuilder private func whole(_ until: String?) -> some View {
        PosterFit(CouponTitle.cut(offer.title), tone: .miel, cap: big ? 48 : 38, slams: false)
        HStack(spacing: T.s3) {
            if !big { picture(over: false) }
            place(until).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, T.s1)
    }
    private func place(_ until: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(offer.cafe.name).font(.body.weight(.semibold))
            if let until { Text(until).font(.footnote) }
        }
    }
    /// Le sticker du café (`over` : il dépasse du coupon) ; à défaut, sa photo, bords nets.
    @ViewBuilder private func picture(over: Bool) -> some View {
        if let gift = offer.sticker, gift.art != nil {
            StickerView(art: gift.art, id: "partenaire-\(offer.id)", side: over ? 92 : 78).padding(.top, over ? -T.s6 : 0).padding(.trailing, over ? -T.s3 : 0)
        } else {
            PrintedPhoto(cafe?.photo, key: offer.cafe.slug, width: 320, ratio: PhotoFrame.portrait).frame(width: over ? 78 : 64)
        }
    }

    private func talon(_ why: String?) -> some View {
        VStack(alignment: big ? .leading : .center, spacing: T.s2) {
            VStack(alignment: big ? .leading : .center, spacing: -T.s2) { // la police garde de l'air sous ses chiffres
                Text(tight: String(offer.price), size: DesignTokens.fsPoster).font(.poster).lineLimit(1).minimumScaleFactor(0.6)
                Text(offer.price < 2 ? "woffee" : "woffees").font(.subheadline.weight(.semibold))
            }
            if ready { TicketKey(look: .cobalt) { Text("Échanger").lineLimit(1).minimumScaleFactor(0.65) } }
            else if let why { Text(size > .xLarge ? why.replacingOccurrences(of: "\u{00A0}", with: " ") : why).font(.footnote.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
        }
        .multilineTextAlignment(big ? .leading : .center).frame(width: big ? nil : 98).frame(maxWidth: big ? .infinity : nil, maxHeight: .infinity, alignment: big ? .leading : .center)
    }
}

/// La valeur d'un coupon, lue dans son titre et nulle part ailleurs : « -5% sur ta commande » donne « -5% ». nil : rien à détacher.
enum CouponTitle {
    static func split(_ title: String) -> (value: String, rest: String)? {
        let words = title.split(separator: " ", maxSplits: 1).map(String.init)
        guard let value = words.first, value.contains(where: \.isNumber), value.contains("%") || value.contains("€") else { return nil }
        return (value, words.count > 1 ? words[1] : "")
    }
    /// La coupe d'un titre, fixée par ses mots et non par sa largeur : « Un espresso / offert ». Choisie par `PosterFit`, elle changeait pour un tiers
    /// de point : deux lignes comptées, trois dessinées, et la page se remesurait. Un petit mot reste avec celui qui le suit.
    static func cut(_ title: String, at room: Int = 12) -> String {
        var groups: [String] = [], held = ""
        for word in title.split(whereSeparator: \.isWhitespace) {
            held += held.isEmpty ? String(word) : " \(word)"
            if word.count > 3 { groups.append(held); held = "" }
        }
        if !held.isEmpty { if let last = groups.last { groups[groups.count - 1] = "\(last) \(held)" } else { groups = [held] } }
        var rows: [String] = []
        for group in groups {
            if let last = rows.last, last.count + 1 + group.count <= room { rows[rows.count - 1] = "\(last) \(group)" } else { rows.append(group) }
        }
        return rows.count > 1 ? rows.joined(separator: "\n") : rows.joined().replacingOccurrences(of: " ", with: "\u{00A0}")
    }
}

// MARK: Les stickers

/// Les stickers à échanger, deux par deux, séparés par une croix d'encre ouverte, comme une planche avant la coupe. Le dernier, seul, prend toute la largeur.
/// Le grain replié se pose au milieu de l'écran : de part et d'autre de la croix, une gouttière large comme lui, où aucun nom ni aucun prix ne s'écrit.
private struct StickerWall: View {
    let items: [Shop.Sticker]
    let guest: Bool
    let now: Date
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    private static let rule: CGFloat = 1.5
    /// La moitié du grain, et un peu d'air.
    private static let gutter: CGFloat = DockMetrics.grain / 2 + T.s2
    /// La largeur de l'écran, jamais celle de la vue (comme la série).
    private let wide = UIScreen.main.bounds.width
    /// Ce qui reste à une case entre la marge et la gouttière.
    private var room: CGFloat { max(88, wide / 2 - T.s4 - Self.gutter) }

    private var rows: [[Shop.Sticker]] {
        let n = size.isAccessibilitySize ? 1 : 2
        return stride(from: 0, to: items.count, by: n).map { Array(items[$0..<min($0 + n, items.count)]) }
    }
    var body: some View {
        let rows = self.rows
        VStack(spacing: 0) {
            ForEach(rows, id: \.first?.id) { row in
                line(row).overlay(alignment: .bottom) { if row.first?.id != rows.last?.first?.id { T.cobalt.frame(height: Self.rule).padding(.horizontal, T.s4) } }
            }
        }
    }
    @ViewBuilder private func line(_ row: [Shop.Sticker]) -> some View {
        if row.count > 1 {
            HStack(alignment: .top, spacing: 0) { ForEach(row, id: \.id) { s in button(s) { cell(s, at: s.id == row.first?.id ? .leading : .trailing) } } }
                .overlay { T.cobalt.frame(width: Self.rule).allowsHitTesting(false) }
        } else if let s = row.first {
            button(s) { if size.isAccessibilitySize { cell(s) } else { alone(s) } }
        }
    }
    /// `at` : son côté de la croix. nil : seule sur sa ligne, en très grand texte.
    private func cell(_ s: Shop.Sticker, at edge: HorizontalEdge? = nil) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            ShopSticker(sticker: s, side: edge == nil ? 132 : min(132, room), guest: guest).frame(maxWidth: .infinity, minHeight: 158)
            words(s)
        }
        .padding(.vertical, T.s4).padding(.leading, edge == .trailing ? Self.gutter : T.s4).padding(.trailing, edge == .leading ? Self.gutter : T.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// Deux moitiés, comme les lignes du dessus sans leur trait : le nom et le prix dans la marge des autres, le dessin en face.
    private func alone(_ s: Shop.Sticker) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: T.s2) { words(s) }
                .padding(.leading, T.s4).padding(.trailing, Self.gutter).frame(maxWidth: .infinity, alignment: .leading)
            ShopSticker(sticker: s, side: min(150, room), guest: guest)
                .padding(.leading, Self.gutter).padding(.trailing, T.s4).frame(maxWidth: .infinity)
        }
        .padding(.vertical, T.s5)
    }
    @ViewBuilder private func words(_ s: Shop.Sticker) -> some View {
        Text(s.name).font(.body.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        if s.state == .owned { Text("Dans ta planche").font(.footnote.weight(.semibold)).foregroundStyle(T.muted) } else {
            Price(woffees: s.price, ready: s.state == .available)
            if !guest, let said = Shop.Item.sticker(s).short(now: now) { Text(said).font(.footnote).foregroundStyle(T.muted).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private func button<L: View>(_ s: Shop.Sticker, @ViewBuilder _ label: () -> L) -> some View {
        Button { Haptic.choice(); router.show(.exchange(s.id)) } label: { label().foregroundStyle(T.cobalt).contentShape(Rectangle()) }
            .buttonStyle(PeelStyle())
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel([s.name, s.state == .owned ? nil : Releve.said(s.price), Shop.Item.sticker(s).why(now: now)].compactMap { $0 }.joined(separator: ", "))
    }
}

// MARK: Gagner

/// Ce que rapporte chaque geste, le nombre d'abord. Le feutre entoure le plus gros.
private struct Earn: View {
    let rules: [Shop.Rule]
    let note: String
    private var best: Int? { rules.enumerated().max { $0.element.woffees < $1.element.woffees }?.offset }
    var body: some View {
        Rubrique(title: "Gagner des woffees", tone: .crema) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rules.enumerated()), id: \.offset) { n, rule in line(rule, best: n == best) }
                Text(note).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.top, T.s3)
            }
            .padding(.horizontal, T.s4)
        }
    }
    private func line(_ rule: Shop.Rule, best: Bool) -> some View {
        SideBySide(alignment: .center, gap: T.s4, stacked: 0) {
            Text(Releve.signed(rule.woffees)).font(.custom("BowlbyOne-Regular", size: 28, relativeTo: .title2)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(minWidth: 84, alignment: .leading)
                .overlay(alignment: .leading) { if best { Scribble(.circle, width: 92, delay: 0.5).offset(x: -12) } }
            Text(rule.label).font(.body).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s1).frame(minHeight: T.rowH).overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(rule.label) : \(Releve.said(rule.woffees))")
    }
}

// MARK: Mes bons

/// Mes bons : à utiliser, posés à plat sur le Miel ; puis, sur le papier, utilisés ou expirés.
struct BonsView: View {
    @ObservedObject var model: ShopModel
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    private var guest: Bool { router.signedIn == false || model.shop?.signedIn == false }

    var body: some View {
        ShopPage(title: "Mes bons", lost: !guest && model.shop == nil && model.failed, kept: "Tes bons sont toujours à toi.", active: active, read: model.follow, retry: model.retry) {
            if guest {
                SceneState(tone: .miel, title: "Ton passeport t’attend", text: "Connecte-toi pour retrouver tes bons.", pose: .welcome) { Button("Me connecter") { Haptic.action(); router.signIn() }.buttonStyle(ActStyle(main: true)) }.topTitle()
            } else if let shop = model.shop {
                TimelineView(.everyMinute) { tick in list(shop, now: Clock.now(tick.date)) }
            } else { waiting }
        }
        .onDisappear { model.unsure = false }
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 0) {
            BonsHead { ForEach(0..<2, id: \.self) { _ in EmptySlot(.rect, tone: .miel).frame(height: 158) } }
            Waiting(label: "Chargement de tes bons").frame(height: 160)
        }
    }

    private func list(_ shop: Shop, now: Date) -> some View {
        let today = Heure.key(now), usable = shop.usable(on: today), past = shop.past(on: today), pressing = shop.pressing(on: today)
        return VStack(alignment: .leading, spacing: 0) {
            if usable.isEmpty {
                let told = model.unsure || model.failed // un échange incertain se lit avant « aucun bon », pas après la scène
                if told { VStack(alignment: .leading, spacing: T.s3) { warnings }.padding(.horizontal, T.s4).padding(.top, 64).frame(maxWidth: .infinity, alignment: .leading).background(T.miel) }
                SceneState(tone: .miel, title: "Aucun bon à utiliser", text: "Échange tes woffees contre un café, une remise ou une douceur chez nos partenaires.", pose: .celebrate, top: told ? T.s5 : 64) { Button("Voir les offres") { Haptic.action(); router.shopHome() }.buttonStyle(ActStyle(main: true)) }.topTitle()
            } else {
                BonsHead {
                    warnings
                    InkHead("À utiliser") // l'intertitre de toute l'app : à l'encre, un filet dessous
                    ForEach(usable) { BonTicket(bon: $0, now: now, first: $0.id == pressing, several: usable.count > 1) }
                }
            }
            if !past.isEmpty {
                VStack(alignment: .leading, spacing: T.s2) {
                    InkHead("Utilisés ou expirés").wholeAboveDock(next: T.rowH + T.s6)
                    VStack(spacing: 0) {
                        ForEach(past) { bon in Button { router.nav.push(.shop(.bon(bon.id))) } label: { NavRow(title: bon.title, detail: "\(bon.cafe.name)\u{00A0}· \(bon.said(now: now))") }.buttonStyle(PressStyle()).wholeAboveDock() }
                    }
                }
                .padding(.horizontal, T.s4).padding(.top, usable.isEmpty ? 0 : T.s5)
            }
        }
    }

    /// Ce qu'il faut savoir avant de lire la liste.
    @ViewBuilder private var warnings: some View {
        if model.unsure { Caution(text: "On n’a pas pu vérifier ton dernier échange. S’il a abouti, ton bon est ici\u{00A0}: regarde avant d’en refaire un.", font: .body.bold()) }
        if model.failed { Caution(text: "\(Trouble.now.title). Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
    }
}

/// Le comptoir Miel où les bons sont posés, déchiré en bas.
private struct BonsHead<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            PosterFit("Mes bons", tone: .miel, cap: 72, lines: 1...1).topTitle()
            content
        }
        .padding(.horizontal, T.s4).padding(.top, 76).padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading)
        .background { T.miel.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed("Mes bons"))) }
    }
}

/// Un bon à utiliser : le ticket ouvre son détail, « Présenter » le tend au comptoir. Tous ceux d'une liste portent le même bouton (Miel pour un bon
/// seul, papier à plusieurs) ; celui qui expire avant les autres le dit au feutre, au-dessus de sa date.
struct BonTicket: View {
    let bon: Shop.Bon
    let now: Date
    /// Son dernier jour tombe avant celui des autres (`Shop.pressing`).
    var first = false
    /// D'autres bons sont à présenter dans la même liste : tous portent alors le même bouton de papier.
    var several = false
    private static let urgent = "Expire en premier"
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        TicketCard {
            Button { Haptic.choice(); router.nav.push(.shop(.bon(bon.id))) } label: {
                HStack(alignment: .bottom, spacing: T.s3) {
                    VStack(alignment: .leading, spacing: T.s2) {
                        PosterFit(CouponTitle.cut(bon.title), tone: .crema, cap: 42, slams: false)
                        Text(bon.cafe.name).font(.body.weight(.semibold))
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    KitIcon(.chevronRight, size: 16)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(bon.title), \(bon.cafe.name). \(bon.said(now: now))\(first ? ". \(Self.urgent)" : "")").accessibilityHint("Affiche le bon et ses conditions")
        } stub: {
            SideBySide(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    if first { Text(Self.urgent).font(Annotation.font()).foregroundStyle(T.tomateText).rotationEffect(.degrees(size.isAccessibilitySize ? 0 : -2), anchor: .leading) }
                    Text(bon.said(now: now)).font(.subheadline.weight(.semibold))
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
                PresentButton(bon: bon.id, title: bon.title, several: several)
            }
        }
        .foregroundStyle(T.cobalt)
    }
}
