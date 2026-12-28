import SwiftUI

/// Moi : qui je suis, ce qui m'attend, puis où aller. La progression (cafés, stickers, journal) reste au Passeport.
struct MeHome: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        MePage(screen: .me, title: "Moi", parts: [.me, .contributions]) {
            MeData(part: .me, value: model.me, guest: "Connecte-toi pour garder tes adresses à visiter, tes tampons et tes stickers. Pas de mot de passe à retenir.", model: model) { me in
                VStack(alignment: .leading, spacing: T.s3) {
                    WhoHead(initial: me.initial, name: me.name) {
                        if let page = me.profileUrl {
                            Button { router.visit(page) } label: { MoreText(text: "Ma page publique", font: .subheadline.weight(.semibold)) }.buttonStyle(PressStyle())
                        } else { Text("Profil privé").font(.subheadline).foregroundStyle(T.muted) }
                    }
                    news(me)
                }
                MeGroup(title: "Mon activité") {
                    MeLink(title: "À visiter", icon: "bookmark", value: me.counts.toVisit == 0 ? nil : "\(me.counts.toVisit)", to: .screen(.toVisit))
                    MeLink(title: "Mes amis", icon: "person.2", value: me.counts.friendRequests == 0 ? nil : plural(me.counts.friendRequests, "demande", "demandes"), to: .screen(.friends))
                    MeLink(title: "Mes contributions", icon: "lightbulb", detail: model.contributions?.detail, to: .screen(.contributions))
                    MeLink(title: "Classement", icon: "trophy", to: .site("/fr/classement/"))
                }
                if me.manager || me.admin {
                    MeGroup(title: "Gérer") {
                        if me.manager { MeLink(title: "Espace gérant", icon: "storefront", to: .site("/fr/proprietaire/")) }
                        if me.admin { MeLink(title: "Gestion", icon: "tray.full", value: me.counts.gestion == 0 ? nil : "\(me.counts.gestion)", to: .site("/fr/profil/gestion/")) }
                    }
                }
            }
            // Hors de ce qui vient du compte : ces écrans s'ouvrent aussi sans réponse, et sans compte.
            MeGroup(title: router.signedIn == false ? nil : "Mon compte") {
                if router.signedIn == false { MeLink(title: "À visiter", icon: "bookmark", to: .screen(.toVisit)) }
                else { MeLink(title: "Mon portefeuille", icon: "list.bullet.rectangle", detail: "Woffees, bons et relevé", value: router.woffees.map(Releve.figure), to: .screen(.woffees)) }
                MeLink(title: "Réglages", icon: "gearshape", detail: router.signedIn == false ? "Rappels, position et notifications" : "Compte, confidentialité, rappels", to: .screen(.settings))
            }
            MeGroup { MeLink(title: "Aide et infos", icon: "questionmark.circle", to: .screen(.help)) }
        }
    }

    /// Une seule nouvelle, en une ligne : quelqu'un attend ma réponse ; sinon, la rédaction vient de me donner la sienne. Le reste se lit dans les lignes.
    @ViewBuilder private func news(_ me: Me) -> some View {
        let n = me.counts.friendRequests
        if n > 0 { call(n == 1 ? "Une demande d’ami t’attend" : "\(n) demandes d’amis t’attendent", icon: "person.badge.plus", to: .friends) }
        else if let c = model.contributions?.news(now: Clock.now()) { call("\(c.name) : \(c.statusLabel.prefix(1).lowercased())\(c.statusLabel.dropFirst())", icon: "checkmark.bubble", to: .contributions) }
    }
    private func call(_ text: String, icon: String, to screen: MeScreen) -> some View {
        Button { router.open(screen) } label: {
            HStack(spacing: T.s2) {
                Image(systemName: icon).dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
                Text(text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.footnote.bold()).dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
            }
            .font(.subheadline.bold()).foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.vertical, T.s2).frame(minHeight: T.tap)
            .background(RoundedRectangle(cornerRadius: T.s5).fill(T.miel)).dynamicTypeSize(...DynamicTypeSize.accessibility1) // une nouvelle, pas une affiche : elle ne chasse pas le reste de l’écran
        }
        .buttonStyle(PressStyle())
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
