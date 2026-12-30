// La Carte native : cadrage, panneau, liste, fond, liens et reprise, sans simulateur. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext}.swift ios/tests/carte-test.swift -o /tmp/carte && /tmp/carte
import CoreLocation
import Foundation

@main struct Check {
    typealias Camera = MapContext.Camera
    static let zone = MapZone(width: 402, height: 874, top: 170, bottom: 402)
    static let noon = ISO8601DateFormatter().date(from: "2026-12-21T11:00:00Z")! // lundi, midi à Bruxelles
    static func cafe(_ slug: String, _ lat: Double, _ lon: Double, opens: String? = "08:00", closes: String = "18:00") -> Cafe {
        let hours = opens.map { #"[{"weekday":0,"opens":"\#($0)","closes":"\#(closes)"}]"# } ?? "[]"
        return try! JSONDecoder().decode(Cafe.self, from: Data(#"{"id":"\#(slug)","slug":"\#(slug)","name":"\#(slug.uppercased())","status":"open","address":"Rue Test 1","quartier":"Centre","citySlug":"liege","cityName":"Liège","countrySlug":"belgique","lat":\#(lat),"lon":\#(lon),"tags":[],"hours":\#(hours),"url":"https://wheres.coffee/fr/belgique/liege/\#(slug)/"}"#.utf8))
    }

    @MainActor static func main() { cadrage(); panneau(); liste(); sansFond(); fond(); liens(); reprise(); position(); villes(); recadrage(); reseau(); toi(); epingles(); print("carte native : ok") }

    static func cadrage() {
        // Même échelle que le site : à zoom 13, un degré de longitude fait 512 × 2^13 / 360 points.
        let c = Camera(lat: 50.6326, lon: 5.5797, zoom: 13), p = zone.point(50.6326, 5.5897, c)
        precondition(abs(p.x - (201 + 0.01 * 512 * 8192 / 360)) < 0.01 && abs(p.y - 437) < 0.01, "\(p)")
        precondition(zone.point(50.64, 5.5797, c).y < 437, "le nord est en haut")
        // Choisi : au milieu de la partie découverte, pas au milieu de l'écran (caché par le panneau).
        let on = zone.centering(50.64, 5.57, zoom: 15), q = zone.point(50.64, 5.57, on)
        precondition(abs(q.x - 201) < 0.01 && abs(q.y - (170 + 472) / 2) < 0.01, "\(q)")
        // Cadré : tout dedans, sans dépasser le zoom demandé.
        let points = [(50.63, 5.56), (50.65, 5.60), (50.64, 5.55)].map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }
        let fit = zone.fitting(points)!
        for p in points.map({ zone.point($0.latitude, $0.longitude, fit) }) { precondition(p.x >= 39.9 && p.x <= 362.1 && p.y >= 209.9 && p.y <= 432.1, "\(p)") }
        precondition(zone.fitting([points[0]])!.zoom == 15 && zone.fitting([]) == nil, "un seul café : le zoom de la rue, pas l'infini")
        // Le cœur : un café très excentré n'impose pas une vue de province.
        let near = (0..<9).map { cafe("n\($0)", 50.64 + Double($0) / 1000, 5.57) }, far = cafe("loin", 50.4, 5.9)
        precondition(!MapList.core(near + [far]).contains { $0.slug == "loin" } && MapList.core([far]).count == 1)
    }

    static func panneau() {
        let h = PanelStep.heights(screen: 874, head: 64, low: 116, top: 214)
        precondition(h == [180, 874 * 0.46, 660], "\(h)")
        precondition(PanelStep.heights(screen: 667, head: 220, low: 82, top: 330) == [302, 337, 337], "très grand texte sur un petit écran : dans l'ordre, jamais plus haut que le bas du haut")
        precondition(PanelStep.half.dropped(20, heights: h) == .half, "un tremblement ne le bouge pas")
        precondition(PanelStep.half.dropped(-60, heights: h) == .full && PanelStep.half.dropped(60, heights: h) == .peek, "un vrai geste change de hauteur")
        precondition(PanelStep.peek.dropped(-480, heights: h) == .full && PanelStep.full.dropped(500, heights: h) == .peek, "lancé, il traverse")
        precondition(PanelStep.full.dropped(-300, heights: h) == .full && PanelStep.peek.dropped(300, heights: h) == .peek)
    }

    static func liste() {
        let cam = zone.centering(50.64, 5.57, zoom: 15)
        let mid = cafe("milieu", 50.64, 5.57), side = cafe("cote", 50.641, 5.571, opens: "18:00", closes: "20:00"), flou = cafe("flou", 50.6405, 5.569, opens: nil), out = cafe("dehors", 50.66, 5.60), under = cafe("dessous", 50.636, 5.57)
        let all = [out, side, under, flou, mid]
        func list(_ chosen: String?, _ found: [Cafe] = all, _ z: MapZone = zone) -> MapList { MapList(found, camera: cam, zone: z, chosen: chosen.map { CafeRoute(city: "liege", slug: $0) }, now: noon) }
        let l = list(nil)
        precondition(l.chosen == nil && l.here.map(\.slug) == ["milieu", "flou", "cote"], "rien de présélectionné, du milieu vers les bords : \(l.here.map(\.slug))")
        precondition(l.elsewhere.map(\.slug) == ["dessous", "dehors"], "sous le panneau, ce n'est pas « ici » ; la liste le garde quand même : \(l.elsewhere.map(\.slug))")
        precondition(l.title == "3 cafés ici" && l.detail == "1 ouvert" && l.openAll == 3 && l.awayDetail == "2 cafés, 2 ouverts", "fermé et « à confirmer » ne comptent pas comme ouverts")
        precondition(flou.status(at: noon).lead == "Horaires à confirmer", "jamais « fermé »")
        // Chaque café une seule fois, choisi ou non, dans la vue ou non.
        for pick in [nil, "milieu", "dehors", "absent"] as [String?] {
            let m = list(pick), ids = [m.chosen?.slug].compactMap { $0 } + m.here.map(\.slug) + m.elsewhere.map(\.slug)
            precondition(ids.count == 5 && Set(ids).count == 5 && m.count == 3, "\(pick ?? "-") \(ids)")
            precondition(pick == nil || pick == "absent" ? m.chosen == nil : ids[0] == pick, "le café choisi ouvre la liste")
        }
        var peek = zone; peek.bottom = 180
        precondition(list(nil, all, peek).count == 4, "panneau baissé : la vue découvre un café de plus")
        precondition(list(nil, []).title == "Aucun café ici" && MapList([mid], camera: cam, zone: zone, chosen: nil, now: noon).title == "1 café ici")
        precondition(MapList([out], camera: cam, zone: zone, chosen: nil, now: noon).detail == "1 ailleurs" && list(nil, []).detail == nil)
        let sans = MapList([mid, out], camera: cam, zone: zone, chosen: nil, plain: true, now: noon); precondition(sans.title == "2 cafés" && sans.here.count == 2 && sans.away == 0 && sans.elsewhere.isEmpty, "sans fond de carte : tout est dans la liste, rien n'est « ailleurs »")
        precondition(MapList([mid], camera: cam, zone: zone, chosen: nil, now: noon).detail == "1 ouvert" && MapList([side, out], camera: cam, zone: zone, chosen: nil, now: noon).detail == "Aucun ouvert", "les ouverts d'ici seulement : le total de la ville est dans la pastille")
        precondition(list("milieu").chosenHere && !list("dehors").chosenHere, "hors de vue, le café choisi se range dans « Ailleurs »")
        precondition(list("dehors", [out]).detail == "1 ailleurs" && list("dehors", [out]).away == 1 && list("dehors").away == 2, "le café choisi hors de vue compte aussi ailleurs")
        precondition(MapList([side], camera: cam, zone: zone, chosen: nil, now: noon).detail == "Aucun ouvert" && MapList([mid, cafe("plus tard", 50.66, 5.60, opens: "18:00", closes: "20:00")], camera: cam, zone: zone, chosen: nil, now: noon).awayDetail == "1 café, aucun ouvert", "zéro se dit : l'en-tête garde sa hauteur")
        let gardes = MapList(all.map { var c = $0; c.stale = true; return c }, camera: cam, zone: zone, chosen: nil, now: noon)
        precondition(gardes.detail == nil && gardes.awayDetail == "2 cafés", "horaires enregistrés : ni ouvert, ni « aucun ouvert » : \(gardes.awayDetail)")
        // Ta position dans la partie découverte règle l'ordre et les distances ; hors de vue, ni l'un ni les autres.
        let here = MapList(all, camera: cam, zone: zone, chosen: nil, me: CLLocation(latitude: 50.6412, longitude: 5.5712), now: noon)
        precondition(here.fromMe && here.here.map(\.slug) == ["cote", "milieu", "flou"] && here.count == 3 && here.elsewhere.count == 2, "du plus proche de toi au plus loin : \(here.here.map(\.slug))")
        let far = MapList(all, camera: cam, zone: zone, chosen: nil, me: CLLocation(latitude: 50.70, longitude: 5.70), now: noon)
        precondition(!far.fromMe && !l.fromMe && far.here.map(\.slug) == l.here.map(\.slug) && far.elsewhere.map(\.slug) == l.elsewhere.map(\.slug), "hors de la vue : l'ordre part du milieu, sans distance")
        precondition(!MapList(all, camera: nil, zone: zone, chosen: nil, me: CLLocation(latitude: 50.64, longitude: 5.57), now: noon).fromMe, "pas encore de carte")
        // Même place : deux adresses restent deux cafés.
        precondition(list(nil, [mid, cafe("jumeau", 50.64, 5.57)]).count == 2)
        // Autour de moi.
        let place = CLLocation(latitude: 50.6411, longitude: 5.57), paris = CLLocation(latitude: 48.85, longitude: 2.35)
        let near = MapList.nearest(all, to: place)!
        precondition(near.cafe.slug == "cote" && near.frame && near.said.hasPrefix("Le plus proche : COTE, à ") && near.said.hasSuffix("\u{00A0}m."), near.said)
        precondition(MapList.nearest([cafe("mug (carmes)", 50.64, 5.57)], to: place)!.said.hasPrefix("Le plus proche : MUG, CARMES, à "), "deux adresses d'une enseigne se distinguent")
        precondition(MapList.nearest(all, to: paris)!.frame == false && MapList.nearest([], to: place) == nil, "à Paris, la carte ne bouge pas")
    }

    /// Sans fond de carte, la liste prend l'écran et le cadrage ne bouge pas.
    static func sansFond() {
        func room(_ lost: Bool) -> MapRoom { MapRoom(width: 402, height: 874, head: 64, low: 100, top: 170, lost: lost) }
        for step in PanelStep.allCases { let z = room(true).zone(step); precondition(z == room(false).zone(step) && z.height - z.top - z.bottom > 100, "la zone de \(step.spoken) reste ordinaire") }
        precondition(room(true).panel == [704, 704, 704] && room(false).panel[1] < 704)
        let cafes = [cafe("a", 50.64, 5.57), cafe("b", 50.645, 5.575)], camera = room(false).zone(.half).fitting(cafes.map(\.coordinate))!
        precondition(room(true).zone(.half).visible(cafes, camera).count == 2, "une recherche hors ligne voit ce qui est sous les yeux : elle ne dézoome pas")
    }

    static func fond() {
        var b = Backdrop()
        b.missed(); b.missed(); precondition(!b.lost, "deux tuiles ratées : on attend")
        b.got(network: true); b.missed(); b.missed(); precondition(!b.lost, "une tuile reçue remet le compte à zéro")
        b.missed(); precondition(b.lost, "trois de suite : on le dit")
        b.got(network: false); precondition(b.lost, "une tuile du cache ne prouve pas que le réseau est revenu")
        b.got(network: true); precondition(!b.lost, "revenu : le message s'en va")
        b.timedOut(); precondition(!b.lost, "déjà affiché : le délai ne compte plus")
        var plein = Backdrop(); plein.got(network: false); plein.timedOut(); precondition(!plein.lost, "tout vient du cache : rien ne manque")
        var c = Backdrop(); c.timedOut(); precondition(c.lost, "rien n'est jamais venu"); c.got(network: false); precondition(!c.lost, "la carte est arrivée après le délai : le message s'en va"); c.timedOut(); precondition(!c.lost); c.missed(); c.missed(); c.missed(); precondition(c.lost)
        // Un nouvel essai ne remontre pas la carte vide : elle revient avec sa première tuile.
        c.retry(); precondition(c.lost && c.trying && c.misses == 0, "pendant l'essai, le fond reste dit manquant")
        c.got(network: false, offline: true); precondition(c.lost, "sans réseau, une tuile gardée ne prouve rien")
        c.timedOut(); precondition(c.lost && !c.trying, "l'essai est fini, sans fond")
        c.retry(); c.got(network: true); precondition(!c.lost && !c.trying, "première tuile : la carte est là")
        c.missed(); c.missed(); c.missed(); c.retry(); c.got(network: false); precondition(!c.lost, "réseau présent : le fond gardé suffit")
        var neuf = Backdrop(); neuf.retry(); precondition(!neuf.lost && !neuf.trying, "rien ne manquait : rien à dire")
    }

    static func liens() {
        func link(_ s: String) -> SiteLink { SiteLink(URL(string: "https://wheres.coffee" + s)!) }
        precondition(link("/fr/carte/") == .map(nil), "sans filtre dans l'adresse : ceux du moment restent")
        precondition(link("/fr/carte/?tag=matcha&tag=maintenant&q=carr%C3%A9") == .map(ExploreFilter(query: "carré", tags: ["matcha"], openNow: true)))
        precondition(link("/fr/carte/?nonvisites=1") == .map(ExploreFilter(tags: ["nonvisites"])) && link("/fr/carte/?tag=inconnu") == .map(ExploreFilter()) && link("/en/carte/") == .web, "une envie inconnue ne vide pas la carte")
        var n = Nav(); n.open("/fr/carte/?tag=matcha", native: { _ in true })
        precondition(n.tab == .map && n.path.isEmpty && n.page == nil, "un lien direct ouvre la carte native, sans page du site")
        n.push(.cafe(CafeRoute(city: "liege", slug: "a")))
        precondition(n.tap(.map) == .popped && n.path.isEmpty && n.tap(.map) == .top, "retoucher Carte ramène à sa racine")
    }

    static func reprise() {
        let map = MapContext(camera: Camera(lat: 50.64, lon: 5.57, zoom: 14.2), chosen: CafeRoute(city: "liege", slug: "a"), step: .full), now = Date(timeIntervalSince1970: 1_800_000_000)
        let read = try! JSONDecoder().decode(Resume.self, from: JSONEncoder().encode(Resume(nav: Nav(), filter: ExploreFilter(), top: nil, ys: [:], savedAt: now, map: map).clean))
        precondition(read.at(now.addingTimeInterval(60)).map == map, "reprise : cadrage, choix et hauteur retrouvés")
        precondition(read.at(now.addingTimeInterval(3600)).map == nil, "lancement ordinaire : rien de présélectionné")
        var old = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(read)) as! [String: Any]; old["map"] = nil
        precondition((try! JSONDecoder().decode(Resume.self, from: JSONSerialization.data(withJSONObject: old))).map == nil, "un état écrit avant la carte native se relit")
    }

    @MainActor static func written(_ m: MapModel) -> String {
        String(decoding: try! JSONEncoder().encode(Resume(nav: Nav(), filter: ExploreFilter(), top: nil, ys: [:], savedAt: noon, map: m.context).clean.map), as: UTF8.self)
    }
    /// La position du visiteur ne s'écrit pas, même déguisée en cadrage.
    @MainActor static func villes() {
        // Chaque ville garde son cadrage : revenir le retrouve, une ville neuve attend sa liste.
        let m = MapModel(), liege = MapContext.Camera(lat: 50.64, lon: 5.57, zoom: 16), namur = MapContext.Camera(lat: 50.46, lon: 4.86, zoom: 13)
        m.context.camera = liege; m.move(from: "liege", to: "namur", start: namur); precondition(m.context.camera == nil)
        m.context.camera = namur; m.move(from: "namur", to: "liege", start: namur); precondition(m.context.camera == liege)
    }
    @MainActor static func position() {
        let m = MapModel(), near = cafe("proche", 50.641, 5.571), other = cafe("autre", 50.65, 5.58), me = CLLocationCoordinate2D(latitude: 50.6411, longitude: 5.5695)
        m.go(zone.centering(50.64, 5.57, zoom: 14)); m.choose(near)
        precondition(written(m).contains("proche") && written(m).contains("zoom"), "touché à la main : retrouvé")
        m.choose(near, fromHere: true); m.go(zone.fitting([me, near.coordinate], air: 56, maxZoom: 16)!, fromHere: true)
        precondition(written(m) == #"{"step":1}"#, "ni cadrage ni café : \(written(m))")
        var c = m.context.camera!; c.lat += 0.00001; m.settled(c)
        precondition(written(m) == #"{"step":1}"#, "un petit geste ne la redonne pas")
        c.lat += 0.2; m.settled(c); precondition(written(m) == #"{"step":1}"#, "un grand non plus : le zoom dit encore la distance")
        precondition(m.context.chosen == near.route && m.context.camera == c, "dans l'app, rien ne se perd")
        // Un regroupement ouvert : son cadrage ne doit rien à la position, mais le café choisi vient toujours d'elle.
        m.go(zone.centering(50.65, 5.58, zoom: 15.5)); precondition(written(m).contains("zoom") && !written(m).contains("proche"))
        // Un autre café touché après « Autour de moi » : zoom fixe, sans trace de l'ancien.
        m.go(zone.fitting([me, near.coordinate], air: 56, maxZoom: 16)!, fromHere: true); m.choose(other)
        m.go(zone.centering(other.lat, other.lon, zoom: m.street)); precondition(m.context.camera!.zoom == 16 && written(m).contains("autre") && written(m).contains("zoom"))
        m.go(zone.centering(50.64, 5.57, zoom: 17)); precondition(m.street == 17, "ailleurs, choisir ne dézoome pas")
    }

    @MainActor static func recadrage() {
        let all = [cafe("a", 50.64, 5.57), cafe("b", 50.65, 5.58), cafe("c", 50.63, 5.56)]
        func set(_ n: Int, _ z: MapZone = zone, refit: Bool = false) -> MapModel.Setting { .init(found: all.prefix(n).map(\.route), zone: z, refit: refit) }
        var low = zone; low.top = 200
        let m = MapModel()
        m.frame(set(0), cafes: all); precondition(m.context.camera == nil, "liste pas encore là")
        m.frame(set(3), cafes: all); let first = m.context.camera!
        m.frame(set(3, low), cafes: all); let laid = m.context.camera!; precondition(laid != first, "la mise en page se mesure : le premier cadrage la suit")
        m.frame(set(1, low), cafes: all); precondition(m.context.camera == laid, "filtrer ne bouge pas une carte jamais touchée")
        m.frame(set(1), cafes: all); precondition(m.context.camera == laid, "ni après, quand la mise en page change")
        m.refit = true; m.frame(set(1, refit: true), cafes: all); let link = m.context.camera!; precondition(link != laid && !m.refit, "un lien filtré, lui, cadre")
        m.frame(set(1, low), cafes: all); precondition(m.context.camera != link, "et suit encore la mise en page")
        m.frame(set(3, low), cafes: all); let kept = m.context.camera; m.frame(set(3), cafes: all); precondition(m.context.camera == kept)
        let g = MapModel(); g.frame(set(3), cafes: all); g.settled(Camera(lat: 50, lon: 5, zoom: 12)); g.frame(set(3, low), cafes: all)
        precondition(g.context.camera == Camera(lat: 50, lon: 5, zoom: 12), "déplacée au doigt : plus rien ne la recadre")
    }

    static func toi() {
        let P = { (x: CGFloat, y: CGFloat) in CGPoint(x: x, y: y) }
        let seul = MeMark(groups: []); precondition(seul.ring == nil && seul.dot && seul.name == P(0, -32), "sans voisin : le rond, l'étiquette au-dessus")
        let dessus = MeMark(groups: [P(0, -40)]); precondition(dessus.ring == nil && dessus.name == P(0, 32), "un nombre au-dessus : l'étiquette passe dessous")
        let pris = MeMark(groups: [P(0, -40), P(0, 40)]); precondition(pris.ring == nil && pris.dot && pris.name == nil, "pris des deux côtés : le rond suffit")
        let sur = MeMark(groups: [P(6, -5)]); precondition(sur.ring == P(6, -5) && !sur.dot && sur.name?.x == 6, "posé sur un nombre : l'anneau, relié au mot, et rien sur les chiffres")
        let bord = MeMark(groups: [P(20, 0)]); precondition(bord.ring == P(20, 0) && bord.dot, "à côté du nombre : l'anneau, et ton point à sa vraie place")
        let serre = MeMark(groups: [P(0, 0), P(0, -50), P(0, 50)]); precondition(serre.ring != nil && serre.name != nil, "« Toi » ne disparaît jamais en entier")
        precondition(MeMark(groups: [], chosen: P(2, 3)).name == P(0, 32), "le café choisi est là où tu es : l'étiquette passe sous son épingle")
        let couvert = MeMark(groups: [], chosen: P(0, 40)); precondition(couvert.name == nil && couvert.dot, "l'épingle te couvre : le rond seul")
        precondition(MeMark(groups: [], chosen: P(60, 0)).name == P(0, -32), "à côté : rien ne change")
        precondition(MeMark(groups: [P(6, -5)], chosen: P(0, 0)).name == P(6, 35), "sur un nombre aussi, l'épingle reste entière")
    }

    @MainActor static func reseau() {
        let m = MapModel(); m.network(up: true); precondition(m.reloads == 0, "premier état : rien à refaire")
        let sec = MapModel(); sec.network(up: false); precondition(m.patience == 8 && sec.patience == 1, "sans réseau, la liste prend la place tout de suite")
        m.network(up: false); m.backdrop.timedOut(); m.network(up: true); precondition(m.reloads == 1 && m.backdrop.trying, "réseau revenu : un essai")
        precondition(!m.network(up: true) && m.reloads == 1, "un seul")
        m.backdrop.got(network: true); precondition(!m.network(up: false) && m.network(up: true) && m.reloads == 1, "le fond est là : on ne refait pas la carte")
        // Hors ligne, cache à moitié rempli : tuiles du cache et ratées se mêlent sans fin, la carte ne se refait jamais.
        for _ in 0..<50 { m.backdrop.got(network: false); m.backdrop.missed() }
        precondition(m.reloads == 1 && m.backdrop.lost)
        // Coupure courte : une seule tuile ratée laisse un trou, sans que le fond soit perdu.
        let court = MapModel(); court.network(up: true); court.backdrop.got(network: true)
        court.network(up: false); court.backdrop.missed(); precondition(!court.backdrop.lost)
        court.network(up: true); precondition(court.reloads == 1 && court.backdrop.misses == 0, "le trou se rebouche au retour du réseau")
    }

    /// carte-style.json, écrit par scripts/map-style.mjs : les épingles du kit, sans rien changer au fond ni au regroupement.
    static func epingles() {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../App/App/Map/carte-style.json")
        let style = try! JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
        let layers = style["layers"] as! [[String: Any]], sources = style["sources"] as! [String: [String: Any]]
        let ids = layers.map { $0["id"] as! String }
        precondition(Set(ids).count == ids.count && Set(sources.keys) == ["omt", "cafes"], "deux sources : le fond, et les cafés que l'app remplit : \(sources.keys)")
        precondition(ids.suffix(3) == ["clusters", "cluster-n", "points"], "les cafés passent au-dessus du fond : \(ids.suffix(4))")
        precondition(layers.allSatisfy { ($0["source"] as? String).map { sources[$0] != nil } ?? true }, "aucune couche sans source")
        precondition(sources["cafes"]!["cluster"] as? Bool == true)
        let pins = layers.last!, layout = pins["layout"] as! [String: Any]
        precondition(pins["type"] as? String == "symbol" && layout["icon-anchor"] as? String == "bottom", "la pointe sur la coordonnée")
        precondition(layout["icon-allow-overlap"] as? Bool == true && layout["icon-ignore-placement"] as? Bool == true, "aucun café ne disparaît sous un voisin ou un nom de rue")
        // Les noms que MapCanvas sait dessiner ; un nombre ne demande aucune police au réseau.
        let image = layout["icon-image"] as! [Any]
        precondition(image.first as? String == "case" && image[1] as? [String] == ["get", "visited"] && image[2] as? String == "pin-visited" && image[3] as? String == "pin-unvisited", "\(image)")
        let number = layers.first { $0["id"] as? String == "cluster-n" }!["layout"] as! [String: Any]
        precondition(number["text-field"] == nil && number["icon-image"] != nil)
    }
}
