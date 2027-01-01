import SwiftUI

/// Moi : ma carte, mes derniers stickers posés dessus, ce qui m'attend, puis où aller. Les Réglages sont en tête, à portée de pouce dès l'ouverture.
/// La progression (cafés, stickers, journal) reste au Passeport, et le document entier (numéro, lignes de lecture) à sa page.
struct MeHome: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter
    @State private var online = true
    @Environment(\.dynamicTypeSize) private var size

    private static let guest = "Connecte-toi pour garder tes adresses à visiter, tes tampons et tes stickers. Pas de mot de passe à retenir."
    private var active: Bool { router.path.last == .me(.me) }
    private var trouble: Trouble? { router.signedIn != false && model.me == nil && model.failed.contains(.me) ? (online ? .silent : .offline) : nil }

    var body: some View {
        MePaper(title: "Moi", active: active, tone: trouble?.tone ?? .cobalt, read: { await router.mine.follow([.me, .contributions]) }) {
            if router.signedIn == false { GuestCover() }
            else if trouble != nil { Unavailable(kept: "Rien n’est perdu.", full: true) { model.retry([.me]) } }
            else { MemberCover(me: model.me, active: active) }
        } content: {
            if router.signedIn == false { invitation }
            else if trouble == nil {
                if model.me != nil { MeStale(part: .me, model: model) }
                if let me = model.me { news(me) }
                // Dès l'ouverture : on y va sans attendre le compte. Ici tout se suit sans trou : la barre peut couvrir une pièce, la page défile.
                TileMosaic(tiles)
            }
            lines
        }
        .overlay(alignment: .topTrailing) { settings }
        .onReceive(router.dock.$online) { online = $0 }
    }

    /// Les Réglages, en tête et toujours à la même place : ils ne dépendent ni du compte ni d'une lecture, rien ne bouge donc quand le membre arrive.
    private var settings: some View {
        TopActions {
            Button { router.open(.settings) } label: {
                HStack(spacing: 6) { KitIcon(.settings, size: 20, relativeTo: .subheadline); Text("Réglages").font(.subheadline.bold()) }
                    .padding(.horizontal, T.s3).frame(minHeight: T.tap).contentShape(Rectangle())
            }
            .accessibilityLabel("Réglages").accessibilityShowsLargeContentViewer { Label("Réglages", kit: .settings) }
        }
        .padding(.top, T.s2).padding(.trailing, T.s4).accessibilitySortPriority(1)
    }

    // MARK: Un invité

    private var invitation: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if size.isAccessibilitySize { signIn; pitch } else { // très grand texte : le titre est dans la tête, et le bouton passe avant la phrase
                PosterFit(GuestCover.title, cap: 48).frame(maxWidth: .infinity, alignment: .leading)
                pitch
                signIn.padding(.top, T.s2)
            }
        }
        .padding(.horizontal, T.s4).padding(.top, size.isAccessibilitySize ? T.s5 : GuestCover.past + T.s4) // sous le disque, qui passe la couture
    }
    private var pitch: some View { Text(Self.guest).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
    private var signIn: some View { Button("Me connecter") { Haptic.action(); router.signIn(from: .me) }.buttonStyle(ActStyle(main: true)) }

    // MARK: Un membre

    private var tiles: [Tile] {
        [Tile(tone: .praline, title: "À visiter", count: model.me?.counts.toVisit, pose: .favorite, big: true) { router.open(.toVisit) },
         // Une mascotte par vue : celle du cœur. Les deux petits aplats ont un picto du kit ; le grain au trophée, dans son disque Miel, était coupé
         // par le bord de l'écran.
         Tile(tone: .crema, title: "Mes amis", kit: .profile) { router.open(.friends) }, // une demande a sa bande, juste au-dessus
         Tile(tone: .cobalt, title: "Classement", kit: .trophy) { router.visit("/fr/classement/") }]
    }

    /// Une ligne chacune, sur le papier : la rédaction vient de répondre, puis quelqu'un attend ma réponse. La demande touche la mosaïque : son compteur
    /// se lit à côté de « Mes amis », où elle mène. L'affiche de la demande, elle, est sur la page des amis.
    @ViewBuilder private func news(_ me: Me) -> some View {
        let n = me.counts.friendRequests, said = model.contributions?.news(now: Clock.now())
        if let said { answered(said) }
        if n > 0 { asked(n, ruled: said != nil) }
    }
    private func asked(_ n: Int, ruled: Bool) -> some View {
        Button { router.open(.friends) } label: {
            HStack(spacing: T.s3) {
                FriendCount(n: n).frame(minWidth: DesignTokens.iconRow)
                Text(n == 1 ? "demande d’ami" : "demandes d’amis").font(.body.bold()).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if !size.isAccessibilitySize { KitIcon(.chevronRight, size: 16) }
            }
            .foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.vertical, T.s2).frame(minHeight: T.rowH).contentShape(Rectangle())
            .overlay(alignment: .top) { if ruled { Hairline().padding(.horizontal, T.s4) } }
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(n == 1 ? "Une demande d’ami t’attend" : "\(n) demandes d’amis t’attendent").accessibilityHint("Ouvre Mes amis").accessibilityAddTraits(.isButton)
    }
    private func answered(_ c: Contributions.Item) -> some View {
        let said = c.message?.title ?? "\(c.name)\u{00A0}: \(c.statusLabel.prefix(1).lowercased())\(c.statusLabel.dropFirst())"
        return Button { router.open(.contributions) } label: {
            HStack(spacing: T.s3) {
                KitIcon(.review).frame(minWidth: DesignTokens.iconRow)
                Text(said).font(.body.bold()).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if !size.isAccessibilitySize { KitIcon(.chevronRight, size: 16) }
            }
            .foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.vertical, T.s2).frame(minHeight: T.rowH).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }

    /// Les lignes calmes. Portefeuille et Aide ne viennent pas du compte : ils s'ouvrent aussi sans réponse, et l'Aide sans compte. Les Réglages sont en tête.
    private var lines: some View {
        VStack(spacing: 0) {
            if router.signedIn == false { MeLink(title: "À visiter", to: .screen(.toVisit)) }
            else {
                MeLink(title: "Mes couronnes", detail: "Les cafés où tu as le plus de visites", to: .screen(.crowns))
                if let page = model.me?.profileUrl { MeLink(title: "Ma page publique", detail: "Ce que les autres membres voient de toi", to: .site(page)) }
                if model.me != nil { MeLink(title: "Mes contributions", detail: model.contributions?.detail, to: .screen(.contributions)) }
                MeLink(title: "Mon portefeuille", detail: "Woffees, bons et relevé", value: router.woffees.map(Releve.figure), to: .screen(.woffees))
                if let me = model.me {
                    if me.manager { MeLink(title: "Espace gérant", to: .site("/fr/proprietaire/")) }
                    if me.admin { MeLink(title: "Gestion", value: me.counts.gestion == 0 ? nil : "\(me.counts.gestion)", to: .site("/fr/profil/gestion/")) }
                }
            }
            MeLink(title: "Aide et infos", to: .screen(.help))
        }
        .padding(.horizontal, T.s4).padding(.top, T.s3).padding(.bottom, T.s5).background(T.crema)
        .environment(\.firstScreen, FirstScreen()) // comme la mosaïque : pas de trou pour passer la barre
    }
}

// MARK: La page d'identité

/// Sans compte : la page est là, vierge, et le grain attend devant. En très grand texte, une page vierge repousserait la connexion hors de l'écran : le
/// titre prend sa place.
private struct GuestCover: View {
    /// Ce que le disque prend sous la couture.
    static let past: CGFloat = 40
    static let title = "Ton passeport\nt’attend"
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if size.isAccessibilitySize { words } else { page }
    }
    private var words: some View {
        PosterFit(Self.title, tone: .cobalt, cap: 48).topTitle()
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, T.s4).padding(.top, 76).padding(.bottom, T.s5 + 10)
            .background { T.cobalt.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed("moi"))).ignoresSafeArea(edges: .top) }
    }
    private var page: some View {
        IdentityPage(name: "", initial: "", number: nil, since: nil).topTitle()
            .padding(.horizontal, 14).padding(.top, 72).padding(.bottom, 40).frame(maxWidth: .infinity)
            .background { T.cobalt.ignoresSafeArea(edges: .top) }
            .overlay(alignment: .bottomTrailing) { SignGrain(text: "Bienvenue\u{00A0}!", side: 160).padding(.trailing, T.s4).offset(y: Self.past) }
    }
}

/// Le titulaire : sa carte, et ses derniers stickers collés à cheval sur la bande. La carte ouvre le document, la bande le Passeport.
private struct MemberCover: View {
    let me: Me?
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    @StateObject private var paper = RecapModel<PassportDocument>()
    @State private var heard = Heard<Passport>()
    /// Ils font relire ; la valeur juste est celle du Passeport.
    @State private var round = 0
    @State private var life = 0
    @State private var photo: UIImage?
    /// Les reprises d'une lecture ratée du document : elles la font repartir sans que le Passeport ait changé.
    @State private var again = 0
    /// Rien n'est encore venu : la place est gardée, vide.
    @State private var waiting = true
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(spacing: 0) {
            page.padding(.horizontal, 14).padding(.top, 72).padding(.bottom, known?.latest.isEmpty == false && !size.isAccessibilitySize ? 34 : T.s5).frame(maxWidth: .infinity)
                .background { T.cobalt.ignoresSafeArea(edges: .top) }
            band
        }
        .task(id: [active, router.signedIn, router.rereads, round] as [AnyHashable]) { if active { await read() } }
        .task(id: [active, router.signedIn, router.rereads, round, life] as [AnyHashable]) {
            guard active, router.signedIn == true else { return }
            if paper.heard.shown == .failed || paper.heard.late { again += 1 }
            paper.sync(router, "/api/me/document/", round: router.passport.round + again, life: router.passport.life, PassportDocument.init)
        }
        .task(id: paper.heard.value?.image) { await portrait(paper.heard.value?.image) }
        .onReceive(router.passport.$life.dropFirst()) { heard = Heard(); photo = nil; life = $0 }
        .onReceive(router.passport.$round.dropFirst()) { round = $0 }
    }

    // MARK: Le papier

    @ViewBuilder private var page: some View {
        if let me {
            let doc = paper.heard.value
            Button { router.go("/fr/passport/document/") } label: {
                MeCard(name: me.name.hasPrefix("@") ? String(me.name.dropFirst()) : me.name, initial: me.initial, since: doc?.since.flatMap(Self.month), photo: photo, shown: me.profileUrl != nil)
            }
            .buttonStyle(PressStyle()).accessibilityHint("Ouvre ton document").accessibilityAddTraits(.isHeader).topTitle()
        } else {
            MeCard(name: "", initial: "", since: nil, photo: nil, shown: nil).accessibilityLabel("Chargement").topTitle()
        }
    }
    /// « Octobre 2026 ».
    private static func month(_ day: String) -> String? { Jour.month(String(day.prefix(7))).map { $0.prefix(1).uppercased() + $0.dropFirst() } }

    private func portrait(_ path: String?) async {
        guard let path else { photo = nil; return }
        let got = path.hasPrefix("/api/") ? await router.passport.image(path) : await RemoteImage.load(Site.media(path) ?? Site.base, side: 124)
        if !Task.isCancelled { photo = got }
    }

    // MARK: La bande

    private var known: Passport? { heard.value ?? router.passport.heard.value }

    /// Toujours la même place, quoi qu'on sache : ce qui suit ne bouge pas sous le doigt.
    @ViewBuilder private var band: some View {
        if let p = known, p.cafes > 0 {
            strip(count(p), "Ouvre ton passeport", over: !p.latest.isEmpty, act: open) { stuck(p) }
        } else if known != nil {
            strip(["Ton premier tampon"], "Lance le tampon", over: false, act: router.stampHere) { CachetView(id: "premier-tampon", day: nil, side: 112, pale: true, core: .blank) }
        } else if waiting {
            strip([], "", over: false, act: {}) { slots }.disabled(true).accessibilityHidden(true)
        } else { strip(["Ouvrir mon passeport"], "", over: false, act: open) { slots } } // une panne : ni chiffre, ni trou
    }
    private func open() { router.go("/fr/passport/") }
    /// Les stickers comme sur la planche : sans ceux qui attendent d'être collés.
    private func count(_ p: Passport) -> [String] {
        let glued = router.passport.reveal.shown(p.stickers).count
        return [plural(p.cafes, "café", "cafés"), glued > 0 ? plural(glued, "sticker", "stickers") : nil].compactMap { $0 }
    }

    private static let side: CGFloat = 80
    /// `over` : l'image passe la couture de moitié ; les mots, eux, restent sur le Miel. Quand le texte grandit, ils descendent dessous.
    private func strip<Art: View>(_ said: [String], _ hint: String, over: Bool, act: @escaping () -> Void, @ViewBuilder art: () -> Art) -> some View {
        let below = size > .xLarge, lifted = over && !size.isAccessibilitySize, art = art()
        return Button(action: act) {
            VStack(alignment: .leading, spacing: T.s2) {
                HStack(alignment: .bottom, spacing: 0) {
                    art.frame(height: over ? Self.side : nil)
                    Spacer(minLength: 0)
                    if !below { words(said, "\n", .trailing).padding(.leading, T.s2).padding(.bottom, over ? -T.s5 : T.s2).layoutPriority(1) }
                }
                .padding(.top, lifted ? -Self.side / 2 : T.s2)
                if below { words(said, size.isAccessibilitySize ? "\n" : ", ", .leading) } // très grand texte : un compte par ligne, sans virgule en fin de ligne
            }
            .padding(.horizontal, T.s4).padding(.bottom, T.s2).frame(maxWidth: .infinity, minHeight: 76, alignment: .topLeading)
            .background(T.miel).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(said.joined(separator: ", ")).accessibilityHint(hint).accessibilityAddTraits(.isButton)
        .accessibilityAction { act() }
    }
    @ViewBuilder private func words(_ said: [String], _ between: String, _ side: TextAlignment) -> some View {
        if !said.isEmpty { Self.counted(said, between).font(.subheadline.bold()).foregroundStyle(T.cobalt).multilineTextAlignment(side).fixedSize(horizontal: false, vertical: true) }
    }

    /// « 12 cafés » : le nombre en affiche, Espresso sur le Miel ; le mot en petit.
    private static func counted(_ said: [String], _ between: String) -> Text {
        var all = Text("")
        for (i, one) in said.enumerated() {
            let figure = String(one.prefix { $0.isNumber }), word = Text(String(one.dropFirst(figure.count)))
            if i > 0 { all = all + Text(between) }
            if !figure.isEmpty { all = all + Text(figure).font(.bowlby(20)).foregroundColor(T.espresso) }
            all = all + word
        }
        return all
    }

    /// Les trois derniers stickers obtenus. Pas encore de sticker : le dernier tampon, entier sur le Miel, son encre se perdrait sur le Cobalt.
    @ViewBuilder private func stuck(_ p: Passport) -> some View {
        if p.latest.isEmpty {
            if let v = p.recent.first { CachetView(id: v.id, day: v.day, side: 112) }
        } else {
            ViewThatFits(in: .horizontal) { row(p, 3); row(p, 2); row(p, 1) }
        }
    }
    private func row(_ p: Passport, _ n: Int) -> some View {
        HStack(spacing: 6) { ForEach(p.latest.prefix(n)) { StickerView(art: $0.art, id: $0.id, side: Self.side) } }
    }
    private var slots: some View {
        HStack(spacing: T.s2) { ForEach(0..<3, id: \.self) { _ in EmptySlot(.round, tone: .miel).frame(width: 60, height: 60) } }
    }

    /// Lire seulement : c'est le Passeport qui demande les stickers mérités et les fait découvrir.
    private func read() async {
        guard router.signedIn == true else { return }
        let life = router.passport.life, answer = await router.relay("/api/me/passport/")
        guard life == router.passport.life, !Task.isCancelled else { return }
        heard.hear(answer, Passport.init); waiting = false
    }
}

/// Ma carte de membre : le repère « Moi », le portrait, le pseudo, depuis quand, et si la page est publique. Plus basse que la page d'identité du Passeport,
/// sans numéro ni lignes de lecture : le document entier a sa page (`/fr/passport/document/`). Sans nom : la même, en pointillés, à la même hauteur.
private struct MeCard: View {
    let name: String
    let initial: String
    /// « Octobre 2026 ».
    let since: String?
    let photo: UIImage?
    /// La page publique existe. nil : on ne le sait pas encore.
    let shown: Bool?
    @Environment(\.dynamicTypeSize) private var type
    private static let small = Font.custom("BowlbyOne-Regular", size: DesignTokens.fsXs, relativeTo: .footnote)

    private var blank: Bool { name.isEmpty }

    var body: some View {
        let tall = type.isAccessibilitySize
        VStack(alignment: .leading, spacing: T.s3) {
            head
            HStack(alignment: .top, spacing: 14) { if !tall { portrait }; facts }
                .overlay { if !blank, type <= .xLarge { GeometryReader { g in if g.size.width >= 308 { seal } } } } // plus étroit ou plus grand, il couvrirait la date
        }
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s4)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .foregroundStyle(T.cobalt).background(T.paperHi)
        .background { Rectangle().fill(T.espresso.opacity(0.2)).offset(x: 2, y: 4) } // l'ombre du papier, à plat
        .rotationEffect(.degrees(tall ? 0 : -1.4))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }

    /// Le repère de l'écran, imprimé sur la carte : « Moi » à gauche, l'état du profil à droite, un filet dessous.
    private var head: some View {
        VStack(alignment: .leading, spacing: 3) {
            SideBySide(alignment: .firstTextBaseline, gap: T.s2, stacked: 0) {
                PosterText(text: "Moi", font: .section).frame(maxWidth: .infinity, alignment: .leading)
                if let shown, !blank { state(shown) }
            }
            Rectangle().fill(T.cobalt).frame(height: T.stroke)
        }
    }
    /// Un état, pas un lien : l'œil, ou le cadenas du profil privé. Très grand texte : en texte courant sous « Moi » ; en affiche, il devenait plus
    /// large et plus fort que le repère de l'écran.
    @ViewBuilder private func state(_ shown: Bool) -> some View {
        let word = shown ? "Profil public" : "Profil privé"
        if type.isAccessibilitySize { Label { Text(word).font(.subheadline.weight(.semibold)) } icon: { KitIcon(shown ? .eye : .lock, size: 14, relativeTo: .footnote) }.lineLimit(2) }
        else { Label { Text(word.poster).font(Self.small) } icon: { KitIcon(shown ? .eye : .lock, size: 14, relativeTo: .footnote) }.lineLimit(1) }
    }

    @ViewBuilder private var portrait: some View {
        if blank { EmptySlot(.rect).frame(width: 84, height: 98) }
        else {
            Tone.praline.ground.frame(width: 84, height: 98).overlay {
                if let photo { Image(uiImage: photo).resizable().scaledToFill() }
                else { Text(initial.poster).font(.custom("BowlbyOne-Regular", fixedSize: 68)).foregroundStyle(Tone.praline.title).fixedSize().offset(y: 3) }
            }
            .clipped()
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if blank {
                Text("Pseudo").font(.footnote).foregroundStyle(T.muted); EmptyLine(width: 160, height: 26)
                Text("Membre depuis").font(.footnote).foregroundStyle(T.muted); EmptyLine(width: 110)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pseudo").font(.footnote).foregroundStyle(T.muted)
                    PosterFit(Self.cut(name), cap: type.isAccessibilitySize ? 48 : 28, lines: 1...2, slams: false)
                }
                if let since { // deux lignes courtes : le cachet garde la droite
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Membre depuis").font(.footnote).foregroundStyle(T.muted)
                        Text(since).font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: type.isAccessibilitySize ? nil : 98, alignment: .topLeading)
    }

    /// Un long pseudo sans espace passe à la ligne après son tiret le plus central, comme sur le document.
    private static func cut(_ name: String) -> String {
        guard name.count > 9, !name.contains(" ") else { return name }
        let half = name.count / 2, dashes = name.indices.filter { name[$0] == "-" && $0 != name.startIndex && name.index(after: $0) != name.endIndex }
        guard let at = dashes.min(by: { abs(name.distance(from: name.startIndex, to: $0) - half) < abs(name.distance(from: name.startIndex, to: $1) - half) }) else { return name }
        return name[...at] + "\n" + name[name.index(after: at)...]
    }

    /// Le cachet de membre du kit, en une encre, calé en bas de la carte.
    private var seal: some View {
        Image(decorative: "Identity-member").resizable().scaledToFit().frame(width: 76).foregroundStyle(T.cobalt)
            .rotationEffect(.degrees(12)).offset(x: T.s2, y: T.s2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).allowsHitTesting(false)
    }

    private var spoken: String {
        blank ? "Moi" : ["Moi", name, since.map { "membre depuis \($0.lowercased())" }, shown.map { $0 ? "profil public" : "profil privé" }].compactMap { $0 }.joined(separator: ", ")
    }
}

/// Combien de demandes attendent : le nombre en affiche, Espresso dans une pastille Miel, comme les comptes de la bande.
private struct FriendCount: View {
    let n: Int
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 30
    var body: some View {
        Text("\(n)").font(.bowlby(16, .body)).foregroundStyle(T.espresso).monospacedDigit().lineLimit(1).fixedSize()
            .padding(.horizontal, T.s2).frame(minWidth: side, minHeight: side).background(T.miel, in: Capsule())
            .accessibilityHidden(true)
    }
}

// MARK: Mon portefeuille

/// Mon portefeuille : le solde en affiche, une ligne vers « Mes bons », puis le relevé en entier ; chaque ligne dit ce qui a changé le solde.
struct WalletView: View {
    @ObservedObject var model: MeModel
    @ObservedObject var shop: ShopModel
    @EnvironmentObject private var router: AppRouter
    private var active: Bool { router.path.last == .me(.woffees) }

    var body: some View {
        MeStage(screen: .woffees, title: "Mon portefeuille", value: model.releve, tone: .miel, guestTone: .miel, model: model) {
            SceneState(tone: .miel, title: "Ton passeport\nt’attend", text: "Connecte-toi pour retrouver tes woffees et tes bons.", pose: .coffeeBreak) {
                Button("Me connecter") { Haptic.action(); router.signIn(from: .woffees) }.buttonStyle(ActStyle(main: true))
            }
        } head: { releve in
            WalletHead(woffees: releve.map { router.woffees ?? $0.woffees })
        } content: { releve in
            MeColumn {
                bons
                if let releve { statement(releve) } else { MeShape(rows: 6) }
            }
        }
        .task(id: [active, router.signedIn, router.rereads] as [AnyHashable]) { if active, router.signedIn != false { await shop.follow() } }
    }

    private var bons: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            Button("Échanger à la Boutique") { Haptic.action(); router.shopHome() }.buttonStyle(ActStyle())
            TimelineView(.everyMinute) { tick in
                let usable = shop.shop?.usable(on: Heure.key(Clock.now(tick.date))).count ?? 0
                Button { router.nav.push(.shop(.bons)) } label: { NavRow(title: "Mes bons", kit: .shoppingBag, value: usable == 0 ? nil : "\(usable) à utiliser") }.buttonStyle(PressStyle())
            }
        }
    }
    @ViewBuilder private func statement(_ releve: Releve) -> some View {
        if releve.entries.isEmpty {
            VStack(alignment: .leading, spacing: T.s4) {
                CachetView(id: "premier-tampon", day: nil, side: 190, pale: true, core: .blank).frame(maxWidth: .infinity).accessibilityHidden(true)
                Text("Ton premier tampon ouvrira ce relevé.").font(.body).foregroundStyle(T.cobalt)
            }
        } else {
            MeGroup(title: "Relevé") {
                LazyVStack(spacing: 0) { ForEach(Array(releve.entries.enumerated()), id: \.offset) { _, line in ReleveLine(line: line) } } // un relevé ne se réordonne pas : la place suffit
            }
        }
    }
}

/// Le nom de l'écran, puis le solde : c'est lui le géant.
private struct WalletHead: View {
    let woffees: Int?
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            PosterFit("Mon portefeuille", tone: .miel, cap: size.isAccessibilitySize ? 48 : 34, lines: 1...1, slams: false)
            HStack(alignment: .bottom, spacing: T.s2) { amount; Spacer(minLength: 0); if !size.isAccessibilitySize { GrainView(.coffeeBreak).frame(width: 128).padding(.bottom, -T.s4) } }
        }
        .padding(.top, 72).padding(.horizontal, T.s4).padding(.bottom, 10).frame(maxWidth: .infinity, alignment: .leading)
        .background { T.miel.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed("portefeuille"))).ignoresSafeArea(edges: .top) }
        .accessibilityElement(children: .ignore).accessibilityLabel("Mon portefeuille, \(woffees.map(Releve.said) ?? "chargement")").accessibilityAddTraits(.isHeader)
        .topTitle()
    }
    private var amount: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if let woffees {
                // Très grand texte : le même nombre qu'à la Boutique ; à 48, il se lisait moins que « woffees »
                if size.isAccessibilitySize { BigCount(n: Double(woffees), size: BigCount.size(for: woffees)).foregroundStyle(T.espresso).padding(.top, T.s2) }
                else { PosterFit(Releve.figure(woffees), tone: .miel, cap: 96, lines: 1...1, ink: T.espresso) }
                Text(abs(woffees) <= 1 ? "woffee" : "woffees").font(.title3.bold()).foregroundStyle(T.espresso)
            } else { EmptyLine(width: 150, height: 84, tone: .miel); EmptyLine(width: 90, tone: .miel).padding(.top, T.s3) }
        }
        .padding(.bottom, T.s5)
    }
}

private struct ReleveLine: View {
    let line: Releve.Line
    var body: some View {
        SideBySide(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.label).font(.body.weight(.semibold))
                Text((Heure.date(line.day).map { Heure.day($0, now: Clock.now()) } ?? line.day) + " · solde \(line.balance)").font(.subheadline).foregroundStyle(T.muted)
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Text(Releve.signed(line.amount)).font(.section).fixedSize()
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s3).overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}
