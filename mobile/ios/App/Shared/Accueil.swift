import Foundation

// L'Accueil, sans interface : le contrat (docs/api-mobile.md, « Accueil »), ce qui en reste valable, « À deux pas » et les tris d'Explorer.
// Prouvé en ligne de commande (mobile/ios/tests/accueil-test.swift).

/// Une ville du guide (GET /api/villes.json).
struct Ville: Codable, Equatable, Identifiable {
    let slug: String, name: String, countrySlug: String, countryName: String, lat: Double, lon: Double, cafeCount: Int
    /// Chemin d'un PNG du site, ou nil.
    var stamp: String? = nil
    /// Le plan dessiné existe. Son SVG ne se lit pas dans l'app : elle a le sien (AmeArt.liegeCarte).
    var map: String? = nil
    /// Son fuseau (IANA). Absent ou illisible : Bruxelles.
    var timezone: String? = nil
    var id: String { slug }

    struct Page: Codable { let cities: [Ville] }
    /// La ville à montrer : la dernière choisie si le guide l'a toujours, sinon la première dans l'ordre du guide, comme le site. `known` vide : pas encore
    /// lu, le dernier choix vaut. `lost` : la ville choisie n'est plus là, c'est au visiteur d'en prendre une autre.
    static func pick(_ last: String?, known: [Ville]) -> (slug: String?, lost: Bool) {
        guard !known.isEmpty else { return (last, false) }
        if let last, known.contains(where: { $0.slug == last }) { return (last, false) }
        return (known[0].slug, last != nil)
    }
}

extension Ville {
    /// « il est 14 h 05 », à l'heure de cette ville.
    func hour(_ now: Date) -> String { let c = Cafe.calendar(in: timezone).dateComponents([.hour, .minute], from: now); return "il est \(Heure.label(c.hour! * 60 + c.minute!))" }
    /// Dans une extension : l'initialiseur par champs reste. Un fuseau illisible ne fait perdre ni la ville ni son édition.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(slug: try c.decode(String.self, forKey: .slug), name: try c.decode(String.self, forKey: .name),
                  countrySlug: try c.decode(String.self, forKey: .countrySlug), countryName: try c.decode(String.self, forKey: .countryName),
                  lat: try c.decode(Double.self, forKey: .lat), lon: try c.decode(Double.self, forKey: .lon), cafeCount: try c.decode(Int.self, forKey: .cafeCount),
                  stamp: try c.decodeIfPresent(String.self, forKey: .stamp), map: try c.decodeIfPresent(String.self, forKey: .map),
                  timezone: (try? c.decodeIfPresent(String.self, forKey: .timezone)) ?? nil)
    }
}

enum Accueil {
    struct Cover: Codable, Equatable { let cafe: String, angle: String }
    struct Selection: Codable, Equatable {
        /// `id` nil : le site l’a composée lui-même, sans page à elle.
        let id: String?, theme: String?, title: String, intro: String?, featured: Bool, cafes: [String], count: Int, url: String?, until: Moment?
        /// Toutes ses adresses, dans l'ordre de la page du site. nil : le site ne les donne pas, la page de son thème la remplace.
        var list: [String]?
        var pose: String?
        struct Note: Codable, Equatable { let cafe: String, text: String }
        /// Un mot de la rédaction par café. Un café sans texte n'y est pas.
        var notes: [Note]?
        func holds(at now: Date) -> Bool { until.map { $0.date > now } ?? true }
    }
    struct Quartier: Codable, Equatable { let name: String, slug: String, url: String, cafeCount: Int, tourMeters: Int, sticker: String?, cafe: String }

    /// GET /api/accueil/{ville}.json
    struct Edition: Codable, Equatable {
        let city: Ville, day: String, issue: Int, covers: [Cover]
        var selection: Selection?, quartier: Quartier?, until: Moment?
        /// À relire : un autre jour dans la ville, ou une sélection qui a changé depuis.
        func isOld(at now: Date) -> Bool { day != Parution.key(now, in: Cafe.calendar(in: city.timezone)) || until.map { $0.date <= now } ?? false }
    }

    enum Front: String, Codable { case escale, carnet, dhab, magazine }
    struct Idea: Codable, Equatable { let cafe: String, reason: String }
    struct Usual: Codable, Equatable { let cafe: String, reason: String, line: String?, drink: String?, closed: Bool? }
    struct Suggestion: Codable, Equatable { let usual: Usual, different: Idea?, surprise: Idea? }
    struct Progress: Codable, Equatable { let visited: Int, total: Int }
    struct Stamp: Codable, Equatable {
        struct Place: Codable, Equatable { let slug: String, name: String, quartier: String? }
        struct Sticker: Codable, Equatable { let name: String, art: String? }
        let visit: String, cafe: Place, time: String, first: Bool, count: Int, progress: Progress?, stickers: [Sticker]
        /// La fin de « Dans ton carnet » : deux heures après le tampon.
        var until: Moment? = nil
    }
    enum Reminder: Equatable, Decodable {
        /// `last` : le dernier jour compris, dit par le site. `ends` est une fin exclue.
        case bon(id: String, title: String, cafe: String, last: Date)
        case goal(id: String, name: String, left: Int, sticker: String?, cafe: String?)
        case first(woffees: Int)
        private enum K: String, CodingKey { case kind, id, title, cafeName, endsAt, lastDay, name, left, sticker, cafe, woffees }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            switch try c.decode(String.self, forKey: .kind) {
            case "bon": self = .bon(id: try c.decode(String.self, forKey: .id), title: try c.decode(String.self, forKey: .title), cafe: try c.decode(String.self, forKey: .cafeName), last: try (try? c.decode(String.self, forKey: .lastDay)).flatMap(Heure.date) ?? c.decode(Moment.self, forKey: .endsAt).date.addingTimeInterval(-1))
            case "objectif": self = .goal(id: try c.decode(String.self, forKey: .id), name: try c.decode(String.self, forKey: .name), left: try c.decode(Int.self, forKey: .left), sticker: try c.decodeIfPresent(String.self, forKey: .sticker), cafe: try c.decodeIfPresent(String.self, forKey: .cafe))
            case "premier": self = .first(woffees: try c.decode(Int.self, forKey: .woffees))
            case let other: throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "rappel inconnu : \(other)")
            }
        }
    }
    struct Near: Codable, Equatable {
        let cafe: String, bon: Bool, ends: Moment?
        /// L'adresse est aussi « À visiter ».
        var saved: Bool? = nil
        /// Ce qu'il en reste à cette heure : son bon fini, elle ne tient plus que par « À visiter ».
        func at(_ now: Date) -> Near? {
            guard bon, let ends, ends.date <= now else { return self }
            return saved == true ? Near(cafe: cafe, bon: false, ends: nil, saved: true) : nil
        }
    }

    /// GET /api/me/accueil/ : ce que ce membre voit. AccueilModel en garde `kept` jusqu'au soir.
    struct Mine: Decodable, Equatable {
        let city: String, day: String, front: Front, firstName: String?, cover: Cover?, suggestion: Suggestion?, stamp: Stamp?
        private(set) var reminder: Reminder?
        /// La fin, exclue, du bon rappelé.
        let bonEnds: Moment?
        let progress: Progress?, selection: Selection?, quartier: Quartier?, until: Moment?, nearby: [Near]
        /// « Comme d’hab ? » est masquée jusqu’à minuit. nil : un site d’avant ce champ.
        let hidden: Bool?
        /// Le fuseau de sa ville, posé par AccueilModel : cette réponse ne le dit pas.
        var timezone: String? = nil
        private enum K: String, CodingKey { case city, day, front, firstName, cover, suggestion, stamp, reminder, progress, selection, quartier, until, nearby, hidden }
        /// Une rubrique que cette version ne sait pas lire manque ; la page reste.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            func maybe<V: Decodable>(_ k: K) -> V? { (try? c.decodeIfPresent(V.self, forKey: k)) ?? nil }
            city = try c.decode(String.self, forKey: .city); day = try c.decode(String.self, forKey: .day)
            firstName = maybe(.firstName); cover = maybe(.cover); suggestion = maybe(.suggestion); stamp = maybe(.stamp); reminder = maybe(.reminder)
            progress = maybe(.progress); selection = maybe(.selection); quartier = maybe(.quartier); until = maybe(.until); nearby = maybe(.nearby) ?? []; hidden = maybe(.hidden)
            struct End: Decodable { let endsAt: Moment }
            bonEnds = (maybe(.reminder) as End?)?.endsAt
            // Une une sans son contenu n'a rien à montrer.
            let asked: Front = maybe(.front) ?? .magazine
            front = asked == .dhab && suggestion == nil || asked == .carnet && stamp == nil ? .magazine : asked
        }
        init?(_ body: [String: Any]) {
            guard let data = try? JSONSerialization.data(withJSONObject: body), let read = try? JSONDecoder().decode(Mine.self, from: data) else { return nil }
            self = read
        }
        /// Ce que le téléphone garde pour la prochaine ouverture : les mots et les cafés de la une, rien d'autre (ni prénom, ni boisson, ni bon, ni
        /// adresses proches). « Dans ton carnet » garde son ticket, deux heures au plus : sans lui, l'intro d'après une visite devrait attendre le site.
        static func kept(_ body: [String: Any]) -> [String: Any]? {
            guard let front = body["front"] as? String else { return nil }
            func only(_ any: Any?, _ keys: [String]) -> [String: Any]? { (any as? [String: Any])?.filter { keys.contains($0.key) && !($0.value is NSNull) } }
            var une = only(body, ["city", "day", "front", "hidden", "until"])!
            une["cover"] = only(body["cover"], ["cafe", "angle"])
            if front == Front.carnet.rawValue { une["stamp"] = only(body["stamp"], ["visit", "cafe", "time", "first", "count", "progress", "stickers", "until"]) }
            guard front == Front.dhab.rawValue, let ideas = body["suggestion"] as? [String: Any], var usual = only(ideas["usual"], ["cafe", "reason", "line"]) else { return une }
            if let line = usual.removeValue(forKey: "line") { usual["reason"] = line } // la phrase affichée, une seule
            var said: [String: Any] = ["usual": usual]
            for key in ["different", "surprise"] { // « On y sert du matcha, comme tu en prends souvent » : la suite dit une boisson, elle revient avec le site
                guard var idea = only(ideas[key], ["cafe", "reason"]) else { continue }
                if let reason = idea["reason"] as? String { idea["reason"] = reason.components(separatedBy: ". ")[0] }
                said[key] = idea
            }
            une["suggestion"] = said
            return une
        }
        /// Les mêmes cafés proposés : la copie du téléphone en sait moins que le site, sans être une autre suggestion.
        func suggests(like other: Mine?) -> Bool {
            let ids = { (s: Suggestion?) in [s?.usual.cafe, s?.different?.cafe, s?.surprise?.cafe] }
            return ids(suggestion) == ids(other?.suggestion)
        }
        /// Sans le rappel d'un bon fini.
        func valid(at now: Date) -> Mine { guard let bonEnds, bonEnds.date <= now else { return self }; var m = self; m.reminder = nil; return m }
        /// Le site l'a dit aujourd'hui, à l'heure de la ville.
        func isToday(_ now: Date) -> Bool { day == Parution.key(now, in: Cafe.calendar(in: timezone)) }
        func isOld(at now: Date) -> Bool { !isToday(now) || [until, stamp?.until].contains { $0.map { $0.date <= now } ?? false } }
    }

    /// Un instant du site : `toISOString()`, avec ses millièmes.
    struct Moment: Codable, Equatable {
        let date: Date
        init(_ date: Date) { self.date = date }
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer(), s = try c.decode(String.self), f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            guard let read = f.date(from: s) ?? ISO8601DateFormatter().date(from: s) else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "instant illisible : \(s)") }
            date = read
        }
        func encode(to encoder: Encoder) throws {
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var c = encoder.singleValueContainer(); try c.encode(f.string(from: date))
        }
    }

    // MARK: Sans le contrat

    /// Le site n'a pas encore ces routes (404) : la même une que lui, tirée de la liste des cafés (src/lib/une.ts). Ni sélection ni quartier de la semaine.
    static func fallback(_ cafes: [Cafe], now: Date) -> (issue: Int, covers: [Cover]) {
        (Parution.issue(now, in: calendar(cafes)), magazine(cafes, now: now).prefix(5).map { Cover(cafe: $0.id, angle: angle($0)) })
    }
    /// Une seule ville à la fois : son fuseau est celui de ses cafés.
    private static func calendar(_ cafes: [Cafe]) -> Calendar { cafes.first?.calendar ?? Cafe.calendar }
    static func magazine(_ cafes: [Cafe], now: Date) -> [Cafe] {
        let tour = cafes.filter { $0.status == "published" && $0.photo != nil }.sorted { (mix($0.id), $0.id) < (mix($1.id), $1.id) }, n = Parution.number(now, in: calendar(cafes))
        let half = { (side: Int) -> [Cafe] in
            let l = tour.enumerated().filter { $0.offset % 2 == side }.map(\.element), at = l.isEmpty ? 0 : n / 2 % l.count
            return Array(l[at...] + l[..<at])
        }
        let list = half(n % 2) + half(1 - n % 2), opens = { (c: Cafe) in c.slots(on: now)?.isEmpty == false }
        return list.filter(opens) + list.filter { !opens($0) }
    }
    /// FNV-1a sur les unités UTF-16, comme `melange`.
    static func mix(_ s: String) -> UInt32 { s.utf16.reduce(0x811c_9dc5) { ($0 ^ UInt32($1)) &* 0x0100_0193 } }
    private static let badges = ["new": "Nouveau dans le guide", "institution": "Une institution", "popular": "Chouchou du coin"]
    private static let traits = [("torrefaction", "Torréfie sur place"), ("patisserie", "Café et pâtisseries"), ("matcha", "On y sert du matcha"), ("brunch", "On y brunche"), ("terrasse", "Une terrasse"), ("specialty", "Café de spécialité")]
    static func angle(_ cafe: Cafe) -> String {
        if let badge = cafe.badges?.lazy.compactMap({ badges[$0] }).first { return badge }
        return traits.first { cafe.tags?.contains($0.0) == true }?.1 ?? cafe.quartier.map { "Quartier \($0)" } ?? "Dans le guide"
    }

    // MARK: À deux pas (src/lib/pres.ts)

    static let radius = 300.0, fresh = 300.0
    /// L'adresse à signaler, ou rien : dans le rayon, ouverte pour sûr, bon encore valable. Un bon d'abord, puis la plus proche. Tout se fait ici.
    static func nearest(_ near: [Near], in cafes: [Cafe], lat: Double, lon: Double, readAt: Date, now: Date) -> (near: Near, cafe: Cafe, meters: Double)? {
        guard now.timeIntervalSince(readAt) <= fresh else { return nil }
        let by = Dictionary(cafes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return near.compactMap { $0.at(now) }.compactMap { n -> (near: Near, cafe: Cafe, meters: Double)? in
            guard let cafe = by[n.cafe] else { return nil }
            let status = cafe.status(at: now), m = meters(cafe.lat, cafe.lon, lat, lon)
            return m <= radius && status.state == .open && !status.saved ? (n, cafe, m) : nil
        }
        .min { ($0.near.bon ? 0 : 1, $0.meters) < ($1.near.bon ? 0 : 1, $1.meters) }
    }
    static func meters(_ lat: Double, _ lon: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = Double.pi / 180, a = sin((lat2 - lat) * r / 2), b = sin((lon2 - lon) * r / 2)
        return 2 * 6_371_008.8 * asin(sqrt(a * a + cos(lat * r) * cos(lat2 * r) * b * b))
    }

    /// La situation à montrer : l'escale, puis ce que le téléphone voit tout près (nil), puis ce que dit le site. Hier ne dit rien d'aujourd'hui, et une
    /// habitude dont le café a quitté la liste cède la place au magazine.
    static func front(escale: Bool, near: Bool, mine: Mine?, now: Date, known: (String) -> Bool) -> Front? {
        if escale { return .escale }
        if near { return nil }
        guard let mine, mine.isToday(now) else { return .magazine }
        switch mine.front {
        case .carnet: return mine.stamp?.until.map { $0.date > now } ?? true ? .carnet : .magazine
        case .dhab: return mine.suggestion.map { known($0.usual.cafe) } == true ? .dhab : .magazine
        default: return .magazine
        }
    }

    /// « Un café au hasard » : un où le membre n'est pas passé, tant qu'il en reste ; jamais un café fermé pour un temps s'il y a mieux.
    static func random(_ cafes: [Cafe], pick: ([Cafe]) -> Cafe? = { $0.randomElement() }) -> Cafe? {
        let open = cafes.filter { $0.status == "published" }, fresh = open.filter { $0.unvisited != false }
        return pick(fresh.isEmpty ? open.isEmpty ? cafes : open : fresh)
    }
}

/// Comment un quartier s'appelle dans une phrase (src/lib/quartier-nom.ts).
enum QuartierNom {
    /// Pour un texte qui passe à la ligne : « Saint-Jacques » ne se coupe pas à son trait d'union.
    static func colle(_ name: String) -> String { name.replacingOccurrences(of: "-", with: "\u{2011}") }
    static func court(_ name: String) -> String { ["Saint-Jacques / Avroy": "Avroy", "Le Carré": "Carré"][name] ?? name.components(separatedBy: " / ")[0] }
    static func avecArticle(_ name: String) -> String {
        let c = court(name)
        return ["Centre": "le Centre", "Carré": "le Carré", "Longdoz": "le Longdoz", "Guillemins": "les Guillemins"][c] ?? c
    }
}

/// Le jour à l'heure de la ville consultée ; sans calendrier, celle de Bruxelles.
enum Parution {
    static func key(_ now: Date, in calendar: Calendar = Cafe.calendar) -> String { Heure.key(now, in: calendar) }
    /// Depuis le 1er janvier 1970.
    static func number(_ now: Date, in calendar: Calendar = Cafe.calendar) -> Int {
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        return Int(utc.date(from: calendar.dateComponents([.year, .month, .day], from: now))!.timeIntervalSince1970 / 86400)
    }
    /// « N° 01 » : la semaine ISO.
    static func issue(_ now: Date, in calendar: Calendar = Cafe.calendar) -> Int { var iso = Calendar(identifier: .iso8601); iso.timeZone = calendar.timeZone; return iso.component(.weekOfYear, from: now) }
}
