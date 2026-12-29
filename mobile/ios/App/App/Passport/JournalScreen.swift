import SwiftUI

/// « Mon journal » : un cahier à trous. Les passages, mois par mois, ou les cafés. Un passage ouvre son café ; le corriger ouvre sa feuille.
struct JournalScreen: View {
    let active: Bool
    @ObservedObject var passport: PassportModel
    @StateObject private var model: JournalModel
    @State private var sorting = false
    /// Le mois qu'on lit, sur l'onglet.
    @State private var month: String?
    @State private var tight = false
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still

    init(filter: JournalFilter, active: Bool, passport: PassportModel) {
        self.active = active; self.passport = passport
        _model = StateObject(wrappedValue: JournalModel(filter: filter))
    }
    /// Ce que l'étiquette du titre prend sur la page du cahier.
    private static let bite: CGFloat = 48
    private struct Key: Equatable { let path: String, round: Int, life: Int }

    private var big: Bool { size.isAccessibilitySize }
    private var guest: Bool { model.heard.shown == .guest }

    var body: some View {
        ScrollViewReader { roll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TapedTitle("Mon journal", size: .points(29)).compositingGroup().shadow(color: T.espresso.opacity(0.2), radius: 0, x: 3, y: 4) // à plat, sans flou : le papier de l'étiquette a la teinte de la page
                        .topTitle().padding(.leading, big ? T.s4 : 38).padding(.trailing, T.s4).padding(.bottom, -Self.bite).zIndex(1)
                    sheet
                }
                .frame(maxWidth: .infinity, alignment: .leading).background(GrainProbe())
                .background(T.crema) // le bureau descend jusqu'au bord du cahier, quelle que soit la hauteur du titre
                .background { GeometryReader { g in Color.clear.onAppear { tight = g.size.width < 350 }.onChange(of: g.size.width) { tight = $0 < 350 } } }
            }
            .modifier(GrainScroll(active: active))
            .refreshable { await router.passport.refresh() }
            .onPreferenceChange(MonthPast.self) { past in read(past) }
            .overlay(alignment: .topTrailing) { tab(roll) }
        }
        .background { VStack(spacing: 0) { T.crema.frame(height: 220); T.paperHi }.ignoresSafeArea() } // le bureau en haut, le cahier jusqu'en bas
        .screenTop(title: "Mon journal") {
            if !guest {
                if !model.filter.cafes { sorter }
                Button { router.go("/fr/passport/remplir/") } label: { KitIcon(.plus, size: 22).frame(width: T.tap, height: T.tap) }.accessibilityLabel("Ajouter des visites passées")
            }
        }
        .sheet(isPresented: $sorting) { JournalSorting(model: model) }
        .task(id: Key(path: model.filter.api(), round: passport.round, life: passport.life)) { model.sync(router, round: passport.round, life: passport.life) }
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            if guest { GuestPassport() } else {
                Seg(label: "Vue du journal", items: [(false, "Passages"), (true, "Mes cafés")], on: model.filter.cafes) { cafes in
                    model.filter.cafes = cafes
                    if cafes { model.filter.cafe = nil }
                }
                .padding(.trailing, big ? 0 : Carnet.tab)
                if model.filter.cafes { album } else { chosen; passages }
            }
        }
        .padding(.leading, big ? T.s4 : Carnet.text).padding(.trailing, T.s4).padding(.top, Self.bite + T.s4).padding(.bottom, T.s6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .top) {
                T.paperHi
                if !big { CarnetBinding() }
                PaperEdge()
            }
        }
    }

    private func retry() { passport.retry() }

    // MARK: Filtres

    private var sorter: some View {
        let count = JournalChoice.all(model).filter { $0.on != nil }.count
        return Button { sorting = true } label: {
            KitIcon(.sliders, size: 22).frame(width: T.tap, height: T.tap)
                .overlay(alignment: .topTrailing) { if count > 0 { Circle().fill(T.tomate).frame(width: 9, height: 9).overlay(Circle().strokeBorder(T.cobalt, lineWidth: 1)).padding(9) } }
        }
        .accessibilityLabel("Filtres").accessibilityValue(count == 0 ? "Tout" : plural(count, "filtre actif", "filtres actifs"))
    }

    /// Ce qui est filtré se lit sur la page, et s'y retire d'un doigt.
    @ViewBuilder private var chosen: some View {
        let on = JournalChoice.all(model).filter { $0.on != nil }
        if !on.isEmpty {
            Flow { ForEach(on) { c in FilterChip(label: c.on ?? c.name, on: true) { model.filter[keyPath: c.key] = nil } } }
                .padding(.trailing, big ? 0 : Carnet.tab)
        }
    }

    // MARK: Passages

    private var passages: some View {
        MemberGate(heard: model.heard, waiting: "Chargement de ton journal", retry: retry) { log in
            if log.visits.isEmpty {
                if model.filter.isEmpty {
                    StateMessage(title: "Rien d’écrit pour l’instant", text: "Ton passeport attend son premier tampon.", pose: .coffeeBreak) { Button("Trouver un café") { router.choose(.home) }.buttonStyle(ActStyle(main: true)) }
                } else {
                    StateMessage(title: "Aucun passage", text: "Rien ne correspond à ces filtres.", pose: .lookout) { Button("Tout effacer") { model.filter = JournalFilter() }.buttonStyle(ActStyle()) }
                }
            } else {
                Text(plural(log.total, "passage", "passages")).font(.subheadline.weight(.semibold)).foregroundStyle(T.muted)
                pages(log)
                if log.next != nil {
                    Button("Voir la suite") { model.more(router) }.buttonStyle(ActStyle(busy: model.busy)).disabled(model.busy)
                }
            }
        }
    }

    private func pages(_ log: Log) -> some View {
        let months = log.months
        return LazyVStack(alignment: .leading, spacing: 0) {
            #if DEBUG
            Color.clear.frame(height: 0).onChange(of: router.anchor) { a in if a == "journal:corriger", let v = log.visits.first { router.correct(v); router.anchor = nil } }
            #endif
            ForEach(months) { m in
                heading(m, shown: big || m.id != months.first?.id)
                ForEach(m.visits) { v in entry(v, first: v.id == m.visits.first?.id) }
            }
        }
    }
    private func entry(_ v: Passport.Visit, first: Bool) -> some View {
        CarnetEntry(visit: v, quartier: router.cafe(v.place.route)?.quartier, first: first, tight: tight, passport: passport, open: { router.go(v.place.path) }, edit: { router.correct(v) })
    }
    /// Le premier mois est sur l'onglet : son nom ne se répète pas, mais VoiceOver y trouve son titre.
    private func heading(_ m: Log.Month, shown: Bool) -> some View {
        Group {
            if shown { CarnetName(m.title, size: 20).foregroundStyle(T.cobalt).padding(.top, T.s4).padding(.bottom, T.s3).padding(.trailing, big ? 0 : Carnet.tab) }
            else { Color.clear.frame(height: 1).accessibilityElement() }
        }
        .accessibilityLabel(m.title).accessibilityAddTraits(.isHeader)
        .background {
            GeometryReader { g in Color.clear.preference(key: MonthPast.self, value: [m.id: g.frame(in: .named(GrainScroll.space)).minY < 150]) }.accessibilityHidden(true)
        }
        .id(m.id)
    }

    // MARK: L'onglet du mois

    private var months: [Log.Month] { model.filter.cafes ? [] : model.heard.value?.months ?? [] }

    /// Les titres montés disent s'ils sont passés sous l'onglet : le dernier passé est le mois qu'on lit. Rien ne change entre deux mois.
    private func read(_ past: [String: Bool]) {
        guard !past.isEmpty else { return }
        let ids = months.map(\.id)
        let now = ids.last { past[$0] == true } ?? ids.firstIndex { past[$0] == false }.map { ids[max(0, $0 - 1)] }
        if let now, now != month { month = now }
    }

    @ViewBuilder private func tab(_ roll: ScrollViewProxy) -> some View {
        if !big, let shown = months.first(where: { $0.id == month }) ?? months.first {
            Menu {
                ForEach(months) { m in
                    MenuPick(title: m.title, on: m.id == shown.id) { withAnimation(still ? nil : Motion.change) { roll.scrollTo(m.id, anchor: .top) } }
                }
            } label: { MonthTab(text: Self.short(shown)) }
                .accessibilityLabel("Mois affiché").accessibilityValue(shown.title).accessibilityHint("Choisis un autre mois")
                .padding(.top, 56).transition(.unveil(.trailing))
        }
    }
    /// « décembre », « novembre 2025 », « sans date ».
    private static func short(_ m: Log.Month) -> String {
        guard Jour.month(m.id) != nil else { return "Sans date" }
        let year = " " + String(Heure.key(Clock.now()).prefix(4))
        return m.title.hasSuffix(year) ? String(m.title.dropLast(year.count)) : m.title
    }

    // MARK: Mes cafés

    private var album: some View {
        MemberGate(heard: model.heard, waiting: "Chargement de tes cafés", retry: retry) { _ in
            if let c = model.choices {
                if c.cafes.isEmpty { StateMessage(title: "Aucun café pour l’instant", text: "Ton passeport attend son premier tampon.", pose: .coffeeBreak) { EmptyView() } } else {
                    order
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(c.album(often: model.filter.often)) { a in
                            AlbumEntry(album: a, photo: router.cafe(a.place.route)?.photo, open: { router.go(a.place.path) }, passages: { model.filter = JournalFilter(cafe: a.id) })
                        }
                    }
                }
            } else { Waiting(label: "Chargement de tes cafés").frame(height: 160) }
        }
    }
    /// Le tri en cours se lit sur la pastille. En très grand texte, elle tient sur sa ligne.
    private var order: some View {
        let often = model.filter.often
        return Menu {
            ForEach([false, true], id: \.self) { way in MenuPick(title: Self.order(way), on: way == often) { model.filter.often = way } }
        } label: { MenuChip(label: Self.order(often), on: false).minimumScaleFactor(0.7).dynamicTypeSize(...DynamicTypeSize.accessibility1) }
            .accessibilityLabel("Tri").accessibilityValue(Self.order(often))
    }
    private static func order(_ often: Bool) -> String { often ? "Les plus visités" : "Derniers passages" }
}

private extension Passport.Place { var route: CafeRoute { CafeRoute(city: city, slug: slug) } }

/// Une ligne de menu : iOS coche lui-même celle qui est prise, et VoiceOver le dit.
private struct MenuPick: View {
    let title: String, on: Bool, act: () -> Void
    var body: some View { Toggle(title, isOn: Binding(get: { on }, set: { _ in Haptic.choice(); act() })) }
}

/// Les titres de mois montés à l'écran : vrai, le titre est passé sous l'onglet.
private struct MonthPast: PreferenceKey {
    static var defaultValue: [String: Bool] { [:] }
    static func reduce(value: inout [String: Bool], nextValue: () -> [String: Bool]) { value.merge(nextValue()) { $1 } }
}

/// L'intercalaire du mois, collé au bord droit. Le doigt a 44 points, le papier en montre moins.
private struct MonthTab: View {
    let text: String
    var body: some View {
        Upright {
            Text(text.poster).font(.custom("BowlbyOne-Regular", size: 14, relativeTo: .footnote)).foregroundStyle(T.crema).lineLimit(1).fixedSize()
                .padding(.horizontal, T.s3).padding(.vertical, 5).background(T.cobalt)
                .rotationEffect(.degrees(90))
        }
        .frame(minWidth: T.tap, minHeight: T.tap, alignment: .trailing).contentShape(Rectangle())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}
/// La place d'un texte debout : sa largeur devient sa hauteur.
private struct Upright: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: s.height, height: s.width)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: b.midX, y: b.midY), anchor: .center, proposal: .unspecified)
    }
}

/// Un café déjà visité : sa photo du guide, son nom, le dernier passage, et le chemin vers ses pages.
private struct AlbumEntry: View {
    let album: Log.Album
    let photo: Cafe.Photo?
    let open, passages: () -> Void
    private var name: String { album.place.shortName }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SideBySide(alignment: .top, gap: T.s4, stacked: T.s3) {
                Button(action: open) {
                    PrintedPhoto(photo, key: album.place.slug, width: 320, ratio: PhotoFrame.portrait, framing: .scissors(for: album.place.slug)).frame(width: 112, height: 140)
                }
                .buttonStyle(PressStyle()).accessibilityHidden(true) // la même porte que le nom
                VStack(alignment: .leading, spacing: T.s1) {
                    Button(action: open) { words }.buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityHint("Ouvre le café")
                    Button(action: passages) {
                        HStack(spacing: T.s1) { Text(plural(album.passages, "passage", "passages")).multilineTextAlignment(.leading); KitIcon(.chevronRight, size: 16, relativeTo: .subheadline) }
                            .font(.subheadline.bold()).frame(minHeight: T.tap).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle()).accessibilityLabel((album.passages > 1 ? "Voir les \(album.passages) passages" : "Voir le passage") + " chez \(name)")
                }
            }
            .padding(.vertical, T.s4)
            InkDashes()
        }
        .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading)
    }
    /// « 26 décembre » : l'année ne s'écrit que si elle est passée.
    private static func short(_ day: String) -> String {
        let full = Jour.full(day), year = " " + String(Heure.key(Clock.now()).prefix(4))
        return full.hasSuffix(year) ? String(full.dropLast(year.count)) : full
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: T.s1) {
            CarnetName(name, size: 21)
            if let line = album.closed ? OpenStatus.closedForGood.lead : album.quartier { Text(line).font(.subheadline.weight(.semibold)) }
            if let day = album.lastDay {
                Text(Self.short(day)).font(Annotation.font(18, relativeTo: .headline)).foregroundStyle(T.tomateText) // la main du journal
                    .accessibilityLabel("Dernier passage\u{00A0}: \(Self.short(day))").padding(.top, T.s1)
            }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

// MARK: La feuille des filtres

/// Un filtre du journal : son nom, ses choix, et celui qui est pris.
private struct JournalChoice: Identifiable {
    struct Item: Identifiable { let id: String, label: String }
    let name: String, key: WritableKeyPath<JournalFilter, String?>, items: [Item], on: String?
    var id: String { name }

    private static let statuses = [Passage.Status.confirmed, .declared, .souvenir].map { Item(id: $0.rawValue, label: $0.label) }

    /// Une ville seule ou un café seul ne se filtrent pas. Un café demandé d'ailleurs, sans la liste pour le nommer, prend le nom de son premier passage.
    @MainActor static func all(_ model: JournalModel) -> [JournalChoice] {
        let f = model.filter, c = model.choices
        func made(_ name: String, _ key: WritableKeyPath<JournalFilter, String?>, _ items: [Item], least: Int, named: String? = nil) -> JournalChoice? {
            let asked = f[keyPath: key]
            guard asked != nil || items.count >= least else { return nil }
            return JournalChoice(name: name, key: key, items: items, on: asked.map { id in items.first { $0.id == id }?.label ?? named ?? id })
        }
        let cities = (c?.cities ?? []).map { Item(id: $0.id, label: $0.name) }, years = (c?.years ?? []).map { Item(id: $0, label: $0) }
        let cafes = (c?.cafes ?? []).map { Item(id: $0.id, label: $0.place.shortName) }
        return [made("Ville", \.city, cities, least: 2), made("Statut", \.status, statuses, least: 1), made("Année", \.year, years, least: 1),
                made("Café", \.cafe, cafes, least: 2, named: model.heard.value?.visits.first?.place.shortName ?? "Un café")].compactMap { $0 }
    }
}

private struct JournalSorting: View {
    @ObservedObject var model: JournalModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                HStack(alignment: .top) {
                    TapedTitle("Filtres")
                    Spacer(minLength: T.s3)
                    CloseCut { dismiss() }
                }
                ForEach(JournalChoice.all(model)) { c in group(c) }
                if !model.filter.isEmpty { Button("Tout effacer") { Haptic.choice(); clear() }.buttonStyle(ActStyle()) }
            }
            .foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s6)
        }
        .background(T.crema.ignoresSafeArea())
        .overlay(alignment: .top) { SheetHandle().padding(.top, T.s2) }
        .presentationDetents([.large]).presentationDragIndicator(.hidden).squareSheet().tint(T.cobalt).covering()
    }
    private func clear() { for key in [\JournalFilter.city, \.status, \.year, \.cafe] { model.filter[keyPath: key] = nil } }

    private func group(_ c: JournalChoice) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text(c.name).font(.headline).accessibilityAddTraits(.isHeader)
            if c.items.count > 6 { menu(c) }
            else { Flow { ForEach(c.items) { item in FilterChip(label: item.label, on: model.filter[keyPath: c.key] == item.id) { pick(c, item.id) } } } }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(c.name).accessibilityValue(c.on ?? "Tout")
    }
    /// Toucher le choix pris le retire.
    private func pick(_ c: JournalChoice, _ id: String) { model.filter[keyPath: c.key] = model.filter[keyPath: c.key] == id ? nil : id }

    /// Une longue liste (les cafés) se déroule.
    private func menu(_ c: JournalChoice) -> some View {
        Menu {
            if c.on != nil { Button("Tout effacer") { model.filter[keyPath: c.key] = nil } }
            ForEach(c.items) { item in
                MenuPick(title: item.label, on: model.filter[keyPath: c.key] == item.id) { model.filter[keyPath: c.key] = item.id }
            }
        } label: { MenuChip(label: c.on ?? "Choisir", on: c.on != nil) }
            .accessibilityLabel(c.name).accessibilityValue(c.on ?? "Tout")
    }
}
