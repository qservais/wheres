// Navigation de la V3 et composition d'Accueil, sans simulateur. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext,Feed}.swift ios/tests/nav-test.swift -o /tmp/nav && /tmp/nav
import Foundation

@main struct Check {
    static let kawa = CafeRoute(city: "liege", slug: "kawa"), yosh = CafeRoute(city: "liege", slug: "yosh")
    static func native(_ r: CafeRoute) -> Bool { r.city == "liege" }
    static func open(_ path: String, from nav: Nav = Nav()) -> Nav { var n = nav; n.open(path, native: native); return n }
    static func follow(_ path: String, from nav: Nav) -> Nav { var n = nav; n.follow(path, native: native); return n }
    static func sites(_ nav: Nav) -> [String] { nav.path.map { if case .web(let p) = $0 { nav.address(p) } else { "natif" } } }

    static func main() async {
        ClubScreen.countries = ["belgique"]
        piles(); retoucher(); liens(); directs(); catalogue(); frontiere(); connexion(); deconnexion(); reprise(); adresses(); gestes(); toutes(); accueil(); await covers(); grain()
        print("navigation V3 : ok")
    }

    static func piles() {
        var n = Nav()
        n.push(.cafe(kawa)); n.push(.cafe(kawa))
        precondition(n.path == [.cafe(kawa)], "le même écran ne s'empile pas deux fois de suite")
        precondition(n.tap(.map) == .switched && n.path.isEmpty && n.page == nil, "un onglet a sa propre pile")
        n.push(.cafe(yosh))
        precondition(n.tap(.home) == .switched && n.path == [.cafe(kawa)], "Accueil est tel qu'on l'a laissé")
        precondition(n.tap(.map) == .switched && n.path == [.cafe(yosh)] && n.page == nil, "la Carte aussi, sa fiche au-dessus")
    }

    static func retoucher() {
        var n = Nav()
        n.push(.list(ListFilter(quartier: "Le Carré"))); n.push(.cafe(kawa))
        precondition(n.tap(.home) == .popped && n.path.isEmpty, "retoucher l'onglet actif ramène à sa racine")
        precondition(n.tap(.home) == .top, "à la racine : en haut")
    }

    static func liens() {
        var n = open("/fr/carte/")
        n = follow("/fr/belgique/liege/kawa/", from: n)
        precondition(n.tab == .map && n.path == [.cafe(kawa)], "une fiche ouverte depuis la Carte garde l'onglet Carte")
        n = follow("/fr/passport/journal/", from: n)
        precondition(n.tab == .map && n.path == [.cafe(kawa), .passport(.journal(JournalFilter()))], "le journal est natif, et s'empile sur l'écran d'où l'on vient")
        n = follow("/fr/belgique/liege/kawa/", from: n)
        precondition(n.path == [.cafe(kawa)], "un lien vers l'écran juste dessous est un retour")
        n = follow("/fr/passport/", from: n)
        precondition(n.tab == .passport && n.path.isEmpty && n[.map] == [.cafe(kawa)], "la racine d'un onglet s'ouvre dans son onglet, sans toucher aux autres")
        n = follow("/fr/carte/?q=matcha", from: n)
        precondition(n.tab == .map && n.path.isEmpty && n.page == nil, "la Carte filtrée est native : le filtre part au routeur, pas à une page")
        var moi = Nav(); moi.push(site: "/fr/profil/"); moi.push(site: "/fr/profil/parametres/")
        precondition(moi.path == [.me(.me), .me(.settings)], "Moi et les réglages sont natifs")
        precondition(follow("/fr/profil/", from: moi).path == [.me(.me)], "réglages, puis « Moi » : un retour, pas une troisième page")
        precondition(follow("/fr/explore/", from: moi).path == [.catalogue], "Explorer du site : tous les cafés, l'Accueil dessous")
        precondition(follow("/fr/profil/parametres/", from: moi).path.count == 2, "un lien vers la page affichée n'empile rien")
        var modif = moi; modif.push(site: "/fr/profil/parametres/#public")
        precondition(modif.path == moi.path, "un réglage montré par une ancre : l'écran déjà là")
        modif.push(site: "/fr/profil/parametres/#identite")
        precondition(modif.path == moi.path + [.me(.identity)] && follow("/fr/profil/parametres/", from: modif).path == moi.path, "choisir son pseudo : l'écran natif, et les réglages sont un retour")
        precondition(sites(follow("/fr/belgique/liege/kawa/?tampon=1", from: Nav())).count == 1, "une fiche avec un geste (tampon) reste la page du site")
    }

    /// Le catalogue est un écran poussé sur l'Accueil, et la page /fr/explore/ du site.
    static func catalogue() {
        var n = Nav(); n.push(.catalogue); n.push(.cafe(kawa))
        precondition(follow("/fr/explore/", from: n).path == [.catalogue], "un lien vers lui depuis une fiche est un retour")
        precondition(follow("/fr/", from: n).path.isEmpty, "un lien vers l'accueil le referme")
        precondition(n.saved.path == n.path, "il se garde sur le disque comme une fiche")
        _ = n.tap(.home); precondition(n.path.isEmpty, "l'onglet touché de nouveau rend l'Accueil")
        for back in ["/fr/", "/fr/explore/"] {
            for start in [[Screen](), [.catalogue]] {
                var l = Nav(); l.path = start; l.push(site: "/fr/connexion/")
                let how = l.moved(l.page!, to: back, pushed: true, native: native)
                precondition(how == .popped && l.path == start && l.tab == .home, "connecté : l'écran d'où l'on vient reprend (\(back))")
            }
        }
        var p = Nav(); _ = p.tap(.passport); p.push(site: "/fr/passport/page-du-site/")
        precondition(p.moved(p.page!, to: "/fr/explore/?tag=matcha", pushed: true, native: native) == .replaced && p.tab == .home && p.path == [.catalogue], "une page du site qui mène à Explorer")
    }

    static func directs() {
        var busy = Nav(); busy.push(.list(ListFilter(tag: "matcha"))); busy.push(.cafe(yosh)); _ = busy.tap(.shop)
        let cafe = open("/fr/belgique/liege/kawa/", from: busy)
        precondition(cafe.tab == .home && cafe.path == [.cafe(kawa)], "un café reçu : Accueil, posé sur la racine, rien d'empilé")
        precondition(open("/fr/passport/planche/").tab == .passport && open("/fr/passport/planche/").path == [.passport(.board(.all))], "la planche : Passeport, native")
        precondition(open("/fr/passport/journal/?ville=liege&statut=declared").path == [.passport(.journal(JournalFilter(city: "liege", status: "declared")))], "le journal, avec les filtres du lien")
        precondition(open("/fr/passport/#stickers").path == [.passport(.board(.all))] && open("/fr/passport/#visas").path.isEmpty && open("/fr/passport/#visas").tab == .passport, "les ancres de l'ancien passeport")
        precondition(open("/fr/passport/#couverture").path == [.passport(.document)] && open("/fr/passport/document/").tab == .passport && sites(open("/fr/passport/page-du-site/")) == ["/fr/passport/page-du-site/"] && open("/fr/passport/page-du-site/").tab == .passport, "une adresse inconnue garde son onglet")
        precondition(open("/fr/passport/journal/?erreur=photo&apres=2026-12-01").path == [.passport(.journal(JournalFilter()))] && open("/fr/passport/annee/?x=1#y").path == [.passport(.year)], "un paramètre inconnu s'ignore")
        let bons = open("/fr/passport/portefeuille/#bons")
        precondition(bons.tab == .shop && bons.path == [.shop(.bons)], "mes bons : Boutique")
        for wallet in ["", "#woffees", "#releve"] { let w = open("/fr/passport/portefeuille/" + wallet); precondition(w.tab == .passport && w.path == [.me(.woffees)] && follow("/fr/passport/portefeuille/" + wallet, from: open("/fr/passport/planche/")).path == [.passport(.board(.all)), .me(.woffees)], "le portefeuille est natif : \(wallet)") }
        precondition(open("/fr/passport/#woffees").path.last == .me(.woffees), "l'ancre de l'ancien passeport")
        let bon = open("/fr/passport/portefeuille/#bon-01ESSABN000000000000000001", from: busy)
        precondition(bon.tab == .shop && bon.path == [.shop(.bons), .shop(.bon("01ESSABN000000000000000001"))], "un bon : Mes bons dessous")
        precondition(follow("/fr/passport/portefeuille/#bon-A1", from: cafe).path == [.cafe(kawa), .shop(.bon("A1"))], "le bon d'une fiche : sur la fiche")
        for odd in ["#bon-", "#bon-../x", "#bon-a%2Fb", "#autre", "#releve", ""] { precondition(ShopScreen(site: "/fr/passport/portefeuille/" + odd) == nil, odd) }
        for s in [ShopScreen.bons, .bon("A1")] { precondition(ShopScreen(site: s.site) == s && Screen(site: s.site) == .shop(s)) }
        precondition(open("/fr/boutique/").tab == .shop && open("/fr/boutique/").path.isEmpty && open("/fr/boutique/").page == nil, "la Boutique est native")
        precondition(open("/fr/boutique/?echange=A1").path == [.shop(.bons), .shop(.bon("A1"))] && follow("/fr/boutique/?echange=A1", from: cafe).path == [.cafe(kawa), .shop(.bon("A1"))] && open("/fr/boutique/?erreur=x").path.isEmpty && open("/fr/boutique/?echange=../x").path.isEmpty, "le bon qu'un échange vient de donner")
        precondition(follow("/fr/boutique/", from: cafe).tab == .shop, "un lien du site vers elle aussi")
        let reglages = open("/fr/profil/parametres/", from: busy)
        precondition(reglages.tab == .shop && reglages.path == [.me(.me), .me(.settings)], "réglages : Moi dessous, dans l'onglet affiché")
        precondition(open("/fr/confidentialite/").path == [.me(.me), .club(.text(.privacy, anchor: nil))], "page légale : Moi dessous")
        // Moi : l'écran natif, même quand l'adresse rend compte d'un geste fait sur le site.
        for (path, screen) in [("/fr/profil/", MeScreen.me), ("/fr/profil", .me), ("/fr/profil/?onglet=club", .me), ("/fr/profil/contributions/?retrait=ok", .contributions), ("/fr/profil/amis/", .friends), ("/fr/profil/amis/?ami=envoyee&id=01X", .friends), ("/fr/profil/contributions/", .contributions), ("/fr/profil/parametres/", .settings), ("/fr/favorites/", .toVisit), ("/fr/passport/portefeuille/#releve", .woffees)] {
            precondition(open(path).path.last == .me(screen), path)
        }
        for path in ["/fr/profil/gestion/", "/fr/passport/portefeuille/#bons", "/fr/proprietaire/", "/fr/classement/", "aide"] {
            precondition(MeScreen(site: path) == nil, "reste sur le site : \(path)")
        }
        for (path, screen) in [("#public", MeScreen.settings), ("#identite", .identity), ("#bloques", .blocked), ("#prefs", .reminders), ("#donnees", .settings), ("?compte=x", .settings)] {
            precondition(MeScreen(site: "/fr/profil/parametres/" + path) == screen, "réglages natifs en entier : \(path)")
        }
        precondition(open("/fr/passport/", from: busy).tab == .passport && open("/fr/passport/").path.isEmpty, "raccourci Passeport")
        let scan = open("/fr/passport/?scan=1")
        precondition(scan.path.isEmpty && scan.tab == .passport && scan.page == nil, "le Passeport n'a plus de page du site dessous")
        precondition(open("/fr/", from: busy).tab == .home && open("/fr/", from: busy).path.isEmpty && open("/fr/explore/", from: busy).path == [.catalogue] && open("/fr/explore/", from: busy).tab == .home, "l'accueil du site est l'Accueil, Explorer est le catalogue")
        precondition(open("/fr/belgique/namur/cafe-x/").path.count == 1 && open("/fr/belgique/namur/cafe-x/").page != nil, "un café sans fiche native : la page du site")
        precondition(open("/fr/belgique/liege/quartier/carre/").tab == .home, "un quartier : Accueil")
        let quete = "/fr/explore/?q=Outremeuse&tag=inconnu"
        precondition(open(quete, from: busy).path == [.catalogue] && open(quete).tab == .home, "une envie inconnue : le catalogue sans ce filtre, et l'app le dit (SiteLink.unserved)")
        var journal = Nav(); journal.push(site: "/fr/passport/page-du-site/")
        precondition(follow(quete, from: journal).path == [.catalogue], "depuis une page posée sur Accueil aussi")
        precondition(follow("/fr/explore/?tag=matcha", from: journal).path == [.catalogue], "une envie connue : le catalogue, filtré")
        ClubScreen.cities = ["liege"]
        precondition(follow("/fr/belgique/liege/?nonvisites=1#toutes", from: journal).path == [.catalogue] && follow("/fr/explore/?q=Outremeuse&nonvisites=1", from: journal).path == [.catalogue], "les cafés qui restent, d'une ville ou d'une quête : le catalogue")
        ClubScreen.cities = ["liege", "namur"]
        precondition(follow("/fr/belgique/liege/?nonvisites=1#toutes", from: journal).path.last == .club(.city("liege")), "deux villes : le guide de la ville")
        ClubScreen.cities = []
        var amis = open("/fr/profil/amis/"); amis.follow("/fr/profil/amis/?ami=refusee&id=01X", native: native)
        precondition(amis.path == [.me(.me), .me(.friends)], "le retour d'un geste du site : la même liste, rien d'empilé")
        var twice = open("/fr/passport/planche/"); twice.open("/fr/passport/planche/", native: native)
        precondition(twice.path.count == 1, "le même lien deux fois : une seule page")
    }

    static func frontiere() {
        var n = open("/fr/passport/page-du-site/")
        let page = n.page!
        precondition(n.moved(page, to: "/fr/membres/quelquun/", pushed: true, native: native) == .pushed && n.path.count == 2, "une navigation du script s'empile")
        n.path.removeLast(); precondition(n.page == page)
        precondition(n.moved(page, to: "/fr/belgique/liege/kawa/", pushed: false, native: native) == .replaced && n.path == [.cafe(kawa)], "une redirection vers une fiche rend la fiche native")
        precondition(n.at[page.id] == nil, "une page sortie de la pile est oubliée")
    }

    static func connexion() {
        var n = Nav(); n.push(.cafe(kawa)); n.push(site: "/fr/connexion/?next=%2Ffr%2Fbelgique%2Fliege%2Fkawa%2F")
        precondition(n.moved(n.page!, to: "/api/auth/callback/google?code=x", pushed: true, native: native) != .popped, "Google, aller-retour")
        precondition(n.moved(n.page!, to: "/fr/belgique/liege/kawa/", pushed: true, native: native) == .popped && n.path == [.cafe(kawa)], "connecté : la fiche d'origine, sans la connexion")
        var p = open("/fr/passport/"); p.push(site: "/fr/connexion/?next=/fr/passport/")
        precondition(p.moved(p.page!, to: "/fr/passport/", pushed: true, native: native) == .popped && p.path.isEmpty, "connecté depuis le Passeport : sa racine")
        // Une page réservée ouverte par un invité : le site redirige vers la connexion dans la même page, puis y revient.
        var f = Nav(); f.push(site: "/fr/page-du-site/")
        precondition(f.moved(f.page!, to: "/fr/connexion/?next=/fr/page-du-site/", pushed: false, native: native) == .replaced && f.path.count == 1)
        precondition(f.moved(f.page!, to: "/fr/page-du-site/", pushed: true, native: native) == .replaced && sites(f) == ["/fr/page-du-site/"], "la connexion ne reste pas sous la page")
        var v = Nav(); v.push(.me(.toVisit)); v.push(site: "/fr/connexion/?next=%2Ffr%2Ffavorites%2F")
        precondition(v.moved(v.page!, to: "/fr/favorites/", pushed: true, native: native) == .popped && v.path == [.me(.toVisit)], "connecté depuis À visiter : l'écran natif, sans la connexion")
        var j = open("/fr/passport/"); j.push(site: "/fr/connexion/?next=/fr/passport/journal/")
        precondition(j.moved(j.page!, to: "/fr/passport/journal/", pushed: true, native: native) == .popped && j.tab == .passport && j.path.isEmpty, "le site rend son journal : la racine native reprend")
        for back in ["/fr/passport/portefeuille/#releve", "/fr/passport/portefeuille/"] { // l'ancre peut se perdre en route
            var w = Nav(); w.push(.me(.me)); w.push(.me(.woffees)); w.push(site: "/fr/connexion/?next=%2Ffr%2Fpassport%2Fportefeuille%2F%23releve")
            precondition(w.moved(w.page!, to: back, pushed: true, native: native) == .popped && w.path == [.me(.me), .me(.woffees)], "connecté depuis Mon portefeuille : le relevé, un seul Moi dessous")
        }
    }

    static func deconnexion() {
        var q = Nav(); _ = q.tap(.passport); q.push(site: "/fr/profil/"); q.push(.me(.settings)); q.push(site: "/fr/page-du-site/")
        precondition(q.moved(q.page!, to: "/fr/", pushed: true, native: native) == .replaced && q.tab == .home && q.path.isEmpty && q[.passport].isEmpty, "déconnecté : Accueil, et plus rien de Moi ni des réglages")
        var r = open("/fr/passport/page-du-site/")
        _ = r.moved(r.page!, to: "/fr/carte/?q=matcha", pushed: true, native: native)
        precondition(r.tab == .map && r.path.isEmpty && r.page == nil && r[.passport].isEmpty, "une page envoyée sur une racine change d'onglet")
        var o = open("/fr/passport/journal/")
        _ = o.tap(.map); o.push(.cafe(yosh)); _ = o.tap(.home); o.push(.cafe(kawa)); o.push(site: "/fr/profil/")
        o.dropOthersPages()
        precondition(o[.passport].isEmpty && o[.map] == [.cafe(yosh)] && o.path.count == 2, "le journal de l'ancien membre ne reste pas dans un autre onglet ; les fiches, si")
        var amis = open("/fr/profil/amis/"); _ = amis.tap(.shop); amis.dropOthersPages()
        precondition(amis[.home].isEmpty, "les écrans de Moi non plus")
        var bons = open("/fr/passport/portefeuille/#bon-A1"); _ = bons.tap(.home); bons.dropOthersPages()
        precondition(bons[.shop].isEmpty, "ni ses bons")
        // Un échange demandé par un invité : la connexion revient à la Boutique, sans rien laisser dessus.
        var e = Nav(); _ = e.tap(.shop); e.push(site: "/fr/connexion/?next=%2Ffr%2Fboutique%2F")
        precondition(e.moved(e.page!, to: "/fr/boutique/", pushed: true, native: native) == .popped && e.tab == .shop && e.path.isEmpty, "connecté : la Boutique")
        var b = Nav(); _ = b.tap(.shop); b.push(.shop(.bons)); b.push(site: "/fr/connexion/?next=x")
        precondition(b.moved(b.page!, to: "/fr/passport/portefeuille/", pushed: true, native: native) == .popped && b.path == [.shop(.bons)], "connecté depuis Mes bons")
        var x: Wish? = .exchange("A"); precondition(!x.take(.exchange("B")) && x.take(.exchange("A")) && x == nil, "l'échange choisi, et lui seul")
        var a = Account()
        precondition(!a.learn(signedIn: true, who: "a") && !a.learn(signedIn: nil) && a.signedIn == true, "une panne n'est pas une déconnexion")
        precondition(!a.learn(signedIn: true) && !a.learn(signedIn: true, who: "a") && a.who == "a", "le même membre, même quand une route ne le nomme pas")
        precondition(a.learn(signedIn: true, who: "b"), "un autre compte")
        precondition(a.learn(signedIn: false) && !a.learn(signedIn: false) && !a.learn(signedIn: true, who: "c"), "déconnecté une fois ; se connecter n'efface rien")
        // Le lien reçu par e-mail : la fiche et l'intention restent.
        var m = Nav(); m.push(.cafe(kawa)); m.push(site: "/fr/connexion/?next=%2Ffr%2Fbelgique%2Fliege%2Fkawa%2F")
        let login = m.page!
        m.open("/api/auth/magic-link/verify?token=SECRET", native: native)
        precondition(m.path.count == 2 && m.page == login && m.signingIn && m.address(login).contains("SECRET"), "le lien de connexion prend la place de la connexion")
        precondition(m.moved(login, to: "/fr/belgique/liege/kawa/", pushed: false, native: native) == .popped && m.path == [.cafe(kawa)], "connecté : la fiche d'origine")
        precondition(open("/api/auth/magic-link/verify?token=x", from: m).path.count == 2, "sans connexion ouverte, il se pose sur l'écran affiché")
        var w: Wish? = .favorite(cafe("kawa", "Centre")); let wanted = w!
        precondition(w.take(wanted) && !w.take(wanted) && w == nil, "deux fiches attendent la même intention : une seule l'obtient")
        // Un toucher auquel le site répond trop tard.
        var c = open("/fr/passport/page-du-site/"); let map = c.page!
        precondition(c.heeds(linkFrom: map, turn: 3, now: 3) && c.heeds(linkFrom: map, turn: nil, now: 3))
        precondition(!c.heeds(linkFrom: map, turn: 3, now: 4), "parti puis revenu : ce toucher-là est oublié")
        precondition(c.touch(byHand: true, sinceActive: 9, from: map, turn: 3, now: 3) == .follow && c.touch(byHand: true, sinceActive: 0, from: map, turn: 3, now: 4) == .stale, "au doigt : suivi, ou périmé, même juste après un retour")
        precondition(c.touch(byHand: false, sinceActive: 1, from: map, turn: 3, now: 3) == .direct && c.touch(byHand: false, sinceActive: 9, from: map, turn: 3, now: 3) == .follow, "sans doigt : notification au retour, sinon la page elle-même")
        _ = c.tap(.home)
        precondition(!c.heeds(linkFrom: map, turn: 3, now: 3), "parti : rien ne surgit")
        precondition(c.touch(byHand: true, sinceActive: 9, from: map, turn: 3, now: 3) == .stale && c.touch(byHand: false, sinceActive: 5, from: map, turn: nil, now: 5) == .direct && c.touch(byHand: false, sinceActive: 5, from: nil, turn: nil, now: 5) == .direct, "une notification relayée tard, un autre écran devant, n'est jamais ignorée")
    }

    /// Une fiche demandée avec un geste : la fiche native, puis le geste dessus.
    static func gestes() {
        for (path, ask) in [("?tampon=1", CafeAsk.stamp), ("?scan=1", .stamp), ("?visite=confirmed&ticket=1-2-ID#ticket", .tab(.journal)), ("?souvenirs=1", .tab(.journal)), ("?vue=prix#vues", .tab(.prix)), ("?vue=journal", .tab(.journal)), ("#avis", .reviews), ("?tampon=1&vue=prix", .stamp)] {
            let whole = "/fr/belgique/liege/kawa/" + path
            precondition(open(whole).path == [.cafe(kawa)] && open(whole).tab == .home, "la fiche native : \(path)")
            precondition(CafeAsk(whole) == ask, "\(path) : \(String(describing: CafeAsk(whole)))")
            var n = Nav(); n.push(.cafe(kawa)); n.follow(whole, native: native)
            precondition(n.path == [.cafe(kawa)], "déjà là : rien ne s'empile")
        }
        precondition(CafeAsk("/fr/belgique/liege/kawa/") == nil && CafeAsk("/fr/belgique/liege/kawa/?utm_source=x") == nil && CafeAsk("/fr/belgique/liege/kawa/?tampon=0") == nil && CafeAsk("/fr/passport/?scan=1") == nil, "rien de demandé")
        precondition(open("/fr/belgique/liege/kawa/?utm_source=x").path == [.cafe(kawa)], "le suivi d'une campagne n'empêche pas la fiche")
    }

    /// Toutes les pages du site, lues dans son code : une page ajoutée sans écran natif fait échouer cette suite.
    static func toutes() {
        let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "../src/pages/[lang]")
        let files = (FileManager.default.enumerator(atPath: root.path)?.compactMap { $0 as? String } ?? []).filter { $0.hasSuffix(".astro") && !$0.hasPrefix("dev/") }
        precondition(files.count > 30, "les pages du site sont introuvables : \(root.path)")
        // Un fragment que la page d'accueil du Passeport charge, et un lien de courriel qui porte un jeton : décision attendue.
        // La page d'une sélection et sa Gestion (30/12/2026) : l'app montre la page du site, comme avant.
        let left: Set<String> = ["/fr/passport/apercu/invite/", "/fr/desabonnement/", "/fr/belgique/liege/selections/", "/fr/profil/gestion/selections/"]
        var web: Set<String> = []
        for file in files {
            var path = "/fr/" + file.dropLast(6)
            for (hole, name) in ["[pays]": "belgique", "[ville]": "liege", "[cafe]": "kawa", "[theme]": "matcha", "[quartier]": "carre", "[handle]": "membre", "[id]": "01X"] { path = path.replacingOccurrences(of: hole, with: name) }
            path = path.replacingOccurrences(of: "/index", with: "") + "/"
            for whole in [path, path + "?utm_source=x", path + "#ancre"] {
                if SitePath.root(whole) == nil, SitePath.cafe(whole).map(native) != true, Screen(site: whole) == nil, Writing(whole) == nil, !SitePath.isLogin(whole) { web.insert(whole == path ? path : path + " avec " + whole.dropFirst(path.count)) }
            }
        }
        web = web.filter { w in !left.contains { w.hasPrefix($0) } }
        precondition(web.isEmpty, "sans écran natif : \(web.sorted().joined(separator: ", "))")
    }

    static func reprise() {
        var n = Nav(); n.push(.cafe(kawa)); _ = n.tap(.shop); n.push(site: "/fr/page-du-site/")
        let web = n.page!.id, now = Date(timeIntervalSince1970: 1_800_000_000), saved = Resume(nav: n, filter: ExploreFilter(tags: ["matcha"]), top: "x", ys: [web: 420], savedAt: now)
        let read = try! JSONDecoder().decode(Resume.self, from: JSONEncoder().encode(saved))
        precondition(read.nav == n, "tout l'état passe par le disque")
        let soon = read.at(now.addingTimeInterval(60)), late = read.at(now.addingTimeInterval(3 * 3600))
        precondition(soon.nav.tab == .shop && soon.nav[.home] == [.cafe(kawa)] && soon.ys[web] == 420, "arrêtée puis reprise : même onglet, mêmes piles, même position")
        precondition(late.nav == Nav() && late.filter.tags == ["matcha"] && late.top == "x", "lancement ordinaire : Accueil, avec ses filtres et sa position")
        var g = Nav(); _ = g.tap(.shop); g.push(.shop(.bons)); g.push(.shop(.bon("SECRET")))
        precondition(Resume(nav: g, filter: ExploreFilter(), top: nil, ys: [:], savedAt: now).clean.nav[.shop] == [.shop(.bons)], "le bon présenté ne s'écrit pas sur le disque")
        // Ni jeton ni membre sur le disque, d'origine ou actuels, même dans un état écrit par une version d'avant.
        var o = Nav(); o.push(.cafe(kawa)); o.push(site: "/api/auth/magic-link/verify?token=SECRET"); _ = o.moved(o.page!, to: "/fr/passport/page-du-site/", pushed: false, native: native)
        _ = o.tap(.shop); o.push(site: "/fr/membres/quelquun/"); o.push(site: "/fr/page-du-site/"); o.push(site: "/fr/profil/gestion/"); o.push(site: "/fr/desabonnement/?t=x"); _ = o.moved(o.page!, to: "/fr/connexion/?next=SECRET", pushed: false, native: native)
        let disk = Resume(nav: o, filter: ExploreFilter(), top: nil, ys: Dictionary(uniqueKeysWithValues: o.pages.map { ($0.id, 1.0) }), savedAt: now)
        for r in [disk.clean, disk.at(now)] {
            let text = String(data: try! JSONEncoder().encode(r), encoding: .utf8)!
            precondition(!text.contains("SECRET") && !text.contains("quelquun") && r.nav[.home] == [.cafe(kawa)] && sites(r.nav) == ["/fr/page-du-site/"] && r.ys.count == 1, text)
        }
        for path in ["/fr/passport/portefeuille/#bon-1", "/fr/passport/journal/?cafe=x", "/fr/passport/mois/?m=2026-12", "/fr/passport/annee/", "/fr/passport/planche/", "/fr/passport/remplir/?ville=liege", "/fr/passport/document/", "/fr/profil/amis/?ami=CODE", "/fr/belgique/liege/kawa/?visite=confirmed&ticket=1-2-ID#ticket"] {
            precondition(SitePath.isPrivate(path), "dit quelque chose du membre : \(path)")
        }
        precondition(!["/fr/passport/", "/fr/profil/", "/fr/carte/?q=matcha", "/fr/belgique/liege/kawa/"].contains(where: SitePath.isPrivate))
        var c = open("/fr/passport/journal/?cafe=01SECRET&vue=cafes")
        c.push(.passport(.month("2026-11")))
        var b = Nav(); b.push(.passport(.board(.all)))
        b.follow("/fr/passport/planche/?filtre=a-gagner", native: native)
        precondition(b.path == [.passport(.board(.toWin))], "la planche déjà là prend le filtre demandé")
        b.push(site: "/fr/passport/page-du-site/"); b.follow("/fr/passport/planche/", native: native)
        precondition(b.path == [.passport(.board(.toWin))], "une adresse nue garde les siens")
        let kept = Resume(nav: c, filter: ExploreFilter(), top: nil, ys: [:], savedAt: now).clean.nav
        precondition(kept.path == [.passport(.journal(JournalFilter())), .passport(.month(nil))], "l'écran du Passeport revient, pas ce qu'on y cherchait")
        var after = read.nav; after.push(site: "/fr/page-du-site/")
        precondition(Set(after.pages.map(\.id)).count == after.pages.count, "une page ouverte après la reprise a son propre numéro")
    }

    static func adresses() {
        precondition(SitePath.of(URL(string: "https://wheres.coffee/fr/carte/?q=caf%C3%A9#x")!) == "/fr/carte/?q=caf%C3%A9#x")
        for bad in ["http://wheres.coffee/fr/", "https://wheres.coffee.evil.be/fr/", "https://wheres.coffee//evil.be", "https://a@wheres.coffee/fr/", "https://wheres.coffee:8443/fr/"] {
            precondition(SitePath.of(URL(string: bad)!) == nil, "hors du site : \(bad)")
        }
        precondition(SitePath.sansAncre("/fr/a/?x=1#b") == SitePath.sansAncre("/fr/a?x=1") && SitePath.page("/fr/a/?x=1") == "/fr/a")
        precondition(SitePath.isLogin("/fr/connexion/?next=/") && SitePath.isLogin("/api/auth/magic-link/verify?token=x") && !SitePath.isLogin("/fr/profil/"))
    }

    static func cafe(_ slug: String, _ q: String, opens: String = "08:00", closes: String = "18:00", status: String = "published") -> Cafe {
        let hours = opens.isEmpty ? "[]" : "[" + (0..<7).map { #"{"weekday":\#($0),"opens":"\#(opens)","closes":"\#(closes)"}"# }.joined(separator: ",") + "]"
        return try! JSONDecoder().decode(Cafe.self, from: Data(#"{"id":"\#(slug)","status":"\#(status)","slug":"\#(slug)","name":"\#(slug)","address":"x","lat":50.6,"lon":5.5,"citySlug":"liege","cityName":"Liège","countrySlug":"belgique","quartier":"\#(q)","hours":\#(hours)}"#.utf8))
    }

    static func accueil() {
        let noon = ISO8601DateFormatter().date(from: "2026-12-21T11:00:00Z")!, night = ISO8601DateFormatter().date(from: "2026-12-21T22:00:00Z")!
        let flou = cafe("flou", "Centre", opens: "")
        let all = [flou, cafe("tard", "Centre", opens: "14:00"), cafe("a", "Centre"), cafe("clos", "Centre", status: "temp_closed"), cafe("tot", "Le Carré", opens: "07:00"), cafe("bientot", "Centre", opens: "13:00")]
        precondition(Feed.sorted(all, now: noon, meters: { _ in nil }).map(\.slug) == ["a", "tot", "bientot", "tard", "flou", "clos"], "ouverts, puis la prochaine ouverture, puis l'incertain")
        let items = Feed.items(all, grouped: true, now: noon, meters: { _ in nil })
        precondition(items.map(\.id) == ["q:Centre", "a", "bientot", "flou", "q:Le Carré", "tot"], "quartier, tête d'affiche, rangées de deux : \(items.map(\.id))")
        precondition(Feed.items(all, grouped: true, now: noon, meters: { $0.slug == "tot" ? 100 : 900 }).first?.id == "q:Le Carré", "le quartier le plus proche d'abord")
        if case .row(let two)? = Feed.items(Array(all.prefix(2)), grouped: false, now: noon, meters: { _ in nil }).first { precondition(two.count == 2, "un résultat ne se met pas en avant") } else { preconditionFailure("une rangée") }
        precondition(!Feed.items(all, grouped: true, lead: false, now: noon, meters: { _ in nil }).contains { if case .lead = $0 { true } else { false } }, "« Ouverts maintenant » est un filtre : pas de tête d'affiche")
        precondition(Cafes.twins([cafe("a", "Centre"), cafe("b", "Centre")]).isEmpty && Cafes.twins([cafe("a", "Centre"), cafe("a", "Le Carré"), cafe("b", "Centre")]) == ["a"], "deux adresses du même nom")
        precondition(Feed.items(all, grouped: false, now: noon, meters: { _ in nil }).count == 3 && Feed.items([], grouped: true, now: noon, meters: { _ in nil }).isEmpty)
        precondition(Feed.closedNote(all, now: noon) == nil, "un café ouvert : la pastille porte le compte")
        let sure = Array(all.dropFirst())
        precondition(Feed.closedNote(sure, now: night) == "Tout est fermé. tot ouvre en premier, demain à\u{00A0}7\u{202F}h.", "\(Feed.closedNote(sure, now: night) ?? "")")
        precondition(Feed.closedNote(all, now: night) == nil, "un seul horaire à confirmer : « Tout est fermé » serait peut-être faux")
        precondition(Feed.noneOpen(sure, now: night).text.hasPrefix("Aucun n’est ouvert") && Feed.noneOpen(all, now: night).text.hasPrefix("Un café correspond"), "un jour férié sans annonce n'est pas une fermeture")
        let k = [cafe("k", "Centre")], avant = ISO8601DateFormatter().date(from: "2026-12-28T16:50:00Z")!, apres = avant.addingTimeInterval(900)
        guard case .title(_, 1, 0) = Feed.items(k, grouped: true, now: apres, sortedAt: avant, meters: { _ in nil })[0] else { preconditionFailure("rangé à 17 h 50, compté à 18 h 05") }
        precondition(Feed.closedNote([all[0]], now: noon) == nil, "rien n'est promis sans horaire sûr")
        let kept = all.map { var c = $0; c.stale = true; return c }, sureKept = sure.map { var c = $0; c.stale = true; return c }
        precondition(Feed.closedNote(sureKept, now: night) == nil, "hors ligne : « Tout est fermé » ne s'affirme pas")
        precondition(Feed.items(kept, grouped: true, now: noon, meters: { _ in nil }).allSatisfy { if case .title(_, _, let open) = $0 { open == 0 } else { true } }, "hors ligne : aucun compte d'ouverts")
        precondition(Feed.noneOpen(sureKept, now: night).title == "Aucun café selon l’horaire", "hors ligne : personne n'est dit fermé")
        var feet = Feet(); let un = UUID(), deux = UUID()
        feet.set(un, .home, 60); feet.set(un, .home, 80); feet.set(deux, .home, 70); precondition(feet.height(.home) == 80 && feet.height(deux, .home) == 70)
        feet.set(un, .home, 0); feet.set(un, .home, 0)
        precondition(feet.on(.home) && feet.height(.home) == 70 && !feet.on(.map), "parti deux fois : le pied de l'autre écran tient")
        feet.set(deux, .home, 0); precondition(!feet.on(.home) && feet.height(.home) == 0)
    }

    /// Le vrai routeur de feuilles (`Presenter`) devant un faux iOS, qui met du temps à fermer : `ended` dit la fin.
    @MainActor final class Ecran: Presenter {
        struct Sheet: RouterSheet { let id: String; var own = false, text = "" }
        var covers = Covers(), sheet: Sheet?
        /// L'alerte qu'iOS finit de fermer ; `ghost` : il répond non, et rappelle quand même.
        var alert = false, ghost = false, done: (() -> Void)?
        func leaving(_ done: @escaping @MainActor () -> Void) -> Bool { self.done = done; return alert && !ghost }
        /// La feuille demandée arrive à l'écran, puis finit de partir ; la photo, le comptoir ou un formulaire aussi.
        func landed() { precondition(sheet != nil); covers.opened(Covers.sheet) }
        func ended() { uncovered(Covers.sheet) }
        var closing: [String] = []
        func cover(_ id: String, keeps: Bool = false) { covers.opened(id, keeps: keeps) { [unowned self] in closing.append(id) } }
        func ask(_ id: String, own: Bool = false) { show(Sheet(id: id, own: own)) }
        /// La connexion, comme presentLogin.
        func login(_ id: String, first: Bool = false) { afterClose(first: first) { self.sheet = Sheet(id: id) } }
    }
    /// Une feuille qui en suit une autre s'ouvre quand l'écran est libre, et rien ne reste bloqué.
    @MainActor static func covers() async {
        var s = Ecran()
        s.ask("a"); precondition(s.sheet?.id == "a", "rien n'est ouvert : tout de suite")
        s.ask("b"); precondition(s.sheet?.id == "b", "« a » n'était pas encore à l'écran : « b » la remplace")
        s.landed(); s.show(.init(id: "b", text: "neuf")); precondition(s.sheet?.text == "neuf", "le même identifiant change sur place")
        s.ask("c"); s.ask("d"); precondition(s.sheet == nil, "la feuille s'en va d'abord")
        s.ended(); precondition(s.sheet?.id == "d", "deux demandes de suite : la dernière")
        s.sheet = nil; s.ended(); precondition(s.sheet == nil, "une seule fois")
        s.ask("e"); precondition(s.sheet?.id == "e", "refermée au doigt sans demande : la suivante ne trouve personne")
        s.landed(); s.ask("f"); s.sheet = nil; s.ended(); s.ended(); precondition(s.sheet?.id == "f", "au doigt pendant l'attente : une seule ouverture")

        // Le membre part pendant l'attente : ce qui était à lui aussi, pas la connexion.
        s = Ecran(); s.ask("a"); s.landed(); s.ask("avis", own: true); s.covers.forget(); s.ended(); precondition(s.sheet == nil)
        s.ask("a"); s.landed(); s.login("connexion"); s.covers.forget(); s.ended(); precondition(s.sheet?.id == "connexion")

        // Un lien de connexion, une photo en grand : elle se ferme, puis la connexion s'ouvre.
        s = Ecran(); s.cover("photo"); s.login("connexion")
        precondition(s.closing == ["photo"] && s.sheet == nil, "jamais dessous")
        s.uncovered("photo"); precondition(s.sheet?.id == "connexion")
        // Deux écrans : les deux partent, celui du dessus d'abord, et chacun compte.
        s = Ecran(); s.cover("comptoir"); s.cover("licences"); s.login("connexion"); precondition(s.closing == ["licences", "comptoir"])
        s.uncovered("comptoir"); precondition(s.sheet == nil); s.uncovered("licences"); precondition(s.sheet?.id == "connexion")
        // Un formulaire commencé : c'est la connexion qui attend. Vide de nouveau, il se ferme comme un autre.
        s = Ecran(); s.cover("réponse"); s.covers.keeps("réponse", true); s.login("connexion"); precondition(s.closing.isEmpty && s.sheet == nil)
        s.uncovered("réponse"); precondition(s.sheet?.id == "connexion")
        s = Ecran(); s.cover("réponse", keeps: true); s.covers.keeps("réponse", false); s.login("connexion"); precondition(s.closing == ["réponse"])
        s.uncovered("réponse"); s.covers.keeps("réponse", true); s.sheet = nil; s.ask("a"); precondition(s.sheet?.id == "a", "un écran parti ne se redéclare pas")

        // Un autre membre : le comptoir se ferme seul, « Compte ouvert » le suit, et aucune autre demande ne le remplace.
        for early in [true, false] {
            s = Ecran(); s.cover("comptoir"); s.ask("avis", own: true); s.covers.forget()
            if early { s.login("compte", first: true); s.ask("avis"); s.uncovered("comptoir") } else { s.uncovered("comptoir"); precondition(s.sheet == nil); s.login("compte", first: true) }
            precondition(s.sheet?.id == "compte", "avant ou après la fin de la fermeture")
        }
        s = Ecran(); s.cover("photo"); s.login("compte", first: true); s.login("autre compte", first: true); s.uncovered("photo"); precondition(s.sheet?.id == "autre compte")

        // Une alerte finit de partir : on l'attend, sans la confondre avec le comptoir arrivé entre-temps.
        s = Ecran(); s.alert = true; s.login("connexion"); precondition(s.sheet == nil); s.cover("comptoir")
        s.done?(); precondition(s.sheet == nil, "le comptoir couvre encore"); s.uncovered("comptoir"); precondition(s.sheet?.id == "connexion")
        s = Ecran(); s.alert = true; s.ghost = true; s.login("connexion"); precondition(s.sheet?.id == "connexion", "iOS refuse de prévenir : tout de suite")
        s.done?(); precondition(s.sheet?.id == "connexion", "un rappel tardif ne change rien"); s.landed(); s.ask("a"); s.ended(); precondition(s.sheet?.id == "a", "et rien ne reste bloqué")

        // La suite de la connexion attend la fin de sa feuille, pas celle d'un formulaire gardé dessous.
        s = Ecran(); await s.closeSheet()
        s.ask("connexion"); s.landed(); s.cover("réponse", keeps: true)
        var went = false
        let after = Task { @MainActor in await s.closeSheet(); went = true }
        for _ in 0..<20 { await Task.yield() }
        precondition(s.sheet == nil && !went); s.ended(); await after.value; precondition(went)
    }

    static func grain() { // les seuils eux-mêmes sont dans guide-test.swift ; ici, la fin de page et le changement d'onglet
        var g = Grain()
        for y in stride(from: 0.0, through: 900, by: 20) { g.scrolled(to: y, end: 800) }
        precondition(g.collapsed, "replié en bas de page, rebond compris")
        g.scrolled(to: 790, end: 800); precondition(g.collapsed, "un tremblement ne le rouvre pas")
        g.scrolled(to: 780, end: 800); precondition(!g.collapsed, "il se rouvre dès qu'on remonte")
        for y in stride(from: 780.0, through: 800, by: 10) { g.scrolled(to: y, end: 800) }
        g.open(); g.scrolled(to: 795, end: 800)
        precondition(!g.collapsed, "ouvert au toucher ou sur un autre onglet : la première mesure ne le referme pas")
    }
}
