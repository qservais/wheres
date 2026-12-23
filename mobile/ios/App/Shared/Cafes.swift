import CoreLocation
import Foundation

// Partagé par l'app (NearbyPlugin) et le widget. La position ne quitte jamais l'appareil : on télécharge la liste publique, on compare ici.
struct Cafe: Decodable {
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

    struct Hours: Decodable { let weekday: Int, opens: String, closes: String } // 0 = lundi
    struct Exception: Decodable { let date: String, closed: Bool, opens: String?, closes: String? }

    /// Sans l'antenne entre parenthèses, comme splitCafeName (src/lib/names.ts) : la place manque, et l'adresse suit.
    var shortName: String { name.replacingOccurrences(of: #"\s*\([^()]+\)\s*$"#, with: "", options: .regularExpression) }
    var url: URL { URL(string: "https://wheres.coffee/fr/\(countrySlug)/\(citySlug)/\(slug)/")! }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
    func meters(from here: CLLocation) -> Double { here.distance(from: CLLocation(latitude: lat, longitude: lon)) }

    // shortcut: tous les cafés sont à l'heure de Bruxelles ; un fuseau par ville le jour où le guide sort de cette zone.
    private static let calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Brussels")!; return c }()

    /// Ouvert à cet instant d'après nos horaires relevés. Horaires inconnus = faux : on n'envoie personne au hasard.
    func isOpen(at date: Date) -> Bool {
        let c = Self.calendar.dateComponents([.hour, .minute], from: date)
        let now = String(format: "%02d:%02d", c.hour!, c.minute!)
        let eve = Self.calendar.date(byAdding: .day, value: -1, to: date)!
        // Une fermeture avant l'ouverture (« 14:00 à 02:00 ») tombe le lendemain.
        return slots(on: date).contains { $0.opens <= now && (now < $0.closes || $0.closes <= $0.opens) }
            || slots(on: eve).contains { $0.closes <= $0.opens && now < $0.closes }
    }

    private func slots(on date: Date) -> [(opens: String, closes: String)] {
        let c = Self.calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        let day = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        let special = (exceptions ?? []).filter { $0.date == day }
        guard special.isEmpty else {
            if special.contains(where: \.closed) { return [] }
            return special.compactMap { e in e.opens.flatMap { o in e.closes.map { (o, $0) } } }
        }
        return (hours ?? []).filter { $0.weekday == (c.weekday! + 5) % 7 }.map { ($0.opens, $0.closes) } // Calendar : 1 = dimanche
    }
}

enum Cafes {
    private struct Page: Decodable { let cafes: [Cafe] }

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

    /// Du plus proche au plus loin, sans deux cafés à moins de `gap` mètres l'un de l'autre : traverser le centre ne fait pas sonner dix fois.
    static func spread(_ cafes: [Cafe], around here: CLLocation, gap: Double, max: Int) -> [Cafe] {
        var kept: [Cafe] = []
        for cafe in cafes.sorted(by: { $0.meters(from: here) < $1.meters(from: here) }) where kept.count < max {
            let spot = CLLocation(latitude: cafe.lat, longitude: cafe.lon)
            if kept.allSatisfy({ $0.meters(from: spot) >= gap }) { kept.append(cafe) }
        }
        return kept
    }

    /// « 120 m », « 1,2 km ».
    static func label(meters: Double) -> String {
        if meters < 995 { return "\(Swift.max(10, Int((meters / 10).rounded()) * 10)) m" }
        return String(format: "%.1f km", locale: Locale(identifier: "fr_BE"), meters / 1000)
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
