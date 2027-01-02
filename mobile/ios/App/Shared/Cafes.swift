import CoreLocation
import Foundation

enum Site {
    /// Constante : seule adresse construite sans donnée reçue. En Debug seulement, `-WCSiteBase https://localhost:8443` vise le site du
    /// dépôt lancé en local derrière un proxy HTTPS (mobile/ios/tests/README.md) ; une app publiée ne connaît que wheres.coffee.
    static let base: URL = {
        #if DEBUG
        if let asked = UserDefaults.standard.string(forKey: "WCSiteBase") {
            // Une adresse de test illisible ne retombe pas en silence sur la production : l'essai écrirait sur le vrai site.
            guard let local = URL(string: asked), local.scheme == "https", let host = local.host, !host.isEmpty, local.path.isEmpty else {
                fatalError("-WCSiteBase « \(asked) » : il faut une adresse https sans chemin, par exemple https://localhost:8443")
            }
            return local
        }
        #endif
        return URL(string: "https://wheres.coffee")!
    }()
    /// Les médias du contrat sont relatifs au site.
    static func media(_ path: String?) -> URL? { path.flatMap { URL(string: $0, relativeTo: base)?.absoluteURL } }
}

// Partagé par l'app (NearbyPlugin) et le widget. La position ne quitte jamais l'appareil : on télécharge la liste publique, on compare ici.
struct Cafe: Decodable {
    let id: String
    let status: String
    let slug: String
    let name: String
    let address: String
    let lat: Double
    let lon: Double
    let citySlug: String
    let countrySlug: String
    let hours: [Hours]?
    let exceptions: [Exception]?
    // Pour Explorer et la fiche natifs (CafeGuide.swift). Le widget ne les lit pas.
    var postalCode: String? = nil
    var cityName: String? = nil
    var quartier: String? = nil
    var tags: [String]? = nil
    var photo: Photo? = nil
    /// Les distinctions publiques, par priorité : `new`, `institution`, `popular`. Un code inconnu de cette version reste ici sans rien montrer.
    var badges: [String]? = nil
    /// Ce qui se boit ou se mange, dans les mots du café.
    var specialties: [String]? = nil
    /// Combien de membres l'aiment, et combien y sont passés : les nombres publics des tris du site.
    var likes = 0, visites = 0
    /// Vrai : ce membre n'y est pas encore passé, d'après son journal. nil : invité, ou journal pas lu. Posé en mémoire par ExploreStore, jamais écrit.
    var unvisited: Bool? = nil
    /// Vrai : copie du téléphone, le site n'a pas répondu. Ses horaires se disent « enregistrés » (status(at:)). Posé par ExploreStore, jamais écrit.
    var stale: Bool? = nil
    /// Le fuseau de sa ville (IANA). Absent ou illisible : Bruxelles.
    var timezone: String? = nil

    struct Hours: Decodable { let weekday: Int, opens: String, closes: String } // 0 = lundi
    /// `unconfirmed` : férié sans annonce du café (appTimes, src/domain/cafes.ts). isOpen le lit fermé ; status(at:) dit « à confirmer ».
    struct Exception: Decodable { let date: String, closed: Bool, opens: String?, closes: String?; var unconfirmed: Bool? = nil, note: String? = nil, source: String? = nil }
    struct Photo: Decodable {
        var url: String? = nil, thumb: String? = nil, large: String? = nil, author: String? = nil, platform: String? = nil, alt: String? = nil
        /// Le point important de la photo, posé par le guide (`focal`, docs/api-mobile.md). nil : il n'y en a pas, et on ne le devine pas.
        var focal: Focal? = nil
    }
    /// De 0 à 1 depuis le coin haut gauche de la photo, comme `object-position` sur le site.
    struct Focal: Decodable, Equatable {
        let x: Double, y: Double
        /// nil hors de la photo ou illisible : un point faux cadrerait plus mal que pas de point.
        init?(x: Double, y: Double) { guard x.isFinite, y.isFinite, (0...1).contains(x), (0...1).contains(y) else { return nil }; self.x = x; self.y = y }
        private enum K: String, CodingKey { case x, y }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            guard let read = Focal(x: try c.decode(Double.self, forKey: .x), y: try c.decode(Double.self, forKey: .y)) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "focal hors de la photo"))
            }
            self = read
        }
    }

    /// Sans l'antenne entre parenthèses, comme splitCafeName (src/lib/names.ts) : la place manque, et l'adresse suit.
    var shortName: String { name.replacingOccurrences(of: #"\s*\([^()]+\)\s*$"#, with: "", options: .regularExpression) }
    var url: URL { URL(string: "\(Site.base.absoluteString)/fr/\(countrySlug)/\(citySlug)/\(slug)/") ?? Site.base } // slugs du serveur : le repli ne sert pas
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
    func meters(from here: CLLocation) -> Double { here.distance(from: CLLocation(latitude: lat, longitude: lon)) }

    /// L'heure de Bruxelles : les dates du membre, et le repli d'une ville sans fuseau. Ce qui tient à un café suit `calendar` de ce café.
    static let calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Brussels")!; return c }()

    /// Un calendrier par fuseau, gardé : le widget et NearbyPlugin le lisent aussi, hors du fil principal.
    static func calendar(in timezone: String?) -> Calendar {
        guard let timezone, timezone != "Europe/Brussels" else { return calendar }
        lock.lock(); defer { lock.unlock() }
        if let known = calendars[timezone] { return known }
        var c = calendar
        if let zone = TimeZone(identifier: timezone) { c.timeZone = zone }
        calendars[timezone] = c
        return c
    }
    private static let lock = NSLock()
    private static var calendars: [String: Calendar] = [:]
    var calendar: Calendar { Self.calendar(in: timezone) }

    /// Les minutes que marque l'horloge de sa ville. L'heure vécue deux fois à l'automne se lit, la seconde fois, comme sa fin : ce qui a fermé ne rouvre pas.
    // shortcut: des changements d'une heure pile ; à revoir pour une ville qui n'en change que de trente minutes (Lord Howe).
    func clock(at date: Date) -> Int {
        let cal = calendar, c = cal.dateComponents([.hour, .minute], from: date)
        let again = cal.timeZone.secondsFromGMT(for: date.addingTimeInterval(-3600)) > cal.timeZone.secondsFromGMT(for: date)
        return c.hour! * 60 + (again ? 59 : c.minute!)
    }

    /// Ouvert à cet instant d'après nos horaires relevés. Horaires inconnus = faux : on n'envoie personne au hasard.
    func isOpen(at date: Date) -> Bool {
        let min = clock(at: date), now = String(format: "%02d:%02d", min / 60, min % 60)
        let eve = calendar.date(byAdding: .day, value: -1, to: date)!
        // Une fermeture avant l'ouverture (« 14:00 à 02:00 ») tombe le lendemain.
        return slots(on: date).contains { $0.opens <= now && (now < $0.closes || $0.closes <= $0.opens) }
            || slots(on: eve).contains { $0.closes <= $0.opens && now < $0.closes }
    }

    /// Ouvert maintenant, et encore dans une heure ? iOS ne nous redonne pas la main au moment de sonner : on ne surveille que ce qui a toutes les
    /// chances d'être ouvert au passage. « Ouvre dans la journée » envoyait vers une porte close (RT-42-02).
    func staysOpen(from date: Date) -> Bool { isOpen(at: date) && isOpen(at: date.addingTimeInterval(3600)) }

    /// Un férié sans annonce du café arrive du serveur comme une date fermée (appTimes, src/domain/cafes.ts) : pas de calendrier des fériés ici.
    private func slots(on date: Date) -> [(opens: String, closes: String)] {
        let c = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        let day = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        let special = (exceptions ?? []).filter { $0.date == day }
        guard special.isEmpty else {
            if special.contains(where: \.closed) { return [] }
            return special.compactMap { e in e.opens.flatMap { o in e.closes.map { (o, $0) } } }
        }
        return (hours ?? []).filter { $0.weekday == (c.weekday! + 5) % 7 }.map { ($0.opens, $0.closes) } // Calendar : 1 = dimanche
    }
}

/// Ce que le passeport du membre dit d'un café (/api/proximite.json). Sans compte : rien, et le message reste neutre.
struct Hint: Decodable {
    var seen: Bool?
    /// Sticker presque complété que ce café ferait avancer, et cafés restants.
    var goal: String?
    var left: Int?
}

extension Cafe {
    private enum K: String, CodingKey {
        case id, status, slug, name, address, lat, lon, citySlug, countrySlug, hours, exceptions, postalCode, cityName, quartier, tags, photo, badges, specialties, likes, visites, timezone
    }
    /// Dans une extension : l'initialiseur par champs reste. Une distinction, une spécialité ou un fuseau illisible ne fait pas perdre le café ; le reste, si,
    /// comme avant : des horaires mal lus diraient « ouvert » à tort.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(id: try c.decode(String.self, forKey: .id), status: try c.decode(String.self, forKey: .status), slug: try c.decode(String.self, forKey: .slug),
                  name: try c.decode(String.self, forKey: .name), address: try c.decode(String.self, forKey: .address),
                  lat: try c.decode(Double.self, forKey: .lat), lon: try c.decode(Double.self, forKey: .lon),
                  citySlug: try c.decode(String.self, forKey: .citySlug), countrySlug: try c.decode(String.self, forKey: .countrySlug),
                  hours: try c.decodeIfPresent([Hours].self, forKey: .hours), exceptions: try c.decodeIfPresent([Exception].self, forKey: .exceptions))
        postalCode = try c.decodeIfPresent(String.self, forKey: .postalCode); cityName = try c.decodeIfPresent(String.self, forKey: .cityName)
        quartier = try c.decodeIfPresent(String.self, forKey: .quartier); tags = try c.decodeIfPresent([String].self, forKey: .tags)
        photo = try c.decodeIfPresent(Photo.self, forKey: .photo)
        badges = try? c.decodeIfPresent([String].self, forKey: .badges)
        specialties = try? c.decodeIfPresent([String].self, forKey: .specialties)
        likes = (try? c.decodeIfPresent(Int.self, forKey: .likes)) ?? 0; visites = (try? c.decodeIfPresent(Int.self, forKey: .visites)) ?? 0
        timezone = try? c.decodeIfPresent(String.self, forKey: .timezone)
    }

    func notice(_ hint: Hint?) -> (title: String, body: String) {
        let where_ = "\(shortName) est tout près : \(address). Touche pour voir ses horaires." // l'heure du passage nous est inconnue
        if let goal = hint?.goal, let left = hint?.left {
            return (left == 1 ? "Plus qu’un café pour « \(goal) »" : "Encore \(left) cafés pour « \(goal) »", where_)
        }
        return (hint == nil ? "Arrête-toi pour un café" : "Un café à découvrir", where_)
    }
}

extension Cafe.Photo {
    private enum K: String, CodingKey { case url, thumb, large, author, platform, alt, focal }
    /// Dans une extension : l'initialiseur par champs reste. Un point focal illisible ne fait perdre ni la photo ni le café : elle se cadre sans lui.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        self.init(url: try c.decodeIfPresent(String.self, forKey: .url), thumb: try c.decodeIfPresent(String.self, forKey: .thumb),
                  large: try c.decodeIfPresent(String.self, forKey: .large), author: try c.decodeIfPresent(String.self, forKey: .author),
                  platform: try c.decodeIfPresent(String.self, forKey: .platform), alt: try c.decodeIfPresent(String.self, forKey: .alt))
        focal = (try? c.decodeIfPresent(Cafe.Focal.self, forKey: .focal)) ?? nil
    }
}

enum Cafes {
    /// Les cafés qu'un nom seul ne distingue pas : même nom affiché qu'un autre de la liste.
    static func twins(_ cafes: [Cafe]) -> Set<String> { Set(Dictionary(grouping: cafes, by: \.shortName).values.filter { $0.count > 1 }.joined().map(\.id)) }
    /// iOS surveille 20 zones au plus par app et prévient en quelques minutes : 200 m laissent le temps au piéton. À 400 m d'écart, deux zones
    /// ne se chevauchent pas : jamais deux notifications au même endroit. `hush` : après l'une d'elles, tout le voisinage se tait.
    static let zoneRadius = 200.0, zoneGap = 400.0, zoneMax = 20, hush = 1000.0
    /// Le widget se tait au-delà : hors des villes du guide, « pas loin » serait faux.
    static let reach = 10_000.0

    /// Les cafés à surveiller : jamais visités, ouverts en ce moment, loin de ceux qui ont sonné ; d'abord ceux qui complètent un sticker, puis les plus proches.
    static func watchList(_ cafes: [Cafe], around here: CLLocation, hints: [String: Hint], rang: Set<String>, now: Date) -> [Cafe] {
        let quiet = cafes.filter { rang.contains($0.id) }.map { CLLocation(latitude: $0.lat, longitude: $0.lon) }
        let near = cafes.filter { cafe in hints[cafe.id]?.seen != true && cafe.staysOpen(from: now) && quiet.allSatisfy { cafe.meters(from: $0) >= hush } }
            .sorted { $0.meters(from: here) < $1.meters(from: here) }.prefix(zoneMax * 2)
        let hasGoal = { (c: Cafe) in hints[c.id]?.goal != nil }
        var kept: [Cafe] = []
        for cafe in near.filter(hasGoal) + near.filter({ !hasGoal($0) }) where kept.count < zoneMax {
            let spot = CLLocation(latitude: cafe.lat, longitude: cafe.lon)
            if kept.allSatisfy({ $0.meters(from: spot) >= zoneGap }) { kept.append(cafe) }
        }
        return kept
    }

    /// La liste publique, lue café par café : une fiche mal formée est écartée, pas toute la liste.
    struct Page: Decodable {
        let cafes: [Cafe]
        private enum K: String, CodingKey { case cafes }
        private struct Skip: Decodable {}
        init(from decoder: Decoder) throws {
            var list = try decoder.container(keyedBy: K.self).nestedUnkeyedContainer(forKey: .cafes), kept: [Cafe] = []
            while !list.isAtEnd {
                if let cafe = try? list.decode(Cafe.self) { kept.append(cafe) } else { _ = try list.decode(Skip.self) }
            }
            cafes = kept
        }
    }

    /// En activité seulement : la liste publique garde les fermetures temporaires. L'heure se vérifie avec isOpen(at:).
    static func load() async throws -> [Cafe] { try await fetch().filter { $0.status == "published" } }

    private static func fetch() async throws -> [Cafe] {
        var request = URLRequest(url: URL(string: "https://wheres.coffee/api/cafes.json")!, timeoutInterval: 10)
        do {
            return try JSONDecoder().decode(Page.self, from: await URLSession.shared.data(for: request).0).cafes
        } catch {
            request.cachePolicy = .returnCacheDataDontLoad // sans réseau : la dernière liste reçue
            return try JSONDecoder().decode(Page.self, from: await URLSession.shared.data(for: request).0).cafes
        }
    }

    /// « 120 m », « 1,2 km ».
    /// Dans une phrase : « à 120 m », ou « tout près ».
    static func at(meters: Double) -> String { (meters < 20 ? "" : "à ") + label(meters: meters) }
    static func label(meters: Double) -> String {
        if meters < 20 { return "tout près" } // à la porte, un nombre de mètres ne dit rien (src/lib/pres.ts)
        if meters < 995 { return "\(Int((meters / 10).rounded()) * 10)\u{00A0}m" }
        return String(format: "%.1f\u{00A0}km", locale: Locale(identifier: "fr_BE"), meters / 1000)
    }
}

/// Une position, une seule fois. Une instance par lecture, créée sur le fil principal (CLLocationManager y rappelle son délégué).
final class OneShotLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var asking: CheckedContinuation<Void, Never>?
    private var reading: CheckedContinuation<CLLocation?, Never>?

    /// Le système n'a encore jamais posé la question.
    var isUndecided: Bool { manager.authorizationStatus == .notDetermined }

    /// Vrai si la position est autorisée ; `ask` affiche la demande du système quand rien n'a encore été choisi.
    @MainActor func allowed(ask: Bool) async -> Bool {
        if ask && manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { asking = $0; manager.delegate = self; manager.requestWhenInUseAuthorization() }
        }
        return ![.notDetermined, .denied, .restricted].contains(manager.authorizationStatus)
    }

    /// iOS ne surveille une zone qu'avec la position exacte.
    var isPrecise: Bool { manager.accuracyAuthorization == .fullAccuracy }

    /// `precise` : une mesure GPS fraîche (tampon sur place), sinon une position de moins de 5 minutes suffit.
    @MainActor func current(precise: Bool = false) async -> CLLocation? {
        if !precise, let last = manager.location, last.timestamp.timeIntervalSinceNow > -300 { return last }
        let read: CLLocation? = await withCheckedContinuation {
            reading = $0
            manager.delegate = self
            manager.desiredAccuracy = precise ? kCLLocationAccuracyBest : kCLLocationAccuracyHundredMeters
            manager.requestLocation()
        }
        // Sans mesure, iOS rend la dernière position connue : trop vieille pour confirmer une visite.
        return precise && (read?.timestamp.timeIntervalSinceNow ?? 0) < -60 ? nil : read
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return } // iOS rappelle aussi dès que le délégué est posé
        asking?.resume()
        asking = nil
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { finish(locations.last) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { finish(manager.location) } // à défaut, la dernière connue
    private func finish(_ location: CLLocation?) {
        reading?.resume(returning: location)
        reading = nil
    }
}
