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

    /// Sans l'antenne entre parenthèses, comme splitCafeName (src/lib/names.ts) : la place manque, et l'adresse suit.
    var shortName: String { name.replacingOccurrences(of: #"\s*\([^()]+\)\s*$"#, with: "", options: .regularExpression) }
    var url: URL { URL(string: "https://wheres.coffee/fr/\(countrySlug)/\(citySlug)/\(slug)/")! }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
    func meters(from here: CLLocation) -> Double { here.distance(from: CLLocation(latitude: lat, longitude: lon)) }
}

enum Cafes {
    private struct Page: Decodable { let cafes: [Cafe] }

    /// Ouverts seulement : la liste publique garde les fermetures temporaires, on n'envoie personne devant une porte close.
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

    /// Vrai si la position est autorisée ; `ask` affiche la demande du système quand rien n'a encore été choisi.
    @MainActor func allowed(ask: Bool) async -> Bool {
        if ask && manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { asking = $0; manager.delegate = self; manager.requestWhenInUseAuthorization() }
        }
        return ![.notDetermined, .denied, .restricted].contains(manager.authorizationStatus)
    }

    /// iOS ne surveille une zone qu'avec la position exacte.
    var isPrecise: Bool { manager.accuracyAuthorization == .fullAccuracy }

    @MainActor func current() async -> CLLocation? {
        if let last = manager.location, last.timestamp.timeIntervalSinceNow > -300 { return last }
        return await withCheckedContinuation {
            reading = $0
            manager.delegate = self
            manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            manager.requestLocation()
        }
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
