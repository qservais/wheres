import Foundation
#if canImport(CoreGraphics)
import CoreGraphics // CGSize comparable, sans SwiftUI
#endif

// Explorer et fiche natifs : décodage, état d'ouverture, filtres, liens. Sans interface, pour se prouver en ligne de commande
// (mobile/ios/tests/guide-test.swift). Le métier reste au serveur : status(at:) reprend statusAt (src/lib/open-status.ts) pour la liste
// seulement ; la fiche affiche `open` tel que le serveur le donne et recharge quand il vieillit.

struct OpenStatus: Equatable {
    enum State: String { case open, soon, closed, unsure, tempClosed = "temp_closed", closedForGood = "closed_for_good" }
    var state: State
    /// « Ouvert », « Fermé », « Horaires à confirmer ».
    var lead: String
    /// « jusqu’à 18h », « Rouvre demain à 8h30 ».
    var rest: String?
    /// Minutes avant la réouverture, quand elle est établie.
    var next: Int?
    /// Lu dans la copie du téléphone, sans pouvoir la vérifier : l'horaire se dit, le présent ne s'affirme pas.
    var saved = false
    var isOpen: Bool { state == .open || state == .soon }
    /// « Ouvert jusqu’à 18h » se lit d'un trait ; « Rouvre à 8h » est une autre phrase : un point les sépare.
    func between(_ space: String = " ") -> String { rest?.first?.isUppercase == true ? "\u{00A0}· " : space }
    var line: String { rest.map { lead + between() + $0 } ?? lead }
    var spoken: String { Heure.spoken([lead, rest].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: saved ? " " : ", ")) }

    static let unsure = OpenStatus(state: .unsure, lead: "Horaires à confirmer")
    static let tempClosed = OpenStatus(state: .tempClosed, lead: "Temporairement fermé")
    static let closedForGood = OpenStatus(state: .closedForGood, lead: "Définitivement fermé")
}

enum Heure {
    static let jours = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]
    /// « 18h », « 8h30 », « minuit » : jamais d'AM/PM, jamais d'espace (Quentin, 1er janvier 2027). Une durée garde le sien : « 2 h ».
    static func label(_ minutes: Int) -> String {
        let h = (minutes / 60) % 24, m = minutes % 60
        if h == 0 && m == 0 { return "minuit" }
        return m == 0 ? "\(h)h" : "\(h)h" + String(format: "%02d", m)
    }
    /// Un texte venu du site : « 18 h 30 » s'y écrit encore avec des espaces.
    static func tight(_ text: String) -> String {
        text.replacingOccurrences(of: "(?<!\\d)(\\d{1,2})[ \u{00A0}\u{202F}]?h[ \u{00A0}\u{202F}]?(\\d{2})(?!\\d)", with: "$1h$2", options: .regularExpression)
            .replacingOccurrences(of: "(?<!\\d)(\\d{1,2})[ \u{00A0}\u{202F}]h(?![\\p{L}\\d])", with: "$1h", options: .regularExpression)
    }
    /// Ce que VoiceOver lit : « 18 heures 30 », « 1 heure ».
    static func spoken(_ text: String) -> String {
        text.replacingOccurrences(of: "(?<!\\d)(0?[01])h(?=\\d{2}(?!\\d))", with: "$1 heure ", options: .regularExpression)
            .replacingOccurrences(of: "(?<!\\d)(\\d{1,2})h(?=\\d{2}(?!\\d))", with: "$1 heures ", options: .regularExpression)
            .replacingOccurrences(of: "(?<!\\d)(0?[01])h(?![\\p{L}\\d])", with: "$1 heure", options: .regularExpression)
            .replacingOccurrences(of: "(?<!\\d)(\\d{1,2})h(?![\\p{L}\\d])", with: "$1 heures", options: .regularExpression)
    }
    static func minutes(_ hhmm: String) -> Int? {
        let p = hhmm.split(separator: ":").compactMap { Int($0) }
        return p.count >= 2 ? p[0] * 60 + p[1] : nil
    }
    /// Le jour d'un instant, à l'heure de Bruxelles ou de la ville donnée.
    static func key(_ date: Date, in calendar: Calendar = Cafe.calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    /// Une date sans heure, posée à midi à Bruxelles : elle se relit avec le calendrier par défaut, quelle que soit la ville.
    static func date(_ key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? Cafe.calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12)) : nil
    }
    /// 0 = lundi.
    static func weekday(_ date: Date, in calendar: Calendar = Cafe.calendar) -> Int { (calendar.component(.weekday, from: date) + 5) % 7 }
    /// « dimanche 27 décembre »
    static func long(_ date: Date, in calendar: Calendar = Cafe.calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar; f.timeZone = calendar.timeZone; f.locale = Locale(identifier: "fr_BE"); f.dateFormat = "EEEE d MMMM"
        return f.string(from: date).replacingOccurrences(of: " 1 ", with: " 1er ")
    }
    /// « 20 décembre », avec l'année seulement si ce n'est pas celle de `now`.
    static func day(_ date: Date, now: Date, in calendar: Calendar = Cafe.calendar) -> String {
        let year = calendar.component(.year, from: date)
        return long(date, in: calendar).drop { $0 != " " }.dropFirst() + (year == calendar.component(.year, from: now) ? "" : " \(year)")
    }
}

extension Cafe {
    var branch: String? {
        guard let r = name.range(of: #"\(([^()]+)\)\s*$"#, options: .regularExpression) else { return nil }
        return name[r].trimmingCharacters(in: CharacterSet(charactersIn: "() ").union(.whitespaces))
    }
    var route: CafeRoute { CafeRoute(city: citySlug, slug: slug) }

    /// Créneaux du jour en minutes (au-delà de 1440 : après minuit). nil : on ne sait pas (horaires absents, annonce sans heures, férié non confirmé).
    func slots(on date: Date) -> [(Int, Int)]? {
        let day = Heure.key(date, in: calendar), special = (exceptions ?? []).filter { $0.date == day }
        if special.contains(where: { $0.unconfirmed == true }) { return nil }
        if special.contains(where: \.closed) { return [] }
        let pairs: [(String?, String?)] = special.isEmpty
            ? (hours ?? []).filter { $0.weekday == Heure.weekday(date, in: calendar) }.map { ($0.opens, $0.closes) }
            : special.map { ($0.opens, $0.closes) }
        if special.isEmpty && (hours ?? []).isEmpty { return nil }
        var out: [(Int, Int)] = []
        for (o, c) in pairs {
            guard let a = o.flatMap(Heure.minutes), let b = c.flatMap(Heure.minutes) else { return nil }
            out.append((a, b <= a ? b + 1440 : b))
        }
        return out.sorted { $0.0 < $1.0 }
    }

    /// Même lecture que statusAt (src/lib/open-status.ts), à l'heure de sa ville. Jamais « fermé » quand on ne sait pas.
    func status(at now: Date) -> OpenStatus {
        let live = liveStatus(at: now)
        guard stale == true else { return live }
        switch live.state {
        case .unsure, .tempClosed, .closedForGood: return live // aucune heure n'est annoncée
        case .open, .soon, .closed:
            var kept = live
            let rest = live.rest.map { $0.prefix(1).lowercased() + $0.dropFirst() }
            kept.saved = true; kept.lead = "Horaire enregistré\u{00A0}:"
            kept.rest = live.isOpen ? rest.map { $0.hasPrefix("jusqu") ? $0 : "ouvert " + $0 } ?? "ouvert" : rest.map { "fermé, " + $0 } ?? "fermé"
            return kept
        }
    }
    /// La minute où il ferme, comptée depuis minuit aujourd'hui (au-delà de 1440 : demain). nil : pas ouvert à cet instant, ou on ne sait pas.
    private func closing(at now: Date, min: Int, today: [(Int, Int)]?) -> Int? {
        let shifted = { (n: Int) -> [(Int, Int)] in
            (self.slots(on: calendar.date(byAdding: .day, value: n, to: now)!) ?? []).map { ($0.0 + n * 1440, $0.1 + n * 1440) }
        }
        let near: [(Int, Int)] = shifted(-1) + (today ?? []) + shifted(1)
        guard var end = near.first(where: { $0.0 <= min && min < $0.1 })?.1 else { return nil }
        for (a, b) in near where a <= end && b > end { end = b } // deux créneaux qui se touchent
        return end
    }
    /// Les vraies minutes jusqu'à une heure comptée depuis minuit aujourd'hui : la nuit du changement d'heure en a soixante de plus ou de moins.
    private func wait(until end: Int, from now: Date) -> Int {
        let day = calendar.date(byAdding: .day, value: end / 1440, to: now)!
        let at = calendar.date(bySettingHour: end % 1440 / 60, minute: end % 60, second: 0, of: day) ?? day
        return Int((at.timeIntervalSince(now) / 60).rounded(.up))
    }
    /// Les minutes qu'il reste avant la fermeture, d'après la même lecture que `status(at:)`. nil : il n'est pas ouvert (fermé, en pause, horaires
    /// inconnus) ; on ne dit alors rien du temps qu'il reste.
    func closesIn(at now: Date) -> Int? {
        guard status != "temp_closed", status != "closed" else { return nil }
        return closing(at: now, min: clock(at: now), today: slots(on: now)).map { wait(until: $0, from: now) }
    }
    private func liveStatus(at now: Date) -> OpenStatus {
        if status == "temp_closed" { return .tempClosed }
        if status == "closed" { return .closedForGood }
        let cal = calendar, min = clock(at: now)
        let day = { (n: Int) in cal.date(byAdding: .day, value: n, to: now)! }
        let today = slots(on: now)
        if let end = closing(at: now, min: min, today: today) {
            let left = wait(until: end, from: now)
            return left <= 30 && stale != true ? OpenStatus(state: .soon, lead: "Ouvert", rest: "Ferme dans \(left) min")
                : OpenStatus(state: .open, lead: "Ouvert", rest: "jusqu’à \(Heure.label(end))")
        }
        guard let today else { return .unsure }
        // Nuit d'un férié non confirmé : le créneau de la veille court peut-être encore.
        if slots(on: day(-1)) == nil, (hours ?? []).contains(where: {
            guard $0.weekday == Heure.weekday(day(-1), in: cal), let o = Heure.minutes($0.opens), let c = Heure.minutes($0.closes) else { return false }
            return c <= o && min < c
        }) { return .unsure }
        if let later = today.first(where: { $0.0 > min }) {
            return OpenStatus(state: .closed, lead: "Fermé", rest: "Rouvre à \(Heure.label(later.0))", next: wait(until: later.0, from: now))
        }
        for n in 1...7 {
            guard let s = slots(on: day(n)) else { break } // jour incertain : rien d'annoncé au-delà
            if let first = s.first {
                return OpenStatus(state: .closed, lead: "Fermé", rest: n == 1 ? "Rouvre demain à \(Heure.label(first.0))" : "Rouvre \(Heure.jours[Heure.weekday(day(n), in: cal)])", next: wait(until: n * 1440 + first.0, from: now))
            }
        }
        return OpenStatus(state: .closed, lead: "Fermé")
    }

    /// La semaine habituelle, lundi d'abord : « 8h30–18h » (tiret demi-cadratin sans espaces, comme src/lib/hours.ts), « Fermé ». Vide si on n'a aucun horaire.
    var week: [(day: String, text: String)] {
        guard let hours, !hours.isEmpty else { return [] }
        return Heure.jours.enumerated().map { i, name in
            let s = hours.filter { $0.weekday == i }.sorted { $0.opens < $1.opens }.compactMap { h in
                Heure.minutes(h.opens).flatMap { o in Heure.minutes(h.closes).map { "\(Heure.label(o))–\(Heure.label($0))" } }
            }
            return (name, s.isEmpty ? "Fermé" : s.joined(separator: ", "))
        }
    }

    /// L'horaire réel de ce jour, même lecture que l'état : un férié ou une fermeture passe avant la semaine habituelle.
    func hours(on date: Date) -> String {
        if status == "temp_closed" || status == "closed" { return "Fermé" }
        guard let slots = slots(on: date) else { return "À confirmer" }
        return slots.isEmpty ? "Fermé" : slots.map { "\(Heure.label($0.0))–\(Heure.label($0.1))" }.joined(separator: ", ")
    }

    /// Les jours relevés aux heures habituelles : ouverts, confirmés, sans note. Semaine inconnue : rien n'est habituel.
    private var usualDates: Set<String> {
        let usual = Dictionary(week.map { ($0.day, $0.text) }, uniquingKeysWith: { a, _ in a })
        return Set(Dictionary(grouping: exceptions ?? [], by: \.date).filter { date, slots in
            guard let day = Heure.date(date), !slots.contains(where: { $0.closed || $0.unconfirmed == true || $0.note?.isEmpty == false }) else { return false }
            let text = slots.sorted { ($0.opens ?? "") < ($1.opens ?? "") }
                .map { e in "\(e.opens.flatMap(Heure.minutes).map(Heure.label) ?? "?")–\(e.closes.flatMap(Heure.minutes).map(Heure.label) ?? "?")" }.joined(separator: ", ")
            return usual[Heure.jours[Heure.weekday(day)]] == text
        }.keys)
    }

    /// Jours particuliers à venir : jours fermés qui se suivent réunis (« du 25 au 31 décembre »), comme groupClosed (src/lib/hours.ts).
    /// `changed` : seulement ceux qui changent quelque chose à la semaine.
    func specialDays(from now: Date, changed: Bool = false) -> [(when: String, text: String, first: String, source: String?)] {
        let today = Heure.key(now, in: calendar)
        var out: [(first: String, last: String, text: String, source: String?)] = []
        let usual = changed ? usualDates : []
        for e in (exceptions ?? []).filter({ $0.date >= today && !usual.contains($0.date) }).sorted(by: { $0.date < $1.date }) {
            var text = "Horaires à confirmer"
            if e.unconfirmed == true { text = "Jour férié\u{00A0}: horaires à confirmer" }
            else if e.closed { text = "Fermé" }
            else if let o = e.opens.flatMap(Heure.minutes), let c = e.closes.flatMap(Heure.minutes) { text = "\(Heure.label(o))–\(Heure.label(c))" }
            if let note = e.note, !note.isEmpty { text += "\u{00A0}· \(Heure.tight(note))" }
            if let last = out.last, last.text == text, e.closed, let d = Heure.date(last.last),
               Heure.key(Cafe.calendar.date(byAdding: .day, value: 1, to: d)!) == e.date {
                out[out.count - 1].last = e.date
            } else if out.last?.last != e.date || out.last?.text != text {
                out.append((e.date, e.date, text, e.source))
            }
        }
        return out.compactMap { r in
            guard let a = Heure.date(r.first), let b = Heure.date(r.last) else { return nil }
            if r.first == r.last { return (Heure.long(a), r.text, r.first, r.source) }
            let sameMonth = r.first.prefix(7) == r.last.prefix(7)
            let one = Cafe.calendar.component(.day, from: a), start = sameMonth ? one == 1 ? "1er" : String(one) : String(Heure.long(a).drop { $0 != " " }.dropFirst())
            return ("du \(start) au \(Heure.long(b).drop { $0 != " " }.dropFirst())", r.text, r.first, r.source)
        }
    }

    /// Le prochain jour qui change vraiment quelque chose, s'il tombe dans les deux semaines : « Jeudi 1er janvier : fermé ». Il accompagne la ligne
    /// d'ouverture. Un jour relevé aux heures habituelles cacherait la fermeture d'après. Aujourd'hui « à confirmer » ou « fermé » ne se redit pas sous le même état,
    /// ni « 18h–2h » sous « Ouvert jusqu’à 2h ».
    func comingUp(from now: Date) -> String? {
        let today = Heure.key(now, in: calendar), live = status(at: now), slots = slots(on: now) ?? [], min = clock(at: now)
        let said = live.isOpen && slots.count == 1 && slots[0].0 <= min
        let days = specialDays(from: now, changed: true)
        guard let next = days.first(where: { day in
            guard day.first == today, !day.when.hasPrefix("du ") else { return true }
            return !(live.state == .unsure && day.text.hasSuffix("à confirmer")) && !(live.state == .closed && day.text.hasSuffix("ermé")) && !(said && !day.text.contains("·"))
        }), let limit = calendar.date(byAdding: .day, value: 14, to: now), next.first <= Heure.key(limit, in: calendar) else { return nil }
        let when = next.first == today && !next.when.hasPrefix("du ") ? "aujourd’hui" : next.when
        let sep = "\u{00A0}· ", same = days.filter { $0.first == next.first && $0.when == next.when }.map { $0.text.components(separatedBy: sep) } // deux services : une ligne
        let text = ([same.map { $0[0] }.joined(separator: ", ")] + same[0].dropFirst()).joined(separator: sep).replacingOccurrences(of: "Jour férié\u{00A0}: ", with: "")
        return "\(when.prefix(1).uppercased())\(when.dropFirst())\u{00A0}: \(text.prefix(1).lowercased())\(text.dropFirst().replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))" // ni « : » ni « · » en tête de ligne, et l'horaire d'un seul tenant
    }
}

/// « Y aller avec… » : les apps d'itinéraire du site (src/lib/directions.ts), en liens universels. Sans l'app, le lien s'ouvre dans Safari.
enum Directions: String, CaseIterable {
    case google, apple, waze, citymapper
    var label: String { switch self { case .google: "Google Maps"; case .apple: "Plans"; case .waze: "Waze"; case .citymapper: "Citymapper" } }
    func url(_ cafe: Cafe) -> URL {
        let at = "\(cafe.lat),\(cafe.lon)"
        let (base, query): (String, [(String, String)]) = switch self {
        case .google: ("https://www.google.com/maps/dir/", [("api", "1"), ("destination", at)])
        case .apple: ("https://maps.apple.com/", [("daddr", at), ("q", cafe.shortName)])
        case .waze: ("https://waze.com/ul", [("ll", at), ("navigate", "yes")])
        case .citymapper: ("https://citymapper.com/directions", [("endcoord", at), ("endname", cafe.shortName)])
        }
        var c = URLComponents(string: base)!
        c.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B") // « Café + Pain » : un « + » s'y lirait comme une espace
        return c.url!
    }
    /// La dernière choisie d'abord, les autres dans l'ordre du site.
    static func ordered(last: String?) -> [Directions] { allCases.filter { $0.rawValue == last } + allCases.filter { $0.rawValue != last } }
}

/// Ce que la pile de navigation retient d'une fiche : assez pour la retrouver après un passage en arrière-plan.
struct CafeRoute: Hashable, Codable { var city: String; var slug: String }

/// Une liste de résultats ouverte depuis une fiche ou l'Accueil : une envie (« Matcha »), une rubrique d'Accueil (« Pour travailler ») ou un quartier
/// (« Le Carré »). Les filtres d'Explorer n'y sont pour rien.
struct ListFilter: Hashable, Codable {
    var tag: String?
    var quartier: String?
    /// Le `slug` d'une rubrique d'Accueil (Envies.home). Facultatif : une pile enregistrée avant lui se relit.
    var envie: String?
    var title: String { quartier ?? Envies.home(envie)?.title ?? tag.flatMap(Envies.label) ?? "" }
    var filter: ExploreFilter { ExploreFilter(tags: tag.map { [$0] } ?? [], quartier: quartier, envie: envie) }
}

/// Une page du site dans la pile : un numéro, et l'adresse par où elle s'est ouverte. Où elle en est ensuite (filtre, vue) vit dans Nav.at :
/// l'identité d'un écran de la pile ne change pas pendant qu'on s'en sert.
struct WebPage: Hashable, Codable { let id: Int; let path: String }

/// Un écran de la pile native. La pile se dépile pas à pas : fiche, liste d'une envie, autre fiche, et retour dans l'ordre inverse.
enum Screen: Hashable, Codable {
    case cafe(CafeRoute)
    case list(ListFilter)
    /// Tous les cafés, avec la recherche et les filtres, un geste après l'Accueil. Une seule fois dans la pile.
    case catalogue
    /// Une page du site, écran de la pile comme un autre (V3, Nav.swift).
    case web(WebPage)
    /// Un écran natif de Moi (V3, App/Me/).
    case me(MeScreen)
    /// Un écran natif du Passeport (V3, App/Passport/).
    case passport(PassportScreen)
    /// Mes bons, et le bon à présenter (V3, App/Shop/).
    case shop(ShopScreen)
    /// Membres, classement, textes, villes, espace gérant et Gestion (V3, App/Club/, App/Reading/, App/Manage/).
    case club(ClubScreen)
    var cafe: CafeRoute? { if case .cafe(let r) = self { return r } else { return nil } }
}

/// Les écrans natifs de Moi, et l'adresse du site que chacun remplace. L'aide n'en a pas : elle rassemble plusieurs pages. Les écrans du compte
/// (App/Account/) sont des morceaux de la page des réglages.
enum MeScreen: String, Hashable, Codable, CaseIterable {
    case me = "/fr/profil/", friends = "/fr/profil/amis/", contributions = "/fr/profil/contributions/", settings = "/fr/profil/parametres/"
    case toVisit = "/fr/favorites/", woffees = "/fr/passport/portefeuille/#releve", help = "aide"
    case identity = "identite", crowns = "couronnes", blocked = "bloques", reminders = "rappels", erase = "supprimer"
}

/// Les écrans natifs du Passeport, et l'adresse du site qu'ils remplacent. Une autre ville n'en a pas. Le portefeuille est à Moi et à la Boutique ;
/// corriger un passage est une feuille (Writing).
enum PassportScreen: Hashable, Codable {
    case journal(JournalFilter), board(BoardView), month(String?), year, document, fill(String?), city(String?)

    /// nil : ce n'est pas une de ces pages. Un paramètre ou une ancre inconnus s'ignorent (`erreur`, `apres`, le suivi d'une campagne) : l'écran se relit de toute façon.
    init?(_ path: String) {
        guard let c = URLComponents(string: path) else { return nil }
        let q = Dictionary((c.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { a, _ in a }, anchor = c.fragment ?? ""
        let text = { (k: String) in q[k].flatMap { $0.isEmpty ? nil : $0 } }
        switch c.path.split(separator: "/").joined(separator: "/") {
        case "fr/passport/journal":
            self = .journal(JournalFilter(cafes: q["vue"] == "cafes", often: q["tri"] == "visites", city: text("ville"), status: text("statut"), year: text("annee"), cafe: text("cafe")))
        case "fr/passport/planche":
            self = .board(BoardView(rawValue: q["filtre"] ?? "") ?? .all)
        case "fr/passport/mois": self = .month(text("m"))
        case "fr/passport/annee": self = .year
        case "fr/passport/document": self = .document
        case "fr/passport/remplir": self = .fill(text("ville"))
        case "fr/passport" where q.isEmpty && ["journal", "historique"].contains(anchor): self = .journal(JournalFilter()) // les ancres de l'ancien passeport (passport.astro)
        case "fr/passport" where q.isEmpty && ["collection", "stickers", "planche"].contains(anchor): self = .board(.all)
        default: return nil
        }
    }
    /// Le même écran, quels que soient ses filtres.
    func same(as other: PassportScreen?) -> Bool {
        switch (self, other) { case (.journal, .journal), (.board, .board), (.month, .month), (.year, .year), (.document, .document), (.fill, .fill), (.city, .city): true; default: false }
    }
    /// Ce qui peut s'écrire sur le disque : l'écran, jamais ce que le membre y cherchait.
    var bare: PassportScreen { switch self { case .journal: .journal(JournalFilter()); case .month: .month(nil); case .fill: .fill(nil); case .city: .city(nil); case .board, .year, .document: self } }
}

/// Les dernières pages du site devenues natives, et l'adresse que chacune remplace.
enum ClubScreen: Hashable, Codable {
    case member(String), ranking(RankingFilter)
    case text(TextPage.Name, anchor: String?)
    case city(String), theme(city: String, path: String, first: [String]? = nil), openDay(city: String, day: String?)
    case owner, managed(String), claim(CafeRoute)
    case queue(QueueFilter), proposal(String), decisions

    /// Les pays du guide, lus dans la liste des cafés (`countrySlug`) : un lien reçu au lancement l'attend déjà (ExploreStore.settled).
    static var countries: Set<String> = []
    static var cities: Set<String> = []

    /// nil : ce n'est pas une de ces pages. Une ancre ne fait que placer la page. Un
    /// paramètre inconnu (suivi d'une campagne, message d'un formulaire) s'ignore.
    init?(_ path: String) {
        guard let c = URLComponents(string: path) else { return nil }
        let q = Dictionary((c.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { a, _ in a }
        let text = { (k: String) in q[k].flatMap { $0.isEmpty ? nil : $0 } }
        let p = c.path.split(separator: "/").map(String.init)
        guard p.count > 1, p[0] == "fr" else { return nil }
        if p[1] == "classement", p.count == 2 { self = .ranking(RankingFilter(month: q["periode"] == "mois", city: text("ville"))); return }
        if p[1] == "profil", p.count > 2, p[2] == "gestion" {
            switch p.dropFirst(3).joined(separator: "/") {
            case "", "contributions": self = .queue(QueueFilter(status: text("statut"), kind: text("type"), city: text("ville"), cafe: text("cafe")))
            case "historique": self = .decisions
            case let rest where rest.hasPrefix("contributions/") && p.count == 5: self = .proposal(p[4])
            default: return nil
            }
            return
        }
        if Self.countries.contains(p[1]), p.count > 2 {
            let city = p[2]
            if p.count == 5, p[3] == "cafes", p[4] == "ouverts-aujourdhui" { self = .openDay(city: city, day: text("jour")); return }
            if p.count == 3 { self = .city(city) } // filtrée : l'Accueil d'abord (SiteLink), tant que le guide n'a qu'une ville
            else if p.count == 5, ["cafes", "quartier", "selections"].contains(p[3]) { self = .theme(city: city, path: "\(p[3])/\(p[4])", first: q["dabord"].map { $0.split(separator: ",").prefix(2).map(String.init) }) } // venue de l'Accueil : ses deux adresses en tête
            else if p.count == 5, p[4] == "revendiquer" { self = .claim(CafeRoute(city: city, slug: p[3])) }
            else { return nil }
            return
        }
        switch (p[1], p.count) {
        case ("membres", 3): self = .member(p[2])
        case ("proprietaire", 2): self = .owner
        case ("proprietaire", 3): self = .managed(p[2])
        default:
            guard let page = TextPage.Name.allCases.first(where: { $0.path == p.dropFirst().joined(separator: "/") }) else { return nil }
            self = .text(page, anchor: c.fragment.flatMap { $0.isEmpty ? nil : $0 })
        }
    }
    /// Le même écran, quels que soient ses filtres.
    func same(as other: ClubScreen?) -> Bool { page == other?.page }
    /// L'écran sans ses filtres ni son ancre.
    var page: ClubScreen { switch self { case .ranking: .ranking(RankingFilter()); case .queue: .queue(QueueFilter()); case .text(let n, _): .text(n, anchor: nil); case .openDay(let c, _): .openDay(city: c, day: nil); case .theme(let c, let p, _): .theme(city: c, path: p); default: self } }
    /// Ces adresses d'abord, dans leur ordre ; le reste garde le sien. Un slug inconnu ne déplace rien.
    static func lead<S>(_ list: [S], with first: [String], slug: (S) -> String?) -> [S] {
        let head = first.compactMap { f in list.firstIndex { slug($0) == f } }
        return head.map { list[$0] } + list.indices.filter { !head.contains($0) }.map { list[$0] }
    }
}

/// Le classement : tous les temps, ce mois-ci, ou une ville ; jamais deux à la fois, comme le site.
struct RankingFilter: Hashable, Codable {
    var month = false, city: String?
    var api: String { month ? "/api/leaderboard/?periode=mois" : "/api/leaderboard/" + SiteQuery.of([("ville", city)]) }
}

/// Les filtres de la file de la Gestion, au nom des paramètres du site.
struct QueueFilter: Hashable, Codable {
    var status: String?, kind: String?, city: String?, cafe: String?
    var isEmpty: Bool { [status, kind, city, cafe].allSatisfy { $0 == nil } }
    var api: String { "/api/gestion/contributions/" + SiteQuery.of([("statut", status), ("type", kind), ("ville", city), ("cafe", cafe)]) }
}

enum SiteQuery {
    static func of(_ items: [(String, String?)]) -> String {
        var c = URLComponents(); c.queryItems = items.compactMap { k, v in v.map { URLQueryItem(name: k, value: $0) } }
        let q = (c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B") // le site lirait un « + » comme une espace
        return q.isEmpty ? "" : "?" + q
    }
}

/// Une page de texte du site (GET /api/pages/{page}.json) : une seule source, rien n'est recopié ici.
struct TextPage: Decodable, Equatable {
    enum Name: String, Codable, CaseIterable {
        case method = "methode", hours = "horaires", privacy = "confidentialite", terms = "conditions", legal = "mentions-legales"
        /// Son adresse, sans la langue.
        var path: String { self == .hours ? "methode/horaires" : rawValue }
        /// Le titre court de la barre ; celui du texte ouvre la page.
        var bar: String { switch self { case .method: "Méthode"; case .hours: "Horaires"; case .privacy: "Confidentialité"; case .terms: "Conditions"; case .legal: "Mentions légales" } }
    }
    struct Span: Decodable, Equatable { let text: String; let href: String?; let strong, em, code: Bool? }
    enum Body: Equatable { case heading([Span]), text([Span]), list([[Span]]), table(caption: String?, head: [String], rows: [[[Span]]]), consent }
    struct Block: Decodable, Equatable {
        let id: String?
        /// nil : un bloc que cette version de l'app ne connaît pas ; il se saute.
        let body: Body?
        private enum K: String, CodingKey { case type, id, spans, items, caption, head, rows }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            id = try? c.decodeIfPresent(String.self, forKey: .id)
            switch try c.decode(String.self, forKey: .type) {
            case "heading": body = .heading(try c.decode([Span].self, forKey: .spans))
            case "text": body = .text(try c.decode([Span].self, forKey: .spans))
            case "list": body = .list(try c.decode([[Span]].self, forKey: .items))
            case "table": body = .table(caption: try c.decodeIfPresent(String.self, forKey: .caption), head: try c.decodeIfPresent([String].self, forKey: .head) ?? [], rows: try c.decode([[[Span]]].self, forKey: .rows))
            case "consent": body = .consent
            default: body = nil
            }
        }
    }
    let title: String
    let updated: String?
    let blocks: [Block]
}

/// Les vues de la planche, au nom de leur filtre dans l'adresse.
enum BoardView: String, Codable { case all = "", held = "obtenus", toWin = "a-gagner" }

/// Le journal tel qu'on le regarde : la vue (passages ou cafés) et les filtres du site.
struct JournalFilter: Hashable, Codable {
    /// « Mes cafés » au lieu des passages ; `often` : les plus visités d'abord.
    var cafes = false, often = false
    var city: String?, status: String?, year: String?, cafe: String?
    var isEmpty: Bool { [city, status, year, cafe].allSatisfy { $0 == nil } }
    private var items: [(String, String?)] { [("ville", city), ("statut", status), ("annee", year)] }
    private static func query(_ items: [(String, String?)]) -> String {
        var c = URLComponents(); c.queryItems = items.compactMap { k, v in v.map { URLQueryItem(name: k, value: $0) } }
        let q = (c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B") // un curseur peut porter un « + », que le site lirait comme une espace
        return q.isEmpty ? "" : "?" + q
    }
    /// GET /api/me/journal/, une tranche. `after` se repasse tel quel.
    func api(after: String? = nil) -> String { "/api/me/journal/" + Self.query(items + [("cafeId", cafe), ("apres", after)]) }
}
/// Les écrans natifs de la Boutique, sous sa racine.
enum ShopScreen: Hashable, Codable { case bons, bon(String) }

/// Les vues de la fiche : « Infos », « Les prix », et « Journal » pour un membre connecté.
enum FicheTab: String, Codable, Equatable {
    case infos, prix, journal

    /// « Les prix » reste là sans carte relevée : la vue le dit, et le sélecteur ne change pas d'un café à l'autre. Fermé pour de bon : plus de prix,
    /// mais les passages d'un membre restent les siens.
    static func available(closed: Bool, signedIn: Bool) -> [FicheTab] { [.infos] + (closed ? [] : [.prix]) + (signedIn ? [.journal] : []) }
    /// « Au menu » quand aucun prix n'est connu, comme le site.
    func label(priced: Bool) -> String { self == .infos ? "Infos" : self == .journal ? "Journal" : priced ? "Les prix" : "Au menu" }
}

/// Ce que fait le tampon central de la barre : sur une fiche, le tampon de ce café ; ailleurs, ou si le café est fermé pour de bon,
/// le sélecteur général « Où es-tu ? ».
enum StampTarget: Equatable {
    case cafe(CafeRoute)
    case picker
    static func resolve(top: Screen?, status: (CafeRoute) -> String?) -> StampTarget {
        guard let route = top?.cafe, let state = status(route), state != "closed" else { return .picker }
        return .cafe(route)
    }
}

/// Combien sont ouverts, partout où l'app le compte. `saved` : la liste vient du téléphone, le présent ne s'affirme pas et rien ne se compte.
enum Opens {
    static func chip(_ n: Int, saved: Bool) -> String { saved ? "Ouverts selon l’horaire" : n == 0 ? "Ouverts maintenant" : "Ouverts maintenant · \(n)" }
    static func spoken(_ n: Int, saved: Bool) -> String { saved ? "Ouverts selon l’horaire enregistré" : "Ouverts maintenant, \(n) \(n < 2 ? "café" : "cafés")" }
    /// « 6 cafés, 5 ouverts »
    static func among(_ all: Int, _ n: Int, saved: Bool) -> String { (all == 1 ? "1 café" : "\(all) cafés") + (saved || n == 0 ? "" : n == 1 ? ", 1 ouvert" : ", \(n) ouverts") }
}

enum Envies {
    /// Ordre et libellés de FILTER_TAGS et attrLabel (src/domain/cafes.ts, src/lib/explore-filters.ts). Un tag inconnu s'affiche tel quel.
    static let all: [(tag: String, label: String)] = [
        ("specialty", "Café de spécialité"), ("torrefaction", "Torréfie sur place"), ("matcha", "Matcha"), ("brunch", "Brunch"), ("patisserie", "Pâtisserie"),
        ("terrasse", "Terrasse"), ("teletravail", "Wi-Fi annoncé"), ("filtre", "Café filtre"), ("chiens", "Chiens admis"),
    ]
    /// nil : une envie que cette version de l'app ne connaît pas. Elle ne s'affiche pas en identifiant brut.
    static func label(_ tag: String) -> String? { (all + asked).first { $0.tag == tag }?.label }
    /// Ce qui se demande sans être un trait du café : son jour (`tag=` du site), et le passeport de qui regarde (`nonvisites=1`).
    static let asked: [(tag: String, label: String)] = [("ouvert", "Ouverts aujourd’hui"), ("demain", "Ouverts demain"), (unvisited, "Pas encore visités")]
    static let unvisited = "nonvisites"
    fileprivate static func holds(_ tag: String, _ cafe: Cafe, now: Date) -> Bool {
        // Ouvre-t-il ce jour-là, pour sûr ? Un férié sans annonce ne compte pas (opensOn, src/lib/open-status.ts).
        let opens = { (n: Int) in cafe.status == "published" && cafe.slots(on: cafe.calendar.date(byAdding: .day, value: n, to: now)!)?.isEmpty == false }
        return switch tag { case "ouvert": opens(0); case "demain": opens(1); case unvisited: cafe.unvisited == true; default: cafe.tags?.contains(tag) == true }
    }
    /// Une rubrique d'Accueil, « Selon l'envie » : ENVIES et inEnvie du site (src/domain/cafes.ts).
    struct Home: Hashable, Identifiable {
        let slug, tag, title: String
        var id: String { slug }
        /// « Pour travailler » est plus large que le filtre « Wi-Fi annoncé » : le Wi-Fi, ou un lieu qui se présente comme un endroit où travailler.
        func holds(_ cafe: Cafe) -> Bool { cafe.tags?.contains(tag) == true || (slug == "travailler" && cafe.specialties?.contains("télétravail") == true) }
    }
    static let home = [
        Home(slug: "torrefie-sur-place", tag: "torrefaction", title: "Torréfié sur place"), Home(slug: "specialite", tag: "specialty", title: "Pour le café de spécialité"),
        Home(slug: "brunch", tag: "brunch", title: "Pour un brunch"), Home(slug: "matcha", tag: "matcha", title: "Matcha & co"),
        Home(slug: "terrasse", tag: "terrasse", title: "Avec une terrasse"), Home(slug: "travailler", tag: "teletravail", title: "Pour travailler"),
    ]
    static func home(_ slug: String?) -> Home? { home.first { $0.slug == slug } }
    /// Les rubriques à montrer et leur compte. Sous trois cafés, ce n'est pas une vraie sélection (MIN_ENVIE).
    static func home(in cafes: [Cafe]) -> [(envie: Home, count: Int)] {
        home.map { envie in (envie, cafes.filter(envie.holds).count) }.filter { $0.count >= 3 }
    }
    /// Les envies que cette liste permet vraiment de filtrer, dans l'ordre du site.
    static func available(in cafes: [Cafe]) -> [String] {
        let present = Set(cafes.flatMap { $0.tags ?? [] })
        return all.map(\.tag).filter(present.contains)
    }
}

/// Les tris d'Explorer, ceux du site (`?tri=`), et « Les plus proches ». Sans choix, le magazine par quartier.
enum Tri: String, Codable, CaseIterable, Identifiable {
    case mine = "moi", likes, visites, near = "proches", name = "nom"
    var id: String { rawValue }
    var label: String {
        switch self { case .mine: "Mes plus visités"; case .likes: "Les plus aimés"; case .visites: "Les plus visités"; case .near: "Les plus proches"; case .name: "Nom, de A à Z" }
    }
    /// À égalité, l'ordre alphabétique. `mine` : les passages du membre par café ; `meters` nil : distance inconnue, à la fin.
    func sorted(_ cafes: [Cafe], mine: [String: Int], meters: (Cafe) -> Double?) -> [Cafe] {
        func key(_ cafe: Cafe) -> Double {
            switch self {
            case .mine: -Double(mine[cafe.id] ?? 0)
            case .likes: -Double(cafe.likes)
            case .visites: -Double(cafe.visites)
            case .near: meters(cafe) ?? .infinity
            case .name: 0
            }
        }
        return cafes.map { ($0, key($0), ExploreFilter.fold($0.name)) }.sorted { ($0.1, $0.2, $0.0.id) < ($1.1, $1.2, $1.0.id) }.map(\.0)
    }
}

struct ExploreFilter: Equatable, Codable {
    var query = ""
    var tags: Set<String> = []
    var openNow = false
    /// Un seul quartier à la fois, combinable avec les envies.
    var quartier: String?
    /// La rubrique d'une liste (ListFilter.envie). Les filtres d'Explorer ne la posent jamais.
    var envie: String?
    /// L'ordre demandé dans Explorer. nil : par quartier, ou les cafés ouverts d'abord. Ce n'est pas un filtre : il n'en retire aucun.
    var tri: Tri?
    /// Ce que la feuille « Filtres » contient d'actif ; la recherche se voit déjà dans son champ.
    var active: Int { tags.count + (quartier == nil ? 0 : 1) + (openNow ? 1 : 0) }
    var isEmpty: Bool { query.trimmingCharacters(in: .whitespaces).isEmpty && tags.isEmpty && !openNow && quartier == nil && envie == nil }

    /// Sur le disque, rien de ce qui tient au passeport du membre.
    var saved: ExploreFilter { var f = self; f.tags.remove(Envies.unvisited); if f.tri == .mine || f.tri == .near { f.tri = nil }; return f }

    /// Les quartiers de la liste, du plus fourni au moins fourni, puis par nom.
    static func quartiers(in cafes: [Cafe]) -> [String] {
        let count = Dictionary(grouping: cafes.compactMap(\.quartier).filter { !$0.isEmpty }) { $0 }.mapValues(\.count)
        return count.keys.sorted { (count[$0]!, $1) > (count[$1]!, $0) }
    }

    static func fold(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr")).lowercased() }

    /// Toutes les envies cochées à la fois ; la recherche lit le nom, l'adresse, le quartier et les envies.
    func apply(to cafes: [Cafe], now: Date) -> [Cafe] {
        let words = Self.fold(query).split(separator: " "), home = Envies.home(envie)
        return cafes.filter { cafe in
            if let home, !home.holds(cafe) { return false }
            guard tags.allSatisfy({ Envies.holds($0, cafe, now: now) }), quartier == nil || cafe.quartier == quartier else { return false }
            if openNow && !cafe.status(at: now).isOpen { return false }
            if words.isEmpty { return true }
            let hay = Self.fold(([cafe.name, cafe.address, cafe.quartier ?? "", cafe.postalCode ?? ""] + (cafe.tags ?? []).compactMap(Envies.label)).joined(separator: " "))
            return words.allSatisfy { hay.contains($0) }
        }
    }
}

/// Un lien du site, lu par l'app : Explorer, la Carte et les fiches s'ouvrent en natif, le reste va à la webview.
enum SiteLink: Equatable {
    /// Ce que l'adresse demandait et qu'Accueil ou la Carte ne savent pas faire : on le dit, plutôt que d'ouvrir le site.
    static func unserved(_ url: URL) -> String? {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if items.contains(where: { $0.name == "tag" && $0.value != "maintenant" && Envies.label($0.value ?? "") == nil }) { return "Un filtre de ce lien n’existe pas encore dans l’app\u{00A0}: il n’est pas appliqué." }
        return nil
    }

    case explore(ExploreFilter?)
    case map(ExploreFilter?)
    case cafe(CafeRoute)
    case web

    init(_ url: URL) {
        self = .web
        guard url.scheme == "https", url.host == Site.base.host else { return }
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.first == "fr" else { return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        // Une ville filtrée est l'Accueil filtré. shortcut: Accueil montre toute la liste, donc seulement tant que le guide n'a qu'une ville ; ensuite, son guide.
        let city = parts.count == 3 && ClubScreen.countries.contains(parts[1]) && ClubScreen.cities == [parts[2]] && items.contains { ["tag", "q", "nonvisites"].contains($0.name) }
        guard city || url.fragment == nil else { return } // « #toutes » : la liste d'une ville
        if city || parts.count == 2 && (parts[1] == "explore" || parts[1] == "carte") {
            // Le suivi d'une campagne s'ignore.
            let known = items.filter { ["tag", "q", "nonvisites"].contains($0.name) }
            var f = ExploreFilter()
            f.tags = Set(items.filter { $0.name == "tag" }.compactMap(\.value))
            f.openNow = f.tags.remove("maintenant") != nil
            f.tags = f.tags.filter { Envies.label($0) != nil && $0 != Envies.unvisited } // une envie que l'app ne connaît pas viderait la liste : `unserved` le dit
            if items.contains(where: { $0.name == Envies.unvisited && $0.value == "1" }) { f.tags.insert(Envies.unvisited) }
            // Le site écrit ses liens comme un formulaire (URLSearchParams) : « ?q=Le+Carré », où « + » vaut une espace. Lu tel quel, le quartier ne trouvait rien.
            f.query = (items.first { $0.name == "q" }?.value ?? "").replacingOccurrences(of: "+", with: " ")
            if parts[1] != "carte" { f.tri = items.first { $0.name == "tri" }?.value.flatMap(Tri.init) }
            self = parts[1] == "carte" ? .map(known.isEmpty ? nil : f) : .explore(known.isEmpty && f.tri == nil ? nil : f)
        } else if parts.count == 4, items.isEmpty, ClubScreen.countries.isEmpty || ClubScreen.countries.contains(parts[1]) {
            self = .cafe(CafeRoute(city: parts[2], slug: parts[3])) // à confirmer contre la liste : d'autres pages ont cette forme
        }
    }
}

/// GET /api/cafes/{ville}/{café}.json. Tout est optionnel hors identité ; un champ mal formé est ignoré, pas la fiche.
struct CafeDetail: Decodable {
    var v: Int?
    var generatedAt: Date?
    var cafe: Body

    struct Tag: Decodable, Equatable { var tag: String?; var label: String? }
    struct Sticker: Decodable { var url: String? }
    struct Open: Decodable { var state: String?; var lead: String?; var rest: String? }
    struct Links: Decodable { var website: String?; var instagram: String?; var facebook: String?; var phone: String? }
    struct Distinction: Decodable { var kind: String?; var label: String }
    /// Une adresse de la même maison : un café à part entière.
    struct Address: Decodable { var id: String, slug: String, citySlug: String, label: String; var detail: String?; var current: Bool? }
    struct Source: Decodable { var url: String? }
    struct Regular: Decodable { var rank: Int?; var handle: String; var url: String?; var days: Int }
    struct Regulars: Decodable { var crown: Regular?; var rows: [Regular]? }
    struct Liked: Decodable { var tag: String; var label: String; var count: Int }
    struct Review: Decodable, Equatable { var id: String, author: String; var url: String?; var body: String?; var createdAt: String?; var tags: [Tag]?; var reply: String? }
    struct Reviews: Decodable { var liked: [Liked]?; var items: [Review]? }
    /// Un café voisin (`meters`) ou du même esprit (`common`) : photo et horaires se lisent dans la liste, par `id`.
    struct Near: Decodable { var id: String; var meters: Double?; var common: String? }
    struct Menu: Decodable {
        var priced: Bool?
        /// Prix relevés sur une carte de livraison : à dire.
        var delivery: Bool?
        var sections: [Section]?
        struct Section: Decodable { var name: String?; var detail: String?; var items: [Item]? }
        struct Item: Decodable {
            var name: String?
            /// « 230 ml »
            var note: String?
            /// Déjà formaté : « 2,80 € ».
            var price: String?
            private enum K: String, CodingKey { case name, note, price }
            init(from d: Decoder) throws {
                let c = try d.container(keyedBy: K.self)
                name = try? c.decodeIfPresent(String.self, forKey: .name)
                note = (try? c.decodeIfPresent(String.self, forKey: .note)).flatMap { $0.isEmpty ? nil : $0 }
                if let n = try? c.decodeIfPresent(Double.self, forKey: .price) { price = Prix.label(n) }
                else { price = (try? c.decodeIfPresent(String.self, forKey: .price)).flatMap { $0.isEmpty ? nil : $0 } }
            }
        }
    }

    struct Body: Decodable {
        var id: String, slug: String, name: String
        var shortName, branch, address, postalCode, cityName, citySlug, countrySlug, quartier, status, description, priceNote, hoursVerifiedAt, url, timezone: String?
        var lat, lon: Double?
        var toConfirm: Bool?
        var tags: [Tag]?
        var specialties: [String]?
        var photos: [Cafe.Photo]?
        var sticker: Sticker?
        var hours: [Cafe.Hours]?
        var exceptions: [Cafe.Exception]?
        var open: Open?
        var menu: Menu?
        var links: Links?
        var distinctions: [Distinction]?
        var addresses: [Address]?
        var hoursSource: Source?
        var regulars: Regulars?
        var reviews: Reviews?
        var nearby: [Near]?
        var sameSpirit: [Near]?

        private enum K: String, CodingKey {
            case id, slug, name, shortName, branch, address, postalCode, cityName, citySlug, countrySlug, quartier, status, description, priceNote, hoursVerifiedAt, url
            case lat, lon, toConfirm, tags, specialties, photos, sticker, hours, exceptions, open, menu, links
            case distinctions, addresses, hoursSource, regulars, reviews, nearby, sameSpirit, timezone
        }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            func opt<T: Decodable>(_ k: K) -> T? { (try? c.decodeIfPresent(T.self, forKey: k)) ?? nil }
            id = try c.decode(String.self, forKey: .id); slug = try c.decode(String.self, forKey: .slug); name = try c.decode(String.self, forKey: .name)
            shortName = opt(.shortName); branch = opt(.branch); address = opt(.address); postalCode = opt(.postalCode); cityName = opt(.cityName)
            citySlug = opt(.citySlug); countrySlug = opt(.countrySlug); quartier = opt(.quartier); status = opt(.status); description = opt(.description).map(Heure.tight)
            priceNote = opt(.priceNote).map(Heure.tight); hoursVerifiedAt = opt(.hoursVerifiedAt); url = opt(.url); lat = opt(.lat); lon = opt(.lon); toConfirm = opt(.toConfirm)
            tags = opt(.tags); specialties = opt(.specialties); photos = opt(.photos); sticker = opt(.sticker); hours = opt(.hours); exceptions = opt(.exceptions)
            open = opt(.open); menu = opt(.menu); links = opt(.links)
            distinctions = opt(.distinctions); addresses = opt(.addresses); hoursSource = opt(.hoursSource); regulars = opt(.regulars)
            reviews = opt(.reviews); nearby = opt(.nearby); sameSpirit = opt(.sameSpirit); timezone = opt(.timezone)
        }
    }

    private enum K: String, CodingKey { case v, generatedAt, cafe }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        v = try? c.decodeIfPresent(Int.self, forKey: .v)
        cafe = try c.decode(Body.self, forKey: .cafe)
        if let s = try? c.decodeIfPresent(String.self, forKey: .generatedAt) {
            let f = ISO8601DateFormatter()
            generatedAt = f.date(from: s) ?? { f.formatOptions.insert(.withFractionalSeconds); return f.date(from: s) }()
        }
    }

    /// L'état d'ouverture tel que le serveur le donne : lui connaît les jours fériés. Sans `open` lisible : « Horaires à confirmer ».
    var serverStatus: OpenStatus {
        guard let o = cafe.open, let lead = o.lead, !lead.isEmpty else { return .unsure }
        return OpenStatus(state: o.state.flatMap(OpenStatus.State.init) ?? .unsure, lead: lead, rest: o.rest.map(Heure.tight))
    }

    /// Plus de deux minutes : « Ferme dans 12 min » ne tient plus, la fiche recharge.
    func isStale(at now: Date) -> Bool { generatedAt.map { now.timeIntervalSince($0) > 120 } ?? true }

    /// Le dessin du café partenaire, un PNG relatif au site.
    var stickerURL: URL? { Site.media(cafe.sticker?.url) }
}

enum Phone {
    /// « +3242230232 » devient « +32 4 223 02 32 » ; un mobile, « +32 470 12 34 56 ». Autre forme : telle quelle.
    static func label(_ raw: String) -> String {
        let digits = raw.filter(\.isNumber)
        guard raw.hasPrefix("+32"), digits.count == 10 || digits.count == 11 else { return raw }
        let rest = Array(digits.dropFirst(2)), sizes = rest.count == 9 ? [3, 2, 2, 2] : [1, 3, 2, 2]
        var i = 0, groups: [String] = []
        for n in sizes { groups.append(String(rest[i..<i + n])); i += n }
        return "+32 " + groups.joined(separator: " ")
    }
}

enum Prix {
    /// « 3,50 € »
    static func label(_ euros: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency; f.currencyCode = "EUR"; f.locale = Locale(identifier: "fr_BE")
        return f.string(from: euros as NSNumber) ?? "\(euros) €"
    }
}

extension CafeDetail.Body {
    /// « On y trouve » : les spécialités, sans redire un attribut déjà en pastille (« matcha » sous « Matcha »), ni deux fois la même.
    var found: [String] {
        var seen = Set((tags ?? []).compactMap { $0.label ?? $0.tag.flatMap(Envies.label) }.map(ExploreFilter.fold))
        return (specialties ?? []).filter { seen.insert(ExploreFilter.fold($0)).inserted }
    }

    /// Un café absent de la liste (fermé pour de bon, lien ancien) : la fiche tient avec le détail seul, s'il dit où il est.
    var standalone: Cafe? {
        guard let address, let lat, let lon, let citySlug, let countrySlug else { return nil }
        return Cafe(id: id, status: status ?? "published", slug: slug, name: name, address: address, lat: lat, lon: lon, citySlug: citySlug, countrySlug: countrySlug,
                    hours: hours, exceptions: exceptions, postalCode: postalCode, cityName: cityName, quartier: quartier, tags: tags?.compactMap(\.tag), photo: photos?.first, timezone: timezone)
    }
}

extension Cafe {
    /// La fiche avec les horaires du détail quand il est arrivé : mêmes règles d'ouverture, données plus fraîches.
    func merged(with d: CafeDetail.Body?) -> Cafe {
        guard let d else { return self }
        // Le détail ne connaît pas les fériés sans annonce, la liste si : ils restent, sauf si le détail dit ce jour-là.
        let sure = d.exceptions.map { sure in sure + (exceptions ?? []).filter { e in e.unconfirmed == true && !sure.contains { $0.date == e.date } } }
        return Cafe(id: id, status: d.status ?? status, slug: slug, name: d.name, address: d.address ?? address, lat: d.lat ?? lat, lon: d.lon ?? lon,
                    citySlug: citySlug, countrySlug: countrySlug, hours: d.hours ?? hours, exceptions: sure ?? exceptions,
                    postalCode: d.postalCode ?? postalCode, cityName: d.cityName ?? cityName, quartier: d.quartier ?? quartier,
                    tags: d.tags?.compactMap(\.tag) ?? tags, photo: photo, badges: badges, specialties: specialties, timezone: d.timezone ?? timezone)
    }
}

/// Le grain : la barre basse se replie en grain quand on descend et se rouvre quand on remonte. Mêmes seuils que le site
/// (src/components/TabBar.astro) : toujours ouverte dans les 80 premiers points, repliée après 40 points de descente franche,
/// rouverte dès 12 points de remontée.
struct Grain: Equatable {
    private(set) var collapsed = false
    private var turn = 0.0, last = 0.0
    private var started = false

    /// `y` : défilement ; `end` : défilement maximal (le rebond ne compte pas). `held` : rien ne se replie pendant une saisie.
    mutating func scrolled(to offset: Double, end: Double, held: Bool = false) {
        let y = min(max(0, offset), max(0, end))
        // Première mesure d'un écran : on part d'où il est. Le site compense aussi un contenu ajouté ; ici une liste qui grandit ne déplace rien,
        // et sa hauteur estimée bouge à chaque ligne créée : s'y fier empêcherait tout repli.
        if !started { started = true; turn = y; last = y }
        if (y - last) * (last - turn) < 0 { turn = last }
        last = y
        // Replié à 80 points du haut, rouvert à 40 : autour d'un seuil unique, un petit va-et-vient ferait clignoter la barre.
        if y < 40 || y - turn < -12 { collapsed = false } else if y >= 80, y - turn > 40, !held { collapsed = true }
    }

    /// Nouvel écran, ou grain touché : la barre est ouverte.
    mutating func open() { started = false; collapsed = false }
}

/// Où en est la barre, de ses onglets (0) au grain (1), et ce que chaque pièce en fait. Le grain se range au bout droit de la capsule
/// (`DockMetrics.shut`), plus au milieu : la fenêtre de `close` est aussi celle de ce trajet. Tout se lit dans `p`, à l'aller comme au retour : interrompue,
/// la transformation repart de l'image affichée. Fenêtres de specs/barre-chrome.md, les mêmes que la maquette.
struct Fold: Equatable {
    let p: Double
    private func span(_ a: Double, _ b: Double) -> Double { min(1, max(0, (p - a) / (b - a))) }
    /// Les mots et les pictos descendent, coupés par le bord de la capsule.
    var drop: Double { span(0.02, 0.22) }
    /// Dans la pastille : l'onglet sort par le haut, le grain entre par le bas.
    var out: Double { span(0, 0.2) }
    var into: Double { span(0.05, 0.26) }
    /// La capsule se referme vers son bout droit, qui ne bouge pas ; la pastille et le tampon la suivent, et le grain roule.
    var close: Double { span(0.08, 1) }
    /// Le tampon rentre dans la barre.
    var dive: Double { span(0, 0.6) }
    /// La barre est presque rouverte : le tampon et l'onglet du bout droit, découverts, se touchent. Avant, le second coup d'un doigt trop vif sur
    /// le grain les aurait pris. C'est aussi l'échange des calques : la pastille passe au-dessus du tampon quand il est faux, avant qu'ils ne se touchent.
    var open: Bool { p < 0.15 }

}

/// Les cotes de la barre selon l'écran, en points, sans interface. Les abscisses partent du milieu de la barre ; les ordonnées, du milieu de la
/// capsule ouverte, vers le bas. Le pied de la capsule ne bouge jamais, son bout droit non plus.
///
/// Le grain replié (décision du 29/12/2026, revue artistique) : au bout droit de la capsule, sur son pied, à 12 du bord comme elle. Au milieu de
/// l'écran, il cachait une légende ou un titre au milieu de la colonne ; à droite, il est là où finissent les lignes alignées à gauche, et où le
/// pouce le trouve. Rien d'autre ne change : même sol, même taille, même trajet lu dans `p`.
///
/// Le dessin (décision du 29/12/2026) : quatre mots en Cobalt sur le papier, une petite pastille Cobalt autour du seul picto de l'onglet ouvert, le
/// tampon Miel au milieu. Autour du tampon, les cases gardent la marge qu'elles ont au bout de la capsule : d'un picto au bord, d'un picto au tampon,
/// la même distance.
struct DockMetrics: Equatable {
    static let side: CGFloat = 12, height: CGFloat = 60, inset: CGFloat = 6, gap: CGFloat = 6, grain: CGFloat = 48, rise: CGFloat = 10, sole: CGFloat = 3, cut: CGFloat = 3
    /// La pastille posée sur un onglet : elle n'entoure que le picto, 3 points au-dessus et dessous. Son milieu, et celui des pictos, est `lift` au-dessus
    /// de celui de la capsule : son sommet reste à `inset` du bord.
    static let lift: CGFloat = 9
    /// `width` : la largeur de la capsule, et celle que prennent les actions d'un écran de décision.
    let width, stamp, cell, foot: CGFloat
    /// La pastille au repos. Sur un écran de 320, elle ne déborde pas de sa case.
    var rest: CGSize { CGSize(width: min(cell, 46), height: 30) }

    /// `home` : l'iPhone a un indicateur d'accueil.
    init(screen: CGFloat, home: Bool) {
        width = max(0, min(416, screen - Self.side * 2))
        stamp = screen < 340 ? 48 : 56
        cell = max(0, (width - Self.inset * 2 - stamp - Self.gap * 2) / 4)
        foot = home ? 22 : 12
    }
    /// Le milieu du grain replié, depuis le milieu de la barre : son bord droit est celui de la capsule ouverte.
    var shut: CGFloat { max(0, (width - Self.grain) / 2) }
    /// Ce dont le grain replié monte pour ne toucher aucune commande : au plus près d’où il est, et jamais plus de `most`. `now` : où il est ;
    /// tant que rien ne l’y gêne, il y reste, un bouton qui se promène ne se retrouve pas. Nulle part de libre : il rentre.
    func aside(in screen: CGRect, commands: [CGRect], now: CGFloat = 0, most: CGFloat = 140) -> CGFloat {
        let home = CGRect(x: screen.midX + shut - Self.grain / 2, y: screen.maxY - foot - Self.grain, width: Self.grain, height: Self.grain).insetBy(dx: -Self.cut, dy: -Self.cut)
        return ([now] + ([0] + commands.map { home.maxY - $0.minY + 4 }).filter { (0...most).contains($0) }.sorted { (abs($0 - now), $0) < (abs($1 - now), $1) })
            .first { up in !commands.contains { $0.intersects(home.offsetBy(dx: 0, dy: -up)) } } ?? 0
    }
    /// La réserve en fin de page, au-dessus de la zone sûre. Constante : le repli n'y change rien.
    func room(safeBottom: CGFloat) -> CGFloat { max(0, foot + Self.height + 20 - safeBottom) }
    /// Du bord bas de l'écran au sommet de la barre ouverte : le haut du tampon, marge de vinyle comprise. Ce qui tient au-dessus se lit en entier.
    /// La réserve de fin de page (`room`) passe toujours plus haut : un écran composé dans sa zone sûre ne met rien sous le tampon.
    var crest: CGFloat { foot + Self.height / 2 + Self.rise + stamp / 2 + Self.cut }

    /// Le milieu d'une place : 0 Accueil, 1 Carte, 2 sous le tampon, 3 Passeport, 4 Boutique. Entre deux places, en ligne droite.
    func x(slot: Double) -> CGFloat {
        let edge = width / 2 - Self.inset, mids = [cell / 2 - edge, cell * 1.5 - edge, 0, edge - cell * 1.5, edge - cell / 2]
        let i = min(3, max(0, Int(slot.rounded(.down))))
        return mids[i] + (mids[i + 1] - mids[i]) * CGFloat(slot - Double(i))
    }
    /// La place sous un doigt, entre 0 et 4.
    private func slot(at x: CGFloat) -> Double {
        let i = (0..<3).first { x < self.x(slot: Double($0 + 1)) } ?? 3, a = self.x(slot: Double(i)), b = self.x(slot: Double(i + 1))
        return b > a ? min(4, max(0, Double(i) + Double((x - a) / (b - a)))) : 0
    }
    /// La place la plus proche. 2 : le doigt est sur le tampon, le lâcher là n'ouvre rien.
    func nearest(to x: CGFloat) -> Int { Int(slot(at: x).rounded()) }
    /// Où va la pastille sous le doigt : aimantée à la place la plus proche, elle ne penche que d'un cinquième vers lui.
    func under(_ x: CGFloat) -> Double { let p = slot(at: x), n = p.rounded(); return n + (p - n) * 0.2 }
    /// L'étirement de la pastille en route : fonction de la place seule, donc nul sur chaque onglet et sans saut si l'on change d'avis.
    static func pull(_ slot: Double) -> CGFloat { let s = sin(.pi * (slot - slot.rounded(.down))); return CGFloat(0.24 * s * s) }

    /// Une image du trajet.
    struct Pose: Equatable {
        /// La capsule, et ce dont son milieu est sous celui de la capsule ouverte : le grain garde le même sol. `shift` : ce dont son milieu est à
        /// droite de celui de la barre ; son bout droit ne bouge pas. Le tampon, qui rentre dedans, a le même milieu.
        var bar: CGSize, sink: CGFloat, shift: CGFloat = 0
        /// La pastille : son milieu (depuis celui de la barre, pas de la capsule), sa taille, et l'angle du grain, en radians. Il roule sans
        /// glisser, et arrive debout.
        var pillX: CGFloat, pillY: CGFloat = 0, pill: CGSize, roll: Double
        /// Le tampon : son échelle, son milieu, et la semelle qui dépasse dessous.
        var stamp: CGFloat, stampY: CGFloat, sole: CGFloat
    }
    /// `press` : de 0 à 1, le tampon sous le doigt.
    func pose(_ fold: Fold, slot: Double, press: Double = 0) -> Pose {
        let k = CGFloat(fold.close), dive = CGFloat(fold.dive), press = CGFloat(press), pull = Self.pull(slot)
        let to = { (a: CGFloat, b: CGFloat) in a + (b - a) * k }
        let high = to(Self.height, Self.grain), sink = (Self.height - high) / 2, shift = shut * k, mid = x(slot: slot) * (1 - k) + shift
        return Pose(bar: CGSize(width: to(width, Self.grain), height: high), sink: sink, shift: shift,
                    // Elle descend au milieu avec les pictos qui se recentrent, sans changer de taille, puis grandit jusqu'au grain.
                    pillX: mid, pillY: -Self.lift * CGFloat(1 - fold.drop),
                    pill: CGSize(width: to(rest.width * (1 + pull), Self.grain), height: to(rest.height, Self.grain) * (1 - pull / 3)), roll: Double((mid - shut) / (Self.grain / 2)),
                    stamp: 1 - (1 - (Self.grain - 4) / stamp) * dive, stampY: sink - Self.rise * (1 - dive) + 2 * press, sole: Self.sole * (1 - dive) * (1 - press * 0.67))
    }
}

/// Qui occupe la barre d'un onglet, écran par écran. Le dernier arrivé se voit ; il s'en va, celui d'avant revient. Pendant un geste de retour annulé,
/// iOS annonce l'écran du dessous puis son départ : par identifiant, rien ne se perd.
struct Seats<Tab: Hashable, Item> {
    private var rows: [Tab: [(id: AnyHashable, item: Item)]] = [:]
    func top(_ tab: Tab) -> Item? { rows[tab]?.last?.item }
    /// Déjà assis : il garde sa place.
    mutating func set(_ item: Item, _ tab: Tab, _ id: AnyHashable) {
        if let i = rows[tab]?.firstIndex(where: { $0.id == id }) { rows[tab]![i].item = item } else { rows[tab, default: []].append((id, item)) }
    }
    mutating func clear(_ tab: Tab, _ id: AnyHashable) { rows[tab]?.removeAll { $0.id == id } }
}

/// Comment une adresse arrive à la webview, et quand on la rejoue.
enum WebRetry {
    enum Delivery: Equatable { case bridge, load }

    /// Par le pont (appUrlOpen : le routeur du site change d'écran sans recharger, et Capacitor retient l'adresse tant que le site n'écoute
    /// pas) ou par un chargement complet. Un lien du système passe par le pont tant que la webview est en premier chargement ou sur le site ;
    /// si elle est ailleurs (page hors ligne), le pont ne livrerait rien maintenant et rejouerait l'adresse plus tard : on la charge.
    /// Une navigation de l'app ne passe par le pont que si le site est chargé et au repos.
    static func delivery(fromSystem: Bool, current: URL?, loading: Bool, loadedOnce: Bool, site: String?) -> Delivery {
        let onSite = current?.host == site
        if fromSystem { return !loadedOnce || onSite ? .bridge : .load }
        return onSite && !loading ? .bridge : .load
    }

    /// Rattrapage à 2,5 s : on ne recharge l'adresse que si la webview n'a pas bougé du tout depuis la demande et ne charge rien. Une adresse
    /// qui redirige (connexion, lien magique à usage unique) a bougé : la rejouer présenterait son jeton deux fois. Jamais sous `/api/`, et
    /// jamais pour un lien du système : le pont l'a reçu, rien ne prouve qu'il ne l'a pas livré (site lent).
    static func shouldReload(target: URL, before: URL?, now: URL?, loading: Bool, fromSystem: Bool) -> Bool {
        !fromSystem && !loading && now == before && now != target && !target.path.hasPrefix("/api/")
    }

    /// Connexion ouverte depuis une fiche (signet d'un invité) : ce que veut dire chaque adresse où passe la webview.
    enum SignIn: Equatable { case stay, backToFiche, release }
    static func signIn(path: String, cafePath: String, isBack: Bool) -> SignIn {
        let trim = { (p: String) in p.hasSuffix("/") ? String(p.dropLast()) : p }
        let here = trim(path)
        if here == trim(cafePath) || isBack { return .backToFiche } // connecté, le site revient au café ; ou retour explicite à la page d'avant
        if here == "/fr/connexion" || path.hasPrefix("/api/auth/") { return .stay }
        return .release // l'invité renonce et navigue dans le site : on ne le ramène pas d'un coup à la fiche
    }
}

/// Ce que le site dit d'un café pour la personne qui regarde : cœurs, le sien, et « À visiter » si elle est connectée.
/// Lu de GET /api/likes/?ids= et GET /api/favorites/?ids= ; ce qui manque reste nil, rien n'est présumé.
struct MemberState: Equatable {
    var likes: Int?
    var liked: Bool?
    /// nil : la route n'a pas répondu (pas encore déployée, panne). Faux : invité.
    var signedIn: Bool?
    var favorite: Bool?

    init(cafeId id: String, likes: [String: Any]?, favorites: [String: Any]?) {
        if let likes {
            self.likes = (likes["counts"] as? [String: Any])?[id] as? Int ?? 0
            liked = (likes["liked"] as? [String])?.contains(id) ?? false
        }
        if let favorites, let on = favorites["signedIn"] as? Bool {
            signedIn = on
            favorite = on ? (favorites["favorites"] as? [String])?.contains(id) ?? false : nil
        }
    }

    /// Toucher le cœur ou le signet. Les routes du site sont des bascules : sans connaître l'état, on retirerait ce qu'on voulait ajouter.
    /// État inconnu : on le relit d'abord (`read`), et s'il reste inconnu on ne fait rien et on le dit.
    enum Tap: Equatable { case signIn, toggle, read }
    static func bookmarkTap(signedIn: Bool?, favorite: Bool?) -> Tap { signedIn == false ? .signIn : signedIn == true && favorite != nil ? .toggle : .read }
    static func heartTap(liked: Bool?) -> Tap { liked == nil ? .read : .toggle }

    /// L'état après une bascule. Réponse reçue et lisible : ce qu'elle dit. Refus du serveur (401, 404, 429…) : rien n'a bougé, l'ancien
    /// état tient. Réponse PERDUE (`status` nil : coupure, délai) ou panne du serveur (5xx) : le serveur a peut-être basculé, on ne sait plus ; l'état redevient
    /// inconnu et sera relu avant toute nouvelle bascule, sinon le toucher suivant ferait l'inverse de ce qu'on veut.
    static func afterToggle(status: Int?, answer: Bool?, was: Bool?) -> Bool? {
        guard let status, status < 500 else { return nil } // 5xx : l'écriture a pu avoir lieu avant la panne
        return status == 200 ? answer : was
    }

    /// Une lecture partie avant une bascule peut revenir après elle : elle n'écrit que si aucune bascule n'a commencé entre-temps.
    struct Epoch: Equatable {
        private(set) var count = 0
        mutating func toggled() { count += 1 }
        func accepts(readStartedAt start: Int) -> Bool { start == count }
    }
}

/// La pile d'écrans quand une fiche est demandée de l'extérieur (notification touchée).
enum Stack {
    /// Déjà dans la pile : on y revient en retirant ce qui est posé dessus. Sinon elle devient la pile.
    static func reveal<S: Equatable>(_ screen: S, in path: [S]) -> [S] {
        path.firstIndex(of: screen).map { Array(path[...$0]) } ?? [screen]
    }
    /// L'écran doit être celui du dessus (tampon demandé depuis Explorer, puis connexion : la reprise se fait sur la fiche du café).
    /// Déjà dans la pile : on y revient ; sinon il se pose par-dessus, et le retour ramène d'où l'on vient.
    static func onTop<S: Equatable>(_ screen: S, in path: [S]) -> [S] {
        path.firstIndex(of: screen).map { Array(path[...$0]) } ?? path + [screen]
    }
}

/// Un détour par le site depuis une fiche native (tampon, journal, connexion) : le retour du site rend la fiche. `stamp` : l'invité voulait
/// tamponner. L'intention vit et meurt avec le détour : abandonné ou remplacé, rien ne rouvre plus tard la feuille d'un autre café.
struct Detour {
    let cafe: Cafe
    let from: URL?
    let endsOnCafe: Bool
    var stamp = false
    /// La feuille du tampon se rouvre après la connexion seulement si ce détour le demandait, s'il finit sur sa fiche, et si cette fiche
    /// est l'écran natif du dessus.
    func reopensStamp(after outcome: WebRetry.SignIn, top: Screen?, showsWeb: Bool) -> Bool {
        stamp && outcome == .backToFiche && top == .cafe(cafe.route) && !showsWeb
    }
}

// MARK: Le tampon

/// Le tampon natif : les décisions, sans interface. Les règles restent au serveur (POST /api/visits/, src/domain/collection.ts) :
/// une seule visite par café et par jour (un doublon est fusionné), confirmée si la position lue est à 150 m au plus avec une précision
/// de 150 m au plus, sinon notée. L'app n'envoie que ce que la feuille du site envoie, et n'affiche que ce que la réponse contient.
enum Stamp {
    /// Le passage du jour d'un membre dans un café, lu de GET /api/visits/?cafeId= avant d'ouvrir la feuille et après une réponse perdue.
    struct Day: Equatable {
        var signedIn: Bool
        /// nil : pas de passage aujourd'hui (ou invité). Sinon, vrai s'il est confirmé, faux s'il est seulement noté.
        var confirmed: Bool?
        /// L'heure du premier tampon confirmé du jour : « Rebonjour ! » compte ses 2 h de là.
        var confirmedAt: Date?
        /// Le passage du jour : son cachet en vient.
        var id: String?
        /// nil : la route n'a pas répondu comme attendu (pas encore déployée, panne). Rien n'est présumé.
        init?(_ json: [String: Any]?) {
            guard let json, let on = json["signedIn"] as? Bool else { return nil }
            signedIn = on
            if let today = json["today"] as? [String: Any] {
                guard on, let c = today["confirmation"] as? String, c == "confirmed" || c == "declared" else { return nil }
                confirmed = c == "confirmed"
                id = today["id"] as? String
                confirmedAt = (today["confirmedAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
            } else if !(json["today"] is NSNull) {
                return nil // `today` absent ou d'un autre type : réponse inexploitable, pas « aucun passage »
            }
        }
    }

    /// Ce que le site a dit d'aujourd'hui dans un café, pour la fiche. Il ne vaut que ce jour-là.
    struct Trace: Codable, Equatable {
        let id: String, day: String, confirmed: Bool, at: Date?
        /// Le jour et l'heure de la ville du café.
        let calendar: Calendar
        init?(_ day: Day?, now: Date, in calendar: Calendar = Cafe.calendar) {
            guard let day, day.signedIn, let confirmed = day.confirmed, let id = day.id else { return nil }
            self.id = id; self.calendar = calendar; self.day = Heure.key(now, in: calendar); self.confirmed = confirmed; at = confirmed ? day.confirmedAt : nil
        }
        /// nil : la visite est d'un autre jour.
        init?(_ t: Ticket, now: Date, in calendar: Calendar = Cafe.calendar) {
            let today = Heure.key(now, in: calendar)
            guard (t.visitedOn ?? today) == today else { return nil }
            self.calendar = calendar; id = t.visitId; day = today; confirmed = t.status == .confirmed; at = confirmed ? t.confirmedAt : nil
        }
        func holds(_ now: Date) -> Bool { day == Heure.key(now, in: calendar) }
        var text: String {
            guard confirmed else { return "Passage noté aujourd’hui" }
            let c = at.map { calendar.dateComponents([.hour, .minute], from: $0) }
            return "Passage confirmé aujourd’hui" + (c.map { " à \(Heure.label(($0.hour ?? 0) * 60 + ($0.minute ?? 0)))" } ?? "")
        }
    }

    /// Le bouton de la fiche. Visite confirmée et aucun autre tampon à prendre (`Back`) : on la revoit, avec ou sans réseau. Seulement notée, elle se confirme encore.
    enum Act: Equatable { case stamp, again, review }
    static func act(_ trace: Trace?, held: Bool, now: Date) -> Act {
        guard let trace, trace.confirmed, trace.holds(now) else { return .stamp }
        return Back(first: trace.at, held: held, now: now, in: trace.calendar) == .ready ? .again : .review
    }

    /// Par où passe « Tamponner ». `confirmOnly` : la visite du jour est déjà notée, il ne reste qu'à la confirmer sur place.
    /// `back` : déjà confirmé aujourd'hui. `closed` : fermé pour de bon. `unknown` : le site n'a pas répondu, rien ne se présume.
    enum Path: Equatable { case web, signIn, sheet(confirmOnly: Bool), back, closed, unknown }

    /// La V3 ne passe jamais par le site.
    static func shell(closed: Bool, day: Day?) -> Path {
        if closed { return .closed }
        guard let day else { return .unknown }
        if day.confirmed == true { return .back }
        return day.signedIn ? .sheet(confirmOnly: day.confirmed == false) : .signIn
    }

    /// « Rebonjour ! » : un second tampon confirmé sur place, le même jour, au moins 2 h après le premier. Copie de src/lib/rebonjour.ts ; le serveur
    /// reste seul juge. `held` : sticker déjà gagné. `stale` : minuit est passé, l'état du jour est à relire.
    enum Back: Equatable {
        case early, tomorrow, ready, held, stale
        static let gap: TimeInterval = 2 * 3600
        static let failed = "On n’a pas pu confirmer ton retour. Ton premier tampon reste dans ton passeport."
        static let lost = "On ne sait pas si ton retour est compté\u{00A0}: la réponse n’est pas arrivée. Ton premier tampon reste dans ton passeport. Tu peux réessayer, rien ne compte deux fois."

        init(first: Date?, held: Bool, now: Date, in calendar: Calendar = Cafe.calendar) {
            guard let first else { self = .held; return }
            if Heure.key(now, in: calendar) != Heure.key(first, in: calendar) { self = .stale }
            else if held { self = .held }
            else if now.timeIntervalSince(first) >= Self.gap { self = .ready }
            else { self = Heure.key(first + Self.gap, in: calendar) == Heure.key(first, in: calendar) ? .early : .tomorrow }
        }
        func copy(first: Date?, in calendar: Calendar = Cafe.calendar) -> (title: String, text: String) {
            switch self {
            case .ready: return ("Tiens, te revoilà\u{00A0}!", "")
            case .held, .stale: return ("Rebonjour\u{202F}!", "Tu as déjà tamponné ici aujourd’hui. Ton passeport compte une visite par café et par jour.")
            case .early:
                let at = { (d: Date) in Heure.label(calendar.component(.hour, from: d) * 60 + calendar.component(.minute, from: d)) }, first = first ?? Date()
                return ("Déjà tamponné", "Tu as déjà tamponné ici à \(at(first)). Repasse à partir de \(at(first + Self.gap)) pour gagner «\u{00A0}Rebonjour\u{202F}!\u{00A0}».")
            case .tomorrow: return ("Déjà tamponné", "Tu as ton tampon du jour. Pour gagner «\u{00A0}Rebonjour\u{202F}!\u{00A0}», il faut deux tampons le même jour, espacés d’au moins 2\u{00A0}h. Tente ta chance une autre fois\u{00A0}!")
            }
        }
    }

    /// `native` : la clé WCNativeStamp. `day` : ce que le site vient de répondre (nil : rien). Déjà confirmé aujourd'hui : le « Rebonjour ! »
    /// (revenir après 2 h) se joue sur la fiche du site, qui connaît l'heure du premier tampon. État inconnu : le site aussi.
    static func path(native: Bool, closed: Bool, day: Day?) -> Path {
        guard native, !closed, let day, day.confirmed != true else { return .web }
        return day.signedIn ? .sheet(confirmOnly: day.confirmed == false) : .signIn
    }

    /// Le jour envoyé. Vide tant que le membre n'a pas choisi un autre jour que celui où la feuille s'est ouverte : le serveur prend alors
    /// le sien, et une feuille restée ouverte à minuit ne tamponne pas « hier » en perdant sa confirmation.
    static func visitedOn(chosen: Date?, openedOn: String, in calendar: Calendar = Cafe.calendar) -> String {
        guard let chosen, Heure.key(chosen, in: calendar) != openedOn else { return "" }
        return Heure.key(chosen, in: calendar)
    }

    enum Mode: String { case onsite, declared }

    /// « Confirmer sur place » selon l'autorisation de position déjà donnée : l'app ne pose jamais la question elle-même.
    enum Confirm: Equatable { case read, askOnSite }
    static func confirm(locationAllowed: Bool) -> Confirm { locationAllowed ? .read : .askOnSite }

    /// Les champs du formulaire « Ma visite » du site (CafeActions.astro), ni plus ni moins. La position ne part qu'avec « Confirmer sur
    /// place » ; pour une autre date que le jour même, le serveur l'écarte et répond « un tampon se prend le jour même ». `visitedOn` vide :
    /// le jour du serveur (Stamp.visitedOn).
    static func fields(cafeId: String, next: String, mode: Mode, visitedOn: String, position: (lat: Double, lon: Double, accuracy: Double)?) -> [String: String] {
        var f = ["cafeId": cafeId, "next": next, "mode": mode.rawValue, "visitedOn": visitedOn, "lat": "", "lon": "", "accuracy": ""]
        if mode == .onsite, let p = position { f["lat"] = String(p.lat); f["lon"] = String(p.lon); f["accuracy"] = String(p.accuracy) }
        return f
    }

    /// Un seul envoi à la fois : deux touchers, ou un retour pendant l'envoi, ne créent pas deux requêtes. Après une réponse perdue, plus
    /// aucun envoi tant que le site n'a pas dit ce qu'il sait (`checking`, puis Stamp.afterLost).
    struct Flow: Equatable {
        enum Phase: Equatable { case idle, locating, sending, checking, done, lost }
        private(set) var phase = Phase.idle
        var busy: Bool { phase == .locating || phase == .sending || phase == .checking }
        /// Vrai si ce toucher peut partir.
        mutating func begin(locating: Bool) -> Bool {
            guard phase == .idle else { return false }
            phase = locating ? .locating : .sending
            return true
        }
        mutating func located() { if phase == .locating { phase = .sending } }
        /// Rien n'est parti (position introuvable), ou le serveur a refusé sans rien écrire : la feuille reste, on peut réessayer.
        mutating func failed() { phase = .idle }
        /// La requête est partie et sa réponse manque : on ne renvoie pas à l'aveugle, on relit d'abord le passage du jour.
        mutating func lostAnswer() { phase = .checking }
        /// Ce que la relecture a dit : rien d'enregistré, ou seulement noté (on peut envoyer), confirmé (fini), ou toujours inconnu (le site).
        mutating func checked(_ r: Recovery) {
            guard phase == .checking else { return }
            phase = r == .site ? .lost : r == .recorded(confirmed: true) ? .done : .idle
        }
        /// « Vérifier » : relire encore, sans rien renvoyer.
        mutating func recheck() -> Bool {
            guard phase == .lost else { return false }
            phase = .checking
            return true
        }
        mutating func finished() { phase = .done }
    }

    /// Après une réponse perdue, ce que dit GET /api/visits/?cafeId=. `recorded` : la visite du jour est là, on l'affiche. `retry` : rien
    /// aujourd'hui, un nouvel essai est permis (le serveur fusionne deux envois du même jour). `site` : relecture impossible, session
    /// perdue, ou visite d'un autre jour (la route ne parle que d'aujourd'hui) : la fiche du site dira ce qu'elle sait.
    /// `dayChanged` : minuit est passé entre l'envoi et la relecture ; « rien aujourd'hui » ne dit alors rien de la visite envoyée hier.
    enum Recovery: Equatable { case site, retry, recorded(confirmed: Bool) }
    static func afterLost(day: Day?, otherDate: Bool, dayChanged: Bool = false) -> Recovery {
        guard !otherDate, !dayChanged, let day, day.signedIn else { return .site }
        return day.confirmed.map { .recorded(confirmed: $0) } ?? .retry
    }

    /// Ce qu'a donné l'envoi. `notSent` : rien n'est parti (la page du site charge, ou n'est pas le site) ; `lost` : parti, sans réponse.
    enum Sent { case notSent, lost, answer(status: Int, body: [String: Any]) }

    /// Ce qu'un échec veut dire.
    enum Failure: Equatable {
        /// 401 : la connexion du site. `retry` : le serveur a répondu sans rien écrire, on peut réessayer. `lost` : pas de réponse, ou une
        /// panne qui a pu tomber après l'écriture ; l'app ne sait pas si la visite existe et renvoie à la fiche du site.
        case signIn, retry(String), lost(String)
        static let unknown = "On ne sait pas si ta visite est enregistrée\u{00A0}: la réponse n’est pas arrivée. Vérifie avant de recommencer, elle ne sera pas comptée deux fois."
        static let position = "Position refusée ou introuvable. Tu peux la noter sans confirmation."
        /// La visite du jour est déjà notée : il n'y a plus de bouton « Noter », le texte du site le dit (CafeActions.astro).
        static let positionNoted = "Position refusée ou introuvable\u{00A0}: ta visite reste notée. Tu peux réessayer au comptoir."
        static let otherDay = "On ne sait pas si ta visite est enregistrée\u{00A0}: la réponse n’est pas arrivée. Vérifie dans ton journal, elle ne sera pas comptée deux fois."
        static let busy = "Trop de demandes à la fois. Réessaie dans un instant."
        static let other = "Impossible pour le moment. Réessaie."
        static let notReady = "Rien n’est parti\u{00A0}: le site ne répond pas encore. Réessaie dans un instant."
        static let nothing = "La réponse n’est pas arrivée et rien n’est enregistré pour aujourd’hui. Tu peux réessayer."
        static let noted = "La réponse n’est pas arrivée, mais ta visite est bien notée, sans confirmation."
        /// `sent` faux : la requête n'est jamais partie, on peut réessayer sans risque. `status` nil : partie, sans réponse (coupure, délai).
        static func from(sent: Bool = true, status: Int?) -> Failure {
            guard sent else { return .retry(notReady) }
            guard let status, status < 500 else { return .lost(unknown) }
            if status == 401 { return .signIn }
            return .retry(status == 429 ? busy : other)
        }
    }

    /// Le ticket, d'après la seule réponse de POST /api/visits/. Rien n'est présumé : ni récompense, ni nombre de passages.
    struct Ticket: Equatable {
        enum Status: String { case confirmed, declared, far, past }
        struct Line: Equatable { var label: String; var amount: Int }
        var status: Status
        var woffees: Int
        var lines: [Line]
        var context: [String]
        var visitsHere: Int?
        /// Le bon de ce café, à déclarer utilisé, et la question facultative du site.
        var bon: (id: String, title: String)?
        var question: Question?
        /// La suite, sous le billet. nil : le serveur n'en dit pas, ou le ticket pose déjà une question (le bon, la question du site).
        private(set) var then: Then?
        /// Stickers gagnés : le Passeport les collera, ou le ticket du site s'il est ouvert avant.
        var won: [String]
        var stickers: Int { won.count }
        /// Ce geste est un retour confirmé le même jour (« Rebonjour ! »), que le sticker soit nouveau ou déjà gagné.
        var back: Bool
        /// Le sticker « Rebonjour ! » vient d'être gagné (le ticket du serveur est alors celui du sticker).
        var wonBack: Bool
        var confirmedAt: Date?
        private var confirmedMs: Double?
        /// Le cachet du passage en vient (Cachet) : le même ici, au journal et sur le site.
        private(set) var visitId: String
        /// Le jour de la visite, d'après le serveur : celui du cachet.
        private(set) var visitedOn: String?
        private var from: Int, to: Int

        /// nil : la réponse n'a pas la forme attendue. On ne montre pas un ticket deviné.
        init?(_ json: [String: Any]) {
            guard let visit = json["visit"] as? [String: Any], let id = visit["id"] as? String, !id.isEmpty, id.allSatisfy({ $0.isLetter || $0.isNumber }),
                  let t = json["ticket"] as? [String: Any], let status = (t["status"] as? String).flatMap(Status.init),
                  let from = t["from"] as? Int, let to = t["to"] as? Int, to >= from else { return nil }
            self.status = status; visitId = id; self.from = from; self.to = to
            woffees = json["woffees"] as? Int ?? 0
            lines = (t["lines"] as? [[String: Any]] ?? []).compactMap { l in (l["label"] as? String).flatMap { label in (l["amount"] as? Int).map { Line(label: label, amount: $0) } } }
            context = t["context"] as? [String] ?? []
            context += t["week"] as? [String] ?? [] // série et quête
            visitsHere = t["visitsHere"] as? Int
            bon = status == .confirmed ? (t["bon"] as? [String: Any]).flatMap { b in (b["id"] as? String).flatMap { id in (b["title"] as? String).map { (id, $0) } } } : nil
            question = (t["question"] as? [String: Any]).flatMap(Question.init)
            won = json["newBadges"] as? [String] ?? []
            back = json["back"] as? Bool ?? false
            visitedOn = visit["visitedOn"] as? String
            wonBack = t["back"] as? Bool ?? false
            confirmedMs = visit["confirmedAt"] as? Double
            confirmedAt = confirmedMs.map { Date(timeIntervalSince1970: $0 / 1000) }
            then = bon == nil && question == nil ? Then(t) : nil
        }

        /// « Et maintenant ? » (VisitTicket.astro), en une ligne et un lien : le sticker à portée, sinon la quête de la semaine encore ouverte, sinon l'avis.
        /// Les phrases et les mots du lien sont ceux du serveur, qui ne nomme jamais un sticker secret. Un lien que l'app ne sait pas suivre chez elle,
        /// ou dont elle n'appliquerait pas un filtre, ne s'affiche pas : la suite passe au suivant.
        struct Then: Equatable {
            /// `site` : une adresse du site qui a son écran ici. `review` : la feuille d'avis de ce café.
            enum Way: Equatable { case site(String), review }
            /// nil : le lien dit tout.
            var text: String?
            var cta: String
            var way: Way

            init?(_ t: [String: Any]) {
                let told = { (k: String, text: String) -> (text: String, href: String, cta: String)? in
                    guard let d = t[k] as? [String: Any], let text = d[text] as? String, !text.isEmpty, let href = d["href"] as? String, Self.native(href),
                          let cta = d["cta"] as? String, !cta.isEmpty else { return nil }
                    return (text, href, cta)
                }
                if let n = told("next", "text") { text = n.text; cta = n.cta; way = .site(n.href) }
                else if let q = told("quest", "label") { text = "Quête de la semaine\u{00A0}: \(q.text)"; cta = q.cta; way = .site(q.href) }
                else if let gain = t["review"] as? Int, gain > 0 { text = nil; cta = "Donner mon avis"; way = .review } // tant que le membre n'en a pas donné ici
                else { return nil }
            }
            /// Explorer ou la Carte avec tous leurs filtres, ou un écran du Passeport. Jamais une autre origine.
            static func native(_ href: String) -> Bool {
                guard href.hasPrefix("/fr/"), let url = URL(string: href, relativeTo: Site.base)?.absoluteURL else { return false }
                switch SiteLink(url) {
                case .explore, .map: return SiteLink.unserved(url) == nil
                case .cafe, .web: return PassportScreen(href) != nil
                }
            }
        }

        static func == (a: Ticket, b: Ticket) -> Bool { a.visitId == b.visitId && a.from == b.from && a.to == b.to && a.status == b.status }

        /// Ce geste vient de confirmer la visite : son heure de confirmation tombe dans la fenêtre de cette requête. Faux pour un tampon du
        /// jour déjà confirmé (le serveur répond « confirmed » avec l'heure du premier tampon) et pour un retour : ni cachet, ni vibration.
        var fresh: Bool { status == .confirmed && !back && confirmedMs.map { Double(from)...Double(to) ~= $0 } == true }

        /// Les deux phrases du ticket du site (VisitTicket.astro, rebonjour.ts), selon ce que le serveur répond.
        var title: String {
            if back { return "Rebonjour\u{00A0}!" }
            if status == .confirmed { return fresh ? "Tamponné\u{00A0}!" : "Déjà tamponné" }
            return status == .far ? "Pas confirmée" : "Visite notée"
        }
        var text: String {
            if back { return wonBack ? "Tu as gagné ce sticker." : "Tu as déjà tamponné ici aujourd’hui. Ton passeport compte une visite par café et par jour." }
            switch status {
            case .confirmed where !fresh: return "Tu as ton tampon du jour ici\u{00A0}: ta visite était déjà confirmée."
            case .confirmed: return "Présence confirmée, elle compte au classement."
            case .declared: return "Repasse sur place pour qu’elle compte au classement."
            case .far: return "Ta position semble trop loin ou trop imprécise\u{00A0}: la visite reste notée, sans confirmation. Réessaie au comptoir."
            case .past: return "Un tampon se prend le jour même, dans un café ouvert. Ta visite est bien dans ton passeport."
            }
        }
        /// Le ticket complet du site (stickers, note, photo, avis, bon) : l'adresse que construit applyVisit (CafeActions.astro).
        func url(cafe: URL) -> URL? { URL(string: cafe.absoluteString + "?visite=\(status.rawValue)&ticket=\(from)-\(to)-\(visitId)#ticket") }
    }

    /// La question qui suit parfois une visite confirmée (VisitQuestion.astro) : trois réponses, ou rien. Un champ inconnu de l'app ne se pose pas.
    struct Question: Equatable {
        let field: String, cafeId: String, weekday: Int, slots: [String]
        init?(_ q: [String: Any]) {
            guard let f = q["field"] as? String, Self.texts[f] != nil, let cafe = q["cafeId"] as? String, let day = q["weekday"] as? Int, 0...6 ~= day else { return nil }
            field = f; cafeId = cafe; weekday = day
            slots = (q["slots"] as? [[String: Any]] ?? []).compactMap { s in
                guard let a = (s["opens"] as? String).flatMap(Heure.minutes), let b = (s["closes"] as? String).flatMap(Heure.minutes) else { return nil }
                return "\(Heure.label(a)) à \(Heure.label(b))"
            }
        }
        var text: String { Self.texts[field] ?? "" }
        /// src/i18n/fr.json, contrib.q.
        private static let texts = ["hours": "Les horaires affichés sur la porte correspondent à la fiche\u{00A0}?", "terrace": "Tu as vu une terrasse\u{00A0}?", "dogs": "Les chiens sont les bienvenus\u{00A0}?",
                                    "laptop": "On peut travailler sur son ordi ici\u{00A0}?", "milk": "Il y a du lait végétal à la carte\u{00A0}?"]
        enum Answer: String { case yes, no, unknown, skip }
    }

    /// Tampon central sur Explorer : les cafés où cette position confirmerait une visite (même règle que /api/nearby : 150 m, précision de
    /// 150 m au plus), du plus proche au plus loin, cinq au plus. Aucun à portée, ou position trop vague : rien, on cherche le café par son nom.
    /// Calculé sur l'appareil : la position ne part nulle part.
    static let radius = 150.0, maxAccuracy = 150.0
    static func nearby(_ cafes: [Cafe], meters: (Cafe) -> Double, accuracy: Double) -> [(cafe: Cafe, meters: Double)] {
        guard usable(accuracy: accuracy), accuracy <= maxAccuracy else { return [] }
        let all = cafes.filter { $0.status != "closed" }.map { (cafe: $0, meters: meters($0)) }.sorted { $0.meters < $1.meters }
        return Array(all.filter { $0.meters <= radius }.prefix(5))
    }
    /// « Où es-tu ? » : du plus proche au plus loin. Position inconnue, ou aucun café dans les environs : par nom, sans distance.
    static func ranked(_ cafes: [Cafe], meters: ((Cafe) -> Double)?) -> [(cafe: Cafe, meters: Double?)] {
        if let meters {
            let all = cafes.map { (cafe: $0, meters: meters($0)) }.sorted { $0.meters < $1.meters }
            if let first = all.first, first.meters <= Cafes.reach { return all.map { ($0.cafe, $0.meters) } }
        }
        return cafes.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }.map { ($0, nil) }
    }
    /// Une précision négative veut dire « mesure invalide » (CLLocation) : elle ne sert ni à choisir un café ni à confirmer une visite.
    static func usable(accuracy: Double) -> Bool { accuracy.isFinite && accuracy >= 0 }
    /// Un lien reçu du système ferme la feuille du tampon, sauf pendant un envoi : sa réponse doit pouvoir s'afficher.
    static func linkCloses(busy: Bool) -> Bool { !busy }
    /// Un seul café à portée : sa feuille s'ouvre ; plusieurs : on laisse choisir. Jamais de tampon sans « Confirmer ».
    static func direct(_ near: [(cafe: Cafe, meters: Double)]) -> Cafe? { near.count == 1 ? near[0].cafe : nil }
}
