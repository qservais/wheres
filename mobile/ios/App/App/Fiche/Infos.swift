import SwiftUI

/// « Infos », dans l'ordre où l'on se pose les questions devant un café : est-ce pour moi (services, ce qu'on y trouve), quand (horaires),
/// qu'en dit-on (rédaction, membres), où sinon (autres adresses, alentours). Les liens et les crédits ferment la marche.
/// Une partie sans donnée n'existe pas : une fiche pauvre est courte, jamais trouée.
struct FicheInfos: View {
    let cafe: Cafe
    let detail: CafeDetail?
    @ObservedObject var member: CafeMember
    @ObservedObject var store: ExploreStore
    let width: CGFloat
    @EnvironmentObject private var router: AppRouter
    @State private var allReviews = false
    /// La hauteur des avis montrés : le temps de les relire au retour du site, la suite de la fiche ne bouge pas.
    @State private var reviewsRoom: CGFloat = 0
    @State private var sources = false

    private var d: CafeDetail.Body? { detail?.cafe }
    private var closed: Bool { cafe.status == "closed" }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            services
            if !closed { hours }
            if let text = d?.description, !text.isEmpty {
                FicheBlock(title: "Le mot de la rédaction") { Text(text).font(.title3).foregroundStyle(T.cobalt).lineSpacing(3).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
            }
            if detail != nil { people }
            addresses
            around
            links
            credits
        }
    }

    // MARK: Est-ce pour moi ?

    /// Les attributs en pastilles : une envie que l'app sait filtrer mène à ses cafés, une autre reste une étiquette. Puis ce qu'on y trouve, en une phrase.
    @ViewBuilder private var services: some View {
        let items: [(tag: String?, label: String)] = d?.tags?.compactMap { t in (t.label ?? t.tag.flatMap(Envies.label)).map { (t.tag, $0) } }
            ?? (cafe.tags ?? []).compactMap { t in Envies.label(t).map { (t, $0) } }
        let found = d?.found ?? []
        if !items.isEmpty || !found.isEmpty {
            VStack(alignment: .leading, spacing: T.s2) {
                if !items.isEmpty {
                    Flow(spacing: T.s2) {
                        ForEach(items, id: \.label) { item in
                            if let tag = item.tag, Envies.label(tag) != nil {
                                NavigationLink(value: Screen.list(ListFilter(tag: tag))) { AttrChip(label: item.label).frame(minHeight: T.tap) }
                                    .buttonStyle(PressStyle()).accessibilityHint("Affiche les cafés de cette envie")
                            } else {
                                AttrChip(label: item.label).frame(minHeight: T.tap)
                            }
                        }
                    }
                    .accessibilityElement(children: .contain).accessibilityLabel("Services")
                }
                if !found.isEmpty {
                    (Text("On y trouve ").bold() + Text(found.joined(separator: ", ") + ".")).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Quand ?

    private var hours: some View {
        let now = Clock.now(), today = Heure.weekday(now), days = cafe.specialDays(from: now)
        return FicheBlock(title: "Horaires", anchor: "horaires") {
            if !days.isEmpty { // ce qui contredit la semaine habituelle se lit avant elle
                VStack(alignment: .leading, spacing: T.s2) {
                    Text("Jours particuliers").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(Array(days.enumerated()), id: \.offset) { _, day in FicheLine(left: day.when.prefix(1).uppercased() + day.when.dropFirst(), right: day.text) }
                    if let url = days.lazy.compactMap({ OutRow.web($0.source) }).first { source("Voir l’annonce", url).padding(.vertical, -T.s2) }
                }
                .foregroundStyle(T.cobalt).padding(T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.miel) // panneau à bords nets
            }
            if cafe.week.isEmpty {
                Text("On ne les connaît pas encore. Vérifie auprès du café avant de partir.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 10) {
                    ForEach(cafe.week, id: \.day) { day in
                        let now = day.day == Heure.jours[today]
                        FicheLine(left: day.day.prefix(1).uppercased() + day.day.dropFirst() + (now ? " (aujourd’hui)" : ""), right: day.text, strong: now)
                    }
                }
            }
            if !cafe.week.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    if let on = Self.verified(d, now: now) { Text("Horaires vérifiés le \(on).").font(.footnote).foregroundStyle(T.muted) }
                    if let url = OutRow.web(d?.hoursSource?.url) { source("Voir la source", url) }
                }
            }
        }
    }

    static func verified(_ d: CafeDetail.Body?, now: Date) -> String? { d?.hoursVerifiedAt.flatMap { Heure.date(String($0.prefix(10))) }.map { Heure.day($0, now: now) } }

    private func source(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: T.s1) { Text(title).underline(); Image(systemName: "arrow.up.right").accessibilityHidden(true) }
                .font(.footnote.bold()).foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .accessibilityLabel("\(title), \(url.host ?? "")")
    }

    // MARK: Qu'en dit-on ?

    /// Avis et habitués. Ni l'un ni l'autre : une seule phrase, pas deux parties vides.
    @ViewBuilder private var people: some View {
        let items = d?.reviews?.items ?? [], liked = d?.reviews?.liked ?? [], rows = d?.regulars?.rows ?? [], crown = d?.regulars?.crown
        if items.isEmpty, liked.isEmpty, rows.isEmpty, crown == nil {
            if !closed {
                FicheBlock(title: "Les avis") {
                    Text("Pas encore d’avis ni d’habitué ici. La Couronne du comptoir est à prendre.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    write
                }
            }
        } else {
            reviews(items, liked)
            if !rows.isEmpty || crown != nil { regulars(crown, rows) }
        }
    }

    private func reviews(_ items: [CafeDetail.Review], _ liked: [CafeDetail.Liked]) -> some View {
        FicheBlock(title: "Les avis", anchor: "avis") {
            if !liked.isEmpty {
                VStack(alignment: .leading, spacing: T.s2) {
                    Text("Ce que les membres ont aimé").font(.headline).foregroundStyle(T.cobalt)
                    Flow { ForEach(liked, id: \.tag) { l in AttrChip(label: l.count > 1 ? "\(l.label) · \(l.count)" : l.label).accessibilityLabel(l.count > 1 ? "\(l.label), \(l.count) fois" : l.label) } }
                }
            }
            switch Avis.shown(items, signedIn: router.signedIn, readable: member.readable, failed: member.reviewsFailed) {
            case .waiting: ProgressView().tint(T.cobalt).frame(maxWidth: .infinity, minHeight: max(T.rowH, reviewsRoom), alignment: reviewsRoom > 300 ? .top : .center).accessibilityLabel("Chargement des avis")
            case .unreadable:
                Text("Les avis n’ont pas pu être chargés.").font(.body).foregroundStyle(T.cobalt)
                Button("Réessayer") { Task { await member.retry() } }.buttonStyle(ActStyle())
            case .list(let shown):
                VStack(alignment: .leading, spacing: T.s3) {
                    if shown.isEmpty { Text("Pas encore d’avis sur \(cafe.shortName).").font(.body).foregroundStyle(T.cobalt) }
                    ForEach(allReviews ? shown : Array(shown.prefix(3)), id: \.id, content: review)
                    if shown.count > 3, !allReviews { Button("Voir les \(shown.count) avis") { allReviews = true }.buttonStyle(ActStyle()) }
                    if !shown.isEmpty { Text("Seuls ceux qui ont confirmé leur visite sur place ont la parole.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                }
                .background(GeometryReader { g in Color.clear.onAppear { reviewsRoom = g.size.height }.onChange(of: g.size.height) { reviewsRoom = $0 } })
            }
            write
        }
    }

    /// Écrire un avis n'a pas de route pour l'app : la page du site s'ouvre, à la bonne hauteur.
    @ViewBuilder private var write: some View {
        if !closed { Button(member.reviewed ? "Modifier mon avis" : "Donner mon avis") { router.visit(page("#avis")) }.buttonStyle(ActStyle()) }
    }

    private func review(_ r: CafeDetail.Review) -> some View {
        VStack(alignment: .leading, spacing: T.s1) {
            HStack(spacing: T.s2) {
                VStack(alignment: .leading, spacing: 2) {
                    who(r.author, r.url)
                    if let on = r.createdAt.flatMap({ Heure.date(String($0.prefix(10))) }) { Text("Le \(Heure.day(on, now: Clock.now()))").font(.footnote).foregroundStyle(T.muted) }
                }
                Spacer(minLength: T.s2)
                Menu {
                    Button("Signaler ou bloquer") { router.visit(page("#avis")) }
                } label: { Image(systemName: "ellipsis").font(.body.bold()).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                    .padding(.trailing, -T.s3).accessibilityLabel("Plus d’actions sur l’avis de \(r.author)") // les points s'alignent sur la marge
            }
            if let body = r.body, !body.isEmpty { Text(body).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            let tags = (r.tags ?? []).compactMap(\.label)
            if !tags.isEmpty { Text(tags.joined(separator: " · ")).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            if let reply = r.reply, !reply.isEmpty {
                VStack(alignment: .leading, spacing: 2) { Text("Réponse du café").font(.footnote.bold()); Text(reply).font(.body) }
                    .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, T.s3).overlay(alignment: .leading) { Rectangle().fill(T.miel).frame(width: 4) }.padding(.top, T.s1)
            }
        }
        .padding(.bottom, T.s2)
    }

    /// Un membre : son profil s'il est public, son nom sinon.
    @ViewBuilder private func who(_ name: String, _ url: String?) -> some View {
        if let url = url.flatMap(URL.init(string:)) {
            Button { router.visit(url) } label: { Text(name).font(.body.bold()).foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle()) }
                .buttonStyle(PressStyle()).padding(.vertical, -T.s2).accessibilityHint("Ouvre son profil")
        } else { Text(name).font(.body.bold()).foregroundStyle(T.cobalt) }
    }

    private static func days(_ n: Int) -> String { n == 1 ? "1 visite" : "\(n) visites" }

    private func regulars(_ crown: CafeDetail.Regular?, _ rows: [CafeDetail.Regular]) -> some View {
        FicheBlock(title: "Les habitués", anchor: "habitues") {
            if let crown {
                HStack(spacing: T.s3) {
                    Image(systemName: "crown.fill").font(.body).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).background(Circle().fill(T.miel)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) { Text("Couronne du comptoir").font(.footnote.weight(.semibold)).foregroundStyle(T.muted); who(crown.handle, crown.url) }
                    Spacer(minLength: T.s2)
                    Text(Self.days(crown.days)).font(.body.bold().monospacedDigit()).foregroundStyle(T.cobalt)
                }
            } else { Text("La Couronne du comptoir est à prendre.").font(.body).foregroundStyle(T.cobalt) }
            ForEach(rows.filter { $0.handle != crown?.handle }, id: \.handle) { r in
                HStack(spacing: T.s3) {
                    Text("\(r.rank ?? 0)").font(.body.monospacedDigit()).foregroundStyle(T.muted).frame(width: T.tap)
                    who(r.handle, r.url)
                    Spacer(minLength: T.s2)
                    Text(Self.days(r.days)).font(.body.monospacedDigit()).foregroundStyle(T.cobalt)
                }
                .frame(minHeight: T.tap)
            }
            Text("Un jour de visite confirmée sur place = une visite.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Où sinon ?

    @ViewBuilder private var addresses: some View {
        let others = (d?.addresses ?? []).filter { $0.current != true && $0.id != cafe.id }
        if !others.isEmpty {
            FicheBlock(title: others.count == 1 ? "Son autre adresse" : "Ses autres adresses") {
                VStack(spacing: 0) {
                    ForEach(others, id: \.id) { a in
                        NavigationLink(value: Screen.cafe(CafeRoute(city: a.citySlug, slug: a.slug))) { NavRow(title: a.label, icon: "mappin.and.ellipse", detail: a.detail) }.buttonStyle(PressStyle())
                    }
                }
                .padding(.bottom, -T.s5 - 1) // le filet de la dernière ligne est celui de la partie suivante
            }
        }
    }

    /// Photo et horaires viennent de la liste ; un café qui n'y est pas (fermé) n'est pas proposé.
    @ViewBuilder private var around: some View {
        let near = listed(d?.nearby) { $0.meters.map(Cafes.label) ?? "" }
        let same = listed(d?.sameSpirit) { $0.common ?? "" }.filter { s in !near.contains { $0.cafe.id == s.cafe.id } }
        if !near.isEmpty { CafeRail(title: "Juste à côté", cafes: near, width: width).id("alentours") }
        if !same.isEmpty { CafeRail(title: "Dans le même esprit", cafes: same, width: width) }
    }
    private func listed(_ all: [CafeDetail.Near]?, place: (CafeDetail.Near) -> String) -> [(cafe: Cafe, place: String)] {
        (all ?? []).compactMap { n in store.cafes.first { $0.id == n.id }.map { ($0, place(n)) } }
    }

    // MARK: Le reste

    private var links: some View {
        VStack(spacing: 0) {
            Hairline()
            if let url = OutRow.web(d?.links?.website) { OutRow(title: "Site du café", icon: "globe", url: url) }
            if let url = OutRow.web(d?.links?.instagram) { OutRow(title: "Instagram", icon: "camera", url: url) }
            if let url = OutRow.web(d?.links?.facebook) { OutRow(title: "Facebook", icon: "person.2", url: url) }
            if let phone = d?.links?.phone, let url = URL(string: "tel:" + phone.filter { $0.isNumber || $0 == "+" }) { OutRow(title: "Appeler le \(Phone.label(phone))", icon: "phone", url: url) }
            Button { router.visit(Site.base.appendingPathComponent("fr/contribuer/").appending(queryItems: [URLQueryItem(name: "cafe", value: cafe.id)])) } label: { NavRow(title: "Signaler une modification", icon: "pencil") }
                .buttonStyle(PressStyle())
            Button { router.visit(cafe.url.appendingPathComponent("revendiquer/")) } label: { NavRow(title: "Tu tiens cet établissement\u{00A0}?", icon: "storefront") }
                .buttonStyle(PressStyle())
        }
        .id("liens")
    }

    private var credits: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Button { sources.toggle() } label: {
                HStack { Text("Sources et crédits").font(.subheadline.bold()); Spacer(); Image(systemName: "chevron.down").font(.footnote.bold()).rotationEffect(.degrees(sources ? 180 : 0)).accessibilityHidden(true) }
                    .foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).accessibilityValue(sources ? "Ouvert" : "Fermé")
            if sources {
                Group {
                    ForEach(d?.photoCredits ?? [], id: \.self) { Text($0) }
                    Text("Emplacement : © les contributeurs d’OpenStreetMap (ODbL).")
                }
                .font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                Button { router.visit(Site.base.appendingPathComponent("fr/methode/horaires/")) } label: { Text("Comment vérifions-nous les horaires ?").font(.footnote.bold()).foregroundStyle(T.cobalt).multilineTextAlignment(.leading).frame(minHeight: T.tap) }
                    .buttonStyle(PressStyle())
            }
        }
        .padding(.top, -T.s4)
    }

    private func page(_ anchor: String) -> URL { URL(string: cafe.url.absoluteString + anchor) ?? cafe.url }
}
