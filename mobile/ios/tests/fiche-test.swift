// La fiche complète : avis lisibles, bon, journal, carte, position par vue, hauteur de la photo. Sans simulateur. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche}.swift ios/App/App/Fiche/HeroHeight.swift ios/tests/fiche-test.swift -o /tmp/fiche && /tmp/fiche
import Foundation

@main struct Check {
    static func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    static func json(_ s: String) -> [String: Any] { try! JSONSerialization.jsonObject(with: Data(s.utf8)) as! [String: Any] }
    static func body(_ more: String) -> CafeDetail.Body {
        try! JSONDecoder().decode(CafeDetail.self, from: Data(#"{"v":1,"cafe":{"id":"a","slug":"a","name":"A"\#(more)}}"#.utf8)).cafe
    }

    @MainActor static func main() async {
        let now = at("2026-12-28T09:00:00Z") // lundi
        detail(now); scroll(); avis(); relire(); await attente(); await lecture(); bon(); journal(now); carte(); hero()
        print("fiche : tout est bon")
    }

    static func detail(_ now: Date) {
        let full = body(#","distinctions":[{"kind":"new","label":"Nouveau !"}],"hoursSource":{"url":"https://a.example"},"addresses":[{"id":"b","slug":"b","citySlug":"liege","label":"Carmes","detail":"Rue X","current":true}],"regulars":{"crown":null,"rows":[{"rank":1,"handle":"noe","url":null,"days":3}]},"nearby":[{"id":"v","slug":"v","meters":61}],"sameSpirit":[{"id":"e","slug":"e","common":"Matcha"}]"#)
        precondition(full.distinctions?.first?.label == "Nouveau !" && full.hoursSource?.url == "https://a.example" && full.addresses?.first?.current == true)
        precondition(full.regulars?.crown == nil && full.regulars?.rows?.first?.days == 3 && full.nearby?.first?.meters == 61 && full.sameSpirit?.first?.common == "Matcha")
        // Un champ mal formé, ou absent (contrat plus ancien) : la fiche tient.
        let poor = body(#","regulars":"?","reviews":3,"nearby":null"#)
        precondition(poor.regulars == nil && poor.reviews == nil && poor.nearby == nil && poor.addresses == nil)

        let photos = body(#","photos":[{"url":"/1","author":"Kawa","platform":"instagram","alt":"Le comptoir"},{"url":"/2","author":"Kawa","platform":"instagram"},{"url":"/3","author":"Kawa","platform":"instagram"},{"url":"/4","author":"Maison","platform":"Maison"},{"url":"/5","author":"Kawa","platform":"instagram"}]"#)
        precondition(photos.photos?.first?.alt == "Le comptoir")
        precondition(photos.photoCredits == ["Photos 1 à 3 et 5 : Kawa (Instagram)", "Photo 4 : Maison"], "\(photos.photoCredits)")

        func cafe(_ exceptions: String) -> Cafe {
            try! JSONDecoder().decode(Cafe.self, from: Data(#"{"id":"a","status":"published","slug":"a","name":"A","address":"Rue","lat":50,"lon":5,"citySlug":"liege","countrySlug":"belgique","exceptions":[\#(exceptions)]}"#.utf8))
        }
        let c = cafe(#"{"date":"2026-12-28","closed":true,"opens":null,"closes":null,"source":"https://s.example"},{"date":"2027-01-01","closed":true,"opens":null,"closes":null,"note":"Nouvel An"}"#)
        precondition(c.comingUp(from: now) == "Vendredi 1er janvier\u{00A0}: fermé\u{00A0}· Nouvel An" /* « Fermé » dit déjà aujourd’hui */ && c.specialDays(from: now).first?.source == "https://s.example")
        precondition(c.comingUp(from: at("2026-12-29T09:00:00Z")) == "Vendredi 1er janvier\u{00A0}: fermé\u{00A0}· Nouvel An")
        // Un jour relevé aux heures de la semaine ne change rien : il ne cache pas la fermeture d'après.
        let feasts = Cafe(id: "a", status: "published", slug: "a", name: "A", address: "Rue", lat: 50, lon: 5, citySlug: "liege", countrySlug: "belgique",
                          hours: [.init(weekday: 3, opens: "08:00", closes: "12:00"), .init(weekday: 3, opens: "13:00", closes: "18:00")],
                          exceptions: [.init(date: "2026-12-31", closed: false, opens: "13:00", closes: "18:00"), .init(date: "2026-12-31", closed: false, opens: "08:00", closes: "12:00"), .init(date: "2027-01-01", closed: true, opens: nil, closes: nil)])
        precondition(feasts.specialDays(from: now, changed: true).map(\.when) == ["vendredi 1er janvier"] && feasts.specialDays(from: now).count == 3)
        precondition(feasts.comingUp(from: now) == "Vendredi 1er janvier\u{00A0}: fermé")
        precondition(cafe(#"{"date":"2027-01-12","closed":true,"opens":null,"closes":null}"#).comingUp(from: now) == nil, "au-delà de deux semaines : dans les horaires, pas sous l'état")
        precondition(cafe("").comingUp(from: now) == nil)
        // La liste connaît les fériés sans annonce, le détail non : la fiche les garde, sauf si le détail dit ce jour-là.
        let feast = cafe(#"{"date":"2027-01-01","closed":true,"opens":null,"closes":null,"unconfirmed":true},{"date":"2027-01-02","closed":true,"opens":null,"closes":null}"#)
        let open = feast.merged(with: body(#","exceptions":[]"#)), said = feast.merged(with: body(#","exceptions":[{"date":"2027-01-01","closed":false,"opens":"10:00","closes":"15:00"}]"#))
        precondition(open.comingUp(from: now) == "Vendredi 1er janvier\u{00A0}: horaires à confirmer" && open.specialDays(from: now).count == 1, "le férié reste, l'ancienne fermeture s'en va : \(open.specialDays(from: now))")
        precondition(said.specialDays(from: now).count == 1 && said.specialDays(from: now)[0].text.contains("–"), "le café l'a dit : son annonce seule")
        precondition(feast.merged(with: body("")).specialDays(from: now).count == 2, "détail sans exceptions (contrat plus ancien) : la liste")
        precondition(Heure.day(at("2026-12-20T12:00:00Z"), now: now) == "20 décembre" && Heure.day(at("2025-03-01T12:00:00Z"), now: now) == "1er mars 2025")
    }

    /// La photo de tête : son format et l'écran la décident, et ce qui se décide reste au-dessus de la barre.
    static func hero() {
        let tall = { (shape: HeroHeight, width: CGFloat, screen: CGFloat, name: CGFloat) in shape.visible(width: width, screen: screen, clock: 59, name: name) }
        let up = HeroHeight(ratio: 0.75), square = HeroHeight(ratio: 1.1), wide = HeroHeight(ratio: 1.5)
        precondition(tall(up, 393, 852, 77) == 307 && tall(square, 393, 852, 77) == 271 && tall(wide, 393, 852, 77) == 233, "debout, presque carrée, couchée")
        precondition(tall(HeroHeight(), 393, 852, 77) == 307, "format inconnu : comme une photo debout, et elle n'en change pas ensuite")
        precondition(tall(HeroHeight(bare: true), 393, 852, 77) == 231 && tall(HeroHeight(bare: true, closed: true), 393, 852, 77) == 241, "sans photo ; fermé pour de bon")
        precondition(tall(up, 375, 812, 77) < 307 && tall(up, 440, 956, 77) > 307, "elle suit la largeur de l'écran")
        for shape in [up, square, wide] {
            for name in [77, 120, 126] as [CGFloat] { precondition(tall(shape, 393, 852, name) == tall(shape, 393, 852, 77), "sans bon, le nom ne lui prend rien") }
            var held = shape
            held.bon = true
            precondition(tall(held, 393, 852, 77) == tall(shape, 393, 852, 77), "un bon, un nom d'une ligne : rien ne change")
            precondition(tall(held, 393, 852, 126) == min(tall(shape, 393, 852, 126), 321 - 59), "un bon, un nom de plusieurs lignes : la photo rend ce qui manque")
            precondition(tall(held, 393, 852, 300) == 240 - 59, "jamais sous 240")
            for (width, screen) in [(375, 812), (393, 852), (440, 956)] as [(CGFloat, CGFloat)] {
                for name in [77, 126] as [CGFloat] {
                    let seam = 59 + tall(held, width, screen, name) - HeroHeight.tear
                    let band = HeroHeight.tear + 46 + name + HeroHeight.foot, decide: CGFloat = 4 + 44 + 2 + 22 + 10 + 55 // l'état, l'adresse, les deux actions
                    precondition(seam + band + decide < screen - 82 - 34, "les deux actions tiennent au-dessus de la barre, à \(width)")
                    precondition(seam + band + decide + 2 + 18 + 10 + 73 <= screen - HeroHeight.dock + 1, "la note et le bon aussi, à \(width)")
                }
            }
        }
        precondition(up.visible(width: 375, screen: 667, clock: 20, name: 77) < 280, "un petit écran : elle se tasse")
        precondition(up.visible(width: 393, screen: 852, clock: 59, name: 300, huge: true) == 293, "très grand texte : un cadre de 1,34 au plus large, la page défile")
        precondition(393 / up.visible(width: 393, screen: 852, clock: 59, name: 300, huge: true) <= 1.345 && up.visible(width: 375, screen: 667, clock: 20, name: 300, huge: true) == 280)
        precondition(up.visible(width: 852, screen: 393, clock: 0, name: 77, huge: true) == 176, "couché, très grand texte : jamais moins que la bande d'avant")
        precondition(up.visible(width: 852, screen: 393, clock: 0, name: 77) <= 197, "couché : jamais plus de la moitié")
        // Le cadrage de la première photo : une façade debout descend vers la rue sans passer son enseigne ; le reste est centré.
        let window = up.visible(width: 393, screen: 852, clock: 59, name: 92), cut = up.focus(width: 393, visible: window), tall393: CGFloat = 393 / 0.75
        precondition(cut > 0.6 && cut <= 2 / 3, "debout, à 393 : la fenêtre descend, deux tiers au plus (\(cut))")
        precondition((tall393 - window) * cut <= tall393 * 0.3, "l'enseigne, à 30 % du haut, reste dans la fenêtre")
        precondition(up.focus(width: 375, visible: 172) == 0.5, "fenêtre trop basse pour l'enseigne et le trottoir : centrée")
        precondition(HeroHeight().focus(width: 393, visible: 296) > 0.5, "format inconnu : comme une photo debout")
        precondition(square.focus(width: 393, visible: 271) == 0.5 && wide.focus(width: 393, visible: 233) == 0.5 && HeroHeight(bare: true).focus(width: 393, visible: 231) == 0.5, "carrée, couchée, dessin : centrées")
        precondition(up.focus(width: 393, visible: 600) == 0.5 && up.focus(width: 0, visible: 0) == 0.5, "rien à couper, ou rien à mesurer")
        // Sans point focal, le décalage reste léger et ne coupe jamais plus de 29 % du haut, quels que soient la photo debout et l'écran.
        for ratio in stride(from: CGFloat(0.5), through: 0.94, by: 0.04) {
            for (w, h) in [(CGFloat(320), CGFloat(568)), (375, 667), (393, 852), (430, 932), (744, 1133)] {
                let shape = HeroHeight(ratio: ratio), seen = shape.visible(width: w, screen: h, clock: 59, name: 92), at = shape.focus(width: w, visible: seen)
                let whole = w / ratio, top = max(0, whole - seen) * at / whole
                precondition((0.5...2 / 3).contains(at), "centrée ou un peu plus bas, jamais plus haut (\(ratio), \(w) : \(at))")
                precondition(at == 0.5 || top <= 0.29 + 0.0001, "elle ne descend que si le haut coupé reste sous 29 % (\(ratio), \(w) : \(top))")
            }
        }
        // Le point focal du guide décide toujours, quel que soit le format, et se borne à la photo. Un dessin de repli n'en a pas.
        precondition(HeroHeight(ratio: 0.75, focal: 0.2).focus(width: 393, visible: window) == 0.2, "une enseigne tout en haut : la fenêtre monte")
        precondition(HeroHeight(ratio: 1.5, focal: 0.85).focus(width: 393, visible: 233) == 0.85 && HeroHeight(ratio: 0.75, focal: 0.5).focus(width: 393, visible: window) == 0.5)
        precondition(HeroHeight(ratio: 0.75, focal: 1.4).focus(width: 393, visible: window) == 1 && HeroHeight(ratio: 0.75, focal: -1).focus(width: 393, visible: window) == 0)
        precondition(HeroHeight(bare: true, focal: 0.9).focus(width: 393, visible: 231) == 0.5 && HeroHeight(ratio: 0.75, focal: .nan).focus(width: 393, visible: window) == cut)
        // Les intercalaires : entiers au-dessus du tampon, ou sous le premier écran. 627 de place et 102 de réserve : un iPhone de 852.
        precondition(HeroHeight.fold(block: 560, strip: 56, room: 627, below: 102) == nil, "sans bon : ils tiennent, rien ne bouge")
        precondition(HeroHeight.fold(block: 587, strip: 56, room: 627, below: 102) == nil, "ils mordent de 16 sur la réserve : leur pied s'arrête à un point de la capsule")
        precondition(HeroHeight.fold(block: 588, strip: 56, room: 627, below: 102) == 729, "un point de plus : ils commencent au bord de l'écran")
        precondition(HeroHeight.fold(block: 643, strip: 56, room: 627, below: 102) == 729, "avec un bon : sous le premier écran")
        precondition(HeroHeight.push(top: 594, height: 83, room: 627, below: 102) == 135, "un bon que la barre couperait : il descend au bord de l'écran")
        precondition(HeroHeight.push(top: 540, height: 83, room: 627, below: 102) == 0 && HeroHeight.push(top: 700, height: 83, room: 627, below: 102) == 0, "entier au-dessus, ou déjà dessous : il ne bouge pas")
        precondition(HeroHeight.push(top: 852 - 123 - HeroHeight.dock - 83, height: 83, room: 627, below: 102) == 0, "là où la photo le pose (visible) : il reste")
        // L'empreinte du jour, le bon, les intercalaires : la première pièce coupée emporte la suite, du même pas, sans ajouter de hauteur à la page.
        let rests = { (stamp: CGFloat, bon: CGFloat, block: CGFloat) in HeroHeight.rests([(480, stamp), (480 + stamp, bon)], block: block, strip: 56, room: 627, below: 102) }
        precondition(rests(0, 0, 496) == [0, 0, 0] && rests(78, 0, 574) == [0, 0, 0], "tout tient : rien ne bouge")
        precondition(rests(78, 93, 667) == [0, 171, 171], "l'empreinte tient, le bon non : il part au bord de l'écran, les intercalaires le suivent")
        precondition(rests(200, 93, 789) == [249, 249, 249], "l'empreinte ne tient pas : le bon et les intercalaires descendent avec elle")
        precondition(rests(120, 0, 616) == [0, 0, 113] && rests(0, 0, 760) == [0, 0, 0], "seuls les intercalaires seraient coupés, ou sont déjà dessous")
        // Hors de la fiche (Réglages, Moi, Mes bons, À visiter, Boutique) : la ligne est le bas de la zone sûre, au-dessus du sommet du tampon.
        precondition(HeroHeight.push(top: 580, height: 60, room: 627, below: 102, clear: true) == 149, "une ligne que le tampon couperait : elle commence sous l'écran")
        precondition(HeroHeight.push(top: 560, height: 60, room: 627, below: 102, clear: true) == 0, "entière dans la zone sûre : elle reste")
        precondition(HeroHeight.push(top: 640, height: 60, room: 627, below: 102, clear: true) == 89, "son haut dépasserait de la capsule : elle descend aussi")
        precondition(HeroHeight.push(top: 729, height: 60, room: 627, below: 102, clear: true) == 0, "déjà sous l'écran : elle ne bouge pas")
        // Instagram en tête d'Infos (RT-41-09) : 24 d'écart, 44 de pastille, 8 d'air.
        let contact = { (top: CGFloat) in HeroHeight.push(top: top, height: 24 + 44 + 8, room: 627, below: 102, clear: true) }
        precondition(contact(551) == 0 && contact(552) == 177 && contact(740) == 0, "entière au-dessus de la barre, ou tout commence au bord de l'écran ; déjà dessous, rien ne bouge")
        // RT-43-01 : un iPhone de 430 x 932 après un tampon, l'empreinte du jour finit un point trop bas pour l'ancienne limite.
        precondition(HeroHeight.fold(block: 658, strip: 56, room: 707, below: 102) == nil, "l'empreinte du jour à 430 de large : les intercalaires restent sous elle")
        for block in stride(from: CGFloat(500), through: 809, by: 1) where HeroHeight.fold(block: block, strip: 56, room: 707, below: 102) != nil {
            precondition(707 + 102 - HeroHeight.dock - block <= 56, "\(block) : plus d'un intercalaire de vide au-dessus de la barre")
        }
        precondition(HeroHeight.push(top: 594, height: 0, room: 627, below: 102) == 0 && HeroHeight.push(top: 594, height: 83, room: 0, below: 0) == 0, "pas de pièce, ou pas encore de mesure")
        // La une de l'Accueil : la photo cède d'abord, puis la ligne passe entière sous l'écran. Titre, photo, action, liens.
        let une = { (photo: CGFloat, from: CGFloat, room: CGFloat) in HeroHeight.column([.init(height: 80), .init(height: photo, least: 150), .init(height: 60, command: true), .init(height: 56, command: true)], from: from, room: room, below: 92) }
        precondition(une(240, 60, 520).map(\.height) == [80, 240, 60, 56] && une(240, 60, 520).map(\.top) == [0, 80, 320, 380], "tout tient : rien ne bouge")
        precondition(une(240, 104, 520).map(\.height) == [80, 220, 60, 56] && une(240, 104, 520)[3].top + 56 + 104 == 520, "le bandeau de panne : la photo rend sa hauteur, la ligne finit à la barre")
        precondition(une(240, 200, 520).map(\.height) == [80, 180, 60, 56] && une(240, 200, 520)[3].top + 200 == 612, "les liens ne tiennent pas : ils commencent sous l'écran, l'action tient")
        precondition(une(240, 270, 520).map(\.height) == [80, 170, 60, 56] && une(240, 270, 520).map(\.top) == [0, 80, 342, 402], "aucune commande ne tient : la photo cède pour ce qu'elle porte, l'action part sous l'écran et la suite avec elle")
        let hors = { (from: CGFloat) in HeroHeight.column([.init(height: 80), .init(height: 240, least: 150), .init(height: 60, command: true), .init(height: 56, command: true)], from: from, calm: 150, room: 520, below: 92)[1].height }
        precondition(hors(150) == 174 && hors(200) == 174 && une(240, 200, 520)[1].height == 180, "le bandeau « Hors ligne » arrive : la photo ne grandit pas")
        for k in 0..<3000 { // des tiers de point, comme à l'écran : une commande pour qui la photo a cédé reste au-dessus de la barre
            let third = { (n: Int) in CGFloat(n) / 3 }, from = third(180 + k % 37), room = third(1700 + k % 53)
            let rows = HeroHeight.column([.init(height: third(260 + k % 41)), .init(height: third(1240 + k % 97), least: 150), .init(height: third(180 + k % 7), command: true), .init(height: third(165 + k % 11), command: true)], from: from, room: room, below: 92)
            precondition(rows[3].top + rows[3].height + from <= room + 0.01 && rows[3].top - rows[2].top - rows[2].height < 0.01, "arrondi : \(k)")
        }
        precondition(une(240, 300, 0).map(\.top) == [0, 80, 320, 380], "très grand texte : la barre a sa bande")
        let minor = HeroHeight.column([.init(height: 80), .init(height: 300, least: 150), .init(height: 60, command: true), .init(height: 44, command: true, minor: true)], from: 100, room: 520, below: 92)
        precondition(minor.map(\.height) == [80, 280, 60, 44] && minor[3].top + 100 + 22 == 520 + HeroHeight.capsule, "« Masquer » ne prend rien à la photo : elle attend, entière, derrière la capsule")
        precondition(HeroHeight.fold(block: 0, strip: 56, room: 627, below: 102) == nil && HeroHeight.fold(block: 900, strip: 0, room: 627, below: 102) == nil, "pas encore mesuré, ou pas d'intercalaires")
    }

    static func scroll() {
        var s = FicheScroll()
        precondition(s.change(from: .infos, to: .prix, y: 200, pin: 600) == 200, "sélecteur au milieu de l'écran : rien ne bouge")
        precondition(s.change(from: .prix, to: .infos, y: 1400, pin: 600) == 600, "Infos n'avait pas défilé : son début, sous le sélecteur")
        precondition(s.change(from: .infos, to: .prix, y: 900, pin: 600) == 1400, "Les prix reprennent où on les avait laissés")
        precondition(s.change(from: .prix, to: .infos, y: 1400, pin: 600) == 900)
        precondition(s.change(from: .infos, to: .journal, y: 900, pin: 600) == 600, "première visite : au début")
    }

    static func avis() {
        let items = body(#","reviews":{"items":[{"id":"1","author":"lea"},{"id":"2","author":"noe"}]}"#).reviews!.items!
        precondition(Avis.shown(items, signedIn: false, readable: nil, failed: false) == .list(items), "invité : ce que tout le monde voit")
        precondition(Avis.shown(items, signedIn: true, readable: ["2"], failed: false) == .list([items[1]]), "l'auteur bloqué disparaît")
        precondition(Avis.shown(items, signedIn: true, readable: nil, failed: true) == .unreadable, "lecture en échec : aucun avis")
        precondition(Avis.shown(items, signedIn: true, readable: nil, failed: false) == .waiting)
        precondition(Avis.shown(items, signedIn: nil, readable: nil, failed: false) == .waiting, "on ne sait pas qui regarde : on ne montre rien trop tôt")
        precondition(Avis.shown(items, signedIn: nil, readable: nil, failed: true) == .unreadable)
        precondition(Avis.shown([], signedIn: true, readable: nil, failed: true) == .list([]), "aucun avis : rien à cacher ni à relire")
        precondition(Avis.readable(json(#"{"reviews":[{"id":"1"}],"tags":[]}"#)) == ["1"] && Avis.readable(json(#"{"error":"x"}"#)) == nil)
    }

    static func relire() {
        precondition(!Relire.done(likes: true, signedIn: nil, answered: false), "cœurs connus, favoris en panne : on ne sait pas encore qui regarde")
        precondition(!Relire.done(likes: true, signedIn: true, answered: false), "la page du site charge encore : on réessaie")
        precondition(Relire.done(likes: true, signedIn: true, answered: true) && Relire.done(likes: true, signedIn: false, answered: false) && !Relire.done(likes: false, signedIn: true, answered: true))
        precondition(Relire.warning < Relire.tries, "on le dit avant de renoncer")
    }

    /// L'enchaînement entier : les essais, ce que l'écran montre après chacun, et la fin. `answers` : la réponse de chaque essai, le dernier se répète.
    @MainActor static func attente() async {
        let item = body(#","reviews":{"items":[{"id":"1","author":"lea"}]}"#).reviews!.items!
        let ok: (status: Int, body: [String: Any]) = (200, json(#"{"reviews":[{"id":"1"}]}"#)), down: (status: Int, body: [String: Any]) = (503, [:])
        func play(_ answers: [(status: Int, body: [String: Any])?], from start: Reponses = Reponses(), others: Bool = true, took: Double = 0.1) async -> (said: Reponses, screens: [Avis], tries: Int, time: Double) {
            var said = start, screens: [Avis] = [], tries = 0, time = 0.0
            func see() { screens.append(Avis.shown(item, signedIn: true, readable: said.readable, failed: said.reviewsFailed)) }
            await Relire.follow(clock: { time }, sleep: { see(); time += $0 }, read: { _ in
                let r = answers[min(tries, answers.count - 1)]
                tries += 1; time += took
                said.heard(reviews: r, others: r != nil && others)
                return Relire.done(likes: r != nil, signedIn: true, answered: said.answered)
            }, warn: { said.unreachable(signedIn: true, journal: false) })
            see()
            return (said, screens, tries, time)
        }
        let mute = await play([nil])
        precondition(mute.tries == Relire.tries && mute.screens.prefix(3).allSatisfy { $0 == .waiting } && mute.screens.dropFirst(3).allSatisfy { $0 == .unreadable }, "page muette : « Réessayer » apparaît et ne repart plus, \(mute.screens)")
        precondition(mute.said.journalFailed, "le journal le dit aussi")
        let slow = await play([nil], took: 16)
        precondition(slow.screens.allSatisfy { $0 == .unreadable }, "chaque essai prend tout son délai : on le dit dès le premier")
        let late = await play([nil, nil, nil, nil, nil, ok])
        precondition(late.tries == 6 && late.screens.last == .list(item) && !late.said.reviewsFailed, "la page arrive enfin : les avis, et plus de message")
        let broken = await play([down])
        precondition(broken.tries == 1 && broken.screens == [.unreadable], "une panne se dit tout de suite, sans insister")
        let shut = await play([nil], from: late.said)
        precondition(shut.screens.last == .unreadable, "feuille refermée, page muette : jamais une attente sans fin")
        let half = await play([ok], others: false)
        precondition(half.tries == Relire.tries && half.screens.last == .list(item) && half.said.journalFailed, "avis lus, journal muet : le journal le dit, les avis restent")
        var again = mute.said
        again.retrying()
        precondition(Avis.shown(item, signedIn: true, readable: again.readable, failed: again.reviewsFailed) == .waiting && !again.journalFailed)
        again.heard(reviews: nil, others: false); again.unreachable(signedIn: true, journal: false)
        precondition(again.reviewsFailed && again.journalFailed, "« Réessayer » sans réponse : le message revient")
        var guest = Reponses(); guest.unreachable(signedIn: false, journal: false)
        precondition(guest == Reponses(), "un invité n'a rien à attendre")
        // Un 503 sur une écriture est une panne : ni connexion demandée, ni état affirmé.
        precondition(MemberState.afterToggle(status: 503, answer: nil, was: true) == nil && Stamp.Failure.from(status: 503) == .lost(Stamp.Failure.unknown))
    }

    /// Réseau lent, tampon posé et feuille refermée pendant une lecture d'avant : le nouveau passage arrive quand même.
    @MainActor static func lecture() async {
        let l = Lecture(); var site = 1, seen: [Int] = [], open: [CheckedContinuation<Void, Never>] = []
        func read(_ turn: Int) -> Task<Bool, Never> {
            Task { @MainActor in await l.run(turn: turn) { let had = site; await withCheckedContinuation { open.append($0) }; seen.append(had); return true } }
        }
        func settle() async { for _ in 0..<50 { await Task.yield() } }
        let old = read(0); await settle()
        let who = read(0); await settle() // apprendre qui est connecté, pendant cette lecture
        precondition(open.count == 1, "partagée : pas de lecture doublée")
        site = 2 // le tampon
        let shut = read(1), back = read(1); await settle()
        precondition(open.count == 1, "la relecture attend la fin de l'ancienne")
        open[0].resume(); await settle()
        precondition(open.count == 2 && seen == [1], "puis une neuve, une seule pour les deux demandes")
        open[1].resume()
        let all = await [old.value, who.value, shut.value, back.value]
        precondition(all == [true, true, true, true] && seen == [1, 2], "le passage du tampon est lu en dernier")
        let gone = read(1); await settle(); l.drop()
        let next = read(1); await settle()
        precondition(open.count == 4, "abandonnée : la suivante ne l'attend pas")
        open[2].resume(); await settle()
        let join = read(1); await settle()
        precondition(open.count == 4, "l'ancienne, en finissant, n'efface pas la nouvelle")
        open[3].resume(); _ = await (gone.value, next.value, join.value)
    }

    static func bon() {
        func bon(_ inside: String, signedIn: Bool = true) -> Bon? { Bon(json(#"{"signedIn":\#(signedIn),"count":2,"bon":\#(inside)}"#), cafeId: "a", today: "2026-12-28") }
        func one(state: String = "active", last: String = "\"2026-12-28\"", cafe: String = "a", url: String = "/fr/passport/portefeuille/#bon-1") -> String {
            #"{"id":"1","title":"Un filtre offert","state":"\#(state)","lastDay":\#(last),"url":"\#(url)","cafe":{"id":"\#(cafe)"}}"#
        }
        precondition(bon(one())?.count == 2 && bon(one(last: "null"))?.lastDay == nil && bon(one(last: "null")) != nil, "dernier jour compris")
        precondition(bon(one(last: "\"2026-12-27\"")) == nil, "expiré hier")
        precondition(bon(one())!.valid(on: "2026-12-28") && !bon(one())!.valid(on: "2026-12-29") && bon(one(last: "null"))!.valid(on: "2030-01-01"), "fiche restée ouverte passé minuit")
        precondition(bon(one(state: "used")) == nil && bon("null") == nil && bon(one(), signedIn: false) == nil)
        precondition(bon(one(cafe: "autre")) == nil, "un bon d'une autre adresse")
        precondition(bon(one(url: "https://ailleurs.example/")) == nil, "seulement la page du bon, sur le site")
    }

    static func journal(_ now: Date) {
        let first = Journal(json(#"{"signedIn":true,"total":3,"next":"suite","passages":[{"id":"1","day":"2026-12-26","status":"confirmed","drink":"Flat white","note":"","photo":"/api/visits/1/photo/"},{"id":"2","day":"2025-11","status":"souvenir","drink":null,"note":"Pluie","photo":"https://ailleurs.example/x"},{"id":"x","status":"inconnu"}]}"#))!
        precondition(first.passages.count == 2, "un passage illisible est écarté, pas le journal")
        precondition(first.passages[0].note == nil && first.passages[0].photo != nil && first.passages[1].photo == nil, "une photo ne vient que du site")
        precondition(first.passages[0].when(now: now) == "samedi 26 décembre" && first.passages[1].when(now: now) == "novembre 2025")
        precondition(first.last(now: now) == "Dernier passage le 26 décembre" && first.drinks.isEmpty, "pas de compte de boissons tant que tout n'est pas là")
        var all = first
        all.append(Journal(json(#"{"signedIn":true,"total":3,"next":null,"passages":[{"id":"2","day":"2025-11","status":"souvenir"},{"id":"3","day":null,"status":"souvenir","drink":"Flat white"}]}"#))!, after: "suite")
        precondition(all.passages.map(\.id) == ["1", "2", "3"] && all.next == nil && all.drinks.first?.name == "Flat white" && all.drinks.first?.count == 2)
        precondition(all.last(now: now) == "Dernier passage daté le 26 décembre" && all.passages[2].when(now: now) == "Sans date")
        var late = first
        late.append(all, after: "ancien repère")
        precondition(late == first, "relu pendant l'attente : une tranche d'avant ne s'ajoute pas")
        precondition(first.missing(from: 3) == "suite" && first.missing(from: 2) == nil && all.missing(from: 9) == nil, "relu depuis le début, autant de passages qu'on en montrait")
        precondition(Journal(json(#"{"signedIn":true,"total":0,"passages":[],"next":null}"#))!.last(now: now) == nil)
        // La trace du jour, retrouvée dans le journal : ni un autre jour, ni un souvenir.
        func trace(_ day: String, _ status: String) -> Stamp.Trace? { Stamp.Trace(Journal(json("{\"signedIn\":true,\"total\":1,\"next\":null,\"passages\":[{\"id\":\"P\",\"day\":\"\(day)\",\"status\":\"\(status)\"}]}")), now: now) }
        let today = Heure.key(now)
        precondition(trace(today, "confirmed")?.text == "Passage confirmé aujourd’hui" && trace(today, "declared")?.text == "Passage noté aujourd’hui")
        precondition(trace(today, "souvenir") == nil && trace("2020-01-01", "confirmed") == nil && Stamp.Trace(nil as Journal?, now: now) == nil)
        // Supprimé ici, et la relecture ratée : le journal gardé ne ramène pas la trace. Redaté : il n'est plus d'aujourd'hui.
        var kept = Journal(json("{\"signedIn\":true,\"total\":2,\"next\":null,\"passages\":[{\"id\":\"P\",\"day\":\"\(today)\",\"status\":\"confirmed\"},{\"id\":\"Q\",\"day\":\"2025-11\",\"status\":\"souvenir\"}]}"))!
        kept.moved(visit: "autre", to: nil); precondition(Stamp.Trace(kept, now: now) != nil && kept.total == 2)
        var dated = kept; dated.moved(visit: "P", to: "2020-01-01"); precondition(Stamp.Trace(dated, now: now) == nil && dated.total == 2)
        kept.moved(visit: "P", to: nil); precondition(Stamp.Trace(kept, now: now) == nil && kept.passages.map(\.id) == ["Q"] && kept.total == 1)
        precondition(Journal(json(#"{"signedIn":false}"#)) == nil && Journal(json(#"{"error":"indisponible"}"#)) == nil)
    }

    static func carte() {
        let menu = body(#","menu":{"priced":true,"sections":[{"name":"Cafés","items":[{"name":"Flat white","price":3.8},{"name":"Café filtré","price":null,"note":"Éthiopie"},{"name":"Autre","price":1}]},{"name":"Vide","items":[]},{"name":"Saison & filtre","items":[{"name":"Praliné","price":5}]},{"name":"Nos Signatures","detail":"toute la journée","items":[{"name":"Yosh","price":5.5}]}]}"#).menu
        let c = Carte(menu, drinks: ["Flat white", "Autre"])
        precondition(c.parts.map(\.name) == ["Nos Signatures", "Saison & filtre", "Cafés"] && c.count == 5)
        precondition(c.parts[2].items.map(\.taken) == [true, false, false], "seul un nom identique, jamais « Autre »")
        precondition(c.search("cafe filtre").flatMap(\.items).map(\.name) == ["Café filtré"] && c.search("ethiopie").count == 1 && c.search("signature").first?.items.first?.name == "Yosh")
        precondition(c.search("  ").count == 3 && c.search("thé glacé").isEmpty)
        precondition(c.parts[2].items[1].price == nil, "pas de prix connu : pas de prix")
        precondition(Carte(nil).parts.isEmpty)
        let twins = Carte(body(#","menu":{"sections":[{"name":"Cafés","items":[{"name":"Noir"}]},{"name":"Vide","items":[]},{"name":"Cafés","items":[{"name":"Lait"}]}]}"#).menu)
        precondition(twins.parts.map(\.id) == [0, 2] && twins.search("lait").map(\.id) == [2], "deux parties du même nom gardent chacune la leur")
    }
}
