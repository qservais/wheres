import SwiftUI

/// Moi : qui je suis, ce qui m'attend, puis où aller. La progression (cafés, stickers, journal) reste au Passeport.
struct MeHome: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        MePage(screen: .me, title: "Moi", parts: [.me, .contributions]) {
            // Les contributions ajoutent une nouvelle en haut et un détail à leur ligne : elles arrivent avec le reste, pas après.
            MeData(part: .me, value: model.contributions != nil || model.failed.contains(.contributions) ? model.me : nil, guest: "Connecte-toi pour garder tes adresses à visiter, tes tampons et tes stickers. Pas de mot de passe à retenir.", model: model) { me in
                VStack(alignment: .leading, spacing: T.s4) {
                    Holder(me: me, active: router.path.last == .me(.me))
                    news(me)
                }
                MeGroup(title: "Mon activité") {
                    MeLink(title: "À visiter", value: me.counts.toVisit == 0 ? nil : "\(me.counts.toVisit)", to: .screen(.toVisit))
                    MeLink(title: "Mes amis", value: me.counts.friendRequests == 0 ? nil : plural(me.counts.friendRequests, "demande", "demandes"), to: .screen(.friends))
                    MeLink(title: "Mes contributions", detail: model.contributions?.detail, to: .screen(.contributions))
                    MeLink(title: "Classement", to: .site("/fr/classement/"))
                }
                if me.manager || me.admin {
                    MeGroup(title: "Gérer") {
                        if me.manager { MeLink(title: "Espace gérant", to: .site("/fr/proprietaire/")) }
                        if me.admin { MeLink(title: "Gestion", value: me.counts.gestion == 0 ? nil : "\(me.counts.gestion)", to: .site("/fr/profil/gestion/")) }
                    }
                }
            }
            // Hors de ce qui vient du compte : ces écrans s'ouvrent aussi sans réponse, et sans compte.
            MeGroup(title: router.asGuest ? nil : "Mon compte") {
                if router.asGuest { MeLink(title: "À visiter", to: .screen(.toVisit)) }
                else { MeLink(title: "Mon portefeuille", detail: "Woffees, bons et relevé", value: router.woffees.map(Releve.figure), to: .screen(.woffees)) }
                MeLink(title: "Réglages", detail: router.asGuest ? "Rappels, position et notifications" : "Compte, confidentialité, rappels", to: .screen(.settings))
            }
            MeGroup { MeLink(title: "Aide et infos", to: .screen(.help)) }
        }
    }

    /// En une ligne chacune : quelqu'un attend ma réponse, en miel ; la rédaction vient de me donner la sienne, en contour.
    @ViewBuilder private func news(_ me: Me) -> some View {
        let n = me.counts.friendRequests
        if n > 0 { call(n == 1 ? "Une demande d’ami t’attend" : "\(n) demandes d’amis t’attendent", icon: "person.badge.plus", to: .friends, waits: true) }
        if let c = model.contributions?.news(now: Clock.now()) { call(c.message?.title ?? "\(c.name) : \(c.statusLabel.prefix(1).lowercased())\(c.statusLabel.dropFirst())", icon: "checkmark.bubble", to: .contributions) }
    }
    private func call(_ text: String, icon: String, to screen: MeScreen, waits: Bool = false) -> some View {
        Button { router.open(screen) } label: {
            HStack(spacing: T.s2) {
                Image(systemName: icon).dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
                Text(text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.footnote.bold()).dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
            }
            .font(.subheadline.bold()).foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.vertical, T.s2).frame(minHeight: T.tap)
            .background(RoundedRectangle(cornerRadius: T.s5).fill(waits ? T.miel : T.paperHi)).overlay(RoundedRectangle(cornerRadius: T.s5).strokeBorder(T.cobalt, lineWidth: waits ? 0 : T.stroke)).dynamicTypeSize(...DynamicTypeSize.accessibility1) // une nouvelle, pas une affiche : elle ne chasse pas le reste de l’écran
        }
        .buttonStyle(PressStyle())
    }
}

/// Le titulaire du passeport : son nom, son dernier cachet et ses derniers stickers. Tout le reste est au Passeport, qu'un toucher ouvre.
private struct Holder: View {
    let me: Me
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    @State private var heard = Heard<Passport>()
    @State private var round = 0
    /// Rien n'est encore venu : la place est gardée, vide.
    @State private var waiting = true
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            VStack(alignment: .leading, spacing: 0) {
                PosterText(text: me.name.hasPrefix("@") ? String(me.name.dropFirst()) : me.name, font: .poster).accessibilityAddTraits(.isHeader)
                if let page = me.profileUrl {
                    Button { router.visit(page) } label: { MoreText(text: "Ma page publique", font: .subheadline.weight(.semibold)) }.buttonStyle(PressStyle())
                } else { Text("Profil privé").font(.subheadline).foregroundStyle(T.muted) }
            }
            let known = heard.value ?? router.passport.heard.value
            if let p = known, p.cafes > 0 {
                strip([plural(p.cafes, "café", "cafés"), p.stickerCount > 0 ? plural(p.stickerCount, "sticker", "stickers") : nil].compactMap { $0 }.joined(separator: ", "), open: { router.go("/fr/passport/") }) {
                    ViewThatFits(in: .horizontal) { stuck(p, 3); stuck(p, 2); stuck(p, 1) }
                }
                .accessibilityHint("Ouvre ton passeport")
            } else if known != nil { strip("Ton premier tampon", open: router.stampHere) { blank }.accessibilityHint("Lance le tampon") }
            else if waiting { strip("12 cafés, 3 stickers", open: {}) { blank }.hidden() }
            else { strip("Ouvrir mon passeport", open: { router.go("/fr/passport/") }) { blank } } // une panne : ni chiffre, ni trou
        }
        .foregroundStyle(T.cobalt)
        .task(id: [active, router.signedIn, router.rereads, round] as [AnyHashable]) { if active { await read() } }
        .onReceive(router.passport.$life.dropFirst()) { _ in heard = Heard() }
        .onReceive(router.passport.$round.dropFirst()) { round = $0 }
    }
    /// Toujours la même place, quoi qu'on sache : ce qui suit ne bouge pas sous le doigt.
    private func strip<Art: View>(_ said: String, open: @escaping () -> Void, @ViewBuilder art: () -> Art) -> some View {
        let art = art()
        return Button(action: open) {
            VStack(alignment: .leading, spacing: T.s2) { art.frame(height: 104); Text(said).font(.body.bold()).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
    /// Un cachet vide, à l'encre pâle.
    private var blank: some View { CachetBare(id: "premier-tampon", side: 104).opacity(0.45) }
    /// L'encre d'abord, puis les stickers, collés l'un sur l'autre comme sur une couverture.
    private func stuck(_ p: Passport, _ n: Int) -> some View {
        HStack(spacing: -T.s2) {
            if let v = p.recent.first { CachetView(id: v.id, day: v.day, side: 104).padding(.trailing, T.s4) }
            ForEach(p.latest.prefix(n)) { s in StickerArt(path: s.art, side: 84).rotationEffect(.degrees(Cachet.tilt(sticker: s.id))) }
        }
    }
    /// Lire seulement : c'est le Passeport qui demande les stickers mérités et les fait découvrir.
    private func read() async {
        guard router.signedIn == true else { return }
        let life = router.passport.life, answer = await router.relay("/api/me/passport/")
        guard life == router.passport.life, !Task.isCancelled else { return }
        heard.hear(answer, Passport.init); waiting = false
    }
}

/// Mon portefeuille : le solde, une ligne vers « Mes bons », puis le relevé en entier ; chaque ligne dit ce qui a changé le solde.
struct WalletView: View {
    @ObservedObject var model: MeModel
    @ObservedObject var shop: ShopModel
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        MePage(screen: .woffees, title: "Mon portefeuille", parts: [.woffees]) {
            MeData(part: .woffees, value: model.releve, guest: "Connecte-toi pour retrouver tes woffees et tes bons.", model: model) { releve in
                PosterText(text: Releve.said(router.woffees ?? releve.woffees), font: .lead).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader)
                Button("Échanger à la Boutique") { Haptic.action(); router.shopHome() }.buttonStyle(ActStyle())
                TimelineView(.everyMinute) { tick in
                    let usable = shop.shop?.usable(on: Heure.key(Clock.now(tick.date))).count ?? 0
                    Button { router.nav.push(.shop(.bons)) } label: { NavRow(title: "Mes bons", value: usable == 0 ? nil : "\(usable) à utiliser") }.buttonStyle(PressStyle())
                }
                if releve.entries.isEmpty {
                    Text("Ton premier tampon ouvrira ce relevé.").font(.body).foregroundStyle(T.cobalt)
                } else {
                    SectionTitle(text: "Relevé")
                    LazyVStack(spacing: 0) { ForEach(Array(releve.entries.enumerated()), id: \.offset) { _, line in ReleveLine(line: line) } } // un relevé ne se réordonne pas : la place suffit
                }
            }
        }
        .task(id: [router.path.last == .me(.woffees), router.signedIn, router.rereads] as [AnyHashable]) { if router.path.last == .me(.woffees), router.signedIn != false { await shop.follow() } }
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
            Text(Releve.signed(line.amount)).font(.body.bold().monospacedDigit())
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s3).overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}
