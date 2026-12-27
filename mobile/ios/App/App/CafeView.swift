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
    /// La vue choisie (« Infos », « Les prix ») : gardée tant que la fiche est dans la pile, donc au retour d'une liste, du site ou de l'arrière-plan.
    @State private var tab = FicheTab.infos
    /// Cœur et signet : ce que le site a répondu. nil : pas encore su, rien n'est présumé.
    @State private var liked: Bool?
    @State private var likes: Int?
    @State private var favorite: Bool?
    /// Une requête est partie : le toucher suivant attend sa réponse (pas de double envoi).
    @State private var sending: Set<AppRouter.SiteAPI> = []
    @State private var likeEpoch = MemberState.Epoch()
    @State private var favEpoch = MemberState.Epoch()
    /// La photo a quitté le haut de l'écran : la barre prend un fond Crema opaque, et le nom du café.
    @State private var pastPhoto = false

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
        .task(id: route) { // tant que la fiche existe : la webview démarre après la liste, et le site peut tarder
            while !Task.isCancelled, !(await readState()) { try? await Task.sleep(nanoseconds: 2_500_000_000) }
        }
        .onChange(of: router.showsWeb) { web in if !web, router.path.last == .cafe(route) { Task { await readState() } } } // retour du site : la fiche du dessus relit son état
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

    // MARK: Cœur et signet, par le site

    /// Cœurs, le mien, signet et connexion, lus sur le site en un aller-retour. Une lecture partie avant une bascule n'écrase pas son
    /// résultat (MemberState.Epoch).
    @discardableResult private func readState() async -> Bool {
        let (likeAt, favAt) = (likeEpoch.count, favEpoch.count)
        guard let id = router.cafe(route)?.id, let state = await router.memberState(cafeId: id) else { return false }
        if let n = state.likes, likeEpoch.accepts(readStartedAt: likeAt) { likes = n; liked = state.liked }
        if state.signedIn != nil, favEpoch.accepts(readStartedAt: favAt) { favorite = state.favorite }
        return state.likes != nil
    }

    /// Commandes de démonstration du pilote, absentes d'une app publiée : « act:fav » (signet), « act:like » (cœur), « act:journal », « demo:actifs » (cœur et signet actifs à
    /// l'affichage, sans rien écrire sur le site), « demo:echec » (le message d'échec).
    private func debug(_ id: String, _ cafe: Cafe) -> Bool {
        #if DEBUG
        if id == "act:fav" { if Debug.mayWrite(id) { keep(cafe) }; return true }
        if id == "act:like" { if Debug.mayWrite(id) { like(cafe) }; return true }
        if id == "act:journal" { router.journal(cafe); return true }
        if id == "demo:actifs" { liked = true; likes = (likes ?? 0) + 1; favorite = true; return true }
        if id == "demo:echec" { say(Self.failed); return true }
        #endif
        return false
    }

    /// Les horaires sont dans « Infos » : on y revient d'abord, puis on défile une fois la vue en place.
    private func showHours(_ proxy: ScrollViewProxy) {
        tab = .infos
        Task { try? await Task.sleep(nanoseconds: 150_000_000); proxy.scrollTo("horaires", anchor: Self.belowBar) }
    }

    /// Un échec se dit : brièvement à l'écran (au-dessus de la barre basse, NativeRoot) et à VoiceOver.
    private func say(_ text: String) { router.say(text) }
    private static let failed = "Impossible pour le moment. Réessaie."
    private var onScreen: Bool { router.path.last == .cafe(route) && !router.showsWeb }

    /// Interrupteur du site (POST /api/likes/), ouvert à tous. État inconnu : on le relit d'abord, pour ne pas retirer un cœur qu'on voulait
    /// donner. L'affichage change tout de suite ; la réponse le confirme, un refus l'annule, une réponse perdue le rend inconnu
    /// (MemberState.afterToggle) ; un échec se dit.
    private func like(_ cafe: Cafe) {
        guard sending.insert(.like).inserted else { return }
        Task {
            defer { sending.remove(.like); Task { await readState() } }
            if MemberState.heartTap(liked: liked) == .read {
                await readState()
                if liked == nil { return say(Self.failed) }
            }
            likeEpoch.toggled()
            let was = (liked, likes), now = !(liked ?? false)
            Kit.impact()
            liked = now
            likes = likes.map { max(0, $0 + (now ? 1 : -1)) }
            let r = await router.toggle(.like, cafeId: cafe.id)
            likeEpoch.toggled() // une lecture partie pendant la bascule a pu lire l'état d'avant l'écriture
            liked = MemberState.afterToggle(status: r?.status, answer: r?.body["liked"] as? Bool, was: was.0)
            if r?.status == 200, liked != nil { likes = r?.body["count"] as? Int ?? likes } else { likes = was.1; say(Self.failed) }
        }
    }

    /// « À visiter » (POST /api/favorites/, réservé aux membres) : un invité va à la connexion, qui revient ici. Pour un membre, une seule
    /// bascule depuis un état connu ; inconnu, on le relit d'abord, et s'il le reste on ne touche à rien.
    private func keep(_ cafe: Cafe) {
        guard sending.insert(.favorite).inserted else { return }
        Task {
            defer { sending.remove(.favorite); Task { await readState() } }
            if MemberState.bookmarkTap(signedIn: router.signedIn, favorite: favorite) == .read { await readState() }
            switch MemberState.bookmarkTap(signedIn: router.signedIn, favorite: favorite) {
            case .read: return say(Self.failed)
            case .signIn: return onScreen ? router.signIn(for: cafe) : ()
            case .toggle: break
            }
            favEpoch.toggled()
            let was = favorite
            Kit.impact()
            favorite = !(favorite ?? false)
            let r = await router.toggle(.favorite, cafeId: cafe.id)
            favEpoch.toggled()
            favorite = MemberState.afterToggle(status: r?.status, answer: r?.body["favorite"] as? Bool, was: was)
            if r?.status == 200, let on = favorite {
                UIAccessibility.post(notification: .announcement, argument: on ? "Ajouté à « À visiter »" : "Retiré de « À visiter »")
            } else if r?.status == 401 {
                if onScreen { router.signIn(for: cafe) } // session perdue : la connexion, si cette fiche est toujours à l'écran
            } else {
                say(Self.failed)
            }
        }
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
        // Sur la barre Cobalt d'une fiche sans photo, là où le système ne dessine pas de rond clair : icônes Crema.
        let ink = photos.isEmpty && !pastPhoto && !Kit.plainBars ? T.crema : T.cobalt
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !photos.isEmpty { gallery(photos, cafe) }
                    banner(cafe, d, bare: photos.isEmpty)
                    VStack(alignment: .leading, spacing: 20) {
                        Button { showHours(proxy) }
                        label: {
                            HStack {
                                if let status { OpenLine(status: status, font: .body) }
                                Spacer(minLength: 8)
                                if cafe.status != "closed" { Image(systemName: "chevron.down").font(.footnote.bold()).foregroundStyle(T.cobalt).accessibilityHidden(true) }
                            }
                            .frame(minHeight: T.tap).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).allowsHitTesting(cafe.status != "closed") // fermé pour de bon : une ligne à lire, sans la griser
                        .accessibilityLabel(status?.spoken ?? "Horaires").accessibilityHint(cafe.status == "closed" ? "" : "Affiche les horaires")
                        .accessibilityRemoveTraits(cafe.status == "closed" ? .isButton : [])
                        if cafe.status != "closed" { actions(cafe) } // fermé pour de bon : ni itinéraire ni tampon
                        let tabs = FicheTab.available(menu: d?.cafe.menu, signedIn: router.signedIn == true && cafe.status != "closed"), priced = d?.cafe.menu?.priced == true
                        if tabs.count > 1 { // une seule vue : pas de sélecteur
                            Seg(label: "Vues de la fiche", items: tabs.map { ($0, $0.label(priced: priced)) }, on: tabs.contains(tab) ? tab : .infos) { picked in
                                if picked == .journal { router.journal(cafe) } else { tab = picked } // le journal est une page du site, on en revient ici
                            }
                            .id("vues")
                        }
                        if tab == .prix, tabs.contains(.prix), let menu = d?.cafe.menu {
                            prices(menu, menu.sections?.filter { !($0.items ?? []).isEmpty } ?? [], note: d?.cafe.priceNote).id("prix")
                        } else {
                            address(cafe)
                            chips(cafe, d)
                            found(d).id("trouve")
                            if cafe.status != "closed" { hours(cafe, d).id("horaires") }
                            if let text = d?.cafe.description, !text.isEmpty {
                                block("Le mot de la rédaction") { Text(text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                            }
                            links(d).id("liens")
                            credits(d)
                        }
                    }
                    .padding(.horizontal, T.s4).padding(.top, 12).padding(.bottom, 32)
                }
                .background(GrainProbe())
            }
            .modifier(GrainScroll(active: router.path.last == .cafe(route)))
            .ignoresSafeArea(edges: photos.isEmpty ? [] : .top)
            .onChange(of: router.anchor) { id in // pilote de debug : « vue:prix », « act:fav », « demo:actifs », ou une section à amener en haut
                guard let id, router.path.last == .cafe(route) else { return }
                if id == "vue:prix" { tab = .prix } else if id == "vue:infos" { tab = .infos } else if id == "act:horaires" { showHours(proxy) }
                else if !debug(id, cafe) { proxy.scrollTo(id, anchor: Self.belowBar) }
                router.anchor = nil
            }
        }
        // Sans photo, le bandeau Cobalt monte jusqu'en haut de l'écran : la barre prend sa couleur.
        // Dès que la photo a quitté le haut, la barre a un fond Crema opaque jusqu'en haut de l'écran, et le nom du café : rien ne se lit dessous.
        .toolbarBackground(photos.isEmpty || pastPhoto ? .visible : .hidden, for: .navigationBar)
        .toolbarBackground(AnyShapeStyle(pastPhoto ? T.crema : photos.isEmpty ? T.cobalt : Color.clear), for: .navigationBar) // rien sur la photo : pas même un voile
        .onPreferenceChange(BannerEdge.self) { bottom in
            let past = bottom < 110
            if past != pastPhoto { pastPhoto = past }
        }
        .navigationTitle(pastPhoto ? cafe.shortName : "") // sur la photo, un titre ferait poser au système un voile sous la barre
        .toolbar {
            // Le cœur et le signet « À visiter » du site, à côté du partage. Fermé pour de bon : le partage seul.
            if pastPhoto { // sur la photo, pas de titre : le système poserait un voile sous la barre
                ToolbarItem(placement: .principal) {
                    Text(cafe.shortName.uppercased(with: Locale(identifier: "fr"))).font(Kit.display(16, relativeTo: .headline)).foregroundStyle(T.cobalt)
                        .lineLimit(1).minimumScaleFactor(0.6).accessibilityHidden(true)
                }
            }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if cafe.status != "closed" {
                    Button { like(cafe) } label: {
                        HStack(spacing: 4) {
                            Image(liked == true ? "IconHeartFilled" : "IconHeart").resizable().frame(width: 22, height: 22).foregroundStyle(liked == true ? T.tomate : ink)
                            if let likes, likes > 0 { Text("\(likes)").font(.subheadline.bold().monospacedDigit()).foregroundStyle(ink) }
                        }
                        .padding(.horizontal, likes ?? 0 > 0 ? 10 : 0).frame(minWidth: T.tap, minHeight: T.tap).modifier(BarDisc()).contentShape(Rectangle())
                    }
                    .accessibilityLabel("J’aime").accessibilityValue(likes.map { $0 == 1 ? "1 cœur" : "\($0) cœurs" } ?? "")
                    .accessibilityAddTraits(liked == true ? .isSelected : [])
                    Button { keep(cafe) } label: {
                        Image(favorite == true ? "IconBookmarkFilled" : "IconBookmark").resizable().frame(width: 22, height: 22).foregroundStyle(ink)
                            .frame(minWidth: T.tap, minHeight: T.tap).modifier(BarDisc()).contentShape(Rectangle())
                    }
                    .accessibilityLabel("À visiter").accessibilityValue(favorite == true ? "Ajouté" : "").accessibilityHint(router.signedIn == false ? "Demande de te connecter" : "")
                    .accessibilityAddTraits(favorite == true ? .isSelected : [])
                }
                ShareLink(item: cafe.url) {
                    Image(systemName: "square.and.arrow.up").frame(minWidth: T.tap, minHeight: T.tap).modifier(BarDisc())
                }
                .accessibilityLabel("Partager")
            }
        }
        .toolbarColorScheme(photos.isEmpty && !pastPhoto ? .dark : nil, for: .navigationBar)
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
            // Avant iOS 26, le retour du système est un chevron nu : un voile Crema en haut de la photo le garde lisible, clair ou sombre dessous.
            .overlay(alignment: .top) {
                if Kit.plainBars { LinearGradient(colors: [T.crema.opacity(0.9), T.crema.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 120).allowsHitTesting(false) }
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
        let branch = d?.cafe.branch ?? cafe.branch, quartier = cafe.quartier.flatMap { $0.isEmpty ? nil : $0 }
        return VStack(alignment: .leading, spacing: 8) {
            if branch != nil || quartier != nil || sticker != nil {
                // Très grand texte : l'antenne et le quartier l'un sous l'autre, chacun sur sa largeur.
                let row = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 6))
                row {
                    if let branch { Text(quartier == nil || size.isAccessibilitySize ? branch : "\(branch) ·") }
                    if let quartier {
                        // Le quartier mène à ses cafés : une liste poussée sur la pile, d'où l'on revient à cette fiche.
                        NavigationLink(value: Screen.list(ListFilter(quartier: quartier))) {
                            HStack(spacing: 4) { Text(quartier).multilineTextAlignment(.leading); Image(systemName: "chevron.right").font(.caption.bold()).accessibilityHidden(true) }
                                .frame(minHeight: T.tap).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Quartier : \(quartier)").accessibilityHint("Affiche les cafés du quartier")
                    }
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(T.crema).tint(T.crema)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: sticker == nil ? nil : 30).padding(.trailing, sticker == nil ? 0 : 116) // le nom commence sous le sticker
            }
            Text((d?.cafe.shortName ?? cafe.shortName).uppercased(with: Locale(identifier: "fr")))
                .font(Kit.display(30)).foregroundStyle(T.crema).minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, T.s4).padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(T.cobalt)
        .background(GeometryReader { g in Color.clear.preference(key: BannerEdge.self, value: g.frame(in: .named(GrainScroll.space)).maxY) })
        .overlay(alignment: .topTrailing) {
            // Sticker du café partenaire : à cheval sur la photo et le bandeau. Décoratif.
            if let sticker { StickerImage(url: sticker).frame(width: 104, height: 104).offset(x: -T.s4, y: bare ? 0 : -52).accessibilityHidden(true).allowsHitTesting(false) }
        }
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

    /// Les attributs en pastilles. Une envie que l'app sait filtrer mène à ses cafés ; une autre reste une étiquette.
    @ViewBuilder private func chips(_ cafe: Cafe, _ d: CafeDetail?) -> some View {
        let items: [(tag: String?, label: String)] = d?.cafe.tags?.compactMap { t in (t.label ?? t.tag.flatMap(Envies.label)).map { (t.tag, $0) } }
            ?? (cafe.tags ?? []).compactMap { t in Envies.label(t).map { (t, $0) } }
        if !items.isEmpty {
            Flow {
                ForEach(items, id: \.label) { item in
                    if let tag = item.tag, Envies.label(tag) != nil {
                        NavigationLink(value: Screen.list(ListFilter(tag: tag))) { AttrChip(label: item.label).frame(minHeight: T.tap) }
                            .buttonStyle(.plain).accessibilityHint("Affiche les cafés de cette envie")
                    } else {
                        AttrChip(label: item.label).frame(minHeight: T.tap)
                    }
                }
            }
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

/// Le bas du bandeau Cobalt dans l'écran qui défile : sous la barre, la photo est passée.
private struct BannerEdge: PreferenceKey {
    static var defaultValue: Double = .infinity
    static func reduce(value: inout Double, nextValue: () -> Double) { value = min(value, nextValue()) }
}
