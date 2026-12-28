// Progression et prochain café du Coffee Tour, sans simulateur :
// swiftc -parse-as-library ios/App/Shared/Cafes.swift ios/App/Shared/CoffeeTour.swift scripts/tour-test.swift -o /tmp/tour && /tmp/tour
import Foundation

@main struct Check {
    static func cafe(_ id: String, hours: String = #"[{"weekday":0,"opens":"08:00","closes":"17:00"}]"#, exceptions: String = "[]") -> Cafe {
        let json = #"{"id":"\#(id)","status":"published","slug":"\#(id)","name":"Café \#(id) (Centre)","address":"rue 1","lat":50.64,"lon":5.57,"citySlug":"liege","countrySlug":"belgique","hours":\#(hours),"exceptions":\#(exceptions)}"#
        return try! JSONDecoder().decode(Cafe.self, from: Data(json.utf8))
    }

    static func main() {
        let monday = ISO8601DateFormatter().date(from: "2026-12-21T09:00:20Z")! // 10 h à Bruxelles
        let ids = ["a", "b", "c"]
        func at(_ cafes: [Cafe], seen: Set<String> = [], now: Date? = nil) -> (state: TourState, until: Date?) { TourState.at(now ?? monday, ids: ids, seen: seen, cafes: cafes) }
        let open = [cafe("c"), cafe("b"), cafe("a")]

        let start = at(open)
        precondition(start.state.count == "0 café sur 3" && start.state.next?.name == "Café a", "départ : le premier de l'ordre de marche, pas de la liste")
        precondition(start.state.next?.url.absoluteString == "https://wheres.coffee/fr/belgique/liege/a/", "lien direct vers la fiche")
        precondition(start.until == ISO8601DateFormatter().date(from: "2026-12-21T16:00:00Z"), "périmé à la fermeture, 17 h")

        let two = at(open, seen: ["a", "b", "ailleurs"])
        precondition(two.state.count == "2 cafés sur 3" && two.state.next?.name == "Café c" && !two.state.isFinished, "une visite hors du tour ne compte pas")

        let shut = cafe("a", exceptions: #"[{"date":"2026-12-21","closed":true}]"#)
        precondition(at([shut, cafe("b")]).state.next?.name == "Café b", "fermeture exceptionnelle : sauté")
        precondition(at([cafe("b")]).state.next?.name == "Café b", "plus dans la liste publique : sauté")
        let unknown = at([shut, cafe("b", hours: "[]")])
        precondition(unknown.state.next?.name == "Café b" && unknown.until == nil, "horaires inconnus : proposé, on ne le sait pas fermé")
        precondition(at(open, now: monday.addingTimeInterval(10 * 3600)).state.next == nil, "tout est fermé : aucun prochain café")
        precondition(at([], seen: ["a"]).state == TourState(done: 1, total: 3, next: nil), "liste injoignable : la progression reste")

        let end = at(open, seen: Set(ids))
        precondition(end.state.isFinished && end.state.next == nil && end.until == nil, "tour fini")

        precondition(TourMoment(start.state, stale: false).title == "Café a" && TourMoment(start.state, stale: false).spoken == "Prochain café : Café a", "le ticket nomme le prochain café")
        let late = TourMoment(start.state, stale: true)
        precondition(late == .paused && late.stop == nil && ![late.title, late.caption, late.spoken].contains { $0.contains("Café a") }, "périmé : le café n'est plus proposé, ni nommé")
        precondition(TourMoment(at([]).state, stale: false) == .paused, "aucun prochain café : la suite est dans l'app")
        precondition(TourMoment(end.state, stale: true) == .finished, "un tour fini reste fini")
        print("tour : ok")
    }
}
