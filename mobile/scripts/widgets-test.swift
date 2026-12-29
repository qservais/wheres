// Message du widget « Un café près d'ici » selon l'heure et l'ouverture, sans simulateur. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/{Cafes,StickerBook}.swift ios/App/Widget/NearbyEntry.swift scripts/widgets-test.swift -o /tmp/widgets && /tmp/widgets
import CoreLocation
import Foundation

@main struct Check {
    static func cafe(_ id: String, north meters: Double, _ opens: String, _ closes: String, hours: String? = nil, exceptions: String = "[]") -> Cafe {
        let days = hours ?? "[" + (0...6).map { #"{"weekday":\#($0),"opens":"\#(opens)","closes":"\#(closes)"}"# }.joined(separator: ",") + "]"
        let json = #"{"id":"\#(id)","status":"published","slug":"\#(id)","name":"Café \#(id)","address":"rue \#(id) 1","lat":\#(50.64 + meters / 111_195),"lon":5.57,"citySlug":"liege","countrySlug":"belgique","hours":\#(days),"exceptions":\#(exceptions)}"#
        return try! JSONDecoder().decode(Cafe.self, from: Data(json.utf8))
    }
    static func next(_ json: String) -> StickerBook.Next { try! JSONDecoder().decode(StickerBook.Next.self, from: Data(json.utf8)) }

    static func main() async {
        let here = CLLocation(latitude: 50.64, longitude: 5.57)
        let day = [cafe("a", north: 100, "08:00", "17:00"), cafe("b", north: 900, "10:00", "18:00")]
        // Lundi 21/12/2026, heure de Bruxelles (UTC+1), quel que soit le fuseau du téléphone.
        func at(_ time: String) -> Date { ISO8601DateFormatter().date(from: "2026-12-21T\(time):00+01:00")! }
        func line(_ time: String, _ cafes: [Cafe]? = nil, _ goal: StickerBook.Next? = nil) -> [NearbyEntry] { NearbyEntry.timeline(cafes ?? day, around: here, next: goal, from: at(time)) }
        func now(_ time: String, _ cafes: [Cafe]? = nil, _ goal: StickerBook.Next? = nil) -> String { let e = line(time, cafes, goal)[0]; return "\(e.message.text) \(e.spot?.name ?? "-")" }

        precondition(now("09:00") == "Bonjour café ! Café a")
        precondition(now("06:00") == "Bonjour café ! -", "avant l'ouverture : ni « demain », ni café")
        precondition(now("12:00") == "Un café pas loin ? Café a")
        precondition(now("15:00") == "Un café de plus ? Café a")
        precondition(now("17:30") == "Un café de plus ? Café b", "a est fermé")
        precondition(now("18:30") == "On se retrouve demain ? -", "tout est fermé")
        precondition(now("20:00", [cafe("bar", north: 50, "10:00", "02:00")]) == "On se retrouve demain ? -", "le soir")
        precondition(now("12:00", [cafe("a", north: 0, "08:00", "17:00", exceptions: #"[{"date":"2026-12-21","closed":true}]"#)]) == "On se retrouve demain ? -", "fermeture exceptionnelle")

        let last = next(#"{"name":"Outremeuse","left":1,"cafe":true}"#)
        precondition(now("15:00", nil, last) == "Plus qu’un café ! Café a")
        precondition(now("09:00", nil, last) == "Bonjour café ! Café a")
        precondition(now("18:30", nil, last) == "On se retrouve demain ? -")
        for goal in [#"{"name":"Outremeuse","left":2,"cafe":true}"#, #"{"name":"3 villes","left":1,"cafe":false}"#, #"{"name":"Outremeuse","left":1}"#] {
            precondition(now("15:00", nil, next(goal)) == "Un café de plus ? Café a", goal)
        }
        precondition(last.line == "Plus qu’un café pour « Outremeuse »")
        precondition(next(#"{"name":"3 villes","left":1,"cafe":false}"#).line == "Encore 1 pour « 3 villes »")
        precondition(next(#"{"name":"Centre","left":2,"cafe":true}"#).line == "Encore 2 cafés pour « Centre »")
        precondition(next(#"{"name":"Centre","left":2}"#).line == "Encore 2 pour « Centre »", "unité inconnue : on ne la devine pas")

        precondition(now("12:00", []) == "Explorer -")
        precondition(now("12:00", [cafe("x", north: 0, "", "", hours: "[]")]) == "Explorer -", "horaires inconnus")
        precondition(now("12:00", [cafe("loin", north: 25_000, "08:00", "17:00")]) == "Explorer -", "hors des villes du guide")

        let all = line("09:07")
        precondition(all.map { "\($0.message.text) \($0.spot?.name ?? "-")" } == ["Bonjour café ! Café a", "Un café pas loin ? Café a", "Un café de plus ? Café a", "Un café de plus ? Café b", "On se retrouve demain ? -", "Explorer -"])
        precondition(all.map(\.date) == [at("09:07"), at("11:00"), at("14:00"), at("17:00"), at("18:00"), at("21:15")], "aux changements seulement, puis plus rien d'affirmé")
        for entry in line("05:00") where entry.spot != nil { precondition(day.contains { $0.shortName == entry.spot!.name && $0.isOpen(at: entry.date) }, "jamais un café fermé") }

        // Le café et ce qui s'écrit dessous.
        precondition(line("15:00", nil, last)[0].detail == "Dernier pour «\u{00A0}Outremeuse\u{00A0}»")
        precondition(line("12:00")[0].detail == "rue a 1")
        precondition(line("15:00", nil, last)[0].mention == "Plus qu’un café !" && line("18:30", nil, last)[0].mention == nil)
        precondition(line("15:00")[0].mention == nil && line("09:00", nil, last)[0].mention == nil, "seulement quand ce café complète un sticker")
        precondition(NearbyEntry(manque: nil).court == "Ouvrir la carte" && !NearbyEntry(manque: nil).detail.contains("Hors ligne"), "cause inconnue : rien d'affirmé")
        precondition(NearbyEntry(manque: .reseau).detail.hasPrefix("Hors ligne"))
        precondition(NearbyEntry(manque: .position).spot == nil && NearbyEntry(manque: .position).court == "Position à activer")

        // Un dessin qui manque emporte son nom ; un sticker réservé au membre n'est ni montré, ni nommé.
        func sticker(_ name: String, _ art: String? = nil) -> StickerBook.Sticker { .init(name: name, art: art ?? "/brand/stickers/png/\(name).png") }
        let book = StickerBook(total: 5, stickers: [sticker("a"), sticker("secret", "/api/me/secrets/x.png"), sticker("b"), sticker("c"), sticker("d")])
        func noms(_ n: Int, la: Set<String>) async -> [String] {
            var asked: [String] = []
            let poses = await book.poses(n) { s, _, _ in asked.append(s.name); return la.contains(s.name) ? "dessin \(s.name)" : nil }
            precondition(poses.allSatisfy { $0.dessin == "dessin \($0.sticker.name)" } && !asked.contains("secret"))
            return poses.map(\.sticker.name)
        }
        var got = await noms(3, la: ["a", "b", "c", "d"]); precondition(got == ["a", "b", "c"])
        got = await noms(3, la: ["b", "c", "d"]); precondition(got == ["b", "c", "d"], "le héros est le premier dessin arrivé, avec son nom")
        got = await noms(2, la: []); precondition(got.isEmpty)
        got = await noms(0, la: ["a"]); precondition(got.isEmpty)
        var reseau: [Bool] = []
        _ = await book.poses(4) { _, _, ouvert -> String? in reseau.append(ouvert); return nil }
        precondition(reseau == [true, true, false, false], "deux échecs : on n'attend plus le réseau")
        print("widgets : ok")
    }
}
