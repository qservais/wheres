// Choix des cafés surveillés et textes, sans simulateur :
// swiftc -parse-as-library ios/App/Shared/Cafes.swift scripts/proximite-test.swift -o /tmp/proximite && /tmp/proximite
import CoreLocation
import Foundation

@main struct Check {
    static func cafe(_ id: String, north meters: Double, hours: String = #"[{"weekday":0,"opens":"08:00","closes":"17:00"}]"#, exceptions: String = "[]") -> Cafe {
        let json = #"{"id":"\#(id)","status":"published","slug":"\#(id)","name":"Café \#(id) (Centre)","address":"rue \#(id) 1","lat":\#(50.64 + meters / 111_195),"lon":5.57,"citySlug":"liege","countrySlug":"belgique","hours":\#(hours),"exceptions":\#(exceptions)}"#
        return try! JSONDecoder().decode(Cafe.self, from: Data(json.utf8))
    }

    static func main() {
        let here = CLLocation(latitude: 50.64, longitude: 5.57)
        let monday = ISO8601DateFormatter().date(from: "2026-12-21T09:00:00Z")!, tuesday = monday.addingTimeInterval(86400)
        func ids(_ cafes: [Cafe], _ hints: [String: Hint] = [:], rang: Set<String> = [], at now: Date? = nil) -> [String] {
            Cafes.watchList(cafes, around: here, hints: hints, rang: rang, now: now ?? monday).map(\.id)
        }
        let row = [cafe("a", north: 0), cafe("b", north: 100), cafe("c", north: 350), cafe("d", north: 700), cafe("e", north: 1200)]
        precondition(ids(row) == ["a", "d", "e"], "400 m entre deux zones, du plus proche au plus loin")
        precondition(ids(row, ["a": Hint(seen: true), "b": Hint(goal: "Outremeuse", left: 1)]) == ["b", "d", "e"], "déjà visité : exclu")
        precondition(ids(row, ["c": Hint(goal: "Outremeuse", left: 1)]) == ["c", "e"], "le café qui complète un sticker passe devant ses voisins")
        precondition(ids(row, rang: ["a"]) == ["e"], "après une notification, 1 km de silence")
        precondition(ids(row, at: tuesday).isEmpty, "fermé tout le jour : pas surveillé")
        // RT-42-02 : un café qui ouvre à 13 h a invité à 9 h 30. Ouvert maintenant et dans une heure, ou rien.
        func at(_ hour: Double) -> Date { monday.addingTimeInterval((hour - 10) * 3600) } // monday : 10 h à Bruxelles
        let tard = cafe("s", north: 0, hours: #"[{"weekday":0,"opens":"13:00","closes":"18:00"}]"#)
        precondition(ids([tard], at: at(9.5)).isEmpty && ids([tard], at: at(12.5)).isEmpty, "pas encore ouvert : pas surveillé")
        precondition(ids([tard], at: at(13)) == ["s"] && ids([tard], at: at(16.9)) == ["s"], "ouvert, et encore dans une heure : surveillé")
        precondition(ids([tard], at: at(17.1)).isEmpty && ids([tard], at: at(20)).isEmpty, "ferme dans l'heure, ou fermé : pas surveillé")
        precondition(ids([cafe("x", north: 0, hours: "[]")]).isEmpty, "horaires inconnus : pas surveillé")
        // Férié sans annonce : le serveur l'envoie ainsi (appTimes, src/domain/cafes.ts), champ inconnu compris.
        let ferie = #"[{"date":"2026-12-21","closed":true,"opens":null,"closes":null,"unconfirmed":true}]"#
        precondition(ids([cafe("f", north: 0, exceptions: ferie)]).isEmpty, "férié sans annonce : pas surveillé")
        precondition(!cafe("f", north: 0, exceptions: ferie).isOpen(at: monday), "férié sans annonce : pas « ouvert » dans le widget")
        let both = #"[{"weekday":0,"opens":"08:00","closes":"17:00"},{"weekday":1,"opens":"08:00","closes":"17:00"}]"#
        precondition(ids([cafe("g", north: 0, hours: both, exceptions: ferie)]).isEmpty, "ouvert seulement le lendemain : pas surveillé")
        precondition(!cafe("g", north: 0, hours: both, exceptions: ferie).isOpen(at: monday), "ouvert le lendemain : pas ouvert aujourd'hui")
        precondition(ids((0..<40).map { cafe("n\($0)", north: Double($0) * 410) }).count == 20, "20 zones au plus")

        precondition(row[0].notice(nil).title == "Un café à découvrir", "l'heure du passage est inconnue : on n'invite pas à s'arrêter")
        precondition(row[0].notice(Hint()).title == "Un café à découvrir")
        precondition(row[0].notice(Hint(goal: "Outremeuse", left: 1)).title == "Plus qu’un café pour « Outremeuse »")
        precondition(row[0].notice(Hint(goal: "Outremeuse", left: 3)).title == "Encore 3 cafés pour « Outremeuse »")
        precondition(row[0].notice(nil).body == "Café a est tout près : rue a 1. Touche pour voir ses horaires.")
        print("proximité : ok")
    }
}
