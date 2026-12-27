import MapKit
import SwiftUI

/// La fiche d'un café, selon l'hybride (docs/design/interface-207-208) : photo bord à bord, bandeau Cobalt, ouverture, deux actions, infos.
/// Elle s'affiche tout de suite avec ce que la liste sait ; le détail (photos, prix, mot de la rédaction, liens) la complète quand il arrive.
struct CafeView: View {
    let route: CafeRoute
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var detail: CafeDetail?
    /// Le détail ne répond pas : la fiche tient avec la liste, et l'ouverture se dit « à confirmer ».
    @State private var failed = false
    /// Le détail a été relu depuis l'ouverture de cet écran : son état d'ouverture vaut d'être montré même s'il vieillit entre deux relectures.
    @State private var checked = false
    @State private var page = 0

    var body: some View {
        Group {
            if let cafe = store.cafe(route)?.merged(with: detail?.cafe) ?? detail?.cafe.standalone {
                fiche(cafe, detail)
            } else if failed {
                gone
            } else {
                ProgressView().tint(T.cobalt).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(T.crema.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task(id: route) {
            detail = store.knownDetail(route)
            while !Task.isCancelled { // un écran resté ouvert : l'état du serveur se relit dès qu'il a deux minutes
                await reload()
                let wait = detail?.generatedAt.map { $0.addingTimeInterval(121).timeIntervalSinceNow } ?? 60
                try? await Task.sleep(nanoseconds: UInt64(max(5, min(wait, 121)) * 1_000_000_000))
            }
        }
        .onChange(of: phase) { now in
            guard now == .active, failed || detail?.isStale(at: Date()) != false else { return }
            checked = false // pas d'« Ouvert jusqu’à 18 h » périmé pendant la relecture
            Task { await reload() }
        }
    }

    /// Le titre d'une section amenée en haut reste sous la barre transparente, pas derrière elle.
    private static let belowBar = UnitPoint(x: 0, y: 0.13)

    private func reload() async {
        guard failed || detail?.isStale(at: Date()) != false else { return }
        if let fresh = await store.detail(route) { detail = fresh; failed = false } else if !Task.isCancelled { failed = true }
        checked = true
        // Ni la liste ni le détail ne connaissent ce café : c'était une autre page du site.
        if failed, detail == nil, store.cafe(route) == nil, store.phase == .ready { router.notACafe(route) }
    }

    /// Sur la fiche, l'ouverture est celle que le serveur calcule (il connaît les jours fériés). Rien tant qu'elle charge, plutôt qu'un état deviné.
    private var status: OpenStatus? {
        if failed { return .unsure }
        guard let detail, checked || !detail.isStale(at: Date()) else { return nil }
        return detail.serverStatus
    }

    private var gone: some View {
        VStack(spacing: 12) {
            SectionTitle(text: "Fiche introuvable")
            Text("Ce café n’est plus dans le guide.").foregroundStyle(T.cobalt)
            Button("Revenir à Explorer") { dismiss() }.buttonStyle(ActStyle()).frame(maxWidth: 280)
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func fiche(_ cafe: Cafe, _ d: CafeDetail?) -> some View {
        let photos = Self.photos(cafe, d)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !photos.isEmpty { gallery(photos, cafe) }
                    banner(cafe, d, bare: photos.isEmpty)
                    VStack(alignment: .leading, spacing: 20) {
                        Button { proxy.scrollTo("horaires", anchor: Self.belowBar) } label: {
                            HStack {
                                if let status { OpenLine(status: status, font: .body) }
                                Spacer(minLength: 8)
                                if cafe.status != "closed" { Image(systemName: "chevron.down").font(.footnote.bold()).foregroundStyle(T.cobalt).accessibilityHidden(true) }
                            }
                            .frame(minHeight: T.tap).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(cafe.status == "closed").accessibilityLabel(status?.spoken ?? "Horaires").accessibilityHint("Affiche les horaires")
                        if cafe.status != "closed" { actions(cafe) } // fermé pour de bon : ni itinéraire ni tampon
                        address(cafe)
                        chips(cafe, d)
                        found(d).id("trouve")
                        if cafe.status != "closed" { hours(cafe, d).id("horaires") }
                        if let menu = d?.cafe.menu, let sections = menu.sections?.filter({ !($0.items ?? []).isEmpty }), !sections.isEmpty {
                            prices(menu, sections, note: d?.cafe.priceNote).id("prix")
                        }
                        if let text = d?.cafe.description, !text.isEmpty {
                            block("Le mot de la rédaction") { Text(text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                        }
                        links(d).id("liens")
                        credits(d)
                    }
                    .padding(.horizontal, T.s4).padding(.top, 12).padding(.bottom, 32)
                }
                .background(GrainProbe())
            }
            .modifier(GrainScroll(active: router.path.last == route))
            .ignoresSafeArea(edges: photos.isEmpty ? [] : .top)
            .onChange(of: router.anchor) { id in if let id { proxy.scrollTo(id, anchor: Self.belowBar) } }
        }
        // Sans photo, le bandeau Cobalt monte jusqu'en haut de l'écran : la barre prend sa couleur.
        .toolbarBackground(photos.isEmpty ? .visible : .hidden, for: .navigationBar)
        .toolbarBackground(T.cobalt, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { ShareLink(item: cafe.url) { Label("Partager", systemImage: "square.and.arrow.up") } } }
        .toolbarColorScheme(photos.isEmpty ? .dark : nil, for: .navigationBar)
        .onAppear { Perf.mark("fiche-ready \(cafe.slug)") }
    }

    private static func photos(_ cafe: Cafe, _ d: CafeDetail?) -> [URL] {
        let all = (d?.cafe.photos ?? []).compactMap { Site.media($0.large ?? $0.url) }
        // Avant le détail : la vignette de la liste, déjà en mémoire, pas l'original.
        return all.isEmpty ? [Site.media(cafe.photo?.thumb ?? cafe.photo?.url)].compactMap { $0 } : all
    }

    // MARK: En-tête

    private func gallery(_ photos: [URL], _ cafe: Cafe) -> some View {
        Color.clear.aspectRatio(1.15, contentMode: .fit)
            .overlay {
                TabView(selection: $page) {
                    ForEach(Array(photos.enumerated()), id: \.offset) { i, url in RemoteImage(url: url).tag(i) } // l'ordre est l'identité : une même photo peut revenir
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .overlay(alignment: .bottomLeading) {
                if photos.count > 1 {
                    Text("\(page + 1) / \(photos.count)").font(.footnote.bold().monospacedDigit()).foregroundStyle(T.crema)
                        .padding(.horizontal, 12).padding(.vertical, 6).background(Capsule().fill(T.espresso.opacity(0.75))).padding(12)
                }
            }
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Photos de \(cafe.shortName)")
            .accessibilityValue(photos.count > 1 ? "\(page + 1) sur \(photos.count)" : "")
            .accessibilityAdjustableAction { direction in
                if direction == .increment, page < photos.count - 1 { page += 1 }
                if direction == .decrement, page > 0 { page -= 1 }
            }
    }

    private func banner(_ cafe: Cafe, _ d: CafeDetail?, bare: Bool) -> some View {
        let sticker = d?.stickerURL
        let kicker = [d?.cafe.branch ?? cafe.branch, cafe.quartier].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 8) {
            if !kicker.isEmpty || sticker != nil {
                Text(kicker).font(.subheadline.weight(.semibold)).foregroundStyle(T.crema)
                    .frame(minHeight: sticker == nil ? nil : 30).padding(.trailing, sticker == nil ? 0 : 116) // le nom commence sous le sticker
            }
            Text((d?.cafe.shortName ?? cafe.shortName).uppercased(with: Locale(identifier: "fr")))
                .font(Kit.display(30)).foregroundStyle(T.crema).minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, T.s4).padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(T.cobalt)
        .overlay(alignment: .topTrailing) {
            // Sticker du café partenaire : à cheval sur la photo et le bandeau. Décoratif.
            if let sticker { StickerImage(url: sticker).frame(width: 104, height: 104).offset(x: -T.s4, y: bare ? 0 : -52).accessibilityHidden(true) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Actions

    private func actions(_ cafe: Cafe) -> some View {
        let go = Button { Kit.impact(); Self.directions(to: cafe) } label: { Label("Y aller", systemImage: "arrow.triangle.turn.up.right.diamond") }
            .buttonStyle(ActStyle()).accessibilityHint("Ouvre l’itinéraire dans Plans")
        let stamp = Button { router.stamp(cafe) } label: { Label("Tamponner", systemImage: "checkmark.seal") }
            .buttonStyle(ActStyle(main: true)).accessibilityHint("Ouvre le tampon de ce café")
        return Group {
            if size.isAccessibilitySize { VStack(spacing: 12) { stamp; go } } else { HStack(spacing: 12) { go; stamp } }
        }
    }

    /// Plans, directement : pas de feuille de choix.
    private static func directions(to cafe: Cafe) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: cafe.coordinate))
        item.name = cafe.shortName
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }

    private func address(_ cafe: Cafe) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "mappin.and.ellipse").foregroundStyle(T.cobalt).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(cafe.address).font(.body.bold()).foregroundStyle(T.cobalt)
                Text([cafe.quartier, [cafe.postalCode, cafe.cityName].compactMap { $0 }.joined(separator: " ")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                    .font(.subheadline).foregroundStyle(Kit.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        }
        .frame(minHeight: T.tap)
        .accessibilityElement(children: .combine).accessibilityLabel("Adresse : \(cafe.address), \(cafe.cityName ?? "")")
    }

    @ViewBuilder private func chips(_ cafe: Cafe, _ d: CafeDetail?) -> some View {
        let labels = d?.cafe.tags?.compactMap { $0.label ?? $0.tag.flatMap(Envies.label) } ?? (cafe.tags ?? []).compactMap(Envies.label)
        if !labels.isEmpty {
            Flow { ForEach(labels, id: \.self) { AttrChip(label: $0) } }
                .accessibilityElement(children: .contain).accessibilityLabel("Attributs")
        }
    }

    /// « On y trouve » : les spécialités en liste simple, comme sur la fiche web. Les attributs restent en pastilles.
    @ViewBuilder private func found(_ d: CafeDetail?) -> some View {
        if let found = d?.cafe.found, !found.isEmpty {
            block("On y trouve") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(found, id: \.self) { Text($0).font(.body).foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading) }
                }
            }
        }
    }

    // MARK: Horaires, prix, liens

    private func block<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Hairline()
            SectionTitle(text: title).padding(.top, 8)
            content()
        }
    }

    private func line(_ left: String, _ right: String, strong: Bool = false) -> some View {
        Group {
            if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) { Text(left).bold(); Text(right) }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline) { Text(left).fontWeight(strong ? .bold : .regular); Spacer(minLength: 12); Text(right).fontWeight(strong ? .bold : .regular).multilineTextAlignment(.trailing) }
            }
        }
        .font(.body.monospacedDigit()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(left) : \(right.replacingOccurrences(of: "–", with: " à "))")
    }

    private func hours(_ cafe: Cafe, _ d: CafeDetail?) -> some View {
        let now = Clock.now(), today = Heure.weekday(now), days = cafe.specialDays(from: now)
        return block("Horaires") {
            if cafe.week.isEmpty {
                Text("Horaires à confirmer : vérifie auprès du café avant de partir.").foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 10) {
                    ForEach(cafe.week, id: \.day) { day in
                        let now = day.day == Heure.jours[today]
                        line(day.day.prefix(1).uppercased() + day.day.dropFirst() + (now ? " (aujourd’hui)" : ""), day.text, strong: now)
                    }
                }
            }
            if !days.isEmpty {
                Text("Jours particuliers").font(.headline).foregroundStyle(T.cobalt).padding(.top, 8).accessibilityAddTraits(.isHeader)
                VStack(spacing: 10) { ForEach(Array(days.enumerated()), id: \.offset) { _, day in line(day.when.prefix(1).uppercased() + day.when.dropFirst(), day.text) } }
                    .padding(12).background(T.miel) // panneau à bords nets
            }
            if let verified = d?.cafe.hoursVerifiedAt.flatMap({ Heure.date(String($0.prefix(10))) }) {
                Text("Horaires vérifiés le \(String(Heure.long(verified).drop { $0 != " " }.dropFirst())).").font(.footnote).foregroundStyle(Kit.muted)
            }
        }
    }

    private func prices(_ menu: CafeDetail.Menu, _ sections: [CafeDetail.Menu.Section], note: String?) -> some View {
        block(menu.priced == true ? "Les prix" : "Au menu") {
            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in // contenu figé, sans identifiant dans le contrat
                VStack(alignment: .leading, spacing: 8) {
                    if let name = section.name, !name.isEmpty { Text(name).font(.headline).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader) }
                    if let more = section.detail, !more.isEmpty { Text(more).font(.footnote).foregroundStyle(Kit.muted) }
                    ForEach(Array((section.items ?? []).enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 2) {
                            if let price = item.price { line(item.name ?? "", price) }
                            else { Text(item.name ?? "").font(.body).foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading) }
                            if let more = item.note { Text(more).font(.footnote).foregroundStyle(Kit.muted) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.bottom, 4)
            }
            let notes = [menu.delivery == true ? "Prix en livraison." : nil, note].compactMap { $0 }.filter { !$0.isEmpty }
            if !notes.isEmpty { Text(notes.joined(separator: " ")).font(.footnote).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }

    /// Un lien du contrat n'ouvre qu'une page web ou un appel : rien d'autre ne sort de la fiche.
    private static func web(_ s: String?) -> URL? { s.flatMap(URL.init(string:)).flatMap { ["https", "http"].contains($0.scheme ?? "") ? $0 : nil } }

    @ViewBuilder private func links(_ d: CafeDetail?) -> some View {
        let l = d?.cafe.links
        let rows: [(String, String, URL)] = [
            Self.web(l?.website).map { ("Site du café", "globe", $0) },
            Self.web(l?.instagram).map { ("Instagram", "camera", $0) },
            Self.web(l?.facebook).map { ("Facebook", "person.2", $0) },
            l?.phone.flatMap { p in URL(string: "tel:" + p.filter { $0.isNumber || $0 == "+" }).map { ("Appeler le \(Phone.label(p))", "phone", $0) } },
        ].compactMap { $0 }
        if !rows.isEmpty {
            block("Liens") {
                VStack(spacing: 0) {
                    ForEach(rows, id: \.0) { title, icon, url in
                        Link(destination: url) {
                            HStack(spacing: 12) {
                                Image(systemName: icon).frame(width: 24).accessibilityHidden(true)
                                Text(title).font(.body.bold()).multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                Image(systemName: "arrow.up.right").font(.footnote.bold()).accessibilityHidden(true)
                            }
                            .foregroundStyle(T.cobalt).frame(minHeight: T.rowH).contentShape(Rectangle())
                        }
                        Hairline()
                    }
                }
            }
        }
    }

    @ViewBuilder private func credits(_ d: CafeDetail?) -> some View {
        let authors = Array(Set((d?.cafe.photos ?? store.cafe(route)?.photo.map { [$0] } ?? []).compactMap(\.author))).sorted()
        if !authors.isEmpty { Text("Photos : \(authors.joined(separator: ", "))").font(.footnote).foregroundStyle(Kit.muted) }
    }
}

/// Le sticker garde ses proportions et sa transparence, sans fond de remplacement.
private struct StickerImage: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFit() } else { Color.clear } }
            .task(id: url) { if let (data, _) = try? await URLSession.shared.data(from: url) { image = UIImage(data: data) } }
    }
}
