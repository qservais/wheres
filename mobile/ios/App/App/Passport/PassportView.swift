import SwiftUI

/// La racine du Passeport, dans l'ordre où l'on vient la voir : où j'en suis dans ma ville, mes derniers cachets, ma planche, mes quartiers ;
/// la semaine et le reste ensuite. Du papier, de l'encre, des stickers : les chiffres accompagnent, ils ne tiennent pas l'écran.
struct PassportView: View {
    @ObservedObject var model: PassportModel
    let active: Bool
    let toTop: Int
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @State private var open: Passport.Slot?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    MemberGate(heard: model.heard, waiting: "Chargement de ton passeport", retry: model.retry, content: page)
                }
                .padding(.horizontal, T.s4).padding(.top, T.s3).padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading)
                .background(GrainProbe()).id("haut")
            }
            .modifier(GrainScroll(active: active))
            .refreshable { await model.refresh() }
            .onChange(of: toTop) { _ in if active { withAnimation(Motion.change) { proxy.scrollTo("haut", anchor: .top) } } }
            .onChange(of: router.anchor) { a in if active, let a { proxy.scrollTo(a, anchor: .top) } } // pilote de debug
        }
        .background(T.crema.ignoresSafeArea())
        .sheet(item: $open) { StickerSheet(slot: $0).environmentObject(router) }
        .onAppear { model.shown() }
    }

    private func page(_ p: Passport) -> some View {
        VStack(alignment: .leading, spacing: T.s6) {
            if let city = p.active { CityPage(city: city) } else { empty }
            if !p.recent.isEmpty { stamps(p) }
            board(p).id("planche")
            if let city = p.active { districts(p.districts(of: city.slug), city.name).id("quartiers") }
            if p.streak != nil || p.quest != nil { WeekNote(streak: p.streak, quest: p.quest).id("semaine") }
            let others = p.cities.filter { $0.slug != p.active?.slug }
            if !others.isEmpty {
                VStack(alignment: .leading, spacing: T.s1) {
                    SectionTitle(text: "Mes autres villes")
                    ForEach(others) { c in Button { router.nav.push(.passport(.city(c.slug))) } label: { NavRow(title: c.name, detail: plural(c.cafes, "café exploré", "cafés explorés")) }.buttonStyle(PressStyle()) }
                }
            }
            VStack(spacing: 0) {
                PassportRow(title: "Mon mois", detail: "Tes petites manies", path: "/fr/passport/mois/")
                PassportRow(title: "Mon année en cafés", path: "/fr/passport/annee/")
                PassportRow(title: "Mon portefeuille", detail: "Woffees, bons et relevé", path: "/fr/passport/portefeuille/")
                PassportRow(title: "Mon document", detail: "Couverture et feuillet d’identité", path: "/fr/passport/document/")
                if p.cafes < 5 { PassportRow(title: "Ajouter des visites passées", path: "/fr/passport/remplir/") }
            }
            .id("suite")
        }
    }

    private var empty: some View {
        StateMessage(title: "Ton passeport est vierge", text: "Il attend son premier tampon. Pousse la porte d’un café, puis touche le tampon jaune.", drawing: "Vide") {
            Button("Trouver un café") { router.choose(.home) }.buttonStyle(ActStyle(main: true))
        }
    }

    // MARK: Derniers cachets

    private func stamps(_ p: Passport) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            SectionTitle(text: "Mes derniers passages")
            if size.isAccessibilitySize { ForEach(p.recent.prefix(3)) { v in stamp(v, side: 112).frame(maxWidth: .infinity) } }
            else { Rangs(columns: 3, gap: T.s2) { ForEach(p.recent.prefix(3)) { v in stamp(v, side: 96) } } }
            PassportRow(title: "Tout mon journal", path: "/fr/passport/journal/")
        }
    }
    private func stamp(_ v: Passport.Visit, side: CGFloat) -> some View {
        Button { router.go(v.place.path) } label: {
            VStack(spacing: T.s2) {
                CachetView(id: v.id, day: v.day, side: side)
                Text(v.place.shortName).font(.subheadline.bold()).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel("\(v.place.shortName), \(Jour.full(v.day)), \(v.status.label)").accessibilityAddTraits(.isButton)
    }

    // MARK: Planche

    private func board(_ p: Passport) -> some View {
        let stuck = model.stickers
        return VStack(alignment: .leading, spacing: T.s3) {
            SectionTitle(text: "Ma planche")
            if stuck.isEmpty {
                Text("Ta planche est vierge. Tamponne ton passeport dans un café pour coller ton premier sticker.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            } else {
                Rangs(columns: 3, gap: T.s2, rowGap: T.s4) { ForEach(stuck.prefix(6)) { s in StickerCell(slot: .held(s), side: size.isAccessibilitySize ? 80 : 96, named: false) { open = $0 } } }
                    .padding(.vertical, T.s5).padding(.horizontal, T.s2).background(T.paperHi) // une feuille, bords nets
            }
            if let next = p.next {
                Button { open = .toWin(next.goal) } label: {
                    HStack(spacing: T.s3) {
                        StickerArt(path: next.goal.art, side: 56, won: false)
                        VStack(alignment: .leading, spacing: T.s2) {
                            Text(next.text).font(.subheadline.bold()).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            InkBar(share: next.goal.share)
                        }
                    }
                    .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.rowH, alignment: .leading)
                }
                .buttonStyle(PressStyle()).accessibilityElement(children: .combine)
            }
            PassportRow(title: "Voir ma planche", detail: p.stickerCount == 0 ? nil : plural(p.stickerCount, "sticker obtenu", "stickers obtenus"), path: "/fr/passport/planche/")
        }
    }

    // MARK: Quartiers

    @ViewBuilder private func districts(_ slots: [Passport.Slot], _ city: String) -> some View {
        if !slots.isEmpty {
            VStack(alignment: .leading, spacing: T.s3) {
                SectionTitle(text: "Quartiers de \(city)")
                if size.isAccessibilitySize { ForEach(slots) { s in StickerCell(slot: s, side: 96, mixed: true) { open = $0 } } }
                else { Rangs(columns: 4, gap: T.s2, rowGap: T.s4) { ForEach(slots) { s in StickerCell(slot: s, side: 68, mixed: true) { open = $0 } } } }
            }
        }
    }
}

/// La page de la ville en cours : son nom, son visa, et une case d'encre par café visité.
struct CityPage: View {
    let city: Passport.City
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            HStack(alignment: .top, spacing: T.s3) {
                VStack(alignment: .leading, spacing: T.s1) {
                    Text(city.name.poster).font(.poster).minimumScaleFactor(0.5).lineLimit(size.isAccessibilitySize ? nil : 1).accessibilityAddTraits(.isHeader)
                    Text(plural(city.cafes, "café exploré", "cafés explorés")).font(.body.bold())
                    if let hint = city.progress?.hint { Text(hint).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                    else if city.complete { Text("Ville complète.").font(.subheadline).foregroundStyle(T.muted) }
                }
                Spacer(minLength: 0)
                if city.stamp != nil, !size.isAccessibilitySize { StickerArt(path: city.stamp, side: 132).rotationEffect(.degrees(-3)) }
            }
            if let p = city.progress, p.target > 0 {
                Group {
                    if p.target <= 80 { Rangs(cell: 18, gap: 7, rowGap: 9) { ForEach(0..<p.target, id: \.self) { Hole(inked: $0 < p.current) } } }
                    else { InkBar(share: Double(p.current) / Double(p.target)) } // une très grande ville : les cases ne se compteraient plus
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("Progression de la ville").accessibilityValue("\(p.current) sur \(p.target)")
                if !city.complete { Button("Continuer à explorer") { router.go(city.path + "?nonvisites=1#toutes") }.buttonStyle(ActStyle(main: true)) }
            }
        }
        .foregroundStyle(T.cobalt)
    }
}

/// Une case de la ville : encrée quand le café est visité.
private struct Hole: View {
    let inked: Bool
    var body: some View {
        ZStack { if inked { Circle().fill(T.tomate) } else { Circle().strokeBorder(T.cobalt.opacity(0.45), lineWidth: T.stroke) } }.frame(width: 18, height: 18)
    }
}

/// « Cette semaine » : la série et la quête, avec les phrases du site.
private struct WeekNote: View {
    let streak: Passport.Streak?
    let quest: Passport.Quest?
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            SectionTitle(text: "Cette semaine")
            if let s = streak {
                VStack(alignment: .leading, spacing: T.s1) {
                    Label(s.weeks > 0 ? "Série de \(plural(s.weeks, "semaine", "semaines"))" : "Pas de série en cours", systemImage: s.thisWeek ? "checkmark.circle.fill" : "circle").font(.body.bold())
                    Text(s.thisWeek ? "Semaine validée." : s.weeks > 0 ? "Un café confirmé sur place avant dimanche la prolonge." : "Un café confirmé sur place cette semaine en lance une.")
                    if s.joker { Text("Joker utilisé : la semaine sautée est pardonnée.") }
                    if s.best > s.weeks { Text("Record : \(plural(s.best, "semaine", "semaines")).").foregroundStyle(T.muted) }
                }
                .accessibilityElement(children: .combine)
            }
            if streak != nil, quest != nil { Hairline() }
            if let q = quest {
                VStack(alignment: .leading, spacing: T.s1) {
                    Label(q.label, systemImage: q.done ? "checkmark.circle.fill" : "flag").font(.body.bold())
                    Text(q.done ? "Réussie. Prime de \(plural(q.woffees, "woffee", "woffees")) versée. Prochaine quête lundi." : "Une visite confirmée sur place avant dimanche soir, et c’est \(plural(q.woffees, "woffee", "woffees")).")
                }
                .accessibilityElement(children: .combine)
                if !q.done { Button(q.cta) { router.go(q.href) }.buttonStyle(ActStyle()) }
            }
        }
        .font(.subheadline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
    }
}

/// L'invité : un passeport d'exemple, dit comme tel, sans un chiffre, et l'invitation à ouvrir le sien.
struct GuestPassport: View {
    @EnvironmentObject private var router: AppRouter
    private static let png = "/brand/stickers/png/"
    private static let districts = ["07-outremeuse", "08-hors-chateau", "09-centre-liege", "quartiers/guillemins"], stickers = ["01-first-sip", "36-premier-tampon", "46-specialite", "31-tour-liege"]
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            VStack(alignment: .leading, spacing: T.s3) {
                SectionTitle(text: "Ton passeport café")
                Text("Un tampon par café visité, des stickers à collectionner quartier par quartier.").font(.body).fixedSize(horizontal: false, vertical: true)
                Button("Créer mon passeport") { router.passportSignIn() }.buttonStyle(ActStyle(main: true))
                Text("Gratuit, sans mot de passe à retenir. Déjà membre ? C’est le même bouton.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: T.s4) {
                Text("Passeport d’exemple").font(.footnote.bold()).padding(.horizontal, T.s3).padding(.vertical, 6).background(Capsule().fill(T.miel))
                StickerArt(path: "/brand/city-stamps/png/liege.png", side: 148).rotationEffect(.degrees(-3))
                sheet(Self.districts); Hairline(); sheet(Self.stickers)
            }
            .padding(T.s4).frame(maxWidth: .infinity).background(T.paperHi)
            .accessibilityElement(children: .ignore).accessibilityLabel("Passeport d’exemple : le visa de Liège, quatre stickers de quartier et quatre stickers de visite.")
        }
        .foregroundStyle(T.cobalt)
    }
    private func sheet(_ names: [String]) -> some View {
        Rangs(columns: 4, gap: T.s2) { ForEach(names, id: \.self) { n in StickerArt(path: Self.png + n + ".png", side: 68).rotationEffect(.degrees(Cachet.tilt(sticker: n))) } }
    }
}

/// Un écran du Passeport, posé sur n'importe quelle pile.
struct PassportDestination: View {
    let screen: PassportScreen
    let active: Bool
    @ObservedObject var model: PassportModel
    @EnvironmentObject private var router: AppRouter
    var body: some View { content.id(screen) } // le même écran, demandé avec un autre filtre, repart de celui-ci
    @ViewBuilder private var content: some View {
        switch screen {
        case .journal(let filter): JournalScreen(filter: filter, active: active, passport: model)
        case .board(let view): BoardScreen(view: view, active: active, model: model)
        case .month(let month): MonthScreen(active: active, passport: model, month: month)
        case .year: YearScreen(active: active, passport: model)
        case .document: DocumentScreen(active: active, passport: model)
        case .fill(let city): FillScreen(city: city ?? API.city, active: active, passport: model, model: router.write)
        case .city(let slug): CityScreen(slug: slug, active: active, model: model)
        }
    }
}
