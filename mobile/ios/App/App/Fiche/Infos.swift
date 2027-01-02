import SwiftUI

/// « Infos », dans l'ordre où l'on se pose les questions devant un café : est-ce pour moi (ce qu'on y trouve), quand (horaires), qu'en dit-on
/// (rédaction, habitués, avis), où sinon (autres adresses, alentours). Joindre le café vient avant tout ; les autres liens et les crédits ferment la marche.
/// Une partie sans donnée n'existe pas : une fiche pauvre est courte, jamais trouée. Chaque partie a sa composition ; les aplats vont bord à bord.
struct FicheInfos: View {
    let cafe: Cafe
    let detail: CafeDetail?
    let photos: [FichePhoto]
    @ObservedObject var member: CafeMember
    @ObservedObject var store: ExploreStore
    /// Ouvrir la photo de ce rang en grand.
    let look: (Int) -> Void
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still
    /// Le texte de la rédaction, un cran au-dessus du texte courant.
    @ScaledMetric(relativeTo: .body) private var prose: CGFloat = 18
    @State private var allReviews = false
    /// La hauteur des avis montrés : le temps de les relire au retour du site, la suite de la fiche ne bouge pas.
    @State private var reviewsRoom: CGFloat = 0
    @State private var sources = false

    private var d: CafeDetail.Body? { detail?.cafe }
    private var closed: Bool { cafe.status == "closed" }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s6) {
            contact
            services
            if !closed { hours }
            voices
            addresses
            around
            VStack(alignment: .leading, spacing: T.s4) { links; credits }.padding(.horizontal, T.s4)
        }
        .padding(.top, T.s5)
    }

    // MARK: Le joindre

    /// Son Instagram, son site, son téléphone : sous le pouce dès l'ouverture de l'onglet, et nulle part ailleurs dans la page.
    @ViewBuilder private var contact: some View {
        let insta = OutRow.web(d?.links?.instagram), web = OutRow.web(d?.links?.website), phone = d?.links?.phone ?? ""
        let call = phone.isEmpty ? nil : URL(string: "tel:" + phone.filter { $0.isNumber || $0 == "+" })
        if insta != nil || web != nil || call != nil {
            Flow(spacing: T.s2) {
                if let insta { OutChip(title: "Instagram", icon: .instagram, url: insta) }
                if let web { OutChip(title: "Site", icon: .website, url: web).accessibilityLabel("Site du café") }
                if let call { OutChip(title: "Appeler", icon: .phone, url: call).accessibilityLabel("Appeler le \(Phone.label(phone))") }
            }
            .padding(.horizontal, T.s4)
        }
    }

    // MARK: Est-ce pour moi ?

    /// Les services d'abord : une envie que l'app sait filtrer mène à ses cafés. Puis ce qu'on y trouve d'autre, en une phrase.
    @ViewBuilder private var services: some View {
        let items: [(tag: String?, label: String)] = d?.tags?.compactMap { t in (t.label ?? t.tag.flatMap(Envies.label)).map { (t.tag, $0) } }
            ?? (cafe.tags ?? []).compactMap { t in Envies.label(t).map { (t, $0) } }
        let names = items.map { ExploreFilter.fold($0.label) }
        // « pâtisserie maison » sous « Pâtisserie » : la même chose, un mot de plus. Une phrase plus longue (« brunch le dimanche ») apprend quelque chose : elle reste.
        let found = (d?.found ?? []).filter { more in
            let said = ExploreFilter.fold(more), length = said.split(separator: " ").count
            return !names.contains { (said + " ").hasPrefix($0 + " ") && length <= $0.split(separator: " ").count + 1 }
        }
        let sticker = size.isAccessibilitySize ? nil : detail?.stickerURL
        if !items.isEmpty || !found.isEmpty {
            // Le sticker du café partenaire, dans le blanc à droite de l'intertitre : lisible, et la photo de tête reste nue.
            FoundList(items: items, found: found, cited: cited(found)).overlay(alignment: .topTrailing) { if let sticker { partner(sticker).offset(y: -28) } }
        } else if let sticker { partner(sticker).frame(maxWidth: .infinity, alignment: .trailing) }
    }
    private func partner(_ url: URL) -> some View {
        PartnerSticker(url: url).frame(width: 104, height: 104).rotationEffect(.degrees(5)).padding(.trailing, T.s5).accessibilityHidden(true).allowsHitTesting(false)
    }
    /// Le premier de ces mots que la rédaction emploie aussi.
    private func cited(_ found: [String]) -> String? {
        guard let text = d?.description.map(ExploreFilter.fold) else { return nil }
        let known = Set((d?.tags ?? []).compactMap { $0.label.map(ExploreFilter.fold) }) // déjà dans l'index : pas deux fois
        return found.map { ($0, ExploreFilter.fold($0)) }.first { !known.contains($0.1) && text.contains($0.1) }?.0
    }

    // MARK: Quand ?

    private var hours: some View {
        let now = Clock.now(), today = Heure.jours[Heure.weekday(now, in: cafe.calendar)]
        let all = cafe.specialDays(from: now), days = cafe.specialDays(from: now, changed: true)
        return VStack(alignment: .leading, spacing: T.s4) {
            TapedTitle("Horaires", tilt: 1.5).padding(.horizontal, T.s4)
            if !all.isEmpty { // ce qui contredit la semaine habituelle se lit avant elle
                VStack(alignment: .leading, spacing: T.s2) {
                    PosterText(text: "Jours particuliers", font: .fiche(17)).accessibilityAddTraits(.isHeader)
                    ForEach(Array(days.enumerated()), id: \.offset) { _, day in FicheLine(left: Self.capital(day.when), right: day.text, alert: day.text.hasPrefix("Fermé")) }
                    if days.count < all.count { // relevés, et comme d'habitude : une phrase suffit
                        Text(days.isEmpty ? "Jours de fête\u{00A0}: heures habituelles." : "Les autres jours de fête\u{00A0}: heures habituelles.").font(.body).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .foregroundStyle(T.cobalt).padding(.leading, T.s5).padding(.trailing, T.s4).padding(.vertical, T.s3)
                .background { T.paperHi.torn(.leading, depth: 7, seed: TornEdge.seed(cafe.id)) }
                .padding(.leading, T.s4)
            }
            if cafe.week.isEmpty {
                Text("On ne les connaît pas encore. Vérifie auprès du café avant de partir.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4)
            } else {
                VStack(spacing: 0) {
                    ForEach(cafe.week, id: \.day) { day in WeekLine(day: Self.capital(day.day), text: day.day == today ? cafe.hours(on: now) : day.text, today: day.day == today) }
                }
            }
        }
        .background(alignment: .top) { Color.clear.frame(height: 1).id("horaires") }
    }
    private static func capital(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    static func verified(_ d: CafeDetail.Body?, now: Date) -> String? { d?.hoursVerifiedAt.flatMap { Heure.date(String($0.prefix(10))) }.map { Heure.day($0, now: now) } }

    /// Ce qui annonce les jours particuliers à venir, chaque page une fois.
    private var notices: [URL] {
        cafe.specialDays(from: Clock.now()).compactMap { OutRow.web($0.source) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
    private func source(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: T.s1) { Text(title); KitIcon(.arrowUpRight, size: 13, relativeTo: .footnote).accessibilityHidden(true) }
                .font(.footnote.bold()).foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .accessibilityLabel("\(title), \(url.host ?? "")")
    }

    // MARK: Qu'en dit-on ?

    /// La rédaction, puis les habitués : deux feuilles qui se touchent, le Miel déchiré par-dessus le Praline.
    @ViewBuilder private var voices: some View {
        let text = d?.description ?? "", some = speaks
        if !text.isEmpty || some {
            VStack(alignment: .leading, spacing: 0) {
                if !text.isEmpty { editorial(text) }
                if some { VStack(alignment: .leading, spacing: T.s6) { people }.padding(.top, text.isEmpty ? 0 : crowned ? -12 : T.s6) }
            }
        }
    }
    private var hasPeople: Bool { !(d?.reviews?.items ?? []).isEmpty || !(d?.reviews?.liked ?? []).isEmpty || hasCrown }
    private var hasCrown: Bool { !(d?.regulars?.rows ?? []).isEmpty || d?.regulars?.crown != nil }
    /// Fermé pour de bon et sans un mot des membres : il n'y a rien à dire.
    private var speaks: Bool { detail != nil && (hasPeople || !closed) }
    /// L'aplat de la Couronne ouvre cette partie : portée, ou à prendre.
    private var crowned: Bool { hasCrown || !hasPeople }

    /// Le mot de la rédaction, sur son aplat Praline. Une troisième photo, s'il y en a une, s'y scotche.
    private func editorial(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            HStack(alignment: .center, spacing: T.s4) {
                TapedTitle("Le mot de la\nrédaction", tone: .praline, tilt: -2).frame(maxWidth: .infinity, alignment: .leading)
                if photos.count > 2, !size.isAccessibilitySize {
                    Button { look(2) } label: { PrintedPhoto(urls: photos[2].small, key: cafe.slug, focus: photos[2].focal ?? .center, ratio: nil).taped(4).frame(width: 112, height: 104).contentShape(Rectangle()) }
                        .buttonStyle(PressStyle()).accessibilityHidden(true) // la galerie la dit déjà
                }
            }
            Text(text).font(.system(size: prose)).lineSpacing(prose * 0.2).foregroundStyle(T.espresso).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(.horizontal, T.s4).padding(.vertical, T.s5).frame(maxWidth: .infinity, alignment: .leading)
        .background(T.praline)
    }

    /// Habitués et avis. Ni l'un ni l'autre : une couronne à prendre et une phrase, pas deux parties vides.
    @ViewBuilder private var people: some View {
        let items = d?.reviews?.items ?? [], liked = d?.reviews?.liked ?? [], rows = d?.regulars?.rows ?? [], crown = d?.regulars?.crown
        if items.isEmpty, liked.isEmpty, rows.isEmpty, crown == nil {
            if !closed { nobody }
        } else {
            if !rows.isEmpty || crown != nil { regulars(crown, rows) }
            reviews(items, liked)
        }
    }

    private var nobody: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            VStack(spacing: 0) {
                CrownBoard(crown: nil) { who($0, $1, big: true) }
                Checker(side: 8)
            }
            SideBySide(alignment: .center) {
                VStack(alignment: .leading, spacing: T.s4) {
                    TapedTitle("Les avis", tilt: -2)
                    Text("Pas encore d’avis ni d’habitué ici.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    write
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !size.isAccessibilitySize { GrainView(.empty).frame(width: 164, height: 164) }
            }
            .padding(.horizontal, T.s4)
        }
        .background(alignment: .top) { Color.clear.frame(height: 1).id("avis") }
    }

    private func reviews(_ items: [CafeDetail.Review], _ liked: [CafeDetail.Liked]) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            TapedTitle("Les avis", tilt: 1.5)
            if !liked.isEmpty { LikedList(liked: liked) }
            switch Avis.shown(items, signedIn: router.signedIn, readable: member.readable, failed: member.reviewsFailed) {
            case .waiting: Waiting(label: "Chargement des avis").frame(height: max(120, reviewsRoom))
            case .unreadable:
                Text("Les avis n’ont pas pu être chargés.").font(.body).foregroundStyle(T.cobalt)
                Button("Réessayer") { Task { await member.retry() } }.buttonStyle(ActStyle(main: true))
            case .list(let shown):
                VStack(alignment: .leading, spacing: T.s4) {
                    if shown.isEmpty { Text("Pas encore d’avis sur \(cafe.shortName).").font(.body).foregroundStyle(T.cobalt) }
                    ForEach(allReviews ? shown : Array(shown.prefix(3)), id: \.id, content: review)
                    if shown.count > 3, !allReviews { Button("Voir les \(shown.count) avis") { allReviews = true }.buttonStyle(ActStyle()) }
                    if !shown.isEmpty { Text("Un avis demande une visite confirmée sur place.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                }
                .background(GeometryReader { g in Color.clear.onAppear { reviewsRoom = g.size.height }.onChange(of: g.size.height) { reviewsRoom = $0 } })
            }
            write
        }
        .padding(.horizontal, T.s4).background(alignment: .top) { Color.clear.frame(height: 1).id("avis") }
    }

    @ViewBuilder private var write: some View {
        if !closed { Button(member.reviewed ? "Modifier mon avis" : "Donner mon avis") { router.write(.review(spot)) }.buttonStyle(ActStyle()) }
    }
    private var spot: Spot { Spot(id: cafe.id, name: cafe.shortName) }

    private func review(_ r: CafeDetail.Review) -> some View {
        VStack(alignment: .leading, spacing: T.s1) {
            HStack(alignment: .top, spacing: T.s2) {
                VStack(alignment: .leading, spacing: 2) {
                    SideBySide(alignment: .center, gap: T.s2, stacked: T.s1) {
                        who(r.author, r.url)
                        MielTag(text: Passage.Status.confirmed.label, font: .footnote.bold()).fixedSize(horizontal: !size.isAccessibilitySize, vertical: false) // le site ne publie que ceux-là ; répétée, elle reste droite
                    }
                    .frame(minHeight: T.tap)
                    if let on = r.createdAt.flatMap({ Heure.date(String($0.prefix(10))) }) { Text("Le \(Heure.day(on, now: Clock.now()))").font(.footnote).foregroundStyle(T.muted) }
                }
                .frame(maxWidth: .infinity, alignment: .leading) // toute la ligne : sinon le nom se décale et l'étiquette passe sur deux lignes
                Button { router.write(.about(spot, review: r.id, author: r.author)) } label: { Image(systemName: "ellipsis").font(.body.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility1).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                    .buttonStyle(PressStyle()).padding(.trailing, -T.s3).accessibilityLabel("Répondre à l’avis de \(r.author), le signaler ou bloquer") // les points s'alignent sur la marge
            }
            if let body = r.body, !body.isEmpty { Text(body).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            let tags = (r.tags ?? []).compactMap(\.label)
            if !tags.isEmpty { Text(tags.joined(separator: "\u{00A0}· ")).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            if let reply = r.reply, !reply.isEmpty { answer(reply) }
        }
        .padding(.bottom, T.s4).overlay(alignment: .bottom) { Hairline() }
    }
    /// La réponse du café, en retrait sur son aplat : on voit tout de suite que ce n'est plus la même voix.
    private func answer(_ reply: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text("Réponse du café").font(.footnote.bold()); Text(reply).font(.body) }
            .foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true)
            .padding(T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.cobalt)
            .padding(.leading, size.isAccessibilitySize ? 0 : 32).padding(.top, T.s2)
    }

    /// Un membre : son profil s'il est public, son nom sinon. `big` : la Couronne, en affiche.
    @ViewBuilder private func who(_ name: String, _ url: String?, big: Bool = false) -> some View {
        if let url = url.flatMap(URL.init(string:)) {
            Button { router.visit(url) } label: { if big { CrownName(name: name, leads: true) } else { MoreText(text: name).modifier(WholeName()) } }
                .buttonStyle(PressStyle()).padding(.vertical, big ? 0 : -T.s2).accessibilityHint("Ouvre son profil")
        } else if big { CrownName(name: name, leads: false) } else { Text(name).font(.body.bold()).foregroundStyle(T.cobalt).modifier(WholeName()) }
    }

    static func days(_ n: Int) -> String { n == 1 ? "1 visite" : "\(n) visites" }

    private func regulars(_ crown: CafeDetail.Regular?, _ rows: [CafeDetail.Regular]) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            CrownBoard(crown: crown) { who($0, $1, big: true) }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.filter { $0.handle != crown?.handle }, id: \.handle) { r in
                    Group {
                        if size.isAccessibilitySize { // le nom d'abord, ses visites dessous
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: T.s3) { rank(r); who(r.handle, r.url) }
                                visits(r)
                            }
                            .padding(.vertical, T.s2).frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            HStack(spacing: T.s3) { rank(r); who(r.handle, r.url); Spacer(minLength: T.s2); visits(r) }
                        }
                    }
                    .frame(minHeight: T.tap).overlay(alignment: .bottom) { Hairline() }
                }
                Text("Une visite par jour compte, confirmée sur place.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.top, T.s2)
            }
            .padding(.horizontal, T.s4)
        }
        .background(alignment: .top) { Color.clear.frame(height: 1).id("habitues") }
    }

    private func rank(_ r: CafeDetail.Regular) -> some View { Text("\(r.rank ?? 0)").font(.fiche(17)).foregroundStyle(T.cobalt).frame(minWidth: 28, alignment: .leading) }
    private func visits(_ r: CafeDetail.Regular) -> some View { Text(Self.days(r.days)).font(.body.monospacedDigit()).foregroundStyle(T.cobalt) }

    // MARK: Où sinon ?

    @ViewBuilder private var addresses: some View {
        let others = (d?.addresses ?? []).filter { $0.current != true && $0.id != cafe.id }
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: T.s2) {
                TapedTitle(others.count == 1 ? "Son autre adresse" : "Ses autres adresses", tilt: 1.5)
                VStack(spacing: 0) {
                    ForEach(others, id: \.id) { a in
                        NavigationLink(value: Screen.cafe(CafeRoute(city: a.citySlug, slug: a.slug))) { NavRow(title: a.label, kit: .pin, detail: a.detail) }.buttonStyle(PressStyle())
                    }
                }
            }
            .padding(.horizontal, T.s4)
        }
    }

    /// Photo et horaires viennent de la liste ; un café qui n'y est pas (fermé) n'est pas proposé.
    @ViewBuilder private var around: some View {
        let near = listed(d?.nearby) { $0.meters.map(Cafes.label) ?? "" }
        let same = listed(d?.sameSpirit) { $0.common ?? "" }.filter { s in !near.contains { $0.cafe.id == s.cafe.id } }
        if !near.isEmpty { NearCollage(cafes: near).background(alignment: .top) { Color.clear.frame(height: 1).id("alentours") } }
        if !same.isEmpty { SpiritPair(cafes: same) }
    }
    private func listed(_ all: [CafeDetail.Near]?, place: (CafeDetail.Near) -> String) -> [Voisin] {
        (all ?? []).compactMap { n in store.cafes.first { $0.id == n.id }.map { ($0, place(n)) } }
    }

    // MARK: Le reste

    private var links: some View {
        VStack(spacing: 0) {
            if let url = OutRow.web(d?.links?.facebook) { OutRow(title: "Facebook", icon: .facebook, url: url) }
            Button { router.visit(Site.base.appendingPathComponent("fr/contribuer/").appending(queryItems: [URLQueryItem(name: "cafe", value: cafe.id)])) } label: { NavRow(title: "Signaler une modification", kit: .edit) }
                .buttonStyle(PressStyle())
            Button { router.visit(cafe.url.appendingPathComponent("revendiquer/")) } label: { NavRow(title: size.isAccessibilitySize ? "Tu tiens ce café\u{00A0}?" : "Tu tiens cet établissement\u{00A0}?", kit: .store) }
                .buttonStyle(PressStyle())
        }
        .id("liens")
    }

    private var credits: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Button { withAnimation(still ? nil : Motion.change) { sources.toggle() } } label: {
                HStack { Text("Sources et crédits").font(.subheadline.bold()); Spacer(); KitIcon(.chevronDown, size: 16).rotationEffect(.degrees(sources ? 180 : 0)).animation(still ? nil : Motion.change, value: sources).accessibilityHidden(true) }
                    .foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).accessibilityValue(sources ? "Ouvert" : "Fermé")
            if sources {
                VStack(alignment: .leading, spacing: T.s2) {
                    ForEach(d?.photoCredits ?? [], id: \.self) { Text($0) }
                    if !cafe.week.isEmpty, let on = Self.verified(d, now: Clock.now()) { Text("Horaires vérifiés le \(on).") }
                    if !closed {
                        if !cafe.week.isEmpty, let url = OutRow.web(d?.hoursSource?.url) { source("Voir la source des horaires", url) }
                        ForEach(notices, id: \.self) { source(notices.count == 1 ? "Voir l’annonce des jours particuliers" : "Voir l’annonce, \($0.host ?? "")", $0) }
                    }
                    Text("Emplacement\u{00A0}: © les contributeurs d’OpenStreetMap (ODbL).")
                    Button { router.visit(Site.base.appendingPathComponent("fr/methode/horaires/")) } label: { MoreText(text: "Comment on vérifie les horaires", font: .footnote.bold()) }
                        .buttonStyle(PressStyle())
                }
                .font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).transition(.unveil(.top))
            }
        }
    }
}

// MARK: Les pièces

/// Un jour de la semaine. Aujourd'hui passe sur une bande Miel, bord à bord, en affiche.
private struct WeekLine: View {
    let day: String, text: String
    let today: Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if today {
            SideBySide(alignment: .firstTextBaseline, stacked: 2) {
                PosterText(text: "Aujourd’hui", font: .fiche(20, .title3)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
                PosterText(text: text, font: .fiche(20, .title3)).multilineTextAlignment(size.isAccessibilitySize ? .leading : .trailing).minimumScaleFactor(0.7)
            }
            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, T.s4).padding(.vertical, T.s2).background(T.miel).padding(.vertical, T.s1)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(day) (aujourd’hui) : \(FicheLine.spoken(text))")
        } else {
            FicheLine(left: day, right: text, quiet: text == "Fermé").padding(.horizontal, T.s4).padding(.vertical, 6)
        }
    }
}

/// La Couronne du comptoir : la tasse couronnée, et le nom de qui la porte, sur un aplat Miel déchiré.
private struct CrownBoard<Who: View>: View {
    let crown: CafeDetail.Regular?
    @ViewBuilder let who: (String, String?) -> Who
    var body: some View {
        SideBySide(alignment: .center, gap: T.s4) {
            AmeArt.tasseCouronnee.image.resizable().scaledToFit().frame(width: crown == nil ? 100 : 78, height: crown == nil ? 104 : 80).accessibilityHidden(true)
            if let crown {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Couronne du comptoir").font(.subheadline.weight(.semibold)).dynamicTypeSize(...DynamicTypeSize.accessibility2).accessibilityLabel("Les habitués, Couronne du comptoir").accessibilityAddTraits(.isHeader)
                    who(crown.handle, crown.url)
                    Text(FicheInfos.days(crown.days)).font(.body.monospacedDigit()).dynamicTypeSize(...DynamicTypeSize.accessibility2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                PosterText(text: "La Couronne du comptoir est à prendre.", font: .fiche(25, .title2)).minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            }
        }
        .foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.top, T.s5 + 6).padding(.bottom, T.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { T.miel.torn(.top, seed: TornEdge.seed(crown?.handle ?? "couronne")) }
    }
}

/// Un pseudo est un seul mot : en très grand texte, il se réduit plutôt que de se couper au milieu.
private struct WholeName: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    func body(content: Content) -> some View { if size.isAccessibilitySize { content.lineLimit(1).minimumScaleFactor(0.45) } else { content } }
}

private struct CrownName: View {
    let name: String, leads: Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        HStack(spacing: T.s2) {
            HandlePoster(handle: name, tone: .miel, cap: size.isAccessibilitySize ? 48 : 31) // coupé après un tiret seulement au-delà de douze signes : avant, il se réduit
            if leads { KitIcon(.chevronRight, size: 18).accessibilityHidden(true) }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // déjà en affiche : au-delà, un long pseudo finirait en points de suspension
        .foregroundStyle(T.cobalt).padding(.vertical, T.s1).frame(minHeight: T.tap).contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(name) // le pseudo exact, sans la coupe de l'affiche
    }
}

/// Ce que les membres ont aimé : les mots en affiche, comme les services, et combien de fois chacun revient.
private struct LikedList: View {
    let liked: [CafeDetail.Liked]
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text("Ce que les membres ont aimé").font(.body.bold())
            Flow(spacing: T.s3) {
                ForEach(liked, id: \.tag) { l in
                    HStack(spacing: T.s2) {
                        PosterText(text: l.label, font: .fiche(21, .title3)).multilineTextAlignment(.leading)
                        if l.count > 1 { Text("\(l.count)").font(.fiche(15, .subheadline)).foregroundStyle(T.crema).padding(.horizontal, 6).frame(minWidth: 28, minHeight: 28).background(T.cobalt) }
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(l.count > 1 ? "\(l.label), \(l.count) fois" : l.label)
                }
            }
        }
        .foregroundStyle(T.cobalt)
    }
}
