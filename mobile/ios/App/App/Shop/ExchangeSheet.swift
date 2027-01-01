import SwiftUI

/// L'échange : ce que c'est, ce que ça coûte, ce qu'il me restera, à quelles conditions. Rien ne part sans une confirmation.
struct ExchangeSheet: View {
    let id: String
    @ObservedObject var model: ShopModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size
    @State private var asking = false
    @State private var problem: String?
    @State private var got: ShopModel.Got?
    /// Le solde d'avant, gardé pendant l'envoi et la page qui suit : le calcul affiché reste celui qu'on a confirmé.
    @State private var before: Int?
    /// Retirée de la vente pendant qu'on la regardait, une offre quitte le catalogue : la feuille garde ce qu'elle montrait, et le dit.
    @State private var last: Shop.Item?
    @AccessibilityFocusState private var spoken: Bool

    var body: some View {
        GeometryReader { g in ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let shop = model.shop, let item = shop.item(id) ?? last {
                    if let got { VStack(alignment: .leading, spacing: 0) { done(item, got, room: g.size.height) }.transition(still ? .identity : .asymmetric(insertion: .unveil(.leading), removal: .identity)) }
                    else { VStack(alignment: .leading, spacing: 0) { offer(item, why: why, room: g.size.height) }.transition(.identity) }
                } else if model.shop != nil {
                    StateMessage(title: "Plus en vente", text: "Elle vient de quitter la Boutique.", pose: .empty) { EmptyView() }.padding(.top, 44)
                    Spacer(minLength: 0)
                } else if model.failed {
                    Unavailable(kept: "Rien n’est parti.") { model.retry() }.padding(.top, 44)
                    Spacer(minLength: 0)
                } else { Waiting(label: "Chargement").frame(height: 160).padding(.top, 44); Spacer(minLength: 0) }
                Button(got == nil && why == nil ? "Annuler" : "Fermer") { dismiss() }.buttonStyle(ActStyle()).disabled(model.busy == id)
                    .padding(.horizontal, T.s4).padding(.top, T.s3).padding(.bottom, T.s4)
            }
            .frame(minHeight: size.isAccessibilitySize ? nil : g.size.height, alignment: .top) // l'action se tient en bas de la feuille, sous le pouce
        } }
        .modifier(HeldActions(on: size.isAccessibilitySize) { held })
        .overlay(alignment: .top) { SheetHandle(ink: handle).padding(.top, T.s2) }
        .background(T.crema.ignoresSafeArea())
        .onReceive(model.$shop) { if let item = $0?.item(id) { last = item } }
        .presentationDetents([.large]) // plus basse, iOS 26 la détache des bords et la Boutique se lit tout autour
        .presentationDragIndicator(.hidden).modifier(SquareTop())
        .interactiveDismissDisabled(model.busy == id)
        .tint(T.cobalt)
        #if DEBUG
        .onChange(of: router.anchor) { step in // pilote : « scroll:echange:demander », « scroll:echange:confirmer »
            guard let step, step.hasPrefix("echange:") else { return }
            if step == "echange:demander" { asking = true } else if step == "echange:rappel" { router.reminders.set(.bons, true) } /* « scroll:echange:rappel » : le toucher de « Te prévenir… ? » */ else if Debug.mayWrite(step), let item = model.shop?.item(id) { asking = false; confirm(item); confirm(item) } // deux touchers : un seul envoi
            router.anchor = nil
        }
        #endif
    }

    /// Pourquoi rien n'est possible ici ; nil : l'échange, ou la connexion.
    private var why: String? { model.shop.flatMap { $0.item(id).map { $0.why(now: Clock.now()) } ?? "Plus en vente" } }

    /// La poignée se lit sur l'aplat du dessus.
    private var handle: Color { if case .sticker? = model.shop?.item(id) ?? last { T.crema } else { T.cobalt } }

    /// Le même côté avant et après : il se colle à sa place, et c'est lui qu'on regarde. En très grand texte, la place va aux mots et à l'action.
    private func art(_ room: CGFloat) -> CGFloat { size.isAccessibilitySize ? 120 : min(276, max(150, room * (room < 700 ? 0.31 : 0.35))) }
    /// Entre le sticker et le titre : penché de 6° au plus, il descend d'un vingtième de sa taille sous son cadre, et il reste 16 pt d'air.
    private static func clear(_ side: CGFloat) -> CGFloat { T.s2 + side * 0.06 }

    // MARK: Avant

    @ViewBuilder private func offer(_ item: Shop.Item, why: String?, room: CGFloat) -> some View {
        let now = Clock.now(), balance = before ?? model.shop?.woffees
        switch item {
        case .sticker(let s): stickerHead(s, art(room))
        case .offer(let o): offerHead(o)
        }
        VStack(alignment: .leading, spacing: T.s4) {
            if size.isAccessibilitySize { count(item, balance) }
            if case .offer(let o) = item { terms(o, now: now) }
            if let said = problem ?? why { Text(said).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityFocused($spoken).id(said).transition(.asymmetric(insertion: .unveil(.top), removal: .identity)) }
        }
        .padding(.horizontal, T.s4).padding(.top, item.isSticker && !size.isAccessibilitySize && problem == nil && why == nil ? 0 : T.s4)
        if !item.isSticker || size.isAccessibilitySize { Spacer(minLength: T.s4) } // un sticker : son aplat prend la place, rien ne reste vide
        if !size.isAccessibilitySize { VStack(spacing: T.s3) { count(item, balance); actions(item, blocked: why != nil) }.padding(.horizontal, T.s4).padding(.top, item.isSticker ? T.s4 : 0) }
    }
    /// Le compte, au ras du bouton qui l'engage.
    @ViewBuilder private func count(_ item: Shop.Item, _ balance: Int?) -> some View {
        if item.state != .owned { Ledger(lines: lines(item.price, balance, possible: why == nil)) }
    }
    /// Très grand texte : l'action, son prix compris, reste en bas ; ce qu'elle engage défile au-dessus, et la question du système le redit.
    @ViewBuilder private var held: some View {
        if got == nil, let shop = model.shop, let item = shop.item(id) ?? last { actions(item, blocked: why != nil) }
    }
    private func lines(_ price: Int, _ balance: Int?, possible: Bool) -> [Ledger.Line] {
        var all = [Ledger.Line(label: "Prix", woffees: price)]
        guard let balance else { return all }
        all.append(.init(label: "Ton solde", woffees: balance))
        if possible { all.append(.init(label: "Après l’échange", woffees: balance - price, strong: true)) }
        return all
    }

    /// Le sticker, seul et entier sur le Cobalt de sa série, tel qu'il sera dans la planche.
    private func stickerHead(_ s: Shop.Sticker, _ side: CGFloat) -> some View {
        SheetHead(tone: .cobalt, seed: s.id, fills: true) {
            ShopSticker(sticker: s, side: side, guest: s.state == .guest, leans: true).frame(maxWidth: .infinity).padding(.bottom, Self.clear(side))
            PosterFit(s.name, tone: .cobalt, cap: 52, lines: 1...2, slams: false)
            if let line = s.line { Text(line).font(.body).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true) }
        }
    }
    /// L'offre, écrite comme sur son coupon : la valeur d'abord.
    private func offerHead(_ o: Shop.Offer) -> some View {
        SheetHead(tone: .miel, seed: o.id) {
            VStack(alignment: .leading, spacing: T.s2) {
                if let cut = CouponTitle.split(o.title) {
                    PosterFit(cut.value, tone: .miel, cap: 112, lines: 1...1, slams: false)
                    if !cut.rest.isEmpty { PosterText(text: cut.rest, font: .section) }
                } else { PosterFit(CouponTitle.cut(o.title), tone: .miel, cap: 58, slams: false) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .ignore).accessibilityLabel(o.title).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 2) {
                Text(o.cafe.name).font(.title3.bold())
                if o.stock > 0 { Text(o.stock == 1 ? "1 bon disponible" : "\(o.stock) bons disponibles").font(.subheadline.weight(.semibold)) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
    private func terms(_ o: Shop.Offer, now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if let about = o.description { Text(about).font(.body.bold()).fixedSize(horizontal: false, vertical: true); Hairline() }
            VStack(alignment: .leading, spacing: T.s2) { ForEach(o.conditions(now: now), id: \.self) { Text($0) } }.fixedSize(horizontal: false, vertical: true)
            if let gift = o.sticker {
                HStack(spacing: T.s3) {
                    StickerView(art: gift.art, id: "partenaire-\(o.id)", side: 64)
                    Text(gift.owned ? "Sticker déjà dans ta collection." : "Sticker exclusif «\u{00A0}\(gift.name)\u{00A0}» inclus.").fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.subheadline).foregroundStyle(T.cobalt)
    }

    @ViewBuilder private func actions(_ item: Shop.Item, blocked: Bool) -> some View {
        if item.state == .guest || router.signedIn == false {
            if !blocked { Button("Me connecter pour échanger") { signIn() }.buttonStyle(ActStyle(main: true)) }
        } else if !blocked {
            Button { asking = true } label: {
                HStack(spacing: T.s2) { if model.busy == id { GrainTurn().accessibilityHidden(true) }; Text(model.busy == id ? "Échange en cours" : problem == nil ? "Échanger \(Releve.said(item.price))" : "Réessayer") }
            }
            .buttonStyle(ActStyle(main: true)).disabled(model.busy != nil)
            .alert("Échanger \(Releve.said(item.price)) contre ce \(item.isSticker ? "sticker" : "bon")\u{00A0}?", isPresented: $asking) {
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

    private func signIn() { Haptic.action(); dismiss(); router.shellSignIn(.exchange(id)) }

    private func confirm(_ item: Shop.Item) {
        problem = nil
        before = model.shop?.woffees
        Task {
            guard let r = await model.exchange(item) else { before = nil; return }
            if r.outcome == .guest { return signIn() } // la session a expiré : on se reconnecte, puis on confirme de nouveau
            guard r.outcome == .done else { before = nil; withAnimation(still ? nil : Motion.change) { problem = r.outcome.said }; spoken = true; return }
            withAnimation(still ? nil : Motion.change) { got = r.got }
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    // MARK: Après

    @ViewBuilder private func done(_ item: Shop.Item, _ got: ShopModel.Got, room: CGFloat) -> some View {
        switch item {
        case .sticker(let s): stuck(s, got, art(room))
        case .offer(let o): ticket(o, got)
        }
        VStack(alignment: .leading, spacing: T.s4) {
            if case .offer = item, let s = got.sticker {
                HStack(spacing: T.s3) {
                    StickDown(id: s.id, art: s.art, side: 72, delay: 0.75) // après le ticket
                    Text("Le sticker «\u{00A0}\(s.name)\u{00A0}» reste dans ta collection, même quand le bon a servi.").font(.subheadline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let left = router.woffees { Ledger(lines: [.init(label: "Solde restant", woffees: left, from: before, strong: true)]) } // il descend sous les yeux, de ce qu'on avait à ce qu'il reste
        }
        .padding(.horizontal, T.s4).padding(.top, T.s4)
        if item.isSticker, !size.isAccessibilitySize { Color.clear.frame(height: T.s3) } else { Spacer(minLength: T.s4) }
        VStack(alignment: .leading, spacing: T.s1) {
            if let bon = got.bon {
                Button("Voir mon bon") { dismiss(); router.nav.push(.shop(.bon(bon))) }.buttonStyle(ActStyle(main: true))
                BonReminderOffer(reminders: router.reminders)
            } else {
                Button("Voir ma planche") { dismiss(); router.visit("/fr/passport/planche/") }.buttonStyle(ActStyle(main: true))
                if let s = got.sticker { StickerShareLink(id: s.id, rereads: true).foregroundStyle(T.cobalt) } // rien tant que la planche ne le montre pas
            }
        }
        .padding(.horizontal, T.s4)
    }
    /// Au même endroit que tout à l'heure, il se colle pour de bon.
    private func stuck(_ s: Shop.Sticker, _ got: ShopModel.Got, _ side: CGFloat) -> some View {
        SheetHead(tone: .cobalt, seed: s.id, fills: true) {
            StickDown(id: got.sticker?.id ?? s.id, art: got.sticker?.art ?? s.art, side: side).frame(maxWidth: .infinity).padding(.bottom, Self.clear(side) + T.s2) // et l'accent du À
            PosterFit("Il est à toi", tone: .cobalt, cap: 60, lines: 1...2, slams: false)
            Text("\(s.name) a rejoint ta collection.").font(.body).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func ticket(_ o: Shop.Offer, _ got: ShopModel.Got) -> some View {
        let bon = model.shop?.bons.first { $0.id == got.bon }
        return SheetHead(tone: .miel, seed: o.id) {
            PosterFit("Ton bon est prêt", tone: .miel, cap: 60, lines: 1...2, slams: false)
            TornTicket(title: o.title, cafe: o.cafe.name, until: bon?.said(now: Clock.now()))
        }
    }
}

/// Un bon vient d'arriver : le rappel de sa fin, proposé sous « Voir mon bon ». Un lien, posé une seule fois sur cet iPhone, jamais si le rappel est
/// déjà allumé (Reminders.offersBons). Le toucher fait ce que fait l'interrupteur « Fin de mes bons » des réglages, et rien d'autre ne s'allume.
private struct BonReminderOffer: View {
    @ObservedObject var reminders: Reminders
    @State private var asked = false
    /// Un refus d'avant, dans les réglages, ne se relit pas sous la question.
    @State private var tried = false

    private var on: Bool { reminders.on?.contains(.bons) == true }
    private var busy: Bool { reminders.asked[.bons] != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if asked, on {
                Text("C’est noté. Ce rappel se coupe dans Moi, Réglages, «\u{00A0}Choisir mes rappels\u{00A0}».")
                    .font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s2).transition(.unveil(.top))
            } else if asked {
                Button { tried = true; reminders.set(.bons, true) } label: {
                    HStack(spacing: T.s2) {
                        if busy { GrainTurn().accessibilityHidden(true) }
                        Text(Rappel.bonsQuestion).font(.subheadline.bold()).underline().multilineTextAlignment(.leading)
                    }
                    .frame(minHeight: T.tap).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle()).disabled(busy).accessibilityHint("Allume le rappel de fin de tes bons").transition(.unveil(.top))
                if tried, let problem = reminders.problems[.bons] { Text(problem).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true).transition(.unveil(.top)) }
            }
        }
        .foregroundStyle(T.cobalt)
        .animation(Motion.change, value: asked).animation(Motion.change, value: on).animation(Motion.change, value: reminders.problems[.bons])
        .task { if !asked, await reminders.offersBons() { asked = true } }
        .onChange(of: on) { if $0, asked { UIAccessibility.post(notification: .announcement, argument: "Rappel allumé") } }
    }
}

/// Les actions dans la capsule du bas, sur demande ; sinon la feuille reste telle quelle.
private struct HeldActions<Actions: View>: ViewModifier {
    let on: Bool
    @ViewBuilder let actions: Actions
    func body(content: Content) -> some View {
        if on { content.actionFooter(paper: T.crema) { actions }.environment(\.shellTab, nil) } else { content }
    }
}

/// Le haut de la feuille : un aplat d'un bord à l'autre, déchiré en bas. Tirée vers le bas, elle montre encore son aplat.
private struct SheetHead<Content: View>: View {
    let tone: Tone
    let seed: String
    /// Il prend toute la place libre, sur le papier à grain : la scène d'un sticker.
    var fills = false
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) { content }
            .foregroundStyle(tone.ink).padding(.horizontal, T.s4).padding(.top, 40).padding(.bottom, T.s5).frame(maxWidth: .infinity, maxHeight: fills && !size.isAccessibilitySize ? .infinity : nil, alignment: .leading)
            .background { ZStack { tone.ground; if fills { Trame(.grain, tone: tone) } }.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed(seed))) }
            .background(alignment: .top) { tone.ground.frame(height: 600).offset(y: -600).accessibilityHidden(true) }
    }
}

/// Le compte, en grands chiffres côte à côte : le prix, le solde, le reste. En très grand texte, une ligne chacun.
private struct Ledger: View {
    /// `from` : le nombre d'avant. Il descend alors jusqu'à `woffees`, une fois, à l'arrivée.
    struct Line { let label: String; let woffees: Int; var from: Int?; var strong = false }
    let lines: [Line]
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout { ForEach(lines, id: \.label) { cell($0, first: $0.label == lines.first?.label, big: big) } }
            .fixedSize(horizontal: false, vertical: true)
            .overlay(alignment: .top) { T.cobalt.frame(height: T.strokeBold) }.overlay(alignment: .bottom) { T.cobalt.frame(height: T.strokeBold) }
    }
    private func cell(_ line: Line, first: Bool, big: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(line.label).font(.footnote.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0) // un intitulé sur deux lignes : les trois nombres restent alignés
            Tally(to: line.woffees, from: line.from)
        }
        .foregroundStyle(T.cobalt).padding(.horizontal, T.s2).padding(.top, T.s2)
        .frame(maxWidth: .infinity, maxHeight: big ? nil : .infinity, alignment: .topLeading)
        .background(line.strong ? T.miel : .clear)
        .overlay(alignment: .leading) { if !first, !big { T.cobalt.frame(width: T.stroke) } }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(line.label), \(Releve.said(line.woffees))")
    }
}

/// Un nombre du compte. Avec un nombre d'avant, il descend jusqu'au sien pendant que le ticket se pose, au temps du solde de la Boutique (`land`) :
/// les deux disent la même chose, du même geste. Net, chiffre après chiffre ; sa ligne garde sa hauteur. « Réduire les animations » : il est là.
private struct Tally: View {
    let to: Int
    var from: Int?
    @State private var shown: Double?
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Digits(n: still ? Double(to) : shown ?? Double(from ?? to))
            .onAppear { guard !still, let from, from != to, shown == nil else { return }; shown = Double(from); withAnimation(Motion.land.delay(0.4)) { shown = Double(to) } }
            .onChange(of: to) { now in withAnimation(still || (shown == nil && from == nil) ? nil : Motion.land) { shown = Double(now) } } // parti de `from`, même arrivé après coup
    }
    private struct Digits: View, Animatable {
        var n: Double
        var animatableData: Double { get { n } set { n = newValue } }
        var body: some View {
            Text(tight: Int(n.rounded()).formatted(.number.locale(Locale(identifier: "fr_BE"))), size: DesignTokens.fsPoster).font(.poster).lineLimit(1).minimumScaleFactor(0.5)
        }
    }
}

/// Une feuille de papier a le bord net (iOS 16.4 ; avant, l'arrondi du système).
private struct SquareTop: ViewModifier {
    func body(content: Content) -> some View { if #available(iOS 16.4, *) { content.presentationCornerRadius(0) } else { content } }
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
            VStack(alignment: .leading, spacing: 2) { PosterText(text: title, font: .section); Text(cafe).font(.subheadline.weight(.semibold)) }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        } stub: { Text(until ?? "À utiliser").font(.subheadline.bold()).frame(maxWidth: .infinity, alignment: .leading) }
            .fixedSize(horizontal: false, vertical: true).foregroundStyle(T.cobalt)
            .background { GeometryReader { g in Color.clear.onAppear { tall = g.size.height }.onChange(of: g.size.height) { tall = $0 } } }
            .offset(y: out || still ? 0 : -tall)
            .padding(.top, 2).mask { Rectangle().padding(.horizontal, torn ? -T.s4 : 0).padding(.bottom, -T.s5).padding(.top, torn ? -T.s4 : 0) }
            .overlay(alignment: .top) { Capsule().fill(T.cobalt).frame(height: 4).padding(.horizontal, -T.s1).scaleEffect(x: torn || still ? 0 : 1) }
            .rotationEffect(.degrees(torn && !still ? -1.4 : 0), anchor: .topTrailing).offset(y: torn && !still ? T.s1 : 0)
            .padding(.bottom, T.s2)
            .accessibilityElement(children: .combine)
            .task {
                guard !still else { return }
                withAnimation(Motion.print) { out = true }
                try? await Task.sleep(nanoseconds: 380_000_000)
                withAnimation(Motion.press) { torn = true }
            }
    }
}

private extension Shop.Item { var isSticker: Bool { if case .sticker = self { true } else { false } } }
