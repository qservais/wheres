import SwiftUI

// Les pages du Passeport qui restaient au site : le document, les visites passées, le passeport d'une autre ville.

/// Le document : un passeport qu'on ouvre. L'identité est dessous la couverture, qui tourne sur son dos à l'arrivée. Un vrai papier de voyage, sans valeur officielle, et c'est écrit.
struct DocumentScreen: View {
    let active: Bool
    @ObservedObject var passport: PassportModel
    @EnvironmentObject private var router: AppRouter
    @StateObject private var model = RecapModel<PassportDocument>()
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        PassportPage(title: "Mon document", active: active, compact: true) {
            MemberGate(heard: model.heard, waiting: "Chargement de ton document", retry: { passport.retry() }) { d in
                VStack(alignment: .leading, spacing: T.s6) {
                    Booklet { cover(d) } inside: { identity(d) }
                    Button { router.nav.push(.me(.identity)) } label: { NavRow(title: "Modifier mon profil", detail: "Pseudo, photo et visibilité") }.buttonStyle(PressStyle())
                }
            }
        }
        .task(id: [passport.round, passport.life]) { model.sync(router, "/api/me/document/", round: passport.round, life: passport.life, PassportDocument.init) }
    }

    private func cover(_ d: PassportDocument) -> some View {
        VStack(spacing: T.s4) {
            Text("Passeport café").font(.subheadline.bold())
            Image("NavBean").resizable().scaledToFit().frame(width: 72, height: 72).accessibilityHidden(true)
            PosterText(text: "Mon passeport", font: .poster).multilineTextAlignment(.center).minimumScaleFactor(0.5)
            if let h = d.handle { Text("@\(h)").font(.body.bold()) }
            if let since = d.since, let month = Jour.month(String(since.prefix(7))) { Text("Membre depuis \(month)").font(.subheadline) }
        }
        .foregroundStyle(T.crema).padding(.vertical, T.s6).padding(.horizontal, T.s5).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(T.cobalt)
        .overlay(alignment: .leading) { Rectangle().fill(.clear).frame(width: 1).overlay(DashLine().stroke(T.crema.opacity(0.6), style: StrokeStyle(lineWidth: T.stroke, dash: [6, 6]))).padding(.leading, T.s4) } // la couture
        .accessibilityElement(children: .combine)
    }

    private func identity(_ d: PassportDocument) -> some View {
        let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s4)) : AnyLayout(HStackLayout(alignment: .top, spacing: T.s4))
        return VStack(alignment: .leading, spacing: T.s4) {
            SectionTitle(text: "Mon identité")
            line {
                Portrait(path: d.image)
                VStack(alignment: .leading, spacing: T.s2) {
                    row("Prénom", d.given); row("Nom", d.surname); row("Pseudo", d.handle.map { "@\($0)" }); row("Ville", d.city)
                    row("N° de membre", d.memberNo); row("Collection", plural(d.stickers, "sticker", "stickers"))
                }
            }
            if let name = d.signature {
                VStack(alignment: .leading, spacing: 2) { Text(name).font(.title2.italic()); Hairline(); Text("Signature du titulaire").font(.footnote).foregroundStyle(T.muted) }.accessibilityElement(children: .combine)
            }
            if !d.mrz.isEmpty {
                VStack(alignment: .leading, spacing: 2) { ForEach(d.mrz, id: \.self) { Text($0).font(.system(size: 16, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.4) } }.accessibilityHidden(true) // la bande de lecture : un décor
            }
            Text([d.since.flatMap(Heure.date).map { "Titulaire du passeport depuis le \(Heure.long($0))." }, "Cachet du passeport, sans valeur de pièce d’identité."].compactMap { $0 }.joined(separator: " ")).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(T.cobalt).padding(T.s4).frame(maxWidth: .infinity, alignment: .leading).background(T.paperHi)
    }
    @ViewBuilder private func row(_ label: String, _ value: String?) -> some View {
        if let value { VStack(alignment: .leading, spacing: 0) { Text(label).font(.footnote).foregroundStyle(T.muted); Text(value).font(.body.bold()) }.fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine) }
    }
}

/// Un livret : la couverture se rabat vers la gauche, sur son dos. À l'arrivée elle s'ouvre seule ; on la referme si on veut la voir.
private struct Booklet<Cover: View, Inside: View>: View {
    @ViewBuilder let cover: Cover
    @ViewBuilder let inside: Inside
    @State private var open = false
    @State private var met = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            inside.accessibilityHidden(!open)
                .background(alignment: .trailing) { T.paperLo.frame(width: T.s4).offset(x: 4, y: 4) } // les pages d'après
                .overlay {
                    if still { cover.opacity(open ? 0 : 1).animation(Motion.change, value: open) }
                    else { cover.modifier(Turned(share: open ? 1 : 0)).animation(.timingCurve(0.45, 0.05, 0.2, 1, duration: 0.75), value: open) }
                }
                .onTapGesture { if !open { turn() } }
            Button(open ? "Voir la couverture" : "Ouvrir", action: turn).buttonStyle(SmallAct())
        }
        .task {
            guard !met else { return }
            met = true
            if !still { try? await Task.sleep(nanoseconds: 450_000_000) }
            open = true
        }
    }
    private func turn() { Haptic.choice(); open.toggle() }
}
private struct Turned: ViewModifier, Animatable {
    var share: Double
    var animatableData: Double { get { share } set { share = newValue } }
    func body(content: Content) -> some View {
        content.overlay(T.espresso.opacity(0.35 * share).allowsHitTesting(false))
            .rotation3DEffect(.degrees(-100 * share), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.16)
            .opacity(share > 0.9 ? 0 : 1).allowsHitTesting(share < 0.1).accessibilityHidden(share > 0.5) // passé la tranche, elle est hors de l'écran
    }
}
private struct DashLine: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } } }

/// La photo du membre, par sa session si le site la garde ; sinon le grain de la maison.
private struct Portrait: View {
    let path: String?
    @EnvironmentObject private var router: AppRouter
    @State private var image: UIImage?
    var body: some View {
        T.paperLo.frame(width: 120, height: 150)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Image("NavBean").resizable().scaledToFit().frame(width: 48, height: 48).foregroundStyle(T.cobalt) } }
            .clipped().accessibilityHidden(true)
            .task(id: path) { image = nil; if let path { image = path.hasPrefix("/api/") ? await router.passport.image(path) : await RemoteImage.load(Site.media(path) ?? Site.base, side: 150) } }
    }
}

/// Le passeport d'une autre ville : la même page que la sienne, ses quartiers, son journal.
struct CityScreen: View {
    let slug: String?
    let active: Bool
    @ObservedObject var model: PassportModel
    @State private var open: Passport.Slot?
    var body: some View {
        let city = model.heard.value.flatMap { p in p.cities.first { $0.slug == slug } ?? p.active }
        PassportPage(title: "Mon passeport", active: active) {
            MemberGate(heard: model.heard, waiting: "Chargement de ton passeport", retry: model.retry) { p in
                if let city {
                    let slots = p.districts(of: city.slug)
                    VStack(alignment: .leading, spacing: T.s6) {
                        CityPage(city: city)
                        if !slots.isEmpty {
                            VStack(alignment: .leading, spacing: T.s3) {
                                SectionTitle(text: "Quartiers de \(city.name)")
                                Rangs(cell: 96, gap: T.s2, rowGap: T.s4) { ForEach(slots) { s in StickerCell(slot: s, side: 80, mixed: true) { open = $0 } } }
                            }
                        }
                        VStack(spacing: 0) {
                            PassportRow(title: "Mon journal à \(city.name)", path: "/fr/passport/journal/?ville=\(city.slug)")
                            PassportRow(title: "Ajouter des visites passées", path: "/fr/passport/remplir/?ville=\(city.slug)")
                        }
                    }
                } else { StateMessage(title: "Pas encore de passage", text: "Cette page s’ouvrira à ton premier café dans la ville.", drawing: "Vide") { EmptyView() } }
            }
        }
        .sheet(item: $open) { StickerSheet(slot: $0) }
        .onAppear { model.load() }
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
    @FocusState private var typing: Bool

    private var draft: PastDraft { model.drafts.past[city] ?? PastDraft() }
    private var name: String { cafes.first?.cityName ?? "ta ville" }

    var body: some View {
        PassportPage(title: "Remplir mon passeport", active: active, compact: true) {
            if router.signedIn == false { GuestPassport() }
            else if failed { StateMessage(title: "Pas de réponse du site", text: "Rien n’est perdu. Vérifie ta connexion, puis réessaie.", drawing: "Pluie") { Button("Réessayer") { Task { await load() } }.buttonStyle(ActStyle()) } }
            else if let had, !cafes.isEmpty { list(had) }
            else { Waiting(label: "Chargement des cafés").frame(height: 320) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if had != nil, router.signedIn != false, !draft.picks.isEmpty {
                WriteFoot(model: model) {
                    let n = draft.picks.count
                    SendButton(title: "Ajouter \(plural(n, "café", "cafés")) à mon passeport", busy: model.busy, enabled: n <= PastDraft.max) { send() }
                    if n > PastDraft.max { FineText(text: "\(n) cochés\u{00A0}: \(PastDraft.max) au plus par envoi.") }
                }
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
        VStack(alignment: .leading, spacing: T.s2) {
            Text("Touche les cafés de \(name) que tu as déjà faits. Une date\u{00A0}? Si tu l’as, sinon tant pis.").font(.body).foregroundStyle(T.cobalt)
            FineText(text: "Les visites passées remplissent ton passeport et comptent pour tes stickers. Le classement et la Couronne du comptoir ne comptent que les visites confirmées sur place.")
        }
        .fixedSize(horizontal: false, vertical: true)
        if let added {
            VStack(alignment: .leading, spacing: T.s2) {
                Label(said(added), systemImage: "checkmark.circle.fill").font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                Button("Voir mon journal") { router.go("/fr/passport/journal/") }.buttonStyle(SmallAct())
            }
        }
        SearchField(prompt: "Chercher un café", text: $query, focused: $typing)
        if found.isEmpty { Text("Aucun café de ce nom à \(name).").font(.body).foregroundStyle(T.cobalt) }
        LazyVStack(spacing: 0) { ForEach(found, id: \.id) { c in row(c, done: had.contains(c.id)) } }
    }

    private func row(_ c: Cafe, done: Bool) -> some View {
        let on = draft.picks[c.id] != nil
        return VStack(alignment: .leading, spacing: 0) {
            Button { toggle(c.id) } label: {
                HStack(spacing: T.s3) {
                    Image(systemName: done ? "checkmark" : on ? "checkmark.circle.fill" : "circle").font(done ? .body : .title3).frame(width: 26).foregroundStyle(done ? T.muted : T.cobalt).accessibilityHidden(true) // déjà là : ni coché, ni à cocher
                    VStack(alignment: .leading, spacing: 2) { Text(c.name).font(done ? .body : .body.bold()); Text(done ? "Déjà au passeport" : c.address).font(.subheadline).foregroundStyle(T.muted) }.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(done ? T.muted : T.cobalt).padding(.vertical, T.s2).frame(maxWidth: .infinity, minHeight: T.rowH, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).disabled(done).accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            if on { when(c).padding(.bottom, T.s2) }
        }
        .overlay(alignment: .bottom) { Hairline() }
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
        let today = Heure.key(Clock.now()), year = Int(today.prefix(4)) ?? 2026, picked = draft.picks[c.id] ?? ""
        return Menu {
            Button("Je ne sais plus") { model.drafts.past[city]?.picks[c.id] = "" }
            ForEach((0..<15).map { year - $0 }, id: \.self) { y in
                Menu(String(y)) { ForEach(PastDraft.months(year: y, today: today), id: \.self) { m in Button(Jour.month(m) ?? m) { model.drafts.past[city]?.picks[c.id] = m } } }
            }
        } label: {
            Label("Quand\u{00A0}? \(picked.isEmpty ? "Je ne sais plus" : Jour.full(picked))", systemImage: "calendar").font(.subheadline.bold()).foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .disabled(model.busy).padding(.leading, 34).accessibilityLabel("Quand, \(c.name)").accessibilityValue(picked.isEmpty ? "Je ne sais plus" : Jour.full(picked))
    }
}
