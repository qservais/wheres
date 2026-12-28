import SwiftUI

/// La racine du Passeport : la page ouverte, avec ses derniers cachets et la place du prochain, sous la progression de la ville ; mes stickers
/// et le prochain à décrocher ; puis la semaine, les quartiers et le reste. Du papier, de l'encre, des stickers : les chiffres accompagnent, ils ne tiennent pas l'écran.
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
                    if case .waiting = model.heard.shown { PassportShape() }
                    else { MemberGate(heard: model.heard, waiting: "Chargement de ton passeport", retry: model.retry, content: page) }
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
            VStack(alignment: .leading, spacing: T.s4) {
                if let city = p.active { CityPage(city: city) } else { blank }
                VStack(spacing: 0) {
                    PassportBook(recent: p.recent, passport: model)
                    if !p.recent.isEmpty { PassportRow(title: "Tout mon journal", path: "/fr/passport/journal/") }
                }
            }
            board(p).id("planche")
            if p.streak != nil || p.quest != nil { WeekNote(streak: p.streak, quest: p.quest).id("semaine") }
            if let city = p.active { districts(p.districts(of: city.slug), city.name).id("quartiers") }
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

    /// La première fois : une vraie page, vierge, et sa première place.
    private var blank: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            PosterText(text: "Ton passeport est vierge", font: .poster).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text("Pousse la porte d’un café, puis touche le tampon jaune. Il t’attend ici.").font(.body).fixedSize(horizontal: false, vertical: true)
            Button("Trouver un café") { router.choose(.home) }.buttonStyle(ActStyle(main: true))
        }
        .foregroundStyle(T.cobalt)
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
            if let next = p.next ?? p.goals.first.map({ ($0, $0.text) }) { // passeport vierge : le premier à décrocher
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

/// Où j'en suis dans cette ville : son nom, son visa, le compte et la suite. Compact, pour laisser la place à la page.
struct CityPage: View {
    let city: Passport.City
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(alignment: .center, spacing: T.s3) {
                VStack(alignment: .leading, spacing: 2) {
                    PosterText(text: city.name, font: .poster).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(count).font(.body.bold())
                    if city.complete { Text("Ville complète.").font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if city.stamp != nil, !size.isAccessibilitySize { StickerArt(path: city.stamp, side: 96).rotationEffect(.degrees(-3)) }
            }
            line {
                if let p = city.progress, p.target > 0 { InkBar(share: Double(p.current) / Double(p.target)) } else if !size.isAccessibilitySize { Spacer(minLength: 0) }
                if !city.complete { Button("Explorer") { router.go(city.path + "?nonvisites=1#toutes") }.buttonStyle(SmallAct(main: true)).fixedSize().accessibilityLabel("Explorer \(city.name), les cafés pas encore visités") }
            }
        }
        .foregroundStyle(T.cobalt)
    }
    private var count: String { city.progress.map { "\(plural($0.current, "café", "cafés")) sur \($0.target)" } ?? plural(city.cafes, "café exploré", "cafés explorés") }
}

/// Le Passeport avant sa première réponse : sa forme, sans rien inventer. Elle ne lit aucune donnée, donc rien d'un autre membre.
private struct PassportShape: View {
    @State private var wide: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        PageShape(label: "Chargement de ton passeport") {
            VStack(alignment: .leading, spacing: T.s6) { // les mêmes étages que `page` et CityPage : le contenu arrive sans rien déplacer
                VStack(alignment: .leading, spacing: T.s4) {
                    VStack(alignment: .leading, spacing: T.s2) {
                        HStack(alignment: .center, spacing: T.s3) {
                            VStack(alignment: .leading, spacing: 2) { PosterText(text: "Ville", font: .poster); Text("Tes cafés ici").font(.body.bold()) }.frame(maxWidth: .infinity, alignment: .leading)
                            if !size.isAccessibilitySize { T.paperLo.frame(width: 88, height: 60).rotationEffect(.degrees(-3)).frame(width: 96, height: 96) }
                        }
                        line { InkBar(share: 0); Button("Explorer") {}.buttonStyle(SmallAct()).fixedSize().unredacted().hidden().overlay { Capsule().fill(T.paperLo) } }
                    }
                    VStack(spacing: 0) {
                        Leaf(visits: [], first: false, wide: wide, open: { _ in }, stamp: {}, waiting: true)
                        if !size.isAccessibilitySize { Text("Les mois").font(.subheadline.weight(.semibold)).frame(height: T.tap) }
                        NavRow(title: "Tout mon journal")
                    }
                    .background { GeometryReader { g in Color.clear.onAppear { wide = g.size.width }.onChange(of: g.size.width) { wide = $0 } } }
                }
                VStack(alignment: .leading, spacing: T.s3) {
                    SectionTitle(text: "Ma planche")
                    Rangs(columns: 3, gap: T.s2, rowGap: T.s4) { ForEach(0..<6, id: \.self) { _ in Circle().fill(T.paperLo).frame(width: art, height: art).frame(maxWidth: .infinity) } }
                        .padding(.vertical, T.s5).padding(.horizontal, T.s2).background(T.paperHi)
                }
            }
        }
    }
    private var art: CGFloat { size.isAccessibilitySize ? 80 : 96 }
    private var line: AnyLayout { size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3)) }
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
                    if s.joker { Text("Joker utilisé\u{00A0}: la semaine sautée est pardonnée.") }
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
                Text("Gratuit, sans mot de passe à retenir. Déjà membre\u{00A0}? C’est le même bouton.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: T.s4) {
                Text("Passeport d’exemple").font(.footnote.bold()).padding(.horizontal, T.s3).padding(.vertical, 6).background(Capsule().fill(T.miel))
                StickerArt(path: "/brand/city-stamps/png/liege.png", side: 148).rotationEffect(.degrees(-3))
                sheet(Self.districts); Hairline(); sheet(Self.stickers)
            }
            .padding(T.s4).frame(maxWidth: .infinity).background(T.paperHi)
            .accessibilityElement(children: .ignore).accessibilityLabel("Passeport d’exemple\u{00A0}: le visa de Liège, quatre stickers de quartier et quatre stickers de visite.")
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
