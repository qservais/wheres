import SwiftUI

/// Moi : qui je suis, ce qui m'attend, puis où aller. La progression (cafés, stickers, journal) reste au Passeport.
struct MeHome: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        MePage(screen: .me, title: "Moi", parts: [.me, .contributions]) {
            MeData(part: .me, value: model.me, guest: "Connecte-toi pour garder tes adresses à visiter, tes tampons et tes stickers. Pas de mot de passe à retenir.", model: model) { me in
                identity(me)
                waiting(me)
                MeGroup {
                    MeLink(title: "À visiter", icon: "bookmark", value: me.counts.toVisit == 0 ? nil : "\(me.counts.toVisit)", to: .screen(.toVisit))
                    MeLink(title: "Mes amis", icon: "person.2", to: .screen(.friends))
                    MeLink(title: "Mes contributions", icon: "lightbulb", detail: model.contributions?.detail, to: .screen(.contributions))
                    MeLink(title: "Mon portefeuille", icon: "list.bullet.rectangle", detail: "Woffees, bons et relevé", value: "\(router.woffees ?? me.woffees)", to: .screen(.woffees))
                    MeLink(title: "Classement", icon: "trophy", to: .site("/fr/classement/"))
                }
                if me.manager || me.admin {
                    MeGroup(title: "Gérer") {
                        if me.manager { MeLink(title: "Espace gérant", icon: "storefront", to: .site("/fr/proprietaire/")) }
                        if me.admin { MeLink(title: "Gestion", icon: "tray.full", value: me.counts.gestion == 0 ? nil : "\(me.counts.gestion)", to: .site("/fr/profil/gestion/")) }
                    }
                }
            }
            MeGroup {
                if router.signedIn == false { MeLink(title: "À visiter", icon: "bookmark", to: .screen(.toVisit)) }
                MeLink(title: "Réglages", icon: "gearshape", detail: router.signedIn == false ? "Position et notifications" : "Compte, confidentialité, notifications", to: .screen(.settings))
                MeLink(title: "Aide et infos", icon: "questionmark.circle", to: .screen(.help))
            }
        }
    }

    private func identity(_ me: Me) -> some View {
        HStack(spacing: T.s3) {
            Text(me.initial).font(.section).foregroundStyle(T.crema).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 56, height: 56).background(Circle().fill(T.cobalt)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(me.name).font(.title2.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let page = me.profileUrl {
                    Button { router.visit(page) } label: { HStack(spacing: T.s1) { Text("Voir ma page publique").multilineTextAlignment(.leading); Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true) } }.font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
                } else { Text("Profil privé").font(.subheadline).foregroundStyle(T.muted) }
            }
            Spacer(minLength: 0)
        }
    }

    /// Seulement s'il y a quelque chose : une demande d'ami, une réponse récente de la rédaction.
    @ViewBuilder private func waiting(_ me: Me) -> some View {
        let news = model.contributions?.news(now: Clock.now()), n = me.counts.friendRequests
        if n > 0 || news != nil {
            MeGroup {
                if n > 0 { call(n == 1 ? "1 demande d’ami" : "\(n) demandes d’amis", "À accepter ou à refuser", icon: "person.badge.plus", to: .friends) }
                if let news { call(news.message?.title ?? news.statusLabel, news.name, icon: "checkmark.bubble", to: .contributions) }
            }
        }
    }
    /// Une ligne comme les autres ; le rond Miel dit qu'elle attend quelqu'un.
    private func call(_ title: String, _ detail: String, icon: String, to screen: MeScreen) -> some View {
        Button { router.open(screen) } label: {
            HStack(spacing: T.s3) {
                Image(systemName: icon).foregroundStyle(T.cobalt).dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(width: T.tap, height: T.tap).background(Circle().fill(T.miel)).accessibilityHidden(true)
                NavRow(title: title, detail: detail)
            }
        }
        .buttonStyle(PressStyle())
    }
}

/// Mon portefeuille : le solde, les bons à utiliser, puis le relevé en entier ; chaque ligne dit ce qui a changé le solde.
struct WalletView: View {
    @ObservedObject var model: MeModel
    @ObservedObject var shop: ShopModel
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        MePage(screen: .woffees, title: "Mon portefeuille", parts: [.woffees]) {
            MeData(part: .woffees, value: model.releve, guest: "Connecte-toi pour retrouver tes woffees et tes bons.", model: model) { releve in
                PosterText(text: Releve.said(releve.woffees), font: .poster).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader)
                Button("Échanger à la Boutique") { Haptic.action(); router.shopHome() }.buttonStyle(ActStyle())
                TimelineView(.everyMinute) { tick in bons(now: Clock.now(tick.date)) }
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

    private func bons(now: Date) -> some View {
        let usable = shop.shop?.usable(on: Heure.key(now)) ?? []
        return VStack(alignment: .leading, spacing: T.s3) {
            SectionTitle(text: "Mes bons")
            if shop.failed { OfflineBanner(text: "Le site ne répond pas : tes bons peuvent dater. Tire vers le bas pour réessayer.") }
            ForEach(usable.prefix(3)) { BonTicket(bon: $0, now: now) }
            if let all = shop.shop, all.signedIn {
                if usable.isEmpty { Text("Aucun bon à utiliser.").font(.body).foregroundStyle(T.cobalt) }
                if !all.bons.isEmpty { Button { router.nav.push(.shop(.bons)) } label: { NavRow(title: "Tous mes bons", value: "\(all.bons.count)") }.buttonStyle(PressStyle()) }
            } else if !shop.failed { Waiting(label: "Chargement de tes bons").frame(height: 60) }
        }
    }
}
private struct ReleveLine: View {
    let line: Releve.Line
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: T.s3) {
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
