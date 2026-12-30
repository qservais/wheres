import SwiftUI

// Les pages du Passeport qui restaient au site : le document, les visites passées, le passeport d'une autre ville.

/// Le cadre de ces pages : Crema, retour découpé, grain au défilement, tirer pour relire.
private struct PaperPage<Content: View>: View {
    let title: String
    let active: Bool
    /// Vrai : le titre est scotché dans la page. Faux : la page porte le sien, marqué `topTitle`.
    var taped = true
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                if taped { TapedTitle(title, size: .points(29)).topTitle() }
                content
            }
            .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading)
            .background(GrainProbe())
        }
        .modifier(GrainScroll(active: active))
        .refreshable { await router.passport.refresh() }
        .background(T.crema.ignoresSafeArea())
        .screenTop(title: title, plate: .scrolled)
    }
}

/// Le document avant sa première lecture : les contours de sa couverture, au format du livret (0,6), et la ligne qui mène au profil. Il ne lit
/// aucune donnée. Le grain marche dessus après une demi-seconde (`Waiting`), comme partout.
private struct DocumentShape: View {
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            EmptySlot(.rect).aspectRatio(0.6, contentMode: .fit).frame(maxWidth: .infinity)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: T.s3) { EmptyLine(width: 120); EmptyLine(width: 220, height: 44); EmptyLine(width: 180, height: 44) }.padding(T.s5)
                }
                .overlay { Waiting(label: "Chargement de ton document") }
            VStack(alignment: .leading, spacing: T.s2) { EmptyLine(width: 190, height: 18); EmptyLine(width: 240) }.accessibilityHidden(true)
        }
    }
}

/// Le document : un passeport qu'on ouvre. L'identité est sous la couverture, qui tourne sur son dos à l'arrivée. Un vrai papier de voyage, sans valeur officielle, et c'est écrit.
struct DocumentScreen: View {
    let active: Bool
    @ObservedObject var passport: PassportModel
    @EnvironmentObject private var router: AppRouter
    @StateObject private var model = RecapModel<PassportDocument>()
    /// nil : la couverture.
    @State private var at: String?
    @State private var met = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size

    private struct Leaf: Identifiable { let id: String }
    private static let leaf = Leaf(id: "identite")

    var body: some View {
        PaperPage(title: "Mon document", active: active, taped: !told) {
            // L'attente : le document à sa place et à son format, en pointillés. La page n'est jamais vide.
            if case .waiting = model.heard.shown, !size.isAccessibilitySize { DocumentShape() }
            else { MemberGate(heard: model.heard, waiting: "Chargement de ton document", retry: { passport.retry() }) { d in
                VStack(alignment: .leading, spacing: T.s5) {
                    if size.isAccessibilitySize {
                        VStack(spacing: T.s4) { DocumentCover(document: d); DocumentPage(document: d) }.background(alignment: .top) { bandeau } // très grand texte : les pages se suivent
                    } else {
                        BookView(pages: [Self.leaf], selection: $at, label: "Document", ratio: 0.6, single: "Feuillet d’identité") { DocumentCover(document: d) } page: { _ in DocumentPage(document: d) }
                            .background(alignment: .top) { bandeau }
                            .task { await unfold() }
                    }
                    Button { router.nav.push(.me(.identity)) } label: { NavRow(title: "Modifier mon profil", detail: "Pseudo, photo et visibilité") }.buttonStyle(PressStyle())
                    if !size.isAccessibilitySize { Button(at == nil ? "Ouvrir" : "Voir la couverture") { Haptic.choice(); at = at == nil ? Self.leaf.id : nil }.buttonStyle(SmallAct()) }
                    Text(Self.legal(d)).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                }
            } }
        }
        .task(id: [passport.round, passport.life]) { model.sync(router, "/api/me/document/", round: passport.round, life: passport.life, PassportDocument.init) }
    }

    /// Le document est là : son bandeau dit le titre. Avant (attente, invité, panne), la page le dit elle-même.
    private var told: Bool { if case .ready = model.heard.shown { true } else { false } }
    /// La place du titre dans le livret : quand elle passe sous les commandes, la plaque descend.
    private var bandeau: some View { Color.clear.frame(height: 92).topTitle() }

    /// Il s'ouvre seul une fois ; ensuite, il reste où la main l'a laissé.
    private func unfold() async {
        guard !met else { return }
        met = true
        if !still { try? await Task.sleep(nanoseconds: 450_000_000) }
        if at == nil { at = Self.leaf.id }
    }
    private static func legal(_ d: PassportDocument) -> String {
        let since = d.since.flatMap(Heure.date).map { "Titulaire du passeport depuis le \(Heure.long($0))." }
        return [since, "Cachet du passeport, sans valeur de pièce d’identité."].compactMap { $0 }.joined(separator: " ")
    }
}

private extension PassportDocument {
    /// « octobre 2026 »
    var month: String? { since.flatMap { Jour.month(String($0.prefix(7))) } }
}

private struct DocumentCover: View {
    let document: PassportDocument
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        BookCover {
            VStack(spacing: T.s4) {
                Text("Passeport café").font(.subheadline.bold())
                Spacer(minLength: T.s2)
                AmeArt.wQuestion.image.resizable().scaledToFit().frame(maxWidth: 148, maxHeight: 148)
                PosterFit("Mon passeport", tone: .cobalt, cap: 40, lines: 1...2, slams: false)
                if let h = document.handle { Text("@\(h)").font(.body.bold()).lineLimit(big ? 1 : nil).minimumScaleFactor(big ? 0.5 : 1) } // un pseudo ne se coupe pas
                Spacer(minLength: T.s2)
                if let month = document.month { Text("Membre depuis \(month)").font(.subheadline) }
            }
            .padding(.vertical, T.s3).dynamicTypeSize(...DynamicTypeSize.accessibility3) // au-delà, les mots touchent le filet du cadre
        }
        .accessibilityElement(children: .combine)
    }
}

/// La page d'identité : le bandeau, la photo rivetée, les champs, le cachet, la signature et la bande de lecture.
private struct DocumentPage: View {
    let document: PassportDocument
    @Environment(\.dynamicTypeSize) private var size
    /// Le corps d'une valeur, le même que `CarnetName(size: 17)`.
    @ScaledMetric(relativeTo: .title3) private var capital: CGFloat = 17

    private var big: Bool { size.isAccessibilitySize }
    private struct Field: Identifiable { let label: String, value: String?; var id: String { label } }
    private var first: [Field] { [Field(label: "Nom", value: document.surname), Field(label: "Prénom", value: document.given), Field(label: "Ville", value: document.city), Field(label: "Membre depuis", value: document.month)] }
    private var rest: [Field] { [Field(label: "Pseudo", value: document.handle), Field(label: "Collection", value: plural(document.stickers, "sticker", "stickers")), Field(label: "N° de membre", value: document.memberNo)] }

    var body: some View {
        PageFace(inset: false) {
            VStack(alignment: .leading, spacing: 0) {
                band
                VStack(alignment: .leading, spacing: T.s4) {
                    SideBySide(alignment: .top, gap: T.s4, stacked: T.s4) {
                        Portrait(path: document.image, initial: initial)
                        column(first)
                    }
                    HStack(spacing: T.s2) { column(rest); if !big { seal } }
                    signature
                }
                .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.vertical, T.s4)
                Spacer(minLength: 0)
                reading
            }
        }
        .foregroundStyle(T.cobalt)
    }

    private var initial: String { String((document.given ?? document.handle ?? document.surname ?? "?").prefix(1)) }

    private var band: some View {
        VStack(alignment: .leading, spacing: 2) {
            PosterText(text: "Mon document", font: .custom("BowlbyOne-Regular", size: 25, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
            Text("Passeport café · Where’s Coffee?").font(.footnote.weight(.semibold))
        }
        .foregroundStyle(T.crema).padding(.leading, T.s5).padding(.trailing, T.s4).padding(.vertical, T.s3)
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading).background { ZStack { T.cobalt; Trame(.grain, tone: .cobalt) } }
    }
    private func column(_ fields: [Field]) -> some View {
        VStack(alignment: .leading, spacing: big ? T.s3 : T.s2) { ForEach(fields) { row($0) } }.frame(maxWidth: .infinity, alignment: .topLeading)
    }
    @ViewBuilder private func row(_ f: Field) -> some View {
        if let value = f.value {
            VStack(alignment: .leading, spacing: 0) {
                Text(f.label).font(.footnote).foregroundStyle(T.muted)
                CarnetName(value, size: 17).padding(.top, big || PosterCut.hasAccent(value) ? 0 : PosterCut.lift * capital) // la place d'un accent, qu'il y en ait un ou non : le même écart partout
            }
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
        }
    }
    @ViewBuilder private var signature: some View {
        if let name = document.signature {
            VStack(alignment: .leading, spacing: 0) {
                Text("Signature du titulaire").font(.footnote).foregroundStyle(T.muted)
                Text(name).font(Annotation.font(27, relativeTo: .title2)).foregroundStyle(T.espresso).rotationEffect(.degrees(big ? 0 : -4), anchor: .leading)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, T.s1)
            }
            .accessibilityElement(children: .combine)
        }
    }
    /// Le cachet de la maison, dans sa colonne : il ne couvre ni un champ, ni la signature.
    private var seal: some View {
        Image(decorative: "Identity-member").resizable().scaledToFit().frame(width: UIScreen.main.bounds.width < 350 ? 104 : 140).foregroundStyle(T.cobalt).rotationEffect(.degrees(-8)).allowsHitTesting(false)
    }
    /// La bande de lecture : un décor.
    @ViewBuilder private var reading: some View {
        if !document.mrz.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(document.mrz, id: \.self) { Text($0).font(.system(size: 14, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.4) }
            }
            .foregroundStyle(T.espresso).padding(.leading, T.s5).padding(.trailing, T.s4).padding(.vertical, T.s2)
            .frame(maxWidth: .infinity, alignment: .leading).background(T.crema)
            .overlay(alignment: .top) { T.cobalt.frame(height: 1) }.accessibilityHidden(true)
        }
    }
}

/// La photo du membre, rivetée à la page, par sa session si le site la garde ; sinon son initiale.
private struct Portrait: View {
    let path: String?
    let initial: String
    @EnvironmentObject private var router: AppRouter
    @State private var image: UIImage?
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        T.miel.frame(width: narrow ? 92 : 124, height: narrow ? 113 : 152)
            .overlay {
                Text(initial.poster).font(.custom("BowlbyOne-Regular", fixedSize: narrow ? 56 : 76)).foregroundStyle(T.cobalt)
                if let image { Image(uiImage: image).resizable().scaledToFill().transition(.unveil()) }
            }
            .clipped().padding(5).background(T.crema).overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke) }
            .overlay(alignment: .top) { HStack { rivet; Spacer(); rivet }.padding(.horizontal, T.s2).offset(y: -5) }
            .rotationEffect(.degrees(size.isAccessibilitySize ? 0 : -2)).accessibilityHidden(true)
            .task(id: path) { await load() }
    }
    /// Un écran de 320 : les noms gardent leur taille, la photo cède un peu de la sienne.
    private var narrow: Bool { UIScreen.main.bounds.width < 350 }
    private var rivet: some View { Circle().fill(T.paperHi).overlay { Circle().strokeBorder(T.cobalt, lineWidth: 2.5) }.frame(width: 11, height: 11) }

    private func load() async {
        image = nil
        guard let path else { return }
        let got = path.hasPrefix("/api/") ? await router.passport.image(path) : await RemoteImage.load(Site.media(path) ?? Site.base, side: 150)
        guard !Task.isCancelled else { return }
        withAnimation(Motion.print) { image = got }
    }
}

/// Le passeport d'une autre ville : le même livret que le sien, plus court. Sa ville, ses quartiers ; puis son journal.
struct CityScreen: View {
    let slug: String?
    let active: Bool
    @ObservedObject var model: PassportModel
    @State private var open: Passport.Slot?
    @State private var at: String?
    @Environment(\.dynamicTypeSize) private var size

    @State private var wide: CGFloat = 0

    /// `part` nil : la page de la ville ; sinon, un morceau de l'album de ses quartiers.
    private struct Leaf: Identifiable { let id: String, part: Int? }

    var body: some View {
        let city = model.heard.value.flatMap { p in p.cities.first { $0.slug == slug } ?? p.active }
        PaperPage(title: "Mon passeport", active: active) {
            MemberGate(heard: model.heard, waiting: "Chargement de ton passeport", retry: model.retry) { p in
                if let city {
                    VStack(alignment: .leading, spacing: T.s5) {
                        book(city, p.districts(of: city.slug))
                        VStack(spacing: 0) {
                            PassportRow(title: "Mon journal à \(city.name)", path: "/fr/passport/journal/?ville=\(city.slug)")
                            PassportRow(title: "Ajouter des visites passées", path: "/fr/passport/remplir/?ville=\(city.slug)")
                        }
                    }
                } else { StateMessage(title: "Pas encore de passage", text: "Cette page s’ouvrira à ton premier café dans la ville.", pose: .coffeeBreak) { EmptyView() } }
            }
        }
        // La largeur se prend sur l'écran, pas sur le livret : il en dépend, et se mesurer lui-même le ferait grandir sans fin.
        .background { GeometryReader { g in Color.clear.onAppear { wide = g.size.width - 2 * T.s4 }.onChange(of: g.size.width) { wide = $0 - 2 * T.s4 } } }
        .stickerPage($open, .shared)
        .onAppear { model.load() }
    }

    /// Très grand texte : le livret se déplie, ses pages se suivent, comme à la racine.
    @ViewBuilder private func book(_ city: Passport.City, _ slots: [Passport.Slot]) -> some View {
        let leaves = Self.leaves(slots.count)
        if size.isAccessibilitySize {
            VStack(spacing: T.s4) { ForEach(leaves) { leaf($0, city, slots, room: max(200, wide - 40)) } }
        } else {
            BookView(pages: leaves, selection: $at, label: "Passeport de \(city.name)", name: { $0.part == nil ? city.name : "Quartiers de \(city.name)" }) { leaf($0, city, slots, room: wide > 0 ? max(200, wide - 69) : 300) }
        }
    }
    private static func leaves(_ slots: Int) -> [Leaf] {
        let parts = (slots + Livret.quartiersParPage - 1) / Livret.quartiersParPage
        return [Leaf(id: "ville", part: nil)] + (0..<parts).map { Leaf(id: "quartiers-\($0)", part: $0) }
    }
    @ViewBuilder private func leaf(_ l: Leaf, _ city: Passport.City, _ slots: [Passport.Slot], room: CGFloat) -> some View {
        if let part = l.part { QuartiersPage(city: city.name, slots: slots, at: part, room: room) { open = $0 } } else { CityLeaf(city: city) }
    }
}

/// La page d'une ville dans son livret : son nom en affiche sur l'aplat, une case par café, et son timbre en grand qui passe la couture.
/// Toutes les cases pleines : l'aplat est au Miel, comme dans le livret de la ville en cours.
private struct CityLeaf: View {
    let city: Passport.City
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    private var big: Bool { size.isAccessibilitySize }
    private var tone: Tone { city.complete ? .miel : .cobalt }
    private var stamped: Bool { city.stamp != nil && !big }
    private var count: String { city.progress.map { "\(plural($0.current, "café", "cafés")) sur \($0.target)" } ?? plural(city.cafes, "café exploré", "cafés explorés") }

    var body: some View {
        PageFace(inset: false) {
            VStack(spacing: 0) {
                head.zIndex(0)
                rest.zIndex(1) // le timbre passe devant l'aplat
            }
        }
    }
    private var head: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            PosterFit(city.name, tone: tone, cap: 84, budget: big ? nil : 104, lines: 1...2, slams: false)
            Text(count).font(.headline)
            if let p = city.progress, p.target > 0 { CityCells(done: p.current, of: p.target, goal: nil, tone: tone).accessibilityHidden(true) } // le compte vient d'être dit
            if city.complete { Text("Ville complète.").font(.body.weight(.heavy)) }
        }
        .foregroundStyle(tone.ink).padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, T.s4).padding(.bottom, stamped ? 52 : T.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ZStack { tone.ground; Trame(.grain, tone: tone) } }
    }
    private var rest: some View {
        VStack(spacing: T.s3) {
            if stamped { StickerArt(path: city.stamp, side: 176).rotationEffect(.degrees(-4)).padding(.top, -48) }
            Spacer(minLength: 0)
            if !city.complete {
                Button("Explorer") { router.go(city.path + "?nonvisites=1#toutes") }.buttonStyle(ActStyle(main: true)).accessibilityLabel("Explorer \(city.name), les cafés pas encore visités")
            }
        }
        .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, stamped ? 0 : T.s4).padding(.bottom, T.s2).frame(maxHeight: .infinity)
    }
}

/// Remplir son passeport avec d'anciennes visites : on touche les cafés déjà faits, on donne le mois si on s'en souvient.
struct FillScreen: View {
    let city: String
    let active: Bool
    @ObservedObject var passport: PassportModel
    @ObservedObject var model: WriteModel
    @EnvironmentObject private var router: AppRouter
    @State private var cafes: [Cafe] = []
    @State private var had: Set<String>?
    @State private var failed = false
    @State private var query = ""
    @State private var added: WriteModel.Added?
    @State private var foot = UUID()
    @Environment(\.shellTab) private var tab
    @Environment(\.dynamicTypeSize) private var size
    @FocusState private var typing: Bool

    private var draft: PastDraft { model.drafts.past[city] ?? PastDraft() }
    private var name: String { cafes.first?.cityName ?? "ta ville" }

    var body: some View {
        PaperPage(title: "Remplir mon passeport", active: active) {
            if router.signedIn == false { GuestPassport() }
            else if failed { Unavailable { Task { await load() } } }
            else if let had, !cafes.isEmpty { list(had) }
            else { Waiting(label: "Chargement des cafés").frame(height: 320) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if had != nil, router.signedIn != false, !draft.picks.isEmpty {
                WriteFoot(model: model) {
                    let n = draft.picks.count
                    SendButton(title: "Ajouter \(plural(n, "café", "cafés")) à mon passeport", busy: model.busy, enabled: n <= PastDraft.max) { send() }
                    FineText(text: n > PastDraft.max ? "\(n) cochés\u{00A0}: \(PastDraft.max) au plus par envoi." : "Ils comptent pour tes stickers, pas pour le classement.")
                }
                .background { GeometryReader { g in Color.clear.onAppear { router.dock.foot(tab, foot, g.size.height) }.onChange(of: g.size.height) { router.dock.foot(tab, foot, $0) } } }
                .onDisappear { router.dock.foot(tab, foot, 0) } // la coupe est la sienne, la barre n'en trace pas une seconde ; un message bref se pose au-dessus
            }
        }
        .task(id: [router.signedIn == false ? 0 : 1, passport.life]) { model.open(); await load() }
        #if DEBUG
        .onChange(of: router.anchor) { a in if a == "remplir:cocher", let had { cafes.filter { !had.contains($0.id) }.prefix(2).forEach { toggle($0.id) }; router.anchor = nil } }
        #endif
    }

    private func load() async {
        guard router.signedIn != false else { return }
        failed = false
        if cafes.isEmpty { cafes = await Self.read(city) }
        let now = await model.visited()
        guard !Task.isCancelled else { return }
        if let now { model.settle(city, now); had = now }
        failed = cafes.isEmpty || had == nil
    }
    private static func read(_ city: String) async -> [Cafe] {
        var c = URLComponents(url: API.base.appendingPathComponent("api/cafes.json"), resolvingAgainstBaseURL: false)
        c?.queryItems = [URLQueryItem(name: "city", value: city)]
        guard let url = c?.url, let data = try? await API.get(url), let page = try? JSONDecoder().decode(Cafes.Page.self, from: data) else { return [] }
        return page.cafes.filter { $0.status == "published" }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } // les mêmes que sur la page du site
    }
    private func send() {
        typing = false
        Task {
            let sent = Set(draft.picks.keys)
            guard let got = await model.fill(city) else { return }
            router.store.visited(sent.subtracting(model.drafts.past[city]?.picks.keys ?? [:].keys)) // confirmés : ils quittent « Pas encore visités » même si la relecture échoue
            added = got
            UIAccessibility.post(notification: .announcement, argument: said(got))
            if let now = await model.visited() { model.settle(city, now); had = now }
        }
    }
    private func said(_ a: WriteModel.Added) -> String { (a.cafes == 0 ? "Déjà au passeport, rien n’est compté deux fois." : "\(plural(a.cafes, "café ajouté", "cafés ajoutés")) à ton passeport.") + (a.woffees.map { $0 > 0 ? " +\(plural($0, "woffee", "woffees"))." : "" } ?? "") }

    @ViewBuilder private func list(_ had: Set<String>) -> some View {
        let key = { (s: String) in s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_BE")) }
        let found = query.trimmed.isEmpty ? cafes : cafes.filter { key($0.name).contains(key(query.trimmed)) }
        let fresh = found.filter { !had.contains($0.id) }, kept = found.filter { had.contains($0.id) }
        FillCount(kept: cafes.filter { had.contains($0.id) }.count, picked: draft.picks.count, of: cafes.count)
        Text("Touche les cafés de \(name) que tu as déjà faits.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        if let added {
            VStack(alignment: .leading, spacing: T.s2) {
                Label(said(added), kit: .checkCircle).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                Button("Voir mon journal") { router.go("/fr/passport/journal/") }.buttonStyle(SmallAct())
            }
        }
        SearchField(prompt: "Chercher un café", text: $query, focused: $typing)
        if found.isEmpty { Text("Aucun café de ce nom à \(name).").font(.body).foregroundStyle(T.cobalt) }
        else if fresh.isEmpty, query.trimmed.isEmpty { Text("Tous les cafés de \(name) sont déjà dans ton passeport.").font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
        if !fresh.isEmpty { LazyVStack(spacing: 0) { ForEach(fresh, id: \.id) { c in row(c) } } }
        if !kept.isEmpty { FillKept(cafes: kept) } // après : rien à y toucher
    }

    private func row(_ c: Cafe) -> some View {
        let on = draft.picks[c.id] != nil
        return VStack(alignment: .leading, spacing: 0) {
            Button { toggle(c.id) } label: { FillRow(cafe: c, on: on) }
                .buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            if on { when(c).padding(.bottom, T.s2) }
        }
        .overlay(alignment: .bottom) { InkDashes() }
    }
    private func toggle(_ id: String) {
        guard !model.busy else { return }
        Haptic.choice()
        var d = draft
        if d.picks.removeValue(forKey: id) == nil { d.picks[id] = "" }
        model.drafts.past[city] = d
        added = nil
    }
    /// « Quand ? » : l'année, puis le mois. « Je ne sais plus » tant qu'on ne dit rien.
    private func when(_ c: Cafe) -> some View {
        let today = Heure.key(Clock.now(), in: c.calendar), year = Int(today.prefix(4)) ?? 2026, picked = draft.picks[c.id] ?? ""
        return Menu {
            Button("Je ne sais plus") { model.drafts.past[city]?.picks[c.id] = "" }
            ForEach((0..<15).map { year - $0 }, id: \.self) { y in
                Menu(String(y)) { ForEach(PastDraft.months(year: y, today: today), id: \.self) { m in Button(Jour.month(m) ?? m) { model.drafts.past[city]?.picks[c.id] = m } } }
            }
        } label: {
            Label("Quand\u{00A0}? \(picked.isEmpty ? "Je ne sais plus" : Jour.full(picked))", kit: .calendar).font(.subheadline.bold()).foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .disabled(model.busy).padding(.leading, size.isAccessibilitySize ? 0 : 34).accessibilityLabel("Quand, \(c.name)").accessibilityValue(picked.isEmpty ? "Je ne sais plus" : Jour.full(picked))
    }
}

/// Où en est le passeport : une case par café, et chaque café coché remplit la sienne. Ce qui n'est pas encore envoyé se dit à part.
private struct FillCount: View {
    let kept: Int, picked: Int, of: Int
    private var said: String { "\(kept) sur \(of) au passeport" + (picked > 0 ? ", \(picked) à ajouter" : "") }
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            CityCells(done: kept + picked, of: of, goal: nil, tone: .crema).accessibilityHidden(true) // la phrase dit le compte
            Text(said).font(.headline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// La case du livret, celle de la grille du haut : vide, son filet Cobalt ; cochée, un aplat Miel et son grain. Le grain dit l'état, pas la seule couleur.
private struct FillCase: View {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Rectangle().fill(on ? T.miel : T.paperHi).frame(width: 24, height: 24)
            .overlay { if on { Image("NavBean").resizable().scaledToFit().foregroundStyle(T.cobalt).padding(4).transition(still ? AnyTransition.opacity : AnyTransition.unveil(.bottom)) } }
            .overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke) }
            .animation(still ? nil : Motion.change, value: on)
    }
}

/// Un café à cocher : sa photo aide à s'en souvenir mieux que son adresse.
private struct FillRow: View {
    let cafe: Cafe, on: Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        SideBySide(alignment: .center, gap: T.s3) {
            FillCase(on: on).frame(width: size.isAccessibilitySize ? nil : 26, alignment: .leading).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(cafe.name).font(.body.bold())
                Text(cafe.address).font(.subheadline).foregroundStyle(T.muted)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if !size.isAccessibilitySize {
                PrintedPhoto(cafe.photo, key: cafe.slug, width: 320, ratio: PhotoFrame.portrait).frame(width: 56, height: 70) // 4:5, bord net, comme les tirages du journal
            }
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s3).frame(maxWidth: .infinity, minHeight: T.rowH, alignment: .leading).contentShape(Rectangle())
    }
}

/// Les cafés déjà au passeport, dits une fois par leur titre.
private struct FillKept: View {
    let cafes: [Cafe]
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            TapedTitle("Déjà au passeport", tilt: 1.5, size: .points(21))
            ForEach(cafes, id: \.id) { c in
                HStack(alignment: .firstTextBaseline, spacing: T.s2) {
                    KitIcon(.check, size: 18).accessibilityHidden(true)
                    Text(c.name).font(.body).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(T.cobalt).accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
